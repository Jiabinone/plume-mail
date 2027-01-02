# Ticket: AI Natural-Language Retention Policy Architect, Bilingual Compliance Auditor & Safe-Hardening Studio (`ai-retention-policies-bilingual-architect-studio-01`)

## Objective
Implement the end-to-end **AI Retention Policy Bilingual Architect & Safe-Hardening Studio** in `PlumeTriageKit` and `PlumeTriageUI` per `docs/specs/ai-retention-policies-bilingual-architect-studio.md`.

## Owned Paths (Strictly Disjoint)
- `apple/Sources/PlumeTriageKit/RetentionAiArchitectModels.swift` (new)
- `apple/Sources/PlumeTriageKit/RetentionAiArchitectL10n.swift` (new)
- `apple/Sources/PlumeTriageKit/RetentionAiArchitectEngine.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/RetentionAiAuditorDrawerView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/RetentionAiArchitectSheetView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/RetentionPoliciesView+AiArchitect.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/RetentionPoliciesView.swift` (modify — keep strictly ≤ 775 lines)

## Implementation Checklist
1. **Models (`RetentionAiArchitectModels.swift`)**:
   - Define `RetentionAiRiskSeverity`, `RetentionAiRiskKind`, `RetentionAiPatchAction` (with `apply(to policy: RetentionPolicy) -> RetentionPolicy`), `RetentionAiRiskFinding`, `RetentionAiAuditReport`, `RetentionAiFactGuardReport`, `RetentionAiCompiledDraft`, and `RetentionAiIntentPreset` (explicit `public` access, `Codable`, `Sendable`, `Equatable`).
   - Strictly match `RetentionPolicy` fields from `PlumeModels/RetentionModels.swift`: `id`, `name`, `enabled`, `scope` (`RetentionScope`: `.otp`, `.promotions`, `.newsletters`, `.notifications`, `.senderDomain(domain:)`), `olderThanDays: UInt32` (1...365), `onlyIfRead: Bool`, `excludeStarred: Bool`, `excludePinned: Bool`, `excludeVip: Bool`, `action: RetentionAction` (`.archive`, `.trash`).
2. **Localization (`RetentionAiArchitectL10n.swift`)**:
   - Implement `public enum RetentionAiArchitectL10n` with strict 1:1 `en` and `zh-Hans` parity under `retention_ai.*`.
3. **Engine (`RetentionAiArchitectEngine.swift`)**:
   - Implement `auditLocally(policies:localeCode:)` checking aggressive `.trash` windows, missing `excludeVip`/`excludeStarred`/`excludePinned`, `onlyIfRead == false` risks, and overlapping enabled scopes.
   - Implement `buildCompilePrompt(...)`, `parseCompiledDraft(_:intent:localeCode:)` (using `RetentionPolicy.clampDays` and `RetentionPolicy.normalizeDomain`), `buildAuditPrompt(...)`, and `parseAuditEnhancement(...)`.
   - Implement deterministic `verifyFactGuard(prompt:draft:)`, FNV-1a 6h SQLite KV cache helpers, `exportBilingualGovernanceBrief(policies:audit:localeCode:)`, and high-fidelity `--demo` / heuristic compilation fallback (`compileLocallyFallback(intent:localeCode:)`).
4. **Inline Drawer (`RetentionAiAuditorDrawerView.swift`)**:
   - Collapsible drawer showing Governance Score badge, destructive/overlap warning counts, top risk finding with 1-click **"Apply Safe Patch"**, and **"Open AI Policy Architect"** trigger.
5. **Studio Sheet (`RetentionAiArchitectSheetView.swift`)**:
   - 3-tab `840×600` sheet:
     - **NL → Policy Compiler**: ZH/EN prompt box + 4 quick-intent chips → SQLite 6h cache check (`getTranslationCache`) → `store.client.aiTranslateText(...)` with `TranslationGlossaryStore.shared.rpcParams()` → structured `RetentionPolicy` preview + side-by-side ZH/EN explanation + Fact Guard pill + **"Save Policy"** (`controller.savePolicy`) and **"Open in Policy Editor"** (`controller.openNewEditor`).
     - **Bilingual Risk Audit & Hardening**: Displays all policy risks in ZH/EN with 1-click **"Apply Safe Patch"** persisting via `controller.savePolicy(...)` (or in-memory update when in demo disconnected state).
     - **Bilingual Governance Brief**: Displays & copies ZH/EN Markdown retention governance report.
6. **Host Wiring & Line Budget (`RetentionPoliciesView.swift` + `RetentionPoliciesView+AiArchitect.swift`)**:
   - Extract `feedbackStrip` and `emptyState` (~45 lines) from `RetentionPoliciesView.swift` into `RetentionPoliciesView+AiArchitect.swift` (changing needed helpers/state from `private` to `internal`) so `RetentionPoliciesView.swift` stays ≤ 770 lines.
   - Wire sparkle trigger pill in header row next to `"+ New Policy"`, inline `RetentionAiAuditorDrawerView`, and `.sheet(isPresented: $showAiArchitectSheet)` presenting `RetentionAiArchitectSheetView`.

## Fast Zero-Compile Mode Constraints
- **严禁编写单元测试文件**，**严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build`、`scripts/check-file-lines.sh`**（编译、行数红线与实景 AI/UI 验收将在每 3 轮的集中验收轮统一执行）。
- 自觉保证每个新增与修改的 `.swift` 文件严格 ≤ 800 行，无任何第三方依赖包，无假按钮/占位 stub，无未定义符号或访问控制错误，EN/ZH 词条 1:1 对称。
