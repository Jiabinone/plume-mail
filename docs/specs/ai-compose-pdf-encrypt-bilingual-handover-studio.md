# Spec: Compose Encrypted PDF AI Bilingual Cover-Note, Zero-Leak Passcode Handover & Sensitivity Studio

## 1. Background & Problem
Plume Mail already provides local PDF password encryption and basic password-leak detection in `ComposePdfEncryptPopoverView.swift` (`PlumeComposeUI`) and `PdfEncryptEngine.swift` (`PlumeComposeKit`), invoked directly from `ComposeAttachmentBudgetBarView.swift`.

When cross-language professionals send encrypted PDFs (contracts, payroll, tax filings, board decks, NDA packs) to overseas recipients, encrypting the PDF is only half the workflow:
1. They must write a polite, culturally appropriate **email cover-note** in the recipient's language explaining why the PDF is encrypted, how to unlock it on macOS/Windows/iOS, and that the passcode will arrive via a separate channel — without accidentally leaking the passcode in the email!
2. They must craft a separate **out-of-band passcode handover message** (for SMS / WhatsApp / WeChat / Slack / Signal) in the recipient's language, with back-translation verification so they are 100% confident in the tone and instructions.
3. They benefit from an **AI sensitivity & permission audit** that inspects attached PDF names, draft subject/body, and active encryption settings to recommend print/copy lock policies and catch risky hints.

## 2. Goals
1. **AI Sensitivity, Permission & Zero-Leak Auditor (`PlumeComposeKit`)**:
   - Inspects compose subject, body, recipient hint, PDF filenames, current print/copy flags, and `PdfPasswordLeakMatch` items via `ai.complete_text` (`AiScenario.compose`, `responseFormat: "json"`) with rich deterministic offline/`--demo` fallback.
   - Outputs structured sensitivity classification (`contractNda`, `financialTax`, `hrPayroll`, `boardStrategy`, `generalConfidential`), risk score, recommended `allowPrinting`/`allowCopying` policy, and bilingual security advisory notes.
   - Runs a deterministic **Zero-Leak Guard** verifying that the active PDF password (and any ≥5-character sensitive substring) never appears in the generated email cover-note.
2. **AI Bilingual Cover-Note Generator with Back-Translation Verification**:
   - Generates a ready-to-insert cover-note in 7 target languages (`en`, `zh-Hans`, `ja`, `de`, `fr`, `ko`, `es`), selectable register (`executive`, `politeBusiness`, `concise`), preserving active Glossary terms.
   - Includes a 1-click **Back-Translation Verification** in the user's UI language and 1-click **Insert into Draft** (`onInsertCoverNote`) or **Copy Cover-Note**.
3. **Out-of-Band Passcode Handover Composer**:
   - Generates a dedicated bilingual message tailored to the chosen out-of-band channel (`sms`, `whatsapp`, `wechat`, `slack`, `signal`) with masked-passcode preview toggle (default masked in UI, unmasked only when toggled or copied), expiry/auto-delete reminder, recipient-language + user-language parallel preview, and 1-click **Copy Handover Message**.
4. **Seamless Integration Inside `ComposePdfEncryptPopoverView` (Without Touching `ComposeWindowView+EditorAndActions.swift`)**:
   - `ComposeAttachmentBudgetBarView.swift` already holds `store: AppStore?`, `watermarkRecipientHint: String?`, and `onInsertCoverNote: ((String) -> Void)?`; forward those 3 properties to `ComposePdfEncryptChipButton` -> `ComposePdfEncryptPopoverView`.
   - Render a sleek inline AI Security & Handover trigger/drawer (`ComposePdfEncryptAiDrawerView`) inside the popover and open the full Atelier sheet (`ComposePdfEncryptAiStudioSheetView`) on demand.

## 3. Non-Goals & Constraints
- Do NOT touch `ComposeWindowView+EditorAndActions.swift` or any `ComposeMarkdown*` file (reserved by in-flight tickets).
- `ComposePdfEncryptPopoverView.swift` is currently 787 lines — keep it strictly ≤ 790 lines (move helper subviews such as `permissionBadge` or `resultCard` into `ComposePdfEncryptPopoverView+AiHandover.swift` if needed so `ComposePdfEncryptPopoverView.swift` stays comfortably ≤ 770 lines).
- Zero third-party Swift packages; full EN/ZH localization parity in `ComposePdfEncryptAiL10n.swift`.
