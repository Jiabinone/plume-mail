# Ticket 01: 智能规则精选模板库与 JSON 导入/导出

- **ID**: `smart-rules-templates-and-portability-01`
- **Spec**: `docs/specs/smart-rules-templates-and-portability.md`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--open-settings rules`)

## 任务范围与文件清单（Owned Paths）
1. **新建** `apple/Sources/PlumeModels/RuleTemplatesAndPortabilityModels.swift`
   - 实现 `MailRuleTemplate`（6 套非破坏性精选模板）、`MailRuleSignature`、`MailRuleExportBundle`、`MailRuleImportPreview`、`MailRulePortabilityCodec`。
2. **新建** `apple/Sources/PlumeModels/RuleTemplatesAndPortabilityL10n.swift`
   - 实现独立 EN/ZH 本地化词典及 `allKeys`。
3. **新建** `apple/Sources/PlumeApp/State/AppStore+RulePortability.swift`
   - 实现模板安装检测/一键安装/编辑器预填，以及规则集 JSON 导出、导入预检与批量提交。
4. **新建** `apple/Sources/PlumeApp/Views/RuleTemplatesGalleryView.swift`
   - 实现双列精选模板库卡片区与 `RuleImportPreviewSheet` 导入预检确认弹窗。
5. **修改** `apple/Sources/PlumeApp/Views/SettingsView+Rules.swift`
   - 在顶部接入「导入 / 导出」按钮（`NSOpenPanel` / `NSSavePanel`）并嵌入 `RuleTemplatesGalleryView`，保持文件 < 480 行。
6. **新建** `apple/Tests/PlumeModelsTests/RuleTemplatesAndPortabilityTests.swift`
   - 覆盖 6 套模板合法性/非破坏性、签名去重、JSON 编解码与预检过滤、EN/ZH 词典一致性测试。

## 约束与红线
- 严禁触碰 `SettingsView+General.swift`、`SettingsView+RuleEditor.swift`、`Localization.swift`、`AppStore.swift` 及其他非 `owned_paths` 文件。
- 所有内置模板严禁包含破坏性 `delete` 动作。
- 零第三方 Swift 依赖；生产文件 ≤ 800 行，测试文件 ≤ 1,000 行。

## 完成定义（DoD）
- `swift test --package-path apple --filter RuleTemplatesAndPortabilityTests` 通过；
- `bash scripts/build-macos-app.sh --fast --install` 编译安装通过；
- `bash scripts/check-file-lines.sh` 通过；
- Zero-Hijack 后台截图验收 `--demo --open-settings rules`（浅色/深色）经 `decision-gate ui-qa` 判定通过。
