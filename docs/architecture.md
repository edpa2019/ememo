# eMemo 架构设计

本文档描述 eMemo 1.0 的分层结构、核心数据流、同步合并协议、通知适配与扩展方式。需求边界见 [需求确认基线](requirements-confirmation.md)。

## 1. 设计目标与约束

1. **单人、本地优先**：没有自建账号与后端服务；离线必须可完整使用。
2. **三端一致**：Windows、Android、Web 共享领域模型、业务规则与大部分 UI。
3. **可开源、可二次开发**：领域规则与合并算法是纯 Dart 代码，不依赖 Flutter；界面只通过单一控制器改数据。
4. **不静默覆盖用户数据**：同步采用三方合并，冲突保留副本；删除使用墓碑且永久优先；远端文件消失不触发误删。
5. **平台差异显式化**：Web 端是明确的轻量版（不同步、不提醒），不通过伪实现掩盖浏览器限制。

## 2. 分层结构

```text
┌──────────────────────────────────────────────────────────────┐
│ features/   Shell / Todo / Memo / Settings / Common widgets  │
│             只负责展示与交互；通过 AppScope 读取状态、调用控制器 │
├──────────────────────────────────────────────────────────────┤
│ state/      AppController (ChangeNotifier) + AppScope         │
│             唯一可变状态入口：导航、任务/备忘、同步、备份、通知   │
├──────────────────────────────────────────────────────────────┤
│ domain/     models/ + todo_rules + merge + backup_codec        │
│             纯 Dart：不导入 Flutter、网络或平台插件              │
├──────────────────────────────────────────────────────────────┤
│ core/       storage/  sync/  notifications/  files/  theme     │
│             平台与基础设施适配器，可替换实现                    │
└──────────────────────────────────────────────────────────────┘
```

依赖方向严格自上而下：`features → state → domain`，`state → core`；`domain` 不反向依赖任何层。`core/notifications/reminder_scheduler_factory.dart` 通过条件导入在 Web 使用 no-op，在 IO 平台使用 `flutter_local_notifications`。

## 3. 领域模型

### 3.1 聚合根 `AppData`

`AppData` 是本地持久化、WebDAV 同步文件与 JSON 备份载荷的根对象：

| 字段 | 说明 |
| --- | --- |
| `schemaVersion` | 当前为 `1`；高于应用支持版本的数据/备份会被拒绝 |
| `lists` | `TaskListModel[]`，包含墓碑 |
| `tasks` | `TaskModel[]`，包含墓碑 |
| `memos` | `MemoModel[]`，包含墓碑 |

所有实体使用字符串 UUID（生成器 `uuid` 包）作为 `id`，所有实体都有 `createdAt` / `updatedAt` / `deletedAt`。**物理删除从不发生**：删除即写入 `deletedAt` 墓碑，确保同步传播与防复活。墓碑不会展示在界面中。

时间编码（`lib/domain/date_values.dart`）：

- 时间戳（创建、更新、删除、完成、我的一天加入时间、提醒时刻）：UTC ISO-8601 字符串（如 `2026-12-16T12:00:00.000Z`），读取时转本地时区。
- 日历日期（截止日期、重复结束日期）：`yyyy-MM-dd` 字符串，读取时构造本地零点；跨时区保持“同一天”。

### 3.2 `TaskListModel`

`id`、`name`、`colorValue`（ARGB int）、`createdAt`、`updatedAt`、`deletedAt`。侧边栏按 `createdAt` 升序展示；颜色从 12 色 `kListPalette` 中优先选择未使用颜色。

### 3.3 `TaskModel`

