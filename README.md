# eMemo

## 项目名称与简要描述

**把“今天要做的事”和“需要长期记住的事”，放进同一个本地优先的效率工具。**

在个人效率领域，**Microsoft To Do** 凭借免费、跨平台、清爽的交互和对微软生态的良好支持，被许多用户视为市面上性价比最高的待办工具。但它也有一个长期存在的短板：**它本质上是待办清单，无法真正承载长备忘录（memo）**。任务备注只适合记录几句话；会议决策、项目背景、读书笔记、操作手册、健康资料等需要长期保存、整理和反复检索的内容，只能零散地塞进任务备注，或者被迫在另一个笔记软件中再维护一份资料。

eMemo 正是为补齐这一短板而生：它在待办核心体验上**完整复刻 Microsoft To Do**——自定义清单、我的一天、重要 / 已计划 / 全部智能视图、子步骤、截止日期、提醒、重复任务、拖拽排序、右键菜单、批量操作与键盘快捷键——同时原生内置一个完整的**长备忘录 memo 模块**，支持标签与分类、置顶、归档、全文搜索、Markdown 预览，以及备忘录与待办任务的双向关联。

一套 Flutter 代码覆盖 **Windows 10/11、Android 与 Web**；数据本地优先，Windows / Android 通过**坚果云 WebDAV** 自动同步，备份与迁移统一使用带版本号的 **JSON**，不依赖任何自建账号或后端服务。

| 桌面端 · 我的一天 | 桌面端 · 任务详情 |
| --- | --- |
| ![桌面端待办](docs/screenshots/desktop-tasks.png) | ![桌面端任务详情](docs/screenshots/desktop-task-detail.png) |
| 桌面端 · 备忘录编辑与任务关联 | 桌面端 · Markdown 预览 |
| ![备忘录编辑](docs/screenshots/desktop-memo-editor.png) | ![备忘录预览](docs/screenshots/desktop-memo-preview.png) |

| 移动端 · 我的一天 | 移动端 · 全屏备忘录编辑 | Web 端 · 设置与备份 |
| --- | --- | --- |
| ![移动端待办](docs/screenshots/mobile-tasks.png) | ![移动端备忘录](docs/screenshots/mobile-memo-editor.png) | ![设置与备份](docs/screenshots/desktop-settings-web.png) |

> 截图中的任务与备忘录均为演示数据。

## 平台与能力边界

| 能力 | Windows 10/11 | Android | Web（轻量版） |
| --- | --- | --- | --- |
| 待办 + 备忘录完整功能 | ✅ | ✅ | ✅ |
| 本地持久化 | SharedPreferences | SharedPreferences | 浏览器 localStorage |
| 坚果云 WebDAV 自动同步 | ✅ | ✅ | —（仅手动 JSON 迁移） |
| 到期提醒 | Windows 系统计划通知 | 系统本地通知 + 重启恢复 | —（仅展示提醒时间） |
| 响应式布局 | 桌面三栏 | 移动底部导航 + 抽屉 | 桌面 / 移动 |
| JSON 导出 / 导入合并 / 恢复 | ✅ | ✅ | ✅ |
| 键盘快捷键 | ✅ | 外接键盘 | 部分（受浏览器快捷键限制） |

- **Web 端是轻量版**：浏览器受 CORS 与 WebDAV 方法限制，无法可靠直连坚果云；页面关闭后也不能保证发送定时本地通知。因此 Web 端只做本地存储、编辑与 JSON 迁移。
- **提醒取决于系统能力**：Windows 使用系统计划 Toast 通知；Android 依赖通知权限、精确闹钟权限及厂商省电策略。点击通知可定位到对应任务。
- **Windows / Android 的验证状态**：两端的业务代码、插件配置、通知适配与清单已就绪；当前仓库在 macOS 环境完成 Web 构建、自动化测试与真实浏览器验证，原生安装包需在对应工具链或 CI 首次构建并做真机确认。

## 核心功能列表

### 1. 待办事项

