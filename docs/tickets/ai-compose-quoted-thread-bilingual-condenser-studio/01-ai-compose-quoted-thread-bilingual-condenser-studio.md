# Ticket: ai-compose-quoted-thread-bilingual-condenser-studio-01

## 目标
基于 [spec](docs/specs/ai-compose-quoted-thread-bilingual-condenser-studio.md)，在写信窗口的引用清理器（`ComposeQuoteCleanerPopoverView`，`--open-compose`）交付 **AI 引用链双语语境浓缩与干净回复工作室**。

## 极速零编译模式硬约束
- **严禁编写单元测试文件，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**（编译、红线检查与实景 AI/UI 验收统一在每 3 轮验收轮集中执行）。
- 专注一次写出**高质量、严格可编译、符合 Swift 6 并发规则**的生产代码；自觉控制每个文件 ≤ 800 行；保证 EN/ZH 所有 L10n 键完全对称；严禁写入任何真实 API Key 或引入第三方包。

## 仅允许新建/修改的文件（`owned_paths`）
1. `apple/Sources/PlumeComposeKit/ComposeQuoteAiModels.swift`（新建）
2. `apple/Sources/PlumeComposeKit/ComposeQuoteAiEngine.swift`（新建）
3. `apple/Sources/PlumeComposeKit/ComposeQuoteAiL10n.swift`（新建）
4. `apple/Sources/PlumeComposeUI/Views/ComposeQuoteAiCondenserDrawerView.swift`（新建）
5. `apple/Sources/PlumeComposeUI/Views/ComposeQuoteAiStudioSheetView.swift`（新建）
6. `apple/Sources/PlumeComposeUI/Views/ComposeQuoteCleanerPopoverView+AiCondenser.swift`（新建）
7. `apple/Sources/PlumeComposeUI/Views/ComposeQuoteCleanerPopoverView.swift`（仅最小接线改动）

> 注意：严禁触碰 `ComposeMeetingTimesPopoverView*`、`ComposeWindowView*` 或其他未列出的文件。

## 详细实现步骤

### 1. `PlumeComposeKit` 模型、引擎与本地化
- **`ComposeQuoteAiModels.swift`**：
  - `ComposeQuoteAiMode`：`executiveRecap`、`bilingualHandoff`、`commitmentsLedger`、`cleanWithBilingualNotice`（含图标、本地化标题与 prompt 指令）。
  - `ComposeQuoteChainProfile`：`hasQuoteBoundary`, `boundaryLineIndex`, `freshReplyLineCount`, `quotedLineCount`, `quotedCharCount`, `maxQuoteDepth`, `detectedLanguages`, `hasLegalDisclaimer`, `extractedFacts`。
  - `ComposeQuoteAiFactGuard`：`totalFacts`, `preservedFacts`, `missingFacts`, `passed`。
  - `ComposeQuoteAiResult`：`mode`, `targetLanguage`, `summaryHeadline`, `condensedBlock`, `parallelBilingualBlock`, `backTranslation`, `preservedDecisions`, `openQuestions`, `bilingualLegalNote`, `originalQuotedChars`, `condensedChars`, `factGuard`, `glossaryTermCount`, `usedLiveAi`, `cached`, `generatedAt` 及 6h TTL `ComposeQuoteAiCacheEnvelope`。
- **`ComposeQuoteAiEngine.swift`**：
  - 复用 `ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in:)` 精准切分用户新回复与引用链尾部。
  - 多语种检测：识别引用尾部中同时出现的 EN/ZH/JA/KO/DE/FR/ES 语言集合，统计嵌套深度、是否含免责声明及关键事实 token（金额/币种、日期、邮箱、URL、票号/编号）。
  - Prompt 构造器：`buildCondensePrompt(...)`，注入 `TranslationGlossaryEntry` 活跃规则、目标语种与必须保留的事实列表，要求 `ai.translate_text` 在 `translated_body` 输出严格 JSON。
  - 容错 JSON 解析器 + 确定性 Fact Guard 核验（比对源引用尾部关键事实与生成结果）+ FNV-1a 64-bit 6h 缓存键编解码（`quote_ai_condense_v1:`）。
  - 边界安全正文合成函数 `applyingCondensedTail(to originalBody: String, condensedBlock: String) -> String?`：100% 保留 `0..<boundary` 用户新写内容，仅将底部引用链替换为结构清晰的分隔头 + 浓缩语境块。
  - 丰富多语种 `--demo` 示例引用链（`demoMultilingualQuoteThread(localeCode:)`）与 4 种模式的高保真离线演示输出。
- **`ComposeQuoteAiL10n.swift`**：
  - 完整对称的 `en` 与 `zh-Hans` 双语字典和格式化方法。

### 2. `PlumeComposeUI` 抽屉与 Studio Sheet
- **`ComposeQuoteAiCondenserDrawerView.swift`**（`package struct`）：
  - 紧凑嵌入 `ComposeQuoteCleanerPopoverView`（宽度适配 380pt 弹窗，无横向溢出/截断）：展示多语种探测胶囊（如 `EN · JA · ZH`）、字数压缩预估、快捷模式切换以及「打开 AI 双语浓缩工作室」按钮（无引用链时在 `--demo` 提供一键载入多语种示例链）。
- **`ComposeQuoteAiStudioSheetView.swift`**（`package struct`）：
  - 约 `820 x 620` Atelier Studio Sheet：
    - 顶部控制栏：模式分段切换（4 种模式）、目标语种 Picker（`TranslationTargetLanguage`）、术语锁状态徽章（来自 `TranslationGlossaryStore.shared`）、强制重新生成按钮。
    - 主区对比：压缩统计 KPI 条（原引用字数 → 浓缩后字数 & 降噪比例、Fact Guard 徽章、缓存/实时 AI 状态）+ 浓缩语境预览（含双语对照视图与保留的决议/未决问题芯片）+ **回译核验条（Back-Translation）** + 可折叠原文引用尾部对照。
    - 底部动作栏：「应用并替换引用尾部」（仅替换边界以下，支持主 Popover 1 键 Undo）、「复制浓缩摘要」、关闭。
  - 实时 AI 调用：启用 AI 时查 `store.api.getTranslationCache` → 未命中则调 `store.api.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` 并写回缓存；失败时显示可恢复错误横幅；`--demo` 且未开实时 AI 时直接给出高保真结果。
- **`ComposeQuoteCleanerPopoverView+AiCondenser.swift` & `ComposeQuoteCleanerPopoverView.swift`**：
  - 在 `ComposeQuoteCleanerButton` 挂载 `.sheet(isPresented: $showAiCondenserStudio)`，把应用结果写入 `lastCleanupSnapshot`（从而完美复用既有 1 键 `onUndo` 能力）并触发 `onMutated()`。
  - 在 `ComposeQuoteCleanerPopoverView` 的 `findingsSection` 与 `footerActions` 之间接入 `ComposeQuoteAiCondenserDrawerView`，保持视觉紧凑优雅。

## 完成自查清单（无需跑命令）
- [ ] 所有修改严格限定在 `owned_paths` 内，未碰任何 `ComposeMeetingTimesPopoverView*` 或 `ComposeWindowView*` 文件。
- [ ] 所有文件 ≤ 800 行，无 `@_exported import`，无第三方依赖。
- [ ] 替换操作严格保护用户新回复（`0..<boundary`）且与 Undo 快照联动。
- [ ] `ComposeQuoteAiL10n` 中 `en` 与 `zh-Hans` 键集完全对称。