| 字段 | 作用 |
| --- | --- |
| `listId` | 所属自定义清单；必须指向未删除清单才会出现在视图中 |
| `title` / `notes` | 标题与备注（搜索范围包含两者，另含子步骤标题） |
| `dueDate` | 截止日期（日历日期，可为空） |
| `reminderAt` | 提醒绝对时刻（可为空；每条任务首版一个提醒） |
| `isImportant` | 重要标记 |
| `isCompleted` / `completedAt` | 完成状态与完成时刻 |
| `steps` | 内嵌 `TaskStepModel[]`（id、title、isCompleted） |
| `recurrence` | `RecurrenceRule?`（frequency、interval 1–999、endDate 可选） |
| `inMyDay` / `myDayAddedAt` / `myDaySortOrder` | “我的一天”成员标记、加入时间、手动排序值 |
| `sortOrder` | 所属清单内排序值（浮点，新任务插入顶部取最小值 − 1） |
| `seriesId` / `spawnedNextTaskId` | 重复任务系列标识；已生成的下一次任务 id，用于防重复生成 |

任务管理规则集中在 `lib/domain/todo_rules.dart`：

- **视图选择**：
  - 我的一天：`inMyDay && !isCompleted`，按 `myDaySortOrder` 升序；
  - 重要：`isImportant`；
  - 已计划：`dueDate != null || reminderAt != null` 的未完成任务；
  - 全部：所有未完成任务；
  - 自定义清单：`listId` 匹配。
  - 以上均过滤墓碑与所属清单不可用的任务。
- **已完成折叠区**：默认折叠，按完成时间倒序；“我的一天”只显示 `inMyDay && completedAt` 为今天的已完成项。若之后取消完成，只要已跨天滚动就不再回到“我的一天”。
- **我的一天跨天滚动**：`applyMyDayRollover` 清除“昨天或更早完成”的 `inMyDay` 标记并清空排序/加入时间；未完成项保留。由初始化、应用恢复前台、跨午夜定时器触发。
- **重复规则推进**（`nextOccurrenceDate`）：
  - 以原始截止日期为锚点，按 `interval` 步进；
  - 返回**严格晚于完成日**的第一个计划日期（逾期会跳过已错过的周期，提前完成仍按原节拍）；
  - 月末 / 闰年采用“钳制到目标月最后一天，但锚点日不变”（1 月 31 日 → 2 月 28 日 → 3 月 31 日；2 月 29 日 → 次年 2 月 28 日）；
  - 候选日期晚于 `endDate` 时返回 `null`（结束日期包含当天）。
- **完成后生成下一次**：仅当 `recurrence != null && dueDate != null && spawnedNextTaskId == null` 时调用 `buildNextOccurrence`。新实例保留标题、备注、清单、重要标记、重复规则与排序值；子步骤文本保留但全部重置为未完成并生成新 id；提醒时间按相对截止日期的偏移平移（保持本地墙钟时间）；不继承“我的一天”与完成状态；`seriesId` 沿用原系列或取原任务 id。原任务记录 `spawnedNextTaskId`，因此取消完成再重新完成不会重复生成。
- **清除截止日期**同时清除重复规则（重复任务必须有锚点）。设置重复规则时若没有截止日期，自动设为今天。

### 3.4 `MemoModel`

`id`、`title`、`body`、`tags`（字符串列表，去重忽略大小写）、`category`（单值）、`isPinned`、`isArchived`、`linkedTaskIds`、`createdAt`、`updatedAt`、`deletedAt`。

- 排序：置顶优先，其次 `updatedAt` 倒序，id 作为稳定兜底。
- 列表过滤：默认隐藏归档；已置顶过滤归档；已归档只显示归档。标签 / 分类 / 全文搜索（标题 + 正文，大小写不敏感）为叠加条件。
- 任务关联存储在 Memo 一侧（`linkedTaskIds`）；任务被删除或清单级联删除时，控制器会从所有备忘录中移除对应 id 并更新这些备忘录的时间戳。
- 备忘的显示标题为空时 UI 兜底为“无标题备忘录”；数据层不强制标题非空，便于边写边存。

## 4. 状态管理与数据流

`AppController`（`lib/state/app_controller.dart`）是唯一可写状态入口，通过 `AppScope`（`InheritedNotifier<AppController>`）提供给组件树；组件用 `AppScope.of(context)` 订阅变更，事件回调使用 `AppScope.of(context, listen: false)` 避免无谓订阅。