- **清单管理**：新建、重命名、删除自定义清单，侧边栏彩色圆点区分；新建清单默认分配未使用的色板颜色。
- **智能列表**：我的一天、重要、已计划、全部。
- **我的一天**：每天手动挑选任务或从侧边栏拖入；未完成任务跨天自动保留，已完成任务次日自动移出。
- **任务字段**：标题、备注、截止日期、提醒时间、重要标记、子步骤、重复规则、所属清单。
- **重复任务**：完成后按规则生成下一次任务，保留备注、重要标记与子步骤（子步骤重置为未完成）；支持每天 / 每周 / 每月 / 每年、自定义间隔（1–999）与结束日期；支持删除单次实例。
- **完成归档**：已完成任务折叠在清单底部“已完成”区域，可展开查看、取消完成或修改；取消完成再重新完成原始重复任务不会重复生成下一次。
- **永久删除**：删除任务或清单需二次确认，确认后不可恢复；删除清单会级联删除其任务，并自动解除相关备忘录的任务关联。
- **搜索**：按任务标题、备注与子步骤内容实时搜索。
- **拖拽交互**：在清单内或“我的一天”内拖动排序；长按任务可拖到侧边栏清单或“我的一天”。
- **右键菜单 / 更多菜单**：完成、取消完成、标记重要、加入 / 移出我的一天、改期到明天、移动到其他清单、删除。
- **批量操作**：全选 / 取消全选，批量完成、标记重要、移动、删除。
- **移动端手势**：右滑完成，左滑删除并确认；已完成任务支持左滑删除。
- **快捷键**：新建 / 聚焦添加、聚焦搜索、完成选中任务、删除选中任务、关闭详情等。

### 2. 备忘录（memo）

- **长内容记录**：标题 + 正文，正文编辑与 Markdown 轻格式预览切换。
- **Markdown 预览**：支持标题、无序 / 有序列表、引用、围栏代码块、分割线、加粗、斜体与行内代码。
- **分类与标签**：单值分类 + 多值标签，支持按分类 / 标签筛选；标签去重忽略大小写。
- **整理能力**：置顶、归档与恢复归档；归档内容不进入默认列表与置顶列表，但保留在“已归档”中。
- **全文搜索**：按标题与正文实时过滤，可与分类、标签筛选叠加。
- **任务关联**：一条备忘可关联多个待办任务；任务详情显示关联备忘并可跳转，支持解除关联。
- **共享数据体系**：与待办共用本地存储、坚果云同步文件与 JSON 备份，不需要分别维护两套数据。

### 3. 同步与备份

- **本地优先**：每次修改即时写入本机，离线可完整使用。
- **坚果云 WebDAV 自动同步**（Windows / Android）：
  - 本地修改后约 4 秒防抖同步；每 5 分钟周期同步；应用回到前台且超过 2 分钟未同步时按需同步；
  - 基于 ETag 的乐观并发控制（`If-Match` / `If-None-Match`）；
  - 三方合并：单边修改直接采用；双方修改同一条记录时保留较新版本，较旧版本保留为“冲突副本”；
  - 删除墓碑优先：已删除记录不会被旧设备或并发编辑复活；
  - 云端文件意外缺失时不会误判为远端全部删除而清空本地。
- **JSON 完整备份**：导出、导入合并、从备份恢复（整体替换）。
- **Web 与原生端迁移**：Web 端导出备份后，在 Windows / Android 通过“导入并合并”或“恢复备份”迁移。

### 4. 响应式界面

- **桌面宽屏**：侧边栏 + 待办 / 备忘录内容区 + 右侧任务详情面板（备忘录为列表 + 编辑 / 预览双栏）。
- **移动窄屏**：底部导航（待办 / 备忘录 / 设置）+ 抽屉式侧边栏；打开任务或备忘录后进入全屏详情 / 编辑页。
- **系统返回键**：Android 全屏详情页支持系统返回键回到列表。

## 安装与配置说明

### 1. 环境要求

- Flutter **3.47.9**（stable），Dart **3.13.7**；`pubspec.yaml` SDK 约束为 `^3.13.7`
- Web：现代浏览器（Chrome / Edge 等，本次以 Chrome 验证）
- Windows：Windows 10/11 + Visual Studio（Desktop development with C++ 工作负载）
- Android：Android SDK，`minSdk 24`，Java 17，Android Gradle Plugin 9.1.1，开启 core library desugaring

### 2. 获取依赖与运行

