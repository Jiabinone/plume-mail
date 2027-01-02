# Inbox Language Radar, AI Cross-Language Pulse & Selective Batch Translation Studio

## 1. 背景与痛点
Plume Mail 已支持收件箱列表行内翻译（`ListTranslationControlView` + `InboxListTranslationController`），但跨语言重度用户在浏览包含英/日/德/法/韩/中文混合邮件的收件箱时，仍存在四大核心痛点：
1. **收件箱语种结构不可见**：用户无法一眼看清当前文件夹/视图里各语种邮件占比、未读数、VIP 外语邮件分布以及列表翻译缓存覆盖率。
2. **无法按语种定向筛选与批译**：有时用户只需立刻批译收件箱里的日语和德语邮件（英文自己看得懂），现有列表翻译只有全局 ON/OFF，缺少按语种定向批译与一键跳转阅读能力。
3. **外语高优脉搏缺失**：用户打开收件箱时，希望 AI 能跨所有外语邮件快速提炼「各语种最重要/最紧急事项双语简报」，并直接点开对应邮件。
4. **高频外语发件人自动翻译策略割裂**：面对反复发来日语/德语/法语邮件的合作方，用户需要逐封打开再在阅读器里设置「始终自动翻译」，缺少在列表层集中识别高频外语发件人并一键设为「始终自动翻译 / 永不翻译」的策略工作台。

## 2. 产品目标与核心能力
在 `PlumeTriageKit` 与 `PlumeTriageUI` 中构建 **Inbox Language Radar & Batch Translation Studio**，挂载于现有 `ListTranslationControlView.swift` 的下拉菜单及紧凑状态条中：
1. **本地毫秒级多语种雷达统计（`InboxLanguageRadarEngine`）**：
   - 基于确定性脚本与词频启发式算法（CJK 汉字、日文假名、韩文谚文、德/法/西高频词与特征字符、英文）实时扫描当前 `store.messages`，输出：
     - 各语种分布桶（`language`、邮件数、占比、未读数、VIP 数、已在 `InboxListTranslationController` 翻译缓存命中的条数）；
     - 「外语高关注邮件」清单（排除与目标母语相同的邮件，按未读 + VIP + 时间优先排序）；
     - 「高频外语发件人策略建议」列表（统计当前列表中出现频次高的外语发件人，并关联 `store.senderPreference(for:)` 当前状态）。
2. **AI 跨语种收件箱脉搏简报（Responses API）**：
   - 调用 `store.client.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json", glossary:...)`，对当前视图的外语邮件主题与摘要做结构化综合分析，输出：
     - 整体双语态势总结（Executive Headline & Bilingual Pulse）；
     - 按语种分组的重点事项摘要（每组列出关键主题、紧急度 `urgent / action / fyi` 与关联 `messageId`，点击即可在主界面直接定位选中该邮件 `store.selectSingleMessage(id)`）；
     - 智能发件人策略建议（推荐哪些外语发件人适合设为 `Always Auto-Translate`，哪些发件人适合 `Never Translate`）。
   - `--demo` 模式下未启用真实 AI 时，基于当前列表消息自动生成高质量确定性多语种脉冲与建议演示数据。
3. **按语种定向批量翻译闭环**：
   - 用户可在 Studio 中勾选 1 个或多个外语语种（如仅勾选 `日本語 + Deutsch`），点击「仅翻译所选语种」后，直接调用 `InboxListTranslationController.shared` 对筛选出的子集消息执行批量翻译并自动开启列表译文显示（不浪费 Token 去翻用户已看懂的语种）。
4. **一键应用发件人自动翻译策略**：
   - 在 Studio 的「发件人翻译策略」标签页，直接调用 `store.rememberSenderTranslationPreference(for:autoTranslate:displayMode:engine:)`，一键为高频外语发件人启用「始终双语自动翻译」或设为「永不自动翻译」，即时落盘并反馈状态。

## 3. UI 入口与视觉规范
- **列表控件入口（`ListTranslationControlView.swift`）**：
  - 在 `ListTranslationControlView` 的 `Menu` 顶部新增「语种雷达与按语种批译工作室...（Language Radar & Batch Studio...）」菜单项（带 `globe.badge.chevron.backward` / `waveform.path.ecg` 图标与当前外语邮件数量提示）；
  - 在 `ListTranslationStatusBannerView` 中，当检测到当前列表存在 ≥ 2 种语言且用户开启列表翻译时，展示极简可点击的 `InboxLanguageRadarStripView`（紧凑语种占比胶囊，如 `EN 6 · JA 2 · ZH 4` + 点击直达 Studio 按钮），绝不撑爆中栏宽度。
- **工作室弹窗（`InboxLanguageRadarStudioSheetView`）**：`760x560` Atelier 风格 3 标签工作台：
  - Tab 1：**语种分布与定向批译（Language Mix & Selective Translate）** — 可视化比例条、语种勾选卡片（总数/未读/VIP/已缓存进度）与「仅翻译所选语种」主按钮；
  - Tab 2：**AI 外语脉搏简报（AI Foreign-Language Pulse）** — 触发真实 AI 生成双语重点摘要与紧急度卡片，点击条目直接跳转选中收件箱邮件并关闭弹窗；
  - Tab 3：**发件人翻译策略雷达（Sender Auto-Translate Radar）** — 高频外语发件人清单，一键切换「始终双语译 / 永不译 / 重置」。
- 全量 EN / ZH-Hans 双语对称文案（`InboxLanguageRadarL10n`），深浅色及高对比度下层次清晰，零第三方依赖。

## 4. 非目标与约束
- 不触碰 `MessageDetailView+Toolbar.swift`、`MessageListView+Toolbar.swift`、`SmartFolderFiling*` 或 Rust 后端；
- `PlumeTriageKit` 仅依赖 `Foundation` 与 `PlumeModels`；
- 所有新增与修改文件严格控制在 ≤ 800 行。