一次典型写操作：

```text
UI event
  → AppController.<mutation>(...)
  → 校验并生成新的不可变 AppData 快照（更新 updatedAt）
  → _commit():
       _syncRevision++                   ① 记录本地修订号，用于发现同步期间的新编辑
       _schedulePersist()                ② 180ms 防抖写入本地 JSON 字符串
       _scheduleSyncDebounced()          ③ 若已配置 WebDAV，4s 防抖触发同步
       _scheduleReminderRefresh()        ④ 提醒相关修改后 350ms 全量重排通知
       notifyListeners()                 ⑤ 界面重建
```

导航状态（`area`、`todoView`、`selectedListId`、`memoFilter`、`selectedTaskId`、`selectedMemoId`）也保存在控制器里，因此跨模块跳转（任务 ↔ 备忘、通知点击定位任务）无需路由栈即可工作，桌面与移动端共享同一套导航逻辑。

控制器还暴露 `focusComposerTick` / `focusSearchTick` 两个 `ValueNotifier<int>`，供 Shell 的全局快捷键通知当前页面聚焦输入框。

## 5. 本地持久化

键值存储抽象 `KeyValueStore` 位于 `lib/core/storage/key_value_store.dart`，默认实现为 `SharedPreferencesStore`（Android / Windows 使用平台偏好存储；Web 使用 `localStorage`，键前缀 `flutter.`）。测试使用 `MemoryKeyValueStore`。选择“单个 JSON 字符串”而非关系库的原因：

- 与 WebDAV 单文件同步载荷、JSON 备份结构完全同构，减少一套映射层；
- 个人级待办 / 备忘录数据量小，读写简单，无迁移脚本负担；
- 通过接口隔离，未来数据量增大可替换为文件或 SQLite，而不影响 `AppController` 与领域层。

| 存储位置 | 键 | 内容 |
| --- | --- | --- |
| KeyValueStore | `eMemo_app_data_v1` | 当前 `AppData` JSON 字符串 |
| KeyValueStore | `eMemo_sync_base_v1` | 最近一次成功上传/确认的合并快照，作为下次三方合并的 `base` |
| KeyValueStore | `eMemo_pending_force_overwrite_v1` | 值为 `'1'` 时表示下一次同步必须强制覆盖云端（仅“恢复备份”写入，成功后清除） |
| KeyValueStore | `eMemo_corrupt_data_backup_v1` | 损坏的本地数据原文；用于故障隔离后人工恢复 |
| Secure storage | `eMemo_webdav_account_v1` | 坚果云服务器地址、远程路径、账号、应用密码（JSON） |

命名约定：品牌与可自由命名的字符串（界面、日志、键名、通知渠道 `eMemo_task_reminders`、默认路径 `eMemo/eMemo-sync.json`、格式 `eMemo-backup`）使用 `eMemo`；Dart 包名、Android `namespace` / `applicationId` 与 Kotlin 包、Windows AppUserModelId 等强制小写标识使用 `ememo` / `com.ememo.ememo`；入口类为 `EMemoApp`。由于键名与格式随品牌统一变更，本次重命名不包含旧标识的自动迁移。

启动流程（`AppController.initialize`）：

1. 读取并解析本地 `AppData`；解析失败时原文备份到 `eMemo_corrupt_data_backup_v1`，加载空白数据并在设置页显示警告。
2. 执行一次我的一天滚动。
3. 读取坚果云授权（仅原生）；加载 `AppData` 后先立即持久化一次。
4. 订阅并初始化提醒调度器，然后以“带提醒的未完成任务”刷新系统通知，恢复重启后的计划。
5. 调度本地午夜滚动定时器与 5 分钟周期同步定时器；已配置坚果云则立即异步同步一次。

生命周期：`EMemoApp` 监听 `AppLifecycleState.resumed` 调用 `handleAppResumed`，执行滚动并在超过 2 分钟未同步时触发同步。`dispose` 会取消所有定时器、关闭调度器并尽力写入当前数据。

