import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/app_data.dart';
import '../storage/credential_store.dart';

class WebDavException implements Exception {
  WebDavException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => 'WebDavException($statusCode): $message';
}

class WebDavPreconditionException extends WebDavException {
  WebDavPreconditionException(super.message) : super(statusCode: 412);
}

class WebDavSnapshot {
  WebDavSnapshot({this.document, this.etag, this.rawJson});
  final AppData? document;
  final String? etag;
  final String? rawJson;

  bool get exists => document != null;
}

/// Minimal WebDAV client for a single JSON sync file.
///
/// It only uses GET / PUT / MKCOL / PROPFIND with HTTP Basic auth, which is the
/// subset supported by Nutstore's WebDAV endpoint. The client intentionally
/// stays on native platforms: browser WebDAV is blocked by CORS and the Web
/// build is defined as a lightweight, browser-local edition.
class WebDavClient {
  WebDavClient({
    required this.account,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 30),
  }) : _http = httpClient ?? http.Client();

  final WebDavAccount account;
  final Duration timeout;
  final http.Client _http;

  void close() => _http.close();

  String get _base {
    final trimmed = account.baseUrl.trim();
    return trimmed.endsWith('/') ? trimmed : '$trimmed/';
  }

  List<String> get _remoteSegments => account.remotePath
      .trim()
      .split('/')
      .where((segment) => segment.isNotEmpty)
      .toList(growable: false);

  Uri get fileUri => _uriFor(_remoteSegments);

  Uri _uriFor(List<String> segments, {bool directory = false}) {
    final path = segments.map(Uri.encodeComponent).join('/');
    final suffix = directory && path.isNotEmpty ? '/' : '';
    return Uri.parse('$_base$path$suffix');
  }

  Map<String, String> get _authHeaders => <String, String>{
    'Authorization':
        'Basic ${base64Encode(utf8.encode('${account.username}:${account.password}'))}',
  };

  Future<http.Response> _send(
    String method,
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    List<int>? bodyBytes,
  }) async {
    final request = http.Request(method, uri)
      ..followRedirects = true
      ..headers.addAll(_authHeaders)
      ..headers.addAll(headers);
    if (bodyBytes != null) request.bodyBytes = bodyBytes;
    final streamed = await _http.send(request).timeout(timeout);
    return http.Response.fromStream(streamed).timeout(timeout);
  }

  Never _failForStatus(http.Response response, String action) {
    final code = response.statusCode;
    if (code == 401 || code == 403) {
      throw WebDavException('坚果云账号或应用密码无效，无法$action。', statusCode: code);
    }
    if (code == 412) {
      throw WebDavPreconditionException('云端文件在同步期间被其他设备修改。');
    }
    if (code == 507) {
      throw WebDavException('坚果云空间不足，无法$action。', statusCode: code);
    }
    final detail = response.body.trim();
    final suffix = detail.isEmpty
        ? ''
        : '（HTTP $code：${detail.length > 160 ? '${detail.substring(0, 160)}…' : detail}）';
    throw WebDavException('无法$action（HTTP $code）$suffix', statusCode: code);
  }

  /// Sends a shallow PROPFIND request to verify connectivity and credentials.
  Future<void> testConnection() async {
    try {
      final response = await _send(
        'PROPFIND',
        Uri.parse(_base),
        headers: const <String, String>{'Depth': '0'},
      );
      if (response.statusCode == 207 || response.statusCode == 200) return;
      _failForStatus(response, '验证连接');
    } on TimeoutException {
      throw WebDavException('连接坚果云超时，请检查网络后重试。');
    } on WebDavException {
      rethrow;
    } catch (error) {
      throw WebDavException('无法连接坚果云：$error');
    }
  }

  Future<bool> _ensureRemoteDirectory() async {
    final segments = _remoteSegments;
    if (segments.length <= 1) return true;
    for (var i = 1; i < segments.length; i++) {
      final directoryUri = _uriFor(segments.sublist(0, i), directory: true);
      final response = await _send('MKCOL', directoryUri);
      final code = response.statusCode;
      if (code == 201 ||
          code == 200 ||
          code == 204 ||
          code == 405 ||
          code == 301) {
        continue;
      }
      if (code == 401 || code == 403 || code == 409) {
        _failForStatus(response, '创建云端目录');
      }
      // Some implementations return a redirect body for an existing folder;
      // only treat unknown statuses as errors when the folder is definitely absent.
      if (code >= 500) _failForStatus(response, '创建云端目录');
    }
    return true;
  }

  Future<WebDavSnapshot> download() async {
    try {
      final response = await _send('GET', fileUri);
      final code = response.statusCode;
      if (code == 404) {
        return WebDavSnapshot();
      }
      if (code != 200) _failForStatus(response, '读取云端数据');
      final raw = utf8.decode(response.bodyBytes).replaceFirst('\ufeff', '');
      if (raw.trim().isEmpty) return WebDavSnapshot();
      final dynamic decoded;
      try {
        decoded = jsonDecode(raw);
      } on FormatException {
        throw WebDavException('云端同步文件不是有效的 JSON，已停止同步以保护本地数据。');
      }
      if (decoded is! Map) {
        throw WebDavException('云端同步文件结构无效，已停止同步以保护本地数据。');
      }
      final AppData document;
      try {
        document = AppData.fromJson(Map<String, dynamic>.from(decoded));
      } catch (error) {
        throw WebDavException('云端同步文件内容无法解析：$error');
      }
      return WebDavSnapshot(
        document: document,
        etag: response.headers['etag'],
        rawJson: raw,
      );
    } on TimeoutException {
      throw WebDavException('读取云端数据超时，请检查网络后重试。');
    } on WebDavException {
      rethrow;
    } catch (error) {
      throw WebDavException('读取坚果云数据失败：$error');
    }
  }

  /// Uploads [jsonDocument] and returns the new ETag from the response.
  ///
  /// [etag] performs an optimistic-lock update (`If-Match`); when
  /// [ifNoneMatch] is true the request creates the file only if it still does
  /// not exist (`If-None-Match: *`).
  Future<String?> upload(
    String jsonDocument, {
    String? etag,
    bool ifNoneMatch = false,
  }) async {
    try {
      await _ensureRemoteDirectory();
      final headers = <String, String>{
        'Content-Type': 'application/json; charset=utf-8',
      };
      if (etag != null && etag.isNotEmpty) {
        headers['If-Match'] = etag;
      } else if (ifNoneMatch) {
        headers['If-None-Match'] = '*';
      }
      final response = await _send(
        'PUT',
        fileUri,
        headers: headers,
        bodyBytes: utf8.encode(jsonDocument),
      );
      final code = response.statusCode;
      if (code == 200 || code == 201 || code == 204) {
        return response.headers['etag'];
      }
      _failForStatus(response, '上传数据');
    } on TimeoutException {
      throw WebDavException('上传数据超时，请确认网络后重试。');
    } on WebDavException {
      rethrow;
    } catch (error) {
      throw WebDavException('上传坚果云数据失败：$error');
    }
  }
}