```bash
# 安装依赖
flutter pub get

# Web 轻量版
flutter run -d chrome
flutter build web --release

# Windows 原生客户端（需在 Windows 上执行）
flutter run -d windows
flutter build windows --release

# Android 原生客户端（需 Android SDK 与设备 / 模拟器）
flutter run -d android
flutter build apk --release
```

Windows Release 产物位于 `build/windows/x64/runner/Release/eMemo.exe`（具体路径随架构与 Flutter 版本可能略有差异）。

> **验证状态**：当前仓库在 macOS 环境完成了 `flutter analyze`、`flutter test`（59 项）、`flutter build web --release` 及真实 Chrome 交互验证。Windows / Android 原生包需在具备对应工具链的机器或 CI 上首次构建与真机验收；相关平台配置、通知代码与清单已准备好。

### 3. 首次启动与本地数据

- 首次启动无需注册或登录，默认创建“任务”收件箱清单；数据保存在本机。
- Windows / Android 使用 `SharedPreferences` 保存应用数据；Web 使用浏览器 `localStorage`。
- 坚果云账号与应用密码保存在平台安全存储（Windows 凭据管理器 / Android Keystore）；清除授权只会删除凭据，不会删除本地数据或云端文件。
- 建议定期在“设置与备份”中导出 JSON 备份。Web 端清理浏览器站点数据可能导致本地内容丢失。

### 4. 坚果云 WebDAV 配置（Windows / Android）

1. 登录坚果云网页端，进入 **安全设置 → 第三方应用管理**，生成一个**应用密码**（不是网页登录密码）。
2. 打开 eMemo 的 **设置与备份 → 坚果云 WebDAV 同步**，填写：
   - 服务器地址：`https://dav.jianguoyun.com/dav/`（默认）
   - 远程文件路径：`eMemo/eMemo-sync.json`（默认，目录自动创建）
   - 坚果云账号（邮箱）
   - 应用密码
3. 点击“测试连接”验证配置，或直接点击“保存并同步”。
4. 其他设备填写同一账号与远程路径，保存后自动拉取并合并。

**同步与冲突规则**

- 只有上传成功后才会更新本地同步基线；失败时保留旧基线，下次重试仍可正确合并。
- 双方修改同一记录时保留更新时间较新的一方，失败版本生成“冲突副本”（`原ID__conflict__较早时间戳_较晚时间戳`），标题追加“（冲突副本）”；同秒并列时按规范化 JSON 内容确定性选择，保证多端收敛。
- 删除永久优先；如果其他设备离线期间仍保留旧版本，合并时会遵循墓碑删除，不会复活记录。
- 仅当用户执行“从备份恢复（替换）”时，下一次同步才会强制覆盖云端文件；上传仍受 ETag 锁保护。

### 5. JSON 备份格式

导出文件是带外层信封的 UTF-8 JSON：

```json
{
  "format": "eMemo-backup",
  "formatVersion": 1,
  "exportedAt": "2026-12-16T12:00:00.000Z",
  "data": {
    "schemaVersion": 1,
    "lists": [],
    "tasks": [],
    "memos": []
  }
}
```

- `data` 与坚果云同步文件（`eMemo/eMemo-sync.json`）结构一致。
- 时间戳统一以 UTC ISO-8601 存储；截止日期、重复结束日期以 `yyyy-MM-dd` 存储，跨时区不漂移；提醒时间为绝对时刻。
- **导入并合并**：相同 ID 且内容一致则跳过；相同 ID 但内容不同（或本地为同 ID 墓碑）时保留本地数据，导入版本以新 ID 生成“导入副本”；导入数据中的墓碑不会删除本地现有记录。
- **从备份恢复（替换）**：二次确认后整体替换本机数据并重置当前选择与筛选状态；若已配置坚果云，下次同步会覆盖云端文件。

### 6. 名称与配置标识

| 类别 | 值 |
| --- | --- |
| 产品名 / 界面 / 日志 / 文档 | `eMemo` |
| Dart 包名（受小写规范约束） | `ememo`，导入路径 `package:ememo/...` |
| 应用入口类 / 主题构造函数 | `EMemoApp` / `buildEMemoTheme()` |
| Android `namespace` / `applicationId` / Kotlin 包 | `com.ememo.ememo` |
| Windows AppUserModelId | `com.ememo.ememo` |
| Windows 可执行文件 | `eMemo.exe` |
| 本地数据键 | `eMemo_app_data_v1` |
| 同步基线 / 待覆盖标记 / 损坏备份键 | `eMemo_sync_base_v1` / `eMemo_pending_force_overwrite_v1` / `eMemo_corrupt_data_backup_v1` |
| 坚果云凭据键 | `eMemo_webdav_account_v1` |
| Android 通知渠道 | `eMemo_task_reminders` |
| JSON 备份格式 / 文件名 | `eMemo-backup` / `eMemo-backup-YYYYMMDD-HHMMSS.json` |

