# Ticket: ai-reader-synchronized-side-by-side-bilingual-split-studio-01

## 目标
在阅读器翻译体验中新增「双栏同步对照精读工作室（Side-by-Side Bilingual Split Reader Studio）」：突破现有上下交错排版，提供左右并行双栏段落配对与交叉高亮、栏宽比切换（40/60・50/50・60/40）、基于 `ai.complete_text_stream`（Responses API 实时流式 + 可折叠思考过程）的句级对照/漏翻风险分析与单段语体流式重译回写缓存，以及一键复制平行 Markdown/TSV 对照表。

## 极速零编译模式约束（务必遵守）
- **严禁编写单元测试文件或测试函数**；
- **严禁执行 `swift test` / `swift build` / `scripts/check-file-lines.sh`**（编译、行数检查与实景 AI/UI 验收将在验收轮统一执行）；
- 自觉保证所有新建/修改生产文件 **≤ 800 行**；
- **严禁触碰 `MessageDetailView+Toolbar.swift` 或 `MessageDetailView.swift`**（前者已被在途票占用）；
- 严禁引入第三方 Swift 依赖，严禁写入真实 API Key。

## 独占修改范围（owned_paths）
1. `apple/Sources/PlumeReaderKit/ParallelSplitReaderModels.swift`（新建）
2. `apple/Sources/PlumeReaderKit/ParallelSplitReaderEngine.swift`（新建）
3. `apple/Sources/PlumeReaderKit/ParallelSplitReaderL10n.swift`（新建）
4. `apple/Sources/PlumeReaderUI/Views/ParallelSplitReaderRowView.swift`（新建）
5. `apple/Sources/PlumeReaderUI/Views/ParallelSplitAlignmentDrawerView.swift`（新建）
6. `apple/Sources/PlumeReaderUI/Views/ParallelSplitReaderStudioSheetView.swift`（新建）
7. `apple/Sources/PlumeApp/Views/MessageDetailView+ParallelSplitReader.swift`（新建）
8. `apple/Sources/PlumeApp/Views/MessageDetailView+Translation.swift`（约 +14 行菜单入口与 sheet host 挂载）

## 实现清单
1. **领域模型与引擎 (`PlumeReaderKit`)**:
   - `ParallelSplitReaderModels.swift`: 定义 `ParallelSplitRatio`（`.balanced50`, `.sourceWide60`, `.targetWide60`）、`ParallelSplitRegisterPreset`（`.literal`, `.executive`, `.plain`, `.diplomatic`）、`ParallelSplitParagraphPair`（含 `index`, `original`, `translated`, `matchedGlossaryTerms`, `isEdited`）、`ParallelAlignmentOmissionRisk`（`.none`, `.minor`, `.attention`）、`ParallelSentenceAlignmentItem`、`ParallelParagraphAlignmentReport`、`ParallelSplitExportFormat`（`.markdownTable`, `.tsv`）。
   - `ParallelSplitReaderEngine.swift`:
     - 从 `EmailTranslationResult` 或 `MessageDetail` 稳定提取左右配对段落列表，结合 `TranslationGlossaryStore.shared` 匹配两侧术语；
     - 构建 `ai.complete_text_stream` 提示词：1）句级对齐与细微语义/漏翻核查（JSON 输出）；2）单段按目标语体流式重译（纯译文流式输出，带上下文相邻段落与术语锁）；
     - 健壮解析流式完整输出（兼容 Markdown code fence 与部分缺失字段）；
     - 生成规范 Markdown 平行表格与 TSV 文本；
     - 内置 `--demo` 逼真双语句级对齐与语体改译演练数据（中英/日英商务场景）。
   - `ParallelSplitReaderL10n.swift`: 完整 EN/ZH 对称双语键。
2. **双栏精读 UI (`PlumeReaderUI`)**:
   - `ParallelSplitReaderRowView.swift`: 左右双栏对齐卡片行，带 `¶N` 索引槽、点击/悬浮双侧同步高亮、术语高亮徽章、单段「句级精析」与「语体改译」快捷按钮。
   - `ParallelSplitAlignmentDrawerView.swift`: 接入 `AiCompleteStreamHub.shared`（调用 `ai.complete_text_stream` + `ai.cancel_stream`），展示实时流式输出、可折叠 Responses API 思考轨迹、TTFT/耗时徽标、句级对齐卡片（含漏翻风险标签与语义注释）、以及单段流式重译预览 +「应用并写入缓存」/「恢复原译文」操作。
   - `ParallelSplitReaderStudioSheetView.swift`: 960×660 Plume Atelier 工作室窗口，提供栏宽比切换、实时双语搜索筛选、术语高亮开关、上下段快捷导航、未译时一键触发全文 AI 翻译按钮，以及 Markdown/TSV 平行复制导出。
3. **Reader 轻量化挂载 (`PlumeApp`)**:
   - `MessageDetailView+ParallelSplitReader.swift`: 仿照 `MessageDetailView+GlossaryHighlights.swift` 模式，实现 `@MainActor @Observable` 展示桥接与 `.parallelSplitReaderSheetHost(...)` ViewModifier，并实现单段改译写回 `store.activeTranslation`、`store.translationCache` 与 `store.client.setTranslationCache` 持久化。
   - `MessageDetailView+Translation.swift`: 在现有翻译菜单中新增「双栏对照精读 / Side-by-Side Split Reader」入口并挂载 sheet host modifier（控制增量约 14 行，文件保持 < 600 行）。

## 完成标准
- 全部 8 个文件实现完整，跨模块显式 `import`（`PlumeModels`, `PlumeAppCore`, `PlumeReaderKit`, `PlumeReaderUI`, `PlumeClient`）清晰无遗漏；
- EN/ZH 文案严格对称，`--demo` 无需真实 Key 也可完整体验双栏配对、句级对齐、流式语体改译与导出；
- 真实配置 AI 时走 `ai.complete_text_stream` 流式推理并正确回写翻译缓存；
- 所有生产文件 ≤ 800 行。
