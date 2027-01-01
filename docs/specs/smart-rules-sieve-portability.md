# RFC 5228 Sieve Server-Side Filter Compiler & Importer Studio

## Problem Statement

Plume Mail's Smart Mail Rules (`smart-mail-rules-engine` & `smart-rules-templates-and-portability`) can only be exported and imported in Plume's proprietary JSON format. However, power users across Fastmail, ProtonMail, Dovecot, Cyrus, Roundcube, and self-hosted mail servers standardize on **RFC 5228 Sieve** server-side filtering scripts. Today, users migrating from Fastmail/Proton/Dovecot must manually rebuild dozens of rules in Plume, and users authoring rules in Plume cannot export clean server-side Sieve scripts that keep filtering mail 24/7 even when their Mac is asleep.

## Solution

Add a zero-dependency, pure-Swift **RFC 5228 Sieve Bidirectional Studio** accessible from **Settings → Rules**:

1. **Sieve Compiler (`PlumeModels/SieveRulesEngine.swift`)**:
   - Compile selected `MailRule` items into a clean, readable, RFC 5228–compliant Sieve script:
     - Compute the minimal `require [...]` capability list (`fileinto`, `imap4flags`, `copy`, `relational`, `comparator-i;ascii-casemap`) based only on features actually used.
     - Map `matchMode` (`all` → `allof`, `any` → `anyof`), conditions (`from`/`to` → `address`, `fromDomain` → `address :domain`, `subject` → `header`, `hasAttachment` → comment/approximation warning since standard Sieve lacks generic attachment body inspection, `hasUnsubscribe` → `exists "List-Unsubscribe"`, `body`/`category` → explicit lossy-warning comments).
     - Map operators (`contains`, `notContains` → `not ... :contains`, `equals` → `:is`, `endsWith` → `:matches "*<val>"`, escaping glob `*` and `?` appropriately).
     - Map actions (`markRead` → `addflag "\\Seen"`, `star` → `addflag "\\Flagged"`, `archive` → `fileinto "Archive"`, `moveToFolder` → `fileinto "<folder>"`, `stopProcessing` → `stop`, plus lossy-warning comments for Plume-local actions `setCategory` and `markNeedsReply`).
     - Strict string escaping (`\` → `\\`, `"` → `\"`, strip/reject CR/LF control characters to prevent script injection).
   - Return a `SieveCompileResult` containing `script`, `requiredCapabilities`, `exportedRuleCount`, and structured `warnings: [SieveDiagnostic]`.
   - Include a rich realistic bilingual Fastmail/Dovecot sample Sieve script (`SieveRulesEngine.sampleImportScript`) for immediate verification in `--demo` mode.
2. **Sieve Lexer & Parser / Importer (`PlumeModels/SieveRulesParser.swift`)**:
   - Safe bounded lexer & recursive parser (zero regex backtracking, zero force-unwraps) supporting:
     - `#` line comments (preserving preceding comment as rule name when present!) and `/* ... */` block comments.
     - `require [...]` capability declarations.
     - `if` / `elsif` blocks with `allof (...)`, `anyof (...)`, `not`, `address` (`:is`/`:contains`/`:matches`/`:domain`), `header`, `exists "List-Unsubscribe"`, and safe skip/warning for unsupported clauses (e.g., `size`, `envelope`, `body`).
     - Action blocks: `fileinto` (mapping `"Archive"` to `.archive`), `addflag` (`\\Seen` → `.markRead`, `\\Flagged` → `.star`), `keep`, `stop`, and warning diagnostics for unsupported actions (`redirect`, `reject`, `discard`, `vacation`).
   - Produce `SieveImportPreview` with parsed `MailRule` candidates, per-rule conversion fidelity badge (`exact` / `partial` / `skipped`), duplicate fingerprint detection against existing rules, and summary diagnostics.
3. **EN/ZH Localization (`PlumeModels/SieveRulesL10n.swift`)**:
   - 100% EN/ZH-Hans key and placeholder parity.
4. **Atelier Two-Tab Studio Sheet (`PlumeApp/Views/SieveStudioSheetView.swift`)**:
   - 760×580 native Atelier sheet launched via a compact `Sieve` button in `SettingsView+Rules.swift` (currently 397 lines — minimal ~20-line addition stays ~420 lines, well under 800).
   - **Export to Sieve** tab: rule selection checklist, `require` capability pills, monospace script preview, structured lossy-warning callout (when local-only features are omitted/approximated), **Copy Script**, and **Save `.sieve`** via `NSSavePanel`.
   - **Import from Sieve** tab: **Open `.sieve` File** (`NSOpenPanel`), **Load Sample** (loads Fastmail/Dovecot demo script for instant `--demo` inspection), editable monospace script input, live parsed rule preview cards showing fidelity badges (`Exact` / `Partial` / `Duplicate` / `Skipped`), per-rule checkboxes, and **Import Selected Rules** using the existing `AppStore.saveRule` / rule-save flow.

## Non-Goals

- No ManageSieve (RFC 5804) live network upload to remote servers in this ticket (local script generation/import/save only).
- No destructive `discard` or `redirect` rule actions automatically imported into `MailRule` (flagged clearly as unsupported warnings to preserve Plume's non-destructive rules invariant).

## Verification Plan

- Unit tests in `SieveRulesTests.swift`: minimal `require` list calculation, escaping & CR/LF injection protection, `allof`/`anyof`/`not`/wildcard escaping, lossy-warning generation, round-trip compile → parse fidelity, Fastmail/Proton/Dovecot sample parsing, comment-derived rule naming, duplicate detection, unsupported-clause diagnostics, and 100% EN/ZH parity.
- File-size redline check via `bash scripts/check-file-lines.sh`.
- Swift build + targeted `SieveRulesTests`.
- Post-merge UI QA in `--demo --open-settings rules` across Light/Dark & EN/ZH-Hans.