## 6. 坚果云 WebDAV 同步

### 6.1 客户端

`WebDavClient`（`lib/core/sync/webdav_client.dart`）只实现同步所需的最小 WebDAV 子集：

- `GET <file>`：读取同步 JSON 与 `ETag`；`404` 返回“不存在”；`401/403` 转为可读的账号/应用密码错误；内容不是合法 JSON 对象时直接失败，保护本地数据。
- `PUT <file>`：`Content-Type: application/json; charset=utf-8`；存在远端版本时带 `If-Match: <etag>`；首次创建带 `If-None-Match: *`；`412` 抛出 `WebDavPreconditionException`。
- `MKCOL`：按远程路径逐级创建目录，接受 `201/200/204/405/301`（已存在不报错）。
- `PROPFIND`（`Depth: 0`）：用于“测试连接”。
- 认证：HTTP Basic，用户名 + 坚果云应用密码；地址规范化（补尾部 `/`、去远程路径前导 `/`、逐段 URL 编码）。

`http.Client` 可注入，便于使用 `MockClient` 做协议级单测。Web 端不实例化同步服务（`allowWebDav: false`）。

### 6.2 `SyncService` 同步流程

```text
synchronize(local, forceOverwriteRemote?)
  base = loadBase()                              // eMemo_sync_base_v1
  for attempt in 1..3:
    remote = GET()
      ├─ 404 → remoteDoc = empty, etag = null
      └─ 200 → remoteDoc = parse, etag = response.etag
    if remoteDoc == null:
        effectiveBase = empty; effectiveRemote = empty   // 不把文件丢失当作远端删除
    else:
        effectiveBase = base ?? empty
        effectiveRemote = remoteDoc
    merged = forceOverwriteRemote ? local
                                  : mergeSnapshots(effectiveBase, local, effectiveRemote)
    try:
       PUT(merged, etag: remote.etag, ifNoneMatch: remoteDoc == null)
       saveBase(merged)                                // 仅上传成功后更新基线
       return success(data: merged, conflicts)
    on 412:
       if attempt == maxAttempts: return failure
       continue                                        // 重新 GET，并从原始 base/local 重算
  on WebDavException: return failure(message)
```

调用方 `AppController._runSync` 的额外处理：

- 同步期间锁 `_syncing`，并发调用复用同一个进行中的 `Future`。
- 记录同步开始时的 `_syncRevision` 与本地快照。若网络请求期间用户又做了修改：
  - 不直接用上传后的结果覆盖本地；
  - 以“同步开始快照”为 `base`、当前本地为 `local`、上传结果为 `remote` 再执行一次三方合并，合并后再安排一次防抖同步把新改动推上去；
  - 这样慢网络下的持续编辑不会丢失。
- `force` 标记在恢复备份时写入，只有同步成功后才删除；失败则保留以便下次重试。
- 自动同步触发点：启动后、本地修改防抖 4 秒、每 5 分钟、应用恢复前台（距上次同步 > 2 分钟）、手动按钮。WebDAV 不可用时状态与消息显示在侧边栏底部和设置页，不阻塞本地编辑。

### 6.3 三方合并算法

实现位于 `lib/domain/merge.dart`，在记录（Map）层面工作，集合为 `lists` / `tasks` / `memos`，按 `id` 联合：

1. **墓碑优先**：只要 `base / local / remote` 任一侧存在 `deletedAt != null` 的记录，输出最新的墓碑（按 `updatedAt`，并列时按规范化 JSON 字符串比较），忽略所有仍存活的版本。删除因此是永久且跨设备不可逆的。
2. **完全相同**：`local` 与 `remote` 内容深度相等（忽略 Map 键顺序）→ 直接采用（或都为空则跳过）。
3. **单边修改**：与 `base` 比较，仅一侧发生变化 → 采用发生变化的一侧（包括 `null`，兼容极端缺失）。
4. **双方修改同一存活记录**：
   - 比较 `updatedAt` 毫秒值，较新者为胜者，保留在原 `id` 下；
   - 失败版本生成**冲突副本**：
     - 新 id：`<原id>__conflict__<较早时间戳ms>_<较晚时间戳ms>`（若仍碰撞则追加 `_2`、`_3`……，所有设备计算结果一致）；
     - 标题字段（清单用 `name`，任务与备忘用 `title`）追加“（冲突副本）”；
     - `updatedAt` 与清除后的 `deletedAt` 设为 `max(双方 updatedAt) + 1ms`；
     - 其余字段完整保留失败版本内容。
   - 时间戳相同则按规范化 JSON 字符串确定性选胜者，保证 `merge(local, remote)` 与 `merge(remote, local)` 输出相同。
5. 输出集合按 `id` 排序，schema 版本取各输入最大值；`conflicts` 统计本次新生成的冲突副本数。

性质：

- **收敛性**：交换 local / remote 得到完全相同的输出 JSON；对已合并结果再次以自身为三输入合并不会新增副本。
- **副本不膨胀**：冲突副本 id 只依赖原始双方时间戳，重复重试不会为同一冲突生成多个副本。
- **幂等基线**：只有上传成功才更新 `base`；上传失败时旧基线保留，下次重试仍能正确识别单边 / 双边改动。

### 6.4 导入合并（非同步）

`mergeImportedData(local, incoming, now, newId)` 与同步合并独立，语义为“只增不改”：

- 丢弃导入数据中的墓碑；墓碑不影响本地已有数据，避免把历史删除带入当前库。
- 本地不存在相同 id 且导入记录存活 → 直接加入，`updatedAt = now`；若任务引用的清单在本地与导入中均无效，则落到第一个可用清单；若一个清单都没有，则自动创建一个默认“任务”收件箱（优先复用 `newId()`）。
- 本地存在完全相同记录 → 跳过。
- 本地存在不同内容记录或本地为同 id 墓碑 → 保留本地，导入版本以新 id 作为“（导入副本）”加入。
- 导入副本 / 新增项的 `updatedAt` 设为当前时间，使其成为下一次同步中有意推送的本地变更。

已知边界：导入清单副本不会自动重写旧任务的 `listId` 指向副本；若引用清单不可用，任务会落到可用清单或默认收件箱。这是有意避免复杂的引用重映射，首版在 README 与设置页说明了导入副本行为。

### 6.5 备份编解码

`BackupCodec`（`lib/domain/backup_codec.dart`）：

- 导出信封 `{format: "eMemo-backup", formatVersion: 1, exportedAt, data}`，2 空格缩进，UTF-8。
- 解码接受信封或裸 `AppData` 同步文档；拒绝非 JSON、顶层非对象、未知 `format`、`formatVersion` 高于支持值、缺失 `data`、`schemaVersion` 高于应用支持值、集合字段不是数组；非法字段类型会抛出异常并在设置页转为错误提示。
- 导出包含墓碑（完整备份语义）；恢复备份会整体替换并重置 UI 选择状态；导入合并按 6.4 处理。

## 7. 提醒与通知

接口 `ReminderScheduler`（`lib/core/notifications/reminder_scheduler.dart`）提供：

- `Stream<String> notificationTaps`：载荷为任务 id；
- `initialize()`、`reschedule(tasks)`、`requestNotificationPermission()`、`requestExactAlarmPermission()`、`dispose()`。

