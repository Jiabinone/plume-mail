# 智能规则精选模板库与 JSON 导入/导出（Smart Mail Rules Templates Gallery & JSON Import/Export）

## 1. 背景与痛点
Plume Mail 的「设置 → 规则」（`RulesSettingsTab`）已支持多条件/多动作确定性规则、AI 自然语言生成与命中预览，但在实际使用中仍有两大门槛：
1. **空白冷启动门槛高**：多数用户希望开箱启用常见自动化（如账单/发票自动加星、GitHub/CI 通知自动已读归档、物流包裹提醒加星、新闻简报自动归类、促销降噪归档、会议邀请加星），却不想每次手动拼条件或依赖外部 AI Key；
2. **规则无法独立迁移与共享**：重度用户在多台 Mac 间同步规则或与团队分享过滤器时，缺少独立、可读、带版本号与去重校验的规则集 JSON 导出/导入流程。

## 2. 产品目标与非目标
- **目标**：
  - 在 `Settings → Rules` 中新增紧凑可折叠「精选规则模板库」（6 套确定性、非破坏性模板），每套模板清晰展示图标、标题、条件/动作摘要，并提供「一键添加」（已存在同名/同签名规则时显示「已添加」状态防止重复）与「自定义」按钮（将模板预填到现有规则编辑器中修改）；
  - 在 `Settings → Rules` 页眉/页脚新增「导出 JSON」与「导入 JSON」按钮：
    - 导出：序列化为带 `schema_version: 1`、`exported_at_ts` 与净化后规则列表（剔除运行期 `hit_count` / `last_hit_ts` 及本地账号绑定噪音）的格式化 JSON 文件；
    - 导入：解析并校验外部 JSON，先展示导入预检弹窗（列出新增条数、重复跳过条数、无效条数与待导入规则清单），用户确认后逐条写入 `upsertRule` 并刷新规则列表与状态提示；
  - 完整支持 `--demo` 演示模式、EN/ZH 双语对齐与单元测试。
- **非目标**：
  - 不修改 Rust 规则引擎执行逻辑与 RPC 协议（完全复用现有 `rules.upsert` 与 `MailRule` 结构）；
  - 所有内置模板均严格保持非破坏性（不包含 `delete` 动作）。

## 3. 模型与核心逻辑设计（`PlumeModels`）
### 3.1 `RuleTemplatesAndPortabilityModels.swift`
- `MailRuleTemplate: Identifiable, Sendable, Equatable`:
  - `id: String`、`icon: String`、`accentStyle: RuleTemplateAccent`、`titleKey: String`、`subtitleKey: String`、`matchMode: RuleMatchMode`、`conditions: [RuleCondition]`、`actions: [RuleAction]`、`stopProcessing: Bool`。
  - 提供 `materializeRule(localeCode: String, priority: Int32) -> MailRule` 与 `static func builtInTemplates() -> [MailRuleTemplate]`（6 套覆盖：发票与账单加星、代码与 CI 通知静默归档、快递与行程提醒加星、促销推广自动归档、新闻简报归类整理、重要会议邀请加星）。
- `MailRuleSignature`:
  - 确定性指纹比较：基于规范化 `matchMode` + 排序后的 `(field, op, lowercased trimmed value)` 条件集合 + 排序后的动作集合，用于判断模板是否已安装以及导入时的重复检测。
- `MailRuleExportBundle: Codable, Sendable, Equatable`:
  - `schemaVersion: Int`（当前为 `1`）、`exportedAtTs: Int64`、`rules: [MailRule]`。
- `MailRuleImportPreview: Equatable, Sendable`:
  - `rulesToImport: [MailRule]`、`duplicateSkippedCount: Int`、`invalidSkippedCount: Int`、`schemaVersion: Int`。
- `MailRulePortabilityCodec`:
  - `static func encodeBundle(rules: [MailRule], nowTs: Int64) throws -> Data`（输出 pretty-printed + sortedKeys JSON，清零 `hitCount` 与 `lastHitTs`）；
  - `static func previewImport(from data: Data, existingRules: [MailRule]) throws -> MailRuleImportPreview`（校验 `schemaVersion == 1`、过滤空名称/空条件/空动作的非法条目、按 `MailRuleSignature` 跳过已有重复规则，并为待导入规则清空 `id` 以便安全新建）。

### 3.2 `RuleTemplatesAndPortabilityL10n.swift`
- 独立 EN/ZH 本地化词典（`RuleTemplatesAndPortabilityL10n.string(_:localeCode:)` / `formatted(_:localeCode:_:)` 及 `allKeys`），不修改 `Localization.swift`。

## 4. 状态与交互设计（`PlumeApp`）
### 4.1 `AppStore+RulePortability.swift`
- `func isRuleTemplateInstalled(_ template: MailRuleTemplate) -> Bool`
- `func installRuleTemplate(_ template: MailRuleTemplate) async`
- `func openRuleTemplateInEditor(_ template: MailRuleTemplate)`（构造草稿并打开现有 `editingRule` 编辑器）
- `func exportMailRulesBundleData() throws -> Data`
- `func previewImportMailRules(from data: Data) throws -> MailRuleImportPreview`
- `func commitImportedMailRules(_ preview: MailRuleImportPreview) async -> (imported: Int, failed: Int)`

### 4.2 `RuleTemplatesGalleryView.swift` & `SettingsView+Rules.swift`
- `RuleTemplatesGalleryView`：
  - 使用 `SettingsSectionCard` 风格与双列自适应网格（`LazyVGrid`）呈现 6 套精选模板卡片，默认展开或可折叠；每张卡片含语义色图标、标题、一句话说明、以及「添加」/「已添加」与「自定义」按钮；
  - 内置 `RuleImportPreviewSheet`：清晰展示新增/跳过重复/无效统计及规则清单，支持一键确认导入。
- `SettingsView+Rules.swift`：
  - 在顶部操作区新增「导入」「导出」紧凑次级按钮（通过 `NSOpenPanel` / `NSSavePanel` 读写 `.json` 文件，弹出 `RuleImportPreviewSheet` 并更新 `store.ruleStatusMessage` / `store.ruleErrorMessage`）；
  - 在 AI 规则卡片与已保存规则列表之间插入 `RuleTemplatesGalleryView(store: store)`，保持文件 < 480 行。

## 5. 验收标准与测试
1. 单元测试 `RuleTemplatesAndPortabilityTests.swift` 覆盖：6 套模板均为非破坏性且条件/动作合法、指纹去重判定、JSON 导出/导入往返一致性、运行期命中统计剥离、非法版本/残缺规则过滤、EN/ZH 词典 100% 对齐。
2. 所有修改/新建文件严格遵守 ≤ 800 行（测试 ≤ 1,000 行）红线。
3. 编译通过且 Zero-Hijack `--demo --open-settings rules` 深浅色截图经 `decision-gate ui-qa` 验收通过。
