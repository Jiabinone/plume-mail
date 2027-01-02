# Reader Inline Bilingual Glossary Highlighter, Drift Inspector & Live Term Refiner

## 1. 背景与痛点
Plume Mail 已具备 SQLite 翻译术语词库（`TranslationGlossaryStore`）及 `ai.translate_stream` 术语注入能力，但用户在阅读器正文（`EmailWebView` 渲染的译文/双语 HTML 与纯文本双语视图）中仍面临三个真实痛点：
1. **正文不可见**：无法直观看出当前译文究竟在哪几处命中了锁定术语、哪几处保留了原文专有名词；
2. **漂移难发现**：当模型漏翻或改写了某条锁定术语时，用户只能靠肉眼逐段排查；
3. **修订链路长**：发现术语译法偏差后，必须跳去独立工作台整封重译，无法在正文中点击该词条即刻查看规则、流式精校所在段落并写回译文缓存。

## 2. 产品目标与核心能力
1. **行内术语命中与漂移审计引擎（`InlineGlossaryHighlightEngine`）**
   - 针对当前阅读邮件的原文与译文（`MessageDetail` + `EmailTranslationResult?`），扫描 `TranslationGlossaryStore.shared.entries` 中已启用条目（按词长降序优先最长匹配，英文按词边界匹配、CJK 按子串精准匹配，大小写敏感策略遵循词条配置）。
   - 将每个命中规则分类为三种语义状态：
     - `matchedTarget`（绿色虚线下划线）：译文严格命中了锁定目标译法；
     - `preservedOriginal`（主色虚线下划线）：`preserveOriginal == true` 且译文完整保留原文专有名词；
     - `drift`（琥珀色虚线下划线）：原文命中该锁定术语，但译文中未出现锁定目标/原文保留项，存在术语漂移风险。
   - 提取每个命中术语对应的上下文段落索引与摘录，供行内高亮、顺序跳转与段落精校使用。
2. **安全零侵入 DOM 行内高亮与点击回传（`EmailWebView+GlossaryHighlights.swift`）**
   - 在保持邮件正文 `allowsContentJavaScript = false` 安全边界不变的前提下，通过 `WKContentWorld.defaultClient` 注入只读 `TreeWalker` 高亮脚本：
     - 跳过 `SCRIPT`、`STYLE`、`NOSCRIPT`、`CODE`、`PRE`、`A` 属性及已包裹节点，防止破坏原有 HTML 排版与链接；
     - 将正文文本节点中的命中术语包裹为 `<mark class="plume-glossary-hit plume-glossary-<status>" data-glossary-id="..." data-glossary-term="...">`，样式采用克制的 Atelier 虚线底边与极浅底色（支持深浅色模式与 `forceLightPaper`）；
     - 注册独立 `WKScriptMessageHandler`（`"plumeGlossaryHit"`），用户点击正文中任意高亮术语时回传 `{ glossaryId, matchedText, paragraphExcerpt, anchorX, anchorY }` 至 SwiftUI；
     - 支持 `focusGlossaryTerm`（按 `glossaryId + occurrenceIndex + nonce`）平滑滚动定位到正文中对应高亮节点并短暂脉冲提示（遵循 `accessibilityReduceMotion`）。
   - 对于无 HTML 的纯文本译文/双语视图（`MessageDetailView+Translation.swift` 的 `bilingualBodyView` / `translatedBodyView`），同步提供基于 `AttributedString` 的行内术语视觉标注，保持视觉体验一致。
3. **紧凑行内术语丝带（`ReaderGlossaryHighlightsRibbonView`）**
   - 在翻译条下方（或术语高亮开关开启时）展示极简单行/自适应流式丝带：显示总命中数与漂移告警数（如 `3 项术语命中 · 1 处漂移`），支持一键开关行内高亮、点击术语芯片直接打开术语检查器、以及 `上一处 / 下一处` 正文定位跳转。
4. **交互式术语检查器与流式段落精校（`ReaderGlossaryTermInspectorPopoverView`）**
   - 点击正文高亮术语或丝带芯片后打开轻量 Atelier Popover/Sheet：
     - 展示源术语、锁定目标/保留原文徽章、领域备注、本邮件出现次数、合规状态判定（`已遵守 / 原文保留 / 检测到漂移`）及所在段落摘录；
     - **一键「AI 语境解析与段落精校（实时流式）」**：调用 `AiCompleteStreamHub.shared.start(...)`（走 Rust `ai.complete_text_stream` + Responses API `/responses` 实时文本流与可折叠思考轨迹 + SQLite 术语自动注入），流式输出：① 该术语在此邮件语境下的双语用法说明；② 严格遵守锁定术语的修正译文段落；
     - **一键「应用修正到当前译文」**：将修正后的段落原地更新到 `store.activeTranslation`（同步刷新 HTML/双语视图），并通过 `client.setTranslationCache(key:contentJson:)` 持久化到 Daemon 缓存；
     - **一键「即时编辑/锁定/停用术语规则」**：支持在检查器内直接微调目标译法、切换“保留原文”或停用规则，同步写入 `TranslationGlossaryStore.shared` 并异步调用 `client.upsertTranslationGlossary(...)` 落盘 SQLite，即时重算高亮状态。
5. **`--demo` 演示模式与双语完备性**
   - `--demo` 模式下，为示例外语邮件自动匹配内置演示术语（含至少 1 条 `matchedTarget`、1 条 `preservedOriginal`、1 条可演示一键修复的 `drift` 命中），且流式精校通过 `AiCompleteStreamHub` 的 demo 流式回放顺滑工作。
   - 全部新增 UI 文案统一由 `InlineGlossaryHighlightL10n` 管理，严格保证 `en` 与 `zh-Hans` 双语键 100% 对称。

## 3. 架构与文件边界约束
- 严禁引入第三方 Swift 依赖包；所有新增代码严格遵守 Swift 6 并发安全与单文件 `<= 800` 行红线。
- 现有文件仅做极小增量接入：
  - `EmailWebView.swift`（当前 704 行）新增 ≤ 35 行（3 个可选入参 + handler 注册 + `updateNSView` 调用 + CSS 样式规则），总行数严控 `<= 750` 行；
  - `MessageDetailView+Translation.swift`（当前 544 行）新增 ≤ 30 行（术语高亮开关按钮、丝带挂载、纯文本译文标注调用）；
  - `MessageDetailView.swift`（当前 758 行）新增 ≤ 18 行（仅向两处 `EmailWebView(...)` 传递可选参数并挂载 `.sheet`/`.popover` 辅助扩展），总行数严控 `<= 780` 行。
- 严禁触碰在途任务占用的 `MessageDetailView+SelectionTranslate.swift`、`SelectionTranslatePopoverView*.swift` 及 `AppStore+Events.swift`。
