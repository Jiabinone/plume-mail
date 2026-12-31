# 邮件待办提取、交互式任务清单与原生 Apple Reminders 桥接

## 1. 背景与痛点
高频邮件用户每天收到大量包含明确行动项与截止时间的邮件（如「请于周五前确认报价单」「Please review the attached contract before 5pm」）。当前 Plume Mail 虽然支持私人笔记与云端 AI 待办总结，但仍存在两个核心断层：
1. **无 0ms 本地可勾选清单**：无需调用云端 LLM 即可从正文即时识别待办项，并在阅读器内直接勾选完成或补充自定义子任务；
2. **未打通 macOS 原生提醒事项（Apple Reminders）**：用户将邮件转为提醒时需手动复制标题与链接，缺少一键创建 `EKReminder` 并自动写入 `plume://message/<id>` 反向深链的原生闭环。

## 2. 目标与非目标
### 目标
- **0ms 确定性中英双语行动项提取器**（`EmailActionTaskExtractor`）：纯零依赖 Swift 实现，从纯文本或 HTML 剥离正文提取最多 6 条高置信度行动项（识别中英文祈使/请求句式、项目符号/编号列表与截止时间短语），自动跳过自动化通知、验证码（OTP）、推广/订阅与已删除/草稿邮件，避免噪音误报。
- **按邮件持久化的交互式任务清单存储**（`EmailActionTaskStore`）：支持勾选完成、新增自定义任务、删除/隐藏自动提取项，以及恢复默认建议；正常模式持久化于 `$PLUME_HOME/action-tasks.json`（或 Application Support），`--demo` 模式下严格隔离于临时/内存存储，绝不污染真实用户数据。
- **原生 Apple Reminders 桥接（`AppleRemindersBridge`）**：使用 Apple 系统框架 `EventKit`（零第三方依赖）将单条任务或整封邮件未完成任务导出到默认提醒列表，自动填充标题、备注（发件人 + 主题）与 `plume://message/<id>` URL 深链，以及尽力解析的截止日期；在 `--demo` 模式或用户拒绝 Reminders 权限时绝不阻塞，自动提供清晰的权限提示与一键「复制为 Markdown 清单（`- [ ] ...`）」降级方案。
- **Atelier 紧凑折叠任务卡片**：在 `MessageDetailView` 阅读画布顶部卡片区通过独立扩展 `MessageDetailView+ActionTasks.swift` 集成 `EmailActionTasksCardView`，保持零视觉噪点，仅在检测到待办或用户已有保存任务时展示（并支持折叠/展开与一键新增）。
- **EN / ZH-Hans 100% 键对齐**：通过独立 `EmailActionTaskL10n` 字典维护双语键并在单元测试中校验键集合完全一致。

### 非目标
- 不新增 Rust 端 RPC 或 SQLite 表迁移（本票定位为纯客户端原生 macOS 生产力闭环，后续可按需接入配置备份）。
- 不修改 `crates/plume-daemon/src/demo/messages.rs` 或 `MessageDetailView+Controls.swift`（避让在途/排队票）。
- 不实现与 Apple Reminders 的后台双向实时同步（仅做单向导出并记录已导出状态徽章，防止重复导出）。

## 3. 核心设计

### 3.1 模型与提取器（`PlumeModels/EmailActionTaskModels.swift`）
- `EmailActionTask: Codable, Sendable, Equatable, Identifiable`：
  - `id: String`（确定性哈希或 UUID）
  - `title: String`（清理后的精炼行动文本，最长 140 字符）
  - `dueHint: String?`（原始截止时间提示，如 `"by Friday"`、`"周五前"`、`"before 5pm"`）
  - `dueDateTs: Int64?`（可选的本地日历推算截止时间戳）
  - `isCompleted: Bool`
  - `isUserCreated: Bool`
  - `exportedToReminders: Bool`