> 从早期开发版本重命名而来时，本地存储键、凭据键、备份格式与默认远程路径均已变化：旧本地数据、旧 JSON 备份、旧坚果云授权与旧云端同步文件不会被新版本自动识别或迁移，本次不包含旧标识兼容层。

## 使用示例

### 示例 1：用“我的一天”安排今天

1. 打开应用，默认进入 **我的一天**。
2. 在顶部输入框输入任务标题并按 `Enter`；新任务自动加入“我的一天”，排在列表顶部。
3. 在其他清单中，将鼠标悬停在任务上或使用任务尾部“更多”菜单，选择 **我的一天**；移动端可长按任务拖到侧边栏“我的一天”。
4. 点击任务左侧圆圈标记完成；任务移入清单底部“已完成”折叠区。
5. 未完成的“我的一天”任务会在次日继续保留，已完成任务自动清出“我的一天”。

### 示例 2：创建每周重复任务

1. 新建或进入一个自定义清单，例如“工作”，添加任务“整理项目周报”。
2. 点击任务打开详情，设置 **截止日期**（如本周一）。
3. 在 **重复** 中选择“每周”，按需调整间隔或设置结束日期，保存。
4. 到本周一完成任务后，系统自动生成下一次任务（下周一），并平移提醒时间。
5. 逾期完成时，下一次日期会推进到**完成日之后的第一个计划日期**；取消完成再重新完成不会重复生成。

### 示例 3：沉淀项目背景并关联任务

1. 在侧边栏进入 **备忘录 → 新建**，输入标题“项目长期记忆：决策记录”。
2. 正文可使用 Markdown 记录背景、结论和待确认事项；点击工具栏 **预览** 查看渲染效果。
3. 设置分类（如“工作”）、添加标签（如“决策”“架构”），点击图钉置顶。
4. 在下方“关联任务”区域点击“关联”，选择相关任务，例如“整理项目周报”。
5. 之后打开该任务详情，即可在“关联备忘录”中看到这条备忘并跳转；备忘侧也可跳回对应任务。
6. 不再需要时可归档备忘；归档后可在“已归档”中筛选查看或取消归档。

### 示例 4：在 Web 与原生端之间迁移数据

1. 在 Web 端进入 **设置与备份**，点击 **导出完整备份**，浏览器会下载 `eMemo-backup-YYYYMMDD-HHMMSS.json`。
2. 在 Windows / Android 端进入 **设置与备份**：
   - 想保留设备已有数据：点击 **导入并合并**，选择该 JSON 文件；
   - 想以备份完全覆盖当前数据：点击 **从备份恢复（替换）**，确认后生效。
3. 如果已配置坚果云，下一次同步会把结果推送到云端。
4. Web 端不连接 WebDAV，也不会发送到期提醒；需要同步与通知时请使用 Windows / Android 客户端。

### 示例 5：常用快捷键

| 操作 | 快捷键 |
| --- | --- |
| 待办页聚焦“添加任务” / 备忘录页新建备忘录 | `Ctrl+N`（macOS 兼容 `Cmd+N`） |
| 聚焦当前页搜索框 | `Ctrl+F`（macOS 兼容 `Cmd+F`） |
| 完成 / 取消完成当前选中的任务 | `Ctrl+Enter`（macOS 兼容 `Cmd+Enter`） |
| 关闭任务详情 / 返回备忘录列表 | `Esc` |
| 删除当前选中的任务（弹出确认） | `Delete`（焦点在输入框内时不触发） |

> 在 Web 浏览器中，`Ctrl/Cmd+F` 可能被浏览器自身的页面查找占用；原生客户端无此限制。

## 项目结构说明

