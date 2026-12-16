import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const String kDefaultWebDavBaseUrl = 'https://dav.jianguoyun.com/dav/';
const String kDefaultWebDavRemotePath = 'eMemo/eMemo-sync.json';

class WebDavAccount {
  const WebDavAccount({
    this.baseUrl = kDefaultWebDavBaseUrl,
    this.remotePath = kDefaultWebDavRemotePath,
    this.username = '',
    this.password = '',
  });

  final String baseUrl;
  final String remotePath;
  final String username;
  final String password;

  bool get isConfigured =>
      baseUrl.trim().isNotEmpty &&
      remotePath.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      password.isNotEmpty;

  WebDavAccount copyWith({
    String? baseUrl,
    String? remotePath,
    String? username,
    String? password,
  }) {
    return WebDavAccount(
      baseUrl: baseUrl ?? this.baseUrl,
      remotePath: remotePath ?? this.remotePath,
      username: username ?? this.username,
      password: password ?? this.password,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'baseUrl': baseUrl,
    'remotePath': remotePath,
    'username': username,
    'password': password,
  };

  factory WebDavAccount.fromJson(Map<String, dynamic> json) {
    return WebDavAccount(
      baseUrl: json['baseUrl'] as String? ?? kDefaultWebDavBaseUrl,
      remotePath: json['remotePath'] as String? ?? kDefaultWebDavRemotePath,
      username: json['username'] as String? ?? '',
      password: json['password'] as String? ?? '',
    );
  }
}

abstract class CredentialStore {
  Future<WebDavAccount?> load();
  Future<void> save(WebDavAccount account);
  Future<void> clear();
}

/// Stores Nutstore address, account and app password in the platform secure
/// storage (Windows Credential Manager / Android Keystore).
class SecureCredentialStore implements CredentialStore {
  SecureCredentialStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _key = 'eMemo_webdav_account_v1';
  final FlutterSecureStorage _storage;

  @override
  Future<WebDavAccount?> load() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return WebDavAccount.fromJson(Map<String, dynamic>.from(decoded));
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> save(WebDavAccount account) async {
    await _storage.write(key: _key, value: jsonEncode(account.toJson()));
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _key);
  }
}

class MemoryCredentialStore implements CredentialStore {
  MemoryCredentialStore([this._account]);
  WebDavAccount? _account;

  @override
  Future<WebDavAccount?> load() async => _account;

  @override
  Future<void> save(WebDavAccount account) async {
    _account = account;
  }

  @override
  Future<void> clear() async {
    _account = null;
  }
}