- **Web / 测试**：`NoopReminderScheduler`。
- **IO 实现**（`reminder_scheduler_io.dart`）：仅 Android 与 Windows 生效；其他 IO 宿主（如未来 macOS 开发壳）自动退化为 no-op，避免缺少平台设置时崩溃。
  - 初始化：`AndroidInitializationSettings('ic_notification')` + `WindowsInitializationSettings(appName: 'eMemo', appUserModelId: 'com.ememo.ememo', guid: …, groupName: 'eMemo')`；注册点击回调；读取 `getNotificationAppLaunchDetails`，若由通知冷启动则异步发出点击事件。
  - 时区：`timezone` 数据包 + `FlutterTimezone.getLocalTimezone()` → `tz.setLocalLocation`，只初始化一次。
  - 重排策略：先 `cancelAll()` 再按提醒时间升序调度所有“未删除、未完成、提醒时间在未来”的任务，避免残留旧通知。任务通知 id 由任务 id 的 FNV-1a 32 位哈希取正得到。
  - Android：创建高优先级提醒渠道 `eMemo_task_reminders`；`canScheduleExactNotifications()` 为真时使用 `exactAllowWhileIdle`，否则降级为 `inexactAllowWhileIdle`；精确模式调度失败会回退到非精确模式。请求通知权限（Android 13+）与精确闹钟权限由设置页调用；`ScheduledNotificationReceiver` 与开机恢复接收器已在清单中声明。
  - Windows：使用 `WindowsNotificationDetails` 系统 Toast；`zonedSchedule` 由插件调用 `ScheduledToastNotification` / `AddToSchedule` 注册到系统计划通知；`groupName` 保证非 MSIX 打包时 `cancelAll` 能清理历史通知。
  - 点击通知：任务存在时通过 `AppController.openTaskById` 切换到任务所在清单并选中详情；桌面端打开右侧详情面板，移动端进入全屏任务详情。
  - 应用在前台 / 后台收到通知后只负责展示系统通知和跳转；调度内容包含任务标题与备注首行或截止日期。

## 8. 界面与交互

### 8.1 响应式外壳

`AppShell` 以宽度 `1000` 为断点：

- **宽屏**：左侧 278px 固定侧边栏（`AppSidebar`）+ 内容区。待办内容区可再分为“任务列表 + 右侧详情面板”（详情宽 392px，宽屏 ≥1400px 时 430px）；备忘录为“列表栏 352px + 编辑器”。
- **窄屏**：根 Scaffold 提供抽屉（复用侧边栏）与底部 `NavigationBar`（待办 / 备忘录 / 设置）。待办页与备忘录列表页头部有菜单按钮打开抽屉；选中任务或备忘录后隐藏底部导航，显示全屏 `TaskDetailPage` / `MemoEditorPage`，返回按钮及 Escape 关闭；Android 上通过 `PopScope` 拦截系统返回键先关闭全屏页。
- 页面顶部为 `SafeArea`，底部导航 64px。

### 8.2 待办页

- 头部：当前视图图标、标题、副标题与“批量”切换。
- 搜索框：过滤当前视图的活动任务与已完成任务（标题 / 备注 / 子步骤）。
- 添加框：按当前视图决定新任务的隐式清单与属性（详见 `addTaskInCurrentView`）；在“我的一天”“重要”“已计划”“全部”中添加时自动保证默认“任务”清单存在。
- 列表：
  - 我的一天 / 自定义清单使用 `ReorderableListView.builder`，关闭默认拖拽把手，仅在手柄上使用 `ReorderableDragStartListener`，通过 `onReorderItem`（已经是调整后的目标索引）调用 `controller.reorderTasks`；
  - 智能列表使用普通 `ListView.builder`；
  - 已完成区域使用持久化展开状态的 `ExpansionTile` 作为列表 footer。
- 任务卡片 `TaskTile`：
  - 活动任务外层 `Dismissible`（右滑完成 / 左滑删除确认）+ `LongPressDraggable<String>`（长按拖到侧边栏清单或“我的一天”，桌面与移动通用）；
  - 已完成任务只支持左滑删除，不提供拖拽；
  - 右键（`onSecondaryTapDown`）与尾部“更多”按钮共享同一套菜单项；
  - 元信息胶囊：清单色点（非自定义清单视图）、截止日期、提醒时间、子步骤进度、重复标签；逾期截止日期显示红色。