```text
eMemo/
├── lib/
│   ├── main.dart                        启动入口：打开存储、初始化控制器、运行应用
│   ├── app.dart                         MaterialApp、标题、主题、前后台生命周期观察
│   ├── domain/                          纯 Dart 领域层（不依赖 Flutter / 平台插件）
│   │   ├── models/                      AppData、TaskList、Task、TaskStep、Recurrence、Memo
│   │   ├── todo_rules.dart              智能列表筛选、我的一天滚动、重复日期计算、下一次实例
│   │   ├── merge.dart                   三方同步合并、冲突副本、导入合并
│   │   ├── backup_codec.dart            JSON 备份信封编解码与版本校验
│   │   └── date_values.dart             UTC 时间戳与本地日历日期编码
│   ├── core/
│   │   ├── storage/                     KeyValueStore（SharedPreferences）与安全凭据存储
│   │   ├── sync/                        WebDAV 客户端、SyncService（ETag + 三方合并）
│   │   ├── notifications/               ReminderScheduler 接口、IO 实现、Web / 测试 no-op
│   │   ├── files/                       备份文件选择与保存（file_picker）
│   │   ├── theme.dart                   主题与色板
│   │   └── date_format.dart             中文日期 / 时间格式化
│   ├── state/
│   │   ├── app_controller.dart          单一状态机：待办、备忘录、导航、同步、备份、通知
│   │   └── app_scope.dart               InheritedNotifier 依赖注入
│   └── features/
│       ├── shell/                       响应式外壳、侧边栏、导航、全局快捷键
│       ├── todo/                        待办页、全屏详情、任务卡片、任务详情、重复规则对话框
│       ├── memo/                        备忘录列表、编辑器、Markdown 预览
│       ├── settings/                    WebDAV、通知、备份、本地数据统计
│       └── common/                      确认 / 输入 / 移动 / 关联选择对话框
├── test/
│   ├── todo_rules_test.dart             视图筛选、我的一天、重复规则、下一次任务
│   ├── merge_test.dart                  三方合并、冲突副本、删除墓碑、导入合并
│   ├── backup_codec_test.dart           备份编解码与非法格式
│   ├── sync_service_test.dart           Mock WebDAV：ETag、412 重试、强制覆盖、错误处理
│   ├── controller_sync_test.dart        控制器级同步、恢复备份、授权开关
│   ├── app_controller_test.dart         待办 / 备忘录全流程、批量、重排、级联删除
│   ├── persistence_backup_test.dart     重启加载、提醒恢复、损坏隔离、备份恢复
│   ├── widget_test.dart                 桌面 / 移动外壳、详情、设置表单渲染
│   └── support/test_support.dart        测试时钟、提醒记录器、控制器工厂
├── docs/
│   ├── architecture.md                  架构、数据流、同步算法与扩展指南
│   ├── requirements-confirmation.md     已确认的需求基线与实现偏差记录
│   └── screenshots/                     真实 Web 构建运行截图
├── android/                             Android 工程（Kotlin 包 com.ememo.ememo，minSdk 24）
├── windows/                             Windows Runner（CMake、窗口标题 eMemo、资源 eMemo.exe）
├── web/                                 Web 入口（标题、PWA manifest、加载页、图标）
├── pubspec.yaml                         Flutter 依赖与项目元数据
├── pubspec.lock                         依赖锁定文件
├── analysis_options.yaml                Dart / Flutter 静态分析规则
└── README.md
```

**分层约束**：`features` 只通过 `AppScope` 读取状态并调用 `AppController`；`state` 负责所有变更、持久化、同步与提醒编排；`domain` 保持纯 Dart，可独立测试与复用；`core` 封装存储、网络、通知和文件等平台适配。

## 依赖项清单

### 运行时依赖（`pubspec.yaml`）

