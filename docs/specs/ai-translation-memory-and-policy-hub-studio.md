# AI Translation Memory, Cache Audit & Auto-Translation Policy Hub

## 1. 背景与痛点
Plume Mail 已在 SQLite `ai_cache` 中持久化大量阅读器翻译（`email_translation`）、流式双语翻译（`ai.translate_stream`）和收件箱列表行翻译（`list_row|*`），也在 `sender_preferences` 表中保存了发件人级 `auto_translate`、`display_mode` 和 `engine` 偏好。然而在 `Settings -> AI` 的 `Translation Engine` 分区下，用户目前只能看到两个静态控件（翻译引擎切换与外语自动翻译总开关），存在三大核心痛点：
1. **翻译记忆库黑盒**：用户无法查看当前已缓存多少条双语翻译、占用多少本地空间、各目标语种分布，也无法搜索、单条删除、按语种/过期天数精细清理或导出双语翻译记忆（TSV / JSON）。
2. **跨语种自动翻译策略碎片化**：用户很难批量管理「哪些域名/发件人始终双语自动翻译、哪些内部域名永不翻译、各自偏好何种语体与展示模式」，缺乏自然语言编译为结构化策略的能力。
3. **术语漂移无感知**：同一专业术语或产品名在不同历史邮件缓存中可能被译成不同译法，用户缺少一键扫描缓存记忆与 `TranslationGlossaryStore` 冲突、锁定标准术语并定向失效漂移缓存的闭环。

## 2. 产品目标与核心能力
构建全栈 Rust + SwiftUI 的 **Translation Memory & Auto-Translation Policy Hub**，挂载于 `Settings -> AI`（`Translation Engine` 卡片下方）：
1. **Rust SQLite Translation Memory RPC 层**（`#![forbid(unsafe_code)]`）：
   - `ai.translation_memory_summary`：统计 `ai_cache` 中全部翻译类记录（`kind IN ('email_translation', 'ai.translate_stream') OR cache_key LIKE 'list_row|%'`）的总条目数、总字节数、按类型统计、按目标语种分布、最旧/最新时间戳，以及 `sender_preferences` 中配置了翻译覆盖的发件人列表。
   - `ai.translation_memory_list`：支持按 `query`（关键字搜索 cache_key / content_json）、`kind`（`all | reader | stream | list_row`）、`target_language`、`limit`（默认 50，最大 200）、`offset` 分页查询翻译记忆条目，并解析出可读摘要（源语言/目标语言、主题/正文片段预览、字节大小、创建时间）。
   - `ai.translation_memory_delete`：按 `cache_keys` 精确删除单条或批量缓存。
   - `ai.translation_memory_purge`：支持按 `kind`、`target_language`、`older_than_days` 精细清理过期/指定语种缓存，返回删除条数与释放字节数。
   - `--demo` 模式支持：当 daemon 运行在 demo 模式且 `ai_cache` 为空时，自动返回逼真的多语种（EN/JA/DE/FR → ZH-Hans/EN）演示翻译记忆样本与发件人策略数据，且删除/清理操作在演示态下仍可平滑响应。
2. **自动翻译策略矩阵 & AI 自然语言策略编译器**：
   - 本地持久化域名级策略（`TranslationPolicyStore`，存储在 `UserDefaults` 的轻量 JSON，demo 态隔离不污染用户真实配置）并与 daemon 的 `sender_preferences` 汇总展示。
   - 内置 **AI 自然语言策略输入框**（通过 `ai.complete_text` 调用 Responses API，`scenario: "translation"`，`responseFormat: "json"`）：例如输入「日本和德国合作方的邮件自动双语翻译成中文且偏正式商务，内部 @plume.dev 域名永远不自动翻译」，AI 输出结构化规则数组（匹配模式：domain/sender、动作：auto_translate / never_translate、目标语种、显示模式、语体、理由），预览无误后一键应用。
3. **AI 术语一致性与翻译漂移审计器（Consistency & Drift Auditor）**：
   - 将当前翻译记忆库样本与 `TranslationGlossaryStore` 现有词条送入 `ai.complete_text`（Responses API），自动识别：
     - 跨邮件翻译不一致的高频术语/专有名词（列出不一致译文对比、涉及的 `cache_key` 列表、推荐标准译法及双语理由）；
     - 建议直接锁定到 `TranslationGlossaryStore` 的新术语候选项；
     - 一键「锁定术语并清除漂移缓存」闭环操作（调用 `TranslationGlossaryStore` 写入术语 + 调用 `ai.translation_memory_delete` 定向清除相关旧缓存，确保下次阅读立即按新术语重译）。
4. **双语记忆导出**：
   - 支持将当前筛选的翻译记忆库一键复制或导出为结构化 JSON / TSV（`source_lang\ttarget_lang\tkey\tpreview\tupdated_at`）。

## 3. UI 入口与视觉规范
- **设置入口（`Settings -> AI`）**：在 `SettingsView+AI.swift` 的 `Translation Engine` 分区下方嵌入 `TranslationMemorySettingsCardView`，采用 Plume Atelier 风格（统计胶囊：已缓存条数、占用体积、活跃自动翻译策略数 + 主操作按钮「打开翻译记忆与策略中心」）。
- **工作室弹窗（`TranslationMemoryHubSheetView`）**：宽敞 3 标签工作台（`760x560`）：
  - Tab 1：**翻译记忆库（Translation Memory）** — 统计概览条、类型/语种筛选胶囊、关键字搜索框、条目卡片列表（支持展开完整双语片段预览、单条删除）、一键清理过期缓存菜单与 JSON/TSV 导出按钮。
  - Tab 2：**自动翻译策略（Auto-Translate Policies）** — AI 自然语言策略编译栏（含示例提示胶囊 + 实时编译结果预览与一键应用）、域名/发件人规则列表（支持增删与切换动作/目标语种/展示模式）。
  - Tab 3：**AI 术语一致性审计（Consistency Audit）** — 嵌入 `TranslationMemoryAiAuditDrawerView`，展示一致性健康分、漂移术语对比卡、一键锁定术语至词库并失效旧缓存按钮。
- 严格遵循 EN / ZH-Hans 全量双语对称文案，深浅色模式与增加对比度模式清晰可读，不引入任何第三方 Swift 包。

## 4. 非目标与安全边界
- 不修改现有 `ai.translate_stream` 或 `ai.translate_text` 的在线翻译协议，仅读取与管理已落盘的 `ai_cache` 与 `sender_preferences`。
- 所有 Rust 代码遵守 `#![forbid(unsafe_code)]`，所有 SQL 使用参数化查询，严禁拼接用户输入 SQL。
- 所有生产源文件严格控制在 ≤ 800 行。