- 批量栏：全选 / 取消全选、完成、重要、移动、删除；操作前过滤有效选中 id，批量移动跳过已在目标清单的任务。
- 侧边栏清单项与“我的一天”是 `DragTarget<String>`，拖入时高亮；清单菜单提供重命名与永久删除（二次确认并展示将一并删除的任务数量）。

### 8.3 任务详情

- 桌面右侧面板与移动全屏页共用 `TaskDetailView`。标题、备注、添加子步骤使用本地 `TextEditingController`，同步或外部修改到达时仅在输入框未聚焦时回填，避免打断输入。
- 截止日期 / 提醒日期时间使用 Material 日期与时间选择器；提醒时间早于当前时间时提示不会触发通知。
- 重复规则对话框：频率 ChoiceChip、间隔 1–999 数字输入、可选结束日期、实时规则摘要；支持通过字段清除按钮移除重复。
- 子步骤：勾选、删除、回车或按钮添加；不自动完成父任务。
- 关联备忘录：显示已关联备忘（标题、正文摘要），点击跳转；可添加关联或解除。
- 所有修改立即写回控制器并走统一防抖持久化；删除入口与快捷菜单均经过不可逆确认对话框。

### 8.4 备忘录页

- 列表栏：标题、新建、搜索框、分类下拉、标签过滤 chips（可多标签列表但一次单选过滤）、清除筛选、条数统计；卡片展示标题、正文摘要、分类 / 标签、更新时间、置顶与归档图标。
- 编辑器：工具栏（预览 / 编辑切换、置顶状态指示与切换、归档切换、删除）、自动伸缩标题输入、分类选择对话框（支持已有分类快捷选择与文本输入/清除）、标签 InputChip 删除与新增、Markdown 编辑 / 预览、关联任务列表（勾选状态、清单与截止日期摘要、跳转与解除）。
- Markdown 预览是零依赖自研解析器，覆盖标题、无序 / 有序列表、引用、围栏代码块、分割线、加粗、斜体、行内代码；对未覆盖的 Markdown 语法按纯文本展示。正文在编辑与预览之间共享同一个 controller，不丢输入焦点状态。

### 8.5 设置与备份页

- Web：浏览器轻量版说明卡片 + 备份 / 恢复 + 本地统计。
- 原生：WebDAV 配置卡片（服务器地址、远程路径、账号、应用密码、保存并同步、测试连接、立即同步、清除授权、状态徽标与最近结果）；系统通知卡片（权限请求按钮、Android 精确闹钟按钮、提醒计划统计、错误提示）；备份卡片；统计卡片。
- 密码输入框默认隐藏且不回填已保存密码；留空保存表示沿用现有密码。
- 页面顶部统一展示本地数据加载警告、授权读取错误与可关闭的控制器数据提示。

### 8.6 全局快捷键

`AppShell` 用 `Focus(autofocus: true)` 包裹 `CallbackShortcuts`：

- `Ctrl/Cmd+N`：待办页聚焦添加输入框；备忘录页新建备忘录并进入编辑。
- `Ctrl/Cmd+F`：待办页 / 备忘录页聚焦各自搜索框。
- `Ctrl/Cmd+Enter`：切换当前选中任务的完成状态。
- `Escape`：优先关闭任务详情，其次退出备忘录编辑。
- `Delete`：当待办页选中任务且焦点不在文本输入框内时弹出删除确认。

## 9. 测试与验证策略

- **纯领域测试**：不依赖 Flutter 运行时，覆盖视图规则、重复日期边界、合并收敛性 / 墓碑优先 / 导入合并、备份编解码。
- **协议级同步测试**：`MockClient` 模拟 WebDAV 服务器，验证 HTTP 方法、条件头、ETag 412 重试、权限 / 编码错误、远端文件丢失与强制覆盖。
- **控制器集成测试**：`TestClock` 控制时间，`RecordingReminders` 记录通知重排；覆盖重复任务全流程、批处理、级联删除、备忘录关联、重启恢复、损坏数据隔离、恢复备份标记、同步管线与授权开关。
- **组件测试**：桌面 / 移动外壳、详情面板、全屏编辑器、原生 WebDAV 设置表单在宽 / 窄视口下渲染无异常（`tester.takeException()` 为空）。
- **真实 Web 验证**：Release 构建通过本地静态服务器在 Chrome（Playwright 驱动）中验证：响应式布局、任务完成、添加任务、Memo 打开与预览、正文编辑、归档过滤、JSON 下载与文件导入合并、刷新持久化；并生成了 `docs/screenshots/`。
- **未在本机验证**：Windows 与 Android 原生编译、真机通知投递、原生安全存储、通知点击冷启动与 Android 精确闹钟授权流程；需在对应平台 / CI 执行首次构建与验收。