| 依赖 | 版本约束 | 用途 |
| --- | --- | --- |
| Flutter SDK | 3.47.9（已验证） | 跨平台 UI、引擎与工具链 |
| Dart SDK | `^3.13.7` | 应用与领域逻辑语言版本 |
| `cupertino_icons` | `^1.0.8` | Cupertino 图标字体（当前界面以 Material Icons 为主） |
| `shared_preferences` | `^2.5.6` | 本地键值持久化：应用数据、同步基线、状态标记 |
| `flutter_secure_storage` | `^11.2.0` | 安全存储坚果云 WebDAV 账号与应用密码 |
| `http` | `^1.7.0` | WebDAV HTTP / HTTPS 请求，测试中使用内置 `MockClient` |
| `uuid` | `^4.7.0` | 生成清单、任务、子步骤、备忘录的 UUID |
| `flutter_local_notifications` | `^23.2.0` | Windows / Android 系统本地提醒、权限与通知点击 |
| `timezone` | `^0.11.2` | 时区数据与 `zonedSchedule` 定时调度 |
| `flutter_timezone` | `^5.1.1` | 读取设备本地时区 |
| `file_picker` | `^13.6.3` | JSON 备份文件的选择与保存 |

### 开发依赖

| 依赖 | 版本约束 | 用途 |
| --- | --- | --- |
| `flutter_test` | SDK | 单元测试、控制器测试、组件测试 |
| `flutter_lints` | `^6.0.0` | 官方推荐的 Dart / Flutter 静态检查规则 |

传递依赖及精确锁定版本见 `pubspec.lock`。Android 额外使用 core library desugaring `com.android.tools:desugar_jdk_libs:2.1.4`；Android Gradle Plugin 版本为 `9.1.1`。

### 本机工具链

- Flutter 3.47.9 stable（含 Dart 3.13.7）
- Windows：Visual Studio C++ 桌面开发工具链
- Android：Android SDK、JDK 17；设备或模拟器（API 24+）
- 可选：Chrome / Edge 用于 Web 调试

## 常见问题解答（FAQ）

**Q1：eMemo 和 Microsoft To Do 是什么关系？需要登录微软账号吗？**

eMemo 是独立开发的本地优先应用，不是微软官方产品。它在待办核心功能与交互上完整复刻 Microsoft To Do，并新增长备忘录模块；使用 eMemo 本身不需要微软账号，也不要求登录。

**Q2：首版支持与 Microsoft To Do 双向同步吗？如何迁移官方数据？**

不支持直接双向同步。Microsoft To Do 官方不提供完整的通用备份导入导出格式，因此首版使用 eMemo 自有 JSON 备份格式；通过 Microsoft Graph API + 微软账号授权实现真正的任务互通已规划在二期，不在首版范围内。

**Q3：为什么 Web 端不能自动同步坚果云，也没有到期提醒？**

浏览器受 CORS 与 WebDAV 方法限制，无法可靠直连坚果云；页面关闭后也无法像原生应用一样保证本地定时通知。因此 Web 端专注于本地浏览、编辑与 JSON 导入导出；需要自动同步和系统提醒时请使用 Windows / Android 客户端。

**Q4：坚果云提示“账号或应用密码无效”或连接失败怎么办？**

请确认使用的是坚果云 **第三方应用密码**，而不是网页登录密码；服务器地址默认为 `https://dav.jianguoyun.com/dav/`，远程路径为 `eMemo/eMemo-sync.json`。修改配置后先点“测试连接”，再点“保存并同步”。

**Q5：删除的清单或任务还能恢复吗？**

不能。删除任务与清单需要二次确认，确认后永久删除且没有回收站；同步使用删除墓碑保证其他设备也不会复活该记录。如需保留，请提前导出 JSON 备份；恢复整份备份会按备份内容整体替换当前数据。

**Q6：多设备同时修改同一条任务或备忘录会怎样？**

同步采用三方合并：单边修改直接采用；双方修改同一条记录时保留较新版本，较旧版本生成“冲突副本”，不会静默丢失；删除墓碑永远优先；同秒冲突按规范化内容确定性选择，确保各端一致。若需以某一份备份强制覆盖云端，请使用“从备份恢复（替换）”。

**Q7：数据保存在哪里？会有容量限制吗？**

Windows / Android 保存在本机 `SharedPreferences`，Web 保存在浏览器 `localStorage`；本地数据键为 `eMemo_app_data_v1`。当前采用单个 JSON 字符串存储，适合个人级任务与备忘数据量；如果数据规模很大，可通过 `KeyValueStore` 接口替换为文件或 SQLite，而不改动领域层与同步协议。

**Q8：为什么需要自行构建 Windows / Android 版本？托盘和开机启动有吗？**

