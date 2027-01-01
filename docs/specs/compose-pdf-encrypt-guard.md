# Compose PDF Password Encryption & Leak Guard

## Problem Statement

Users routinely email sensitive PDF attachments — tax returns, passports, bank statements, payroll slips, and signed contracts. Sending them unencrypted leaves plaintext copies indefinitely on mail servers and recipient cloud storage. Using macOS Preview to export a password-protected copy takes multiple manual steps, and users frequently forget to disable printing/copying, attach the wrong unencrypted draft, or accidentally paste the password directly into the same email body (defeating the encryption).

## Solution

Add a native, zero-dependency **PDF Password Encryption & Leak Guard** directly inside the Compose attachment budget bar (`ComposeAttachmentBudgetBarView`), right alongside the existing Image Privacy Scrubber and Confidential Watermark chips. Powered by Apple `PDFKit` and `Security` (`SecRandomCopyBytes`), it lets users encrypt any attached PDF in one popover, lock print/copy permissions, verify encryption before replacing the attachment, copy the password separately for out-of-band delivery (Signal/SMS/iMessage), and receive an inline warning if the password accidentally appears in the compose subject or body.

## Key Requirements

1. **Zero-Dependency Models & Engine (`PlumeModels`)**:
   - `PdfEncryptModels.swift`:
     - `PdfEncryptionOptions`: `userPassword: String`, `ownerPassword: String` (when empty, automatically derive a separate strong random owner password so permission locks cannot be trivially bypassed), `allowPrinting: Bool` (default `true`), `allowCopying: Bool` (default `false`).
     - `PdfPasswordStrength`: `weak`, `fair`, `good`, `strong` with numeric score (`0...100`) and localized label.
     - `PdfEncryptResult`: `attachmentId`, `originalBytes`, `encryptedBytes`, `allowPrinting`, `allowCopying`, `verifiedEncrypted`, `appliedAtTs`.
     - `PdfPasswordLeakMatch`: `attachmentFilename`, `inSubject: Bool`, `inBody: Bool`.
     - `PdfEncryptError`: clean typed errors (`invalidPdfData`, `alreadyEncrypted`, `emptyPassword`, `passwordTooShort`, `writeFailed`, `verificationFailed`).
     - `ComposePdfEncryptDemoState`: self-contained `--demo` sample state reusing `ComposeWatermarkDemoState.demoPdfId` (or dedicated valid single-page PDF bytes generated via `PDFKit`/`CGContext`) so `PLUME_DEMO_ATTACHMENTS=budget` works immediately without real accounts.
   - `PdfEncryptEngine.swift`:
     - `isPdfAttachment(_ attachment: ComposeAttachment) -> Bool` (matches `.pdf` suffix or `application/pdf`).
     - `generateStrongPassphrase(wordCount: Int = 4)` and `generateRandomToken(length: Int = 16)` backed strictly by `SecRandomCopyBytes` (no `Int.random`).
     - `evaluatePasswordStrength(_ password: String) -> PdfPasswordStrength` (length, character-class diversity, repeated-char/common-pattern penalty).
     - `encryptPdf(data: Data, options: PdfEncryptionOptions) throws -> Data`:
       1. Validates password length (`>= 6` characters after trim policy: preserve exact characters entered, reject whitespace-only).
       2. Opens `PDFDocument(data:)`; rejects unreadable data or PDFs already reporting `isEncrypted`.
       3. Writes encrypted bytes using `PDFDocumentWriteOption.userPasswordOption`, `.ownerPasswordOption`, `.allowsPrintingOption`, `.allowsCopyingOption`.
       4. Re-opens the written bytes with `PDFDocument(data:)` and verifies `verifyDoc.isEncrypted && verifyDoc.isLocked`; also rejects if unlocking with an empty password succeeds.
       5. Returns verified encrypted `Data`.
     - `detectPasswordLeaks(subject: String, body: String, activePasswords: [(filename: String, password: String)]) -> [PdfPasswordLeakMatch]` (exact case-sensitive match for passwords `>= 6` chars, ignoring empty passwords; never logs plaintext passwords).
2. **Localization (`PdfEncryptL10n.swift`)**:
   - 100% key and format-specifier parity between `en` and `zh-Hans` covering chip labels, popover title/subtitle, password fields, generator buttons, strength tiers, permission toggles, out-of-band warning, leak-guard banner, errors, and demo labels.
3. **Session-Scoped Store Extension (`AppStore+ComposePdfEncrypt.swift`)**:
   - Mirror the `ComposeWatermarkSessionTracker` pattern so `AppStore.swift` stays untouched.
   - Track encrypted attachment IDs, result metadata, original unencrypted source bytes (for idempotent re-encryption inside the same compose session), and **strictly ephemeral in-memory** applied passwords solely for leak detection. Never persist plaintext passwords to `UserDefaults`, disk, or logs; automatically clear on `composeState.sessionId` change or attachment removal.
   - Re-upload encrypted PDF bytes and atomically swap the attachment with a `sessionId` race guard so stale uploads never overwrite a new compose session.
4. **SwiftUI Popover & Attachment Bar Wiring**:
   - `ComposePdfEncryptPopoverView.swift`:
     - `ComposePdfEncryptChipButton` (shows `lock.shield` or filled `lock.shield.fill` badge when all/some PDFs are locked, plus leak warning tint if a password appears in subject/body).
     - Atelier popover (`360pt` wide) supporting multi-PDF selection, password input with show/hide toggle, one-click Generate Passphrase / Token button, strength meter bar, Allow Printing / Allow Copying toggles, **"Copy Password Only"** button (out-of-band delivery tip: *send password via SMS/Signal, not in this email*), primary **Encrypt & Lock** action, and inline result card showing verified lock badge and size delta.
   - `ComposeAttachmentBudgetBarView.swift` (currently 579 lines — keep `<= 800`):
     - Add optional `composeSubject: String = ""`, `composeBody: String = ""`, and PDF-encrypt callbacks defaulting to `nil` (source-compatible with any existing call sites).
     - Mount `ComposePdfEncryptChipButton` next to the Image Privacy / Watermark chips when PDF attachments exist.
     - Render a compact inline danger banner beneath the budget header when `detectPasswordLeaks(...)` returns any match (without echoing the plaintext password back inside the banner text).
   - `ComposeWindowView+Toolbar.swift` (currently 495 lines — keep `<= 800`):
     - Pass `store.composeState.subject`, `store.composeState.body`, and `AppStore+ComposePdfEncrypt` callbacks into `ComposeAttachmentBudgetBarView`.
5. **Testing (`ComposePdfEncryptTests.swift`)**:
   - PDF encryption round-trip (re-opened document is `isEncrypted && isLocked`, wrong password fails `unlock`, empty password fails `unlock`, correct user password succeeds, `allowsPrinting` / `allowsCopying` flags respected when unlocked with user password vs owner password).
   - Already-encrypted PDF and short/empty password rejection.
   - Cryptographic passphrase/token generator length and uniqueness checks.
   - Password strength scoring across weak/fair/good/strong inputs.
   - Leak detector detects password in subject and body without false positives on shorter/unrelated text.
   - Demo state validity and 100% EN/ZH-Hans localization key/placeholder parity.

## Out of Scope

- Writing plaintext passwords to disk, drafts, logs, or clipboard automatically without user click.
- Cracking or re-encrypting already password-locked PDFs.
- Encrypting non-PDF attachments into password-protected ZIPs (can be a separate future ticket).
- Modifying `AppStore.swift`, `ComposeWindowView.swift`, or Rust daemon files.