## 10. 扩展指南

### 10.1 给任务增加字段

1. 在 `TaskModel` 增加字段、`copyWith`、`toJson`、`fromJson`（保持向后兼容默认值）。
2. 在 `AppController` 增加受控修改方法并更新 `updatedAt`，通过 `_commit` 触发持久化 / 同步 / 必要时的提醒重排。
3. 在任务详情或列表 UI 中展示与编辑。
4. 合并算法按完整记录比较，不需要为普通字段修改；若涉及索引或外部资源，新增集合规则。

### 10.2 增加智能列表

1. 在 `TodoView` 添加枚举并扩展 `_matchesView` 与排序分支（视图私有规则只影响 `todo_rules.dart`）。
2. 在侧边栏与 `TodoPage._viewHeader` / `_composerHint` 补充入口与文案。
3. 在 `addTaskInCurrentView` 中决定新任务的隐式属性。

### 10.3 替换存储后端

实现 `KeyValueStore`（例如文件 + 原子重命名、SQLite 或 IndexedDB 封装），在 `main.dart` 打开并注入 `AppController`。同步、备份、领域规则均不需要改动。

### 10.4 二期 Microsoft To Do 互通

建议新增独立集成边界，而不是把 OAuth 泄漏进 `AppController`：

1. 新增 `MicrosoftGraphTodoClient`（依赖 `http`，OAuth 设备码 / PKCE 流程，凭据入安全存储）。
2. 新增映射器处理 To Do 清单 / 任务 / 步骤 / 重要性 / 提醒 / 重复与 eMemo 模型的差异；将 Graph 的 delta / 增量 ID 映射持久化到独立存储，避免污染主数据。
3. 提供显式“从 Microsoft To Do 导入 / 同步到 Microsoft To Do”入口，复用 `mergeImportedData` 或专用差异合并，不与坚果云 WebDAV 的 base 冲突。

### 10.5 Windows 托盘常驻与开机启动

可在 `core/platform` 下新增仅 IO 的条件实现，使用 `tray_manager` 拦截关闭并隐藏窗口、`launch_at_startup` 管理开机启动，并在设置页增加开关。需要确保：

- 托盘退出时先取消同步 / 持久化定时器并刷新本地数据；
- 托盘图标为 `.ico` 资源；
- Web 与 Android 构建不导入桌面实现（条件导入 + 平台判断）。

## 11. 已知技术债

- Windows / Android 原生工程尚未在目标工具链编译，平台插件版本与 Android Gradle 配置需在首次构建时确认（特别是 `flutter_local_notifications` 要求的 AGP 9.1.1 与 desugaring 配置）。
- Web 端依赖首屏从网络加载 Flutter 资源（未做 PWA 预缓存 / Service Worker 离线壳）；本地数据离线可用，但冷启动加载需要网络或已缓存资源。
- 单 JSON 存储与 5 分钟周期同步对个人数据规模足够；大容量或高频多端并行场景应评估增量同步、存储后端升级与同步间隔自适应。
- 同步错误只在侧边栏底部与设置页展示，没有系统级错误通知或失败重试队列可视化；冲突副本目前以普通任务 / 备忘出现，未提供专门的冲突合并向导。
- Android 精确闹钟权限与国产 ROM 后台限制需要真机矩阵验证；Windows 系统计划通知的解包应用激活行为也需实测。
