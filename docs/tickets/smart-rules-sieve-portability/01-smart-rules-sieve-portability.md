# Ticket 01: RFC 5228 Sieve Server-Side Filter Compiler & Importer Studio (`smart-rules-sieve-portability-01`)

## Goal
Build an end-to-end, pure-Swift RFC 5228 Sieve compiler and importer studio mounted in `Settings → Rules`, enabling users to export Plume `MailRule` sets to standards-compliant Sieve scripts and import Fastmail/Dovecot/ProtonMail Sieve scripts with transparent conversion diagnostics.

## Owned Paths
- `apple/Sources/PlumeModels/SieveRulesEngine.swift`
- `apple/Sources/PlumeModels/SieveRulesParser.swift`
- `apple/Sources/PlumeModels/SieveRulesL10n.swift`
- `apple/Sources/PlumeApp/Views/SieveStudioSheetView.swift`
- `apple/Sources/PlumeApp/Views/SettingsView+Rules.swift`
- `apple/Tests/PlumeModelsTests/SieveRulesTests.swift`

## Requirements
1. **Strict constraints**: zero third-party Swift deps, production files ≤ 800 lines, test file ≤ 1,000 lines, no changes outside `owned_paths`.
2. **Compiler (`SieveRulesEngine.swift`)**:
   - Inspect existing `MailRule`, `RuleCondition`, `RuleAction` definitions in `apple/Sources/PlumeModels/MailRuleModels.swift`.
   - Generate clean RFC 5228 scripts with minimal `require [...]` header, deterministic formatting, rule-name `#` comments, `allof`/`anyof`, `address`/`header`/`exists "List-Unsubscribe"`, `fileinto`, `addflag`, `stop`.
   - Neutralize `\`, `"`, and strip/reject CR/LF control characters in all emitted strings; escape `*` and `?` in `:matches` globs for `endsWith`.
   - Emit structured `SieveDiagnostic` warnings (and inline comments) for Plume-local conditions/actions (`category`, `hasAttachment`, `body`, `setCategory`, `markNeedsReply`).
   - Provide `SieveRulesEngine.sampleImportScript(localeCode:)` for one-click `--demo` testing.
3. **Parser/Importer (`SieveRulesParser.swift`)**:
   - Implement a bounded, non-backtracking lexer + parser handling `#` / `/* */` comments, `require`, `if`/`elsif`, `allof`/`anyof`/`not`, `address`, `header`, `exists`, `fileinto`, `addflag`, `keep`, `stop`.
   - Flag unsupported tests/actions (`redirect`, `reject`, `discard`, `vacation`, `size`, `envelope`, `body`) cleanly as partial/skipped diagnostics without crashing or emitting destructive rules.
   - Deduplicate against existing `MailRule` entries using normalized structural signatures.
4. **Localization (`SieveRulesL10n.swift`)**:
   - 100% EN/ZH-Hans key and placeholder parity.
5. **UI (`SieveStudioSheetView.swift`, `SettingsView+Rules.swift`)**:
   - Add a compact `Sieve` button in the `SettingsView+Rules.swift` header beside JSON Import/Export (file stays ~420 lines < 800).
   - Build a 760×580 Atelier sheet with **Export to Sieve** and **Import from Sieve** tabs, `NSSavePanel`/`NSOpenPanel` `.sieve` file support, Load Sample button, copied feedback toast, and batch import via existing `AppStore` rule creation API.
   - Respect Light/Dark palette tokens and `accessibilityReduceMotion`.
6. **Tests (`SieveRulesTests.swift`)**:
   - Verify minimal `require`, string/glob escaping & CR/LF safety, lossy warnings, round-trip compile → parse, sample Fastmail/Dovecot script parsing, duplicate detection, unsupported destructive action handling, and 100% EN/ZH parity.

## Verification
- `swift test --package-path apple --disable-xctest --filter SieveRulesTests`
- `swift build --package-path apple`
- `bash scripts/check-file-lines.sh`