当前仓库在 macOS 环境完成了 Web 构建、静态分析、测试和真实浏览器验证，但该环境缺少 Windows / Android 构建工具链，因此原生安装包需在目标系统或 CI 上首次构建并真机验证。Windows 提醒通过系统计划通知注册；系统托盘常驻、开机启动与托盘菜单尚未内置。

**Q9：从早期开发版本升级后，旧数据、旧备份或旧坚果云授权还能用吗？**

不能自动识别。本次统一品牌与配置标识时同步更改了本地数据键、凭据键、备份格式、通知渠道和默认远程路径；旧本地数据、旧 JSON 备份、旧授权与旧远端同步文件均不会被当前版本自动读取或迁移，当前不包含旧标识兼容层。

**Q10：快捷键在 Web 端不生效？**

`Ctrl/Cmd+F` 在浏览器中可能被页面查找占用，属浏览器限制；`Esc`、`Delete` 等快捷键还取决于当前焦点是否位于输入框中。Windows / Android 原生端不受浏览器快捷键冲突影响。

**Q11：项目的开源许可证是什么？**

仓库当前尚未附带 `LICENSE` 文件。在正式公开发布或接受外部贡献前，需要先确定并添加开源许可证。

## 贡献指南

欢迎提交问题反馈、文档改进、测试补充和功能贡献。

### 参与流程

1. 先阅读 [架构设计](docs/architecture.md) 与 [需求确认基线](docs/requirements-confirmation.md)，了解现有边界与设计约束。
2. 较大功能或行为调整请先通过 Issue / 讨论说明使用场景与方案；小型修复与文档勘误可直接提交 Pull Request。
3. 从主分支创建独立分支，完成修改并补充对应测试与文档。
4. 提交 Pull Request，说明变更内容、验证结果、平台影响与已知限制。

### 代码约定

- **分层清晰**：业务规则放入 `lib/domain/`，跨平台能力放入 `lib/core/`，界面只通过 `AppController` 修改数据，不在 Widget 中直接操作持久化或网络。
- **命名一致**：产品与自由命名字符串使用 `eMemo`；受小写约束的标识使用 `ememo`（Dart 包名、`com.ememo.ememo`、Windows AppUserModelId）；Dart 类型使用 UpperCamelCase（如 `EMemoApp`）；不要重新引入旧品牌名称。
- **同步不变量**：修改合并或同步逻辑时，必须保持删除墓碑优先、冲突副本确定性、交换两侧可收敛、重复合并不膨胀等性质，并补充 `test/merge_test.dart`、`test/sync_service_test.dart` 等测试。
- **备份兼容**：修改数据结构时递增 `schemaVersion` / `formatVersion` 并保留旧版本可读或明确拒绝策略；不要静默丢弃未知字段。
- **界面与文案**：界面文案以中文为主；修改 UI 后请确认桌面与移动布局均无溢出，并更新受影响的截图或文档。
- **依赖最小化**：新增第三方依赖前说明必要性；优先复用已有能力并保持领域层零 Flutter 依赖。

### 提交前检查

```bash
flutter pub get
flutter analyze          # 要求 0 issues
flutter test             # 当前 59 项测试应全部通过
flutter build web --release
```

- UI 变更：补充或更新 `test/widget_test.dart`，必要时用真实浏览器验证交互并更新 `docs/screenshots/`。
- 同步 / 备份变更：补充失败分支、冲突场景和向后兼容性测试。
- 原生平台变更：说明是否在 Windows / Android 上完成构建与真机验证。
- 请勿提交 `.tools/`、`build/`、`.dart_tool/`、`.idea/`、`android/local.properties` 等本地工具链或生成文件。

### Pull Request 检查清单

- [ ] 变更聚焦，描述清楚“改了什么 / 为什么改 / 如何验证”
- [ ] `flutter analyze` 无问题，`flutter test` 全部通过
- [ ] 核心算法、持久化或同步逻辑有对应测试
- [ ] 文档、配置标识、截图与实际行为保持一致
- [ ] 未提交本地环境路径、凭据、构建产物或临时验证脚本
- [ ] 如引入破坏性数据变更，已在 README / 架构文档中明确说明

## 延伸文档

- [架构设计：分层、数据模型、同步合并、通知与扩展指南](docs/architecture.md)
- [需求确认基线与已知偏差记录](docs/requirements-confirmation.md)
- [功能截图目录](docs/screenshots/)