- `EmailActionTaskExtractor`：
  - 抑制条件：`summary.isDraft`、`summary.isAutomated`、`summary.otpCode != nil`、分类为 `.promotion` / `.newsletter` 时默认返回空数组（用户仍可手动点“+ 添加待办”）。
  - 提取流水线：剥离引用块（`>` / `On ... wrote:` / `原始邮件`）与签名块（`-- `）→ 按行/分句切分 → 命中中英行动触发词（EN: `please`, `could you`, `need to`, `action required`, `review`, `approve`, `confirm`, `send`, `reply`, `submit`, `schedule`, `follow up`; ZH: `请`, `麻烦`, `需要`, `务必`, `确认`, `审阅`, `回复`, `提交`, `安排`, `跟进`, `核对`）或显式任务标记（`[ ]`、`TODO:`、`待办：`）→ 抽取截止时间提示并归一化去重，上限 6 条。
  - `exportMarkdownChecklist(subject:messageId:tasks:)`：生成带 `plume://message/<id>` 来源链接的标准 Markdown 清单。
- `EmailActionTaskStore`：线程安全（`NSLock`）本地 JSON 存储，支持 `tasks(for messageId:extracted:)`、`toggleCompleted`、`addTask`、`deleteTask`、`markExported`、`resetExtracted`。遵循 `PLUME_HOME` 与 `--demo` 路径隔离约定（参照 `ContactAutocompleteStore`）。

### 3.2 原生 Apple Reminders 桥接（`PlumeApp/Services/AppleRemindersBridge.swift`）
- 封装 `EKEventStore`（`import EventKit`）：
  - `enum RemindersExportResult: Equatable { case exported(count: Int), demoSimulated(count: Int), permissionDenied, unavailable(String) }`
  - 在 `isDemoMode == true` 时**严禁调用** `requestFullAccessToReminders()`（避免 Zero-Hijack 后台截图或演示模式弹出 macOS 系统隐私授权框），直接返回 `.demoSimulated(count:)` 并在 UI 显示清晰的演示成功反馈。
  - 真实模式下调用 `requestFullAccessToReminders()`，写入 `EKReminder`（`title`、`url = URL(string: "plume://message/...")`、`notes`、若有 `dueDateTs` 则设置 `dueDateComponents`），调用 `eventStore.save(reminder, commit: true)`。

### 3.3 UI 交互（`EmailActionTasksCardView.swift` & `MessageDetailView+ActionTasks.swift`）
- 紧凑 Atelier 卡片风格（与 `StructuredEntityCardView` 视觉对齐）：
  - 顶栏：图标（`checklist`）+ 标题 + 进度胶囊（如 `1/3`）+ 「添加到提醒事项」按钮 + 「复制 Markdown」图标按钮 + 折叠/展开按钮。
  - 任务列表：原生圆角复选框（带触感/减动效适配）、任务标题（完成后轻微划线降噪）、截止时间小胶囊（`dueHint`）、已导出到提醒事项的微小 `checkmark.circle` 标识、悬停删除按钮。
  - 底部单行内联输入框（`+ 添加待办...`，回车即增）。
- 在 `MessageDetailView.swift` 卡片区插入 1 行调用 `actionTasksCardSection(detail)`（新增行数 ≤ 15 行，确保 `MessageDetailView.swift` 总行数维持在 ~610 行，远低于 800 行红线）。

## 4. 验收标准
1. 自动化单测（`EmailActionTaskTests.swift`）覆盖：EN/ZH 行动项提取、引用块与签名过滤、OTP/推广/自动化邮件抑制、截止时间提取、持久化增删改查与 `--demo` 隔离、Markdown 清单导出、EN/ZH 本地化键 100% 对齐。
2. `bash scripts/check-file-lines.sh` 全部通过（无任何文件超 800/1000 行）。
3. `swift test --package-path apple --disable-xctest` 全部通过。
4. `bash scripts/build-macos-app.sh --fast --install` 编译安装成功，并通过 Zero-Hijack `--demo --view unified_inbox` 英文浅色与中文深色截图 + `decision-gate ui-qa` 验收（无系统权限弹窗阻塞、无排版重叠裁切）。
