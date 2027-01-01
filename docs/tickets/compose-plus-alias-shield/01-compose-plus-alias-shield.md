# Ticket: compose-plus-alias-shield-01 — 写信 `+别名` 隐私生成与外部收件人分组矩阵

## 所属规格
- `docs/specs/compose-plus-alias-shield.md`

## 目标范围（Owned Paths）
- `apple/Sources/PlumeModels/ComposeRecipientMatrixEngine.swift`（新建）
- `apple/Sources/PlumeModels/ComposeRecipientMatrixL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeRecipientMatrixPopoverView.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift`（轻量挂载）
- `apple/Tests/PlumeModelsTests/ComposeRecipientMatrixTests.swift`（新建）

## 实施清单
1. **核心分析与 `+别名` 引擎 (`ComposeRecipientMatrixEngine.swift`)**：
   - 定义 `RecipientField`（`to`/`cc`/`bcc`）、`ParsedRecipient`、`RecipientDomainGroup`、`RecipientMatrixReport`、`PlusAliasSupport`、`PlusAliasSuggestion`。
   - 实现 `ComposeRecipientMatrixEngine.analyze(senderAddress:to:cc:bcc:)`：解析所有收件人，按域名聚合（区分内部/外部域），统计重复地址列表及风险摘要。
   - 实现 `deduplicate(to:cc:bcc:)`（保留 To > Cc > Bcc 优先级并保留原显示名）与 `moveExternalToBcc(senderAddress:to:cc:bcc:)`（将外部域地址从 To/Cc 移入 Bcc 并去重）。
   - 实现 `plusAliasSupport(for:)`、`sanitizeTag(_:)`、`suggestedTags(recipients:subject:recentTags:)` 与 `buildPlusAlias(senderAddress:tag:)`（正确处理已有 `+tag` 替换，保证合法邮箱格式）。
   - 实现 `PlusAliasHistoryStore`（支持注入 `UserDefaults`，记录最近使用的最多 8 个标签）。
2. **双语资源 (`ComposeRecipientMatrixL10n.swift`)**：
   - 完整 `en` / `zh-Hans` 双语字典与公开键集合，供单测校验 100% 对齐。
3. **Atelier 浮层 UI (`ComposeRecipientMatrixPopoverView.swift`)**：
   - 展示收件人域名矩阵（内部域绿色徽章、外部域琥珀/主色徽章、各域人数与字段标识）。
   - 存在重复地址时显示紧凑警告条与「一键去重」按钮；存在 ≥ 2 个 To/Cc 外部收件人时显示「外部转密送」按钮。
   - 展示 `+别名` 隐私生成区：支持状态徽章、一键推荐标签胶囊、自定义标签输入框、实时生成的 `user+tag@domain` 等宽预览与「复制别名」按钮（带复制成功反馈）。
   - Demo 模式下提供一键填入多域/重复示例收件人的演示按钮。
4. **写信窗头部挂载 (`ComposeWindowView+Header.swift`)**：
   - 仅在 `From` 行右侧新增紧凑的 `ComposeRecipientMatrixButton` 触发器（内部自持 `@State private var isPresented`），实时展示外部域计数或重复提醒微标；回调中更新 `store.composeState.to/cc/bcc` 并触发草稿自动保存。严禁修改 `ComposeWindowView+Toolbar.swift`，确保 `ComposeWindowView+Header.swift` 总行数 ≤ 670 行。
5. **单元测试 (`ComposeRecipientMatrixTests.swift`)**：
   - 覆盖地址解析（含引号显示名、中文显示名、重复项）、内外域分组、去重优先级、外部转 Bcc、RFC 5233 `+tag` 生成与二次替换、非法标签清洗、历史记录上限与 EN/ZH 双语键对齐。

## 验收标准
- `swift test --package-path apple --disable-xctest --filter ComposeRecipientMatrixTests` 全绿。
- `bash scripts/check-file-lines.sh` 通过。
- `bash scripts/build-macos-app.sh --fast --install` 编译安装成功，界面布局整洁无重叠。
