# 跨邮件附件版本智能配对与对比工坊（Attachment Version Diff Studio）

## 1. 背景与痛点
创始人、法务、PM、财务与工程师在邮件往来中频繁收到同一文件的多个修订版（如 `MSA_Contract_v1.pdf` → `MSA_Contract_v2_final.pdf`、`Q4_Budget.csv` → `Q4_Budget_Revised.csv`、`Spec_draft.md` → `Spec_rev2.md`）。目前用户必须手动下载两份附件并借助外部软件逐行查找差异，效率低且极易遗漏关键条款或数字改动。

Plume Mail 已经拥有纯本地 `AttachmentContentExtractor`（支持 PDFKit、Apple Vision OCR 及 txt/md/csv/tsv/json/yaml/xml/html/rtf 文本抽取）以及跨附件检索索引 `AttachmentContentIndexStore`。在此之上构建原生的 **附件版本智能配对与对比工坊**，零第三方依赖即可实现拉开产品代差的差异审计体验。

## 2. 产品目标与核心能力
1. **模型设计（`AttachmentVersionDiffModels.swift`）**：
   - `AttachmentVersionPair`: `id`, `baseStem`, `fileExtension`, `older: IndexedAttachmentItem`, `newer: IndexedAttachmentItem`, `isSameSender`, `confidence`（`0.0...1.0`）
   - `AttachmentDiffMode`: `.unified`（统一视图）| `.sideBySide`（并排双栏）| `.table`（仅当两份文件均为 CSV/TSV 时启用单元格级语义 diff）
   - `AttachmentDiffLineKind`: `.unchanged` | `.added` | `.removed` | `.modified`
   - `AttachmentDiffLine`: `id`, `oldLineNumber?`, `newLineNumber?`, `kind`, `oldText`, `newText`, `inlineSegments: [AttachmentInlineDiffSpan]?`
   - `AttachmentCsvCellDiff`: `rowIndex`, `columnIndex`, `columnHeader`, `oldValue`, `newValue`, `status`（`.added` / `.removed` / `.modified`）
   - `AttachmentDiffStats`: `addedLines`, `removedLines`, `modifiedLines`, `unchangedLines`, `similarityRatio`（`0.0...1.0`）, `hunkIndices: [Int]`, `usedFallback: Bool`
   - `AttachmentDiffReport`: `olderName`, `newerName`, `lines`, `csvChanges`, `stats`, `isCsvModeAvailable`, `truncated`
2. **智能配对与双模 Diff 引擎（`AttachmentVersionDiffEngine.swift`）**：
   - **文件名版本归一与配对 (`detectVersionPairs(from:)`)**：
     - 剥离常见版本后缀（`_v1`/`-v2`/`_final`/`_draft`/`_revised`/`_rev3`/`_clean`/`_redline`/`_copy`/`(1)`/`(2)`、ISO 日期 `2026-12-01` / `20261201`）；
     - 仅在可对比格式（PDF / txt / md / csv / tsv / json / yaml / xml / html / rtf）间按归一化 `baseStem + ext` 自动成对，按 `messageDateTs` 升序排列出 `older` → `newer`；
     - 支持用户从下拉菜单手动任选任意两份受支持附件进行对比（覆盖命名完全不同的情况）。
   - **行级 LCS Diff + 词级行内高亮 (`computeDiff(oldText:newText:oldName:newName:)`)**：
     - 规范化 CRLF/LF；单文件上限保护（超过 800 行/1,200 词启用窗口化快速匹配回退并置 `usedFallback = true`，绝不 OOM 或卡死主线程）；
     - 对相邻 `removed + added` 配对自动合并为 `.modified` 并计算中英混合词元级 `inlineSegments` 高亮差异词；
     - 输出 `similarityRatio` 与 `hunkIndices` 支持上/下一处差异快速跳转。
   - **CSV/TSV 单元格级语义 Diff (`computeCsvDiff(oldText:newText:)`)**：
     - 支持 RFC 4180 引号字段解析，按表头与行索引精确比对数值与文本改动，输出增/删/改单元格清单，财务审表一眼定位金额变更！
   - **Markdown 差异报告导出 (`exportMarkdownReport(...)`)**：
     - 汇总版本号、相似度百分比、增删改行数、改动摘要及 `plume://message/<id>` 来源邮件深链，可直接粘贴进邮件回复或文档评审。
   - **Demo 样本**：提供 `demoPairs()` 与 `demoTexts(for:)`（1 组法务合同 `MSA_Contract_v1.pdf` ↔ `MSA_Contract_v2_final.pdf` 与 1 组财务预算 `Q4_Budget_v1.csv` ↔ `Q4_Budget_Revised.csv`），在 `--demo` 模式下即点即看红绿并排合同条款与 CSV 金额差异！
3. **Atelier 差异对比工坊（`AttachmentVersionDiffSheetView.swift`）**：
   - 在 `AttachmentsHubView.swift` 顶部搜索操作行 `expenseLedgerButton` 旁增加紧凑胶囊按钮「版本对比 / Compare」（`.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)`），点击弹出 `940×640` Atelier Sheet；
   - **左侧栏（230pt）**：自动检测出的版本对列表（含文件名、相似度/日期标签），以及「手动选择」旧版/新版下拉选择器与互换按钮；
   - **右侧对比区**：
     - 顶部 KPI 条：相似度百分比、`+新增 / -删除 / ~修改` 徽章、上/下一处变更跳转箭头、「仅看变更」折叠开关、模式切换（Unified / Side-by-Side / Table）、导出 Markdown 按钮、打开旧版/新版原邮件按钮；
     - 文本加载策略：优先读取 `AttachmentContentIndexStore` 缓存文本；缺失时在非 demo 模式通过 `store.client.downloadAttachment(messageId:partId:)` 异步拉取字节并用 `AttachmentContentExtractor.extract(...)` 在后台线程提取（带取消保护与加载指示）；`--demo` 模式下直接使用真实感合同/预算文本演示样本；
     - 严格适配 Light/Dark 语义 diff 色（柔和翠绿新增底色、柔和玫红删除底色、柔和琥珀修改底色）与 `accessibilityReduceMotion`。
4. **独立双语本地化（`AttachmentVersionDiffL10n.swift`）**：
   - 独立 `en` / `zh-Hans` 字典，键值与格式占位符 100% 对称。

## 3. 非目标（Non-Goals）
- 不引入第三方 Diff 库；
- 不修改任何 Rust 代码、RPC、SQLite schema、`AttachmentsHubView+Detail.swift` 或共享 `Localizable.strings`；
- 不做二进制像素级图像 diff 或加密 PDF 破解。

## 4. 关键约束与行数红线
- `AttachmentsHubView.swift` 现 581 行，本次仅新增约 30–35 行（改后 ≤ 620 行 ≤ 800）；
- 所有新建生产 `.swift` 文件 ≤ 800 行，测试文件 ≤ 1,000 行；
- `AttachmentVersionDiffEngine` 必须严格保证大文本复杂度有界且无主线程阻塞。
