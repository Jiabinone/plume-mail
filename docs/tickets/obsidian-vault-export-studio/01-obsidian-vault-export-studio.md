# Ticket: `obsidian-vault-export-studio-01`

## 目标
为 Plume Mail 桌面端补齐原生批量邮件知识库 / Obsidian Markdown 导出工坊（纯 Swift 零依赖、EN/ZH 100% 对齐、实时双栏预览与目录安全落盘），在 `LocalArchiveSettingsCardView.swift` 与 `MultiSelectBatchWorkbenchView.swift` 提供轻量入口。

## 边界与 Owned Paths
- `apple/Sources/PlumeModels/KnowledgeVaultModels.swift`（新建）
- `apple/Sources/PlumeModels/KnowledgeVaultEngine.swift`（新建）
- `apple/Sources/PlumeModels/KnowledgeVaultL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/KnowledgeVaultExportSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/MultiSelectBatchWorkbenchView.swift`（最小增量接线 ≤ 25 行）
- `apple/Sources/PlumeApp/Views/LocalArchiveSettingsCardView.swift`（最小增量接线 ≤ 25 行）
- `apple/Tests/PlumeModelsTests/KnowledgeVaultTests.swift`（新建）

严禁修改 Rust crates 或任何未列出的 Swift 文件。

## 验收标准
1. 支持 `.perThread` / `.perMessage` 分组、Obsidian `[[Wikilink]]`、安全 YAML Frontmatter 转义、中英文引用剥离、HTML→Markdown 回退、附件元信息表、`plume://` 深度链接、`index.md` MOC 总览与可选 `MessageRedactionEngine` 脱敏。
2. 文件名严格防路径穿越并附加稳定短哈希防止重名覆盖；`writeVault` 拒绝任何逃逸目标目录的相对路径。
3. 820×580 弹窗左栏配置与右栏 `index.md` / 单篇 Markdown 实时预览联动，支持复制预览与 `NSOpenPanel` 导出后在 Finder 中定位。
4. `KnowledgeVaultL10n` 实现 100% EN / ZH-Hans 键集与占位符对称。
5. `bash scripts/check-file-lines.sh`、`swift build --package-path apple` 与 `swift test --package-path apple --disable-xctest --filter KnowledgeVaultTests` 全部通过。

## UI QA 启动参数
- `--open-settings connection`（滚动至 Local Archive 卡片点击「知识库导出 / Vault Export」验收 Light/Dark × EN/ZH-Hans）
- `--view unified_inbox`（多选 2+ 封邮件后在批处理工作台验收入口按钮与导出弹窗）