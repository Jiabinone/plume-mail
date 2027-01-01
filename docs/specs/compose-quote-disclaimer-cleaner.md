# Compose Smart Quote Trimmer & Disclaimer Cleaner

## Problem Statement

When replying to long email threads or corporate Outlook/Gmail messages, the drafted compose body routinely accumulates 3–6 nested `> > >` quote pyramids, verbose multi-line English/Chinese confidentiality disclaimers ("CONFIDENTIALITY NOTICE: This email and any attachments...", "保密声明：本邮件及附件含有机密信息..."), mobile boilerplate footers ("Sent from my iPhone", "发自我的 iPhone"), and runs of blank lines. Manually selecting and deleting buried noise wastes time and risks accidentally erasing the user's own reply text.

## Solution

Add a deterministic, zero-dependency **Quote Trimmer & Disclaimer Cleaner** button/popover in `ComposeWindowView+Toolbar.swift` (completely avoiding the locked `ComposeWindowView+Header.swift`).

1. **Boundary-Safe Analyzer (`PlumeModels`)**: Strictly locates the first reply quote marker (`On ... wrote:`, `在 ... 写道：`, `-----Original Message-----`, `________________________________`, or leading `>` line). Lines **above** this boundary (the user's fresh reply text) are **never modified**.
2. **Targeted Cleanup Rules**:
   - **Deep Quote Trimming**: Collapses/removes quoted lines exceeding `maxQuoteDepth` (configurable `1...3`, default `1`), optionally preserving the top attribution line and inserting a compact localized omission marker when lines are trimmed.
   - **Legal Disclaimer Stripping**: Detects high-confidence EN/ZH corporate confidentiality notice paragraphs inside the quoted tail only (e.g., `CONFIDENTIALITY NOTICE`, `privileged and confidential`, `intended solely for the addressee`, `保密声明`, `本邮件及附件含有机密信息`, `请勿转发或复制`).
   - **Mobile Boilerplate Removal**: Strips redundant client footers inside the quoted tail (`Sent from my iPhone/iPad/Android`, `Sent from Outlook for iOS`, `发自我的 iPhone`, `发自网易邮箱大师`).
   - **Blank-Line Collapsing**: Collapses 3+ consecutive blank lines inside the quoted tail down to 1 blank line.
3. **Interactive Popover & 1-Step Undo (`PlumeApp`)**: Compact toolbar pill in `ComposeWindowView+Toolbar.swift` displaying a subtle cleanup badge count when clutter is detected. Opening the 380pt popover reveals toggles, max depth stepper/segmented picker (`1`/`2`/`3`), detected removable blocks with line counts and previews, **Apply Cleanup**, **Undo Last Cleanup** (restores exact snapshot when body hasn't diverged), and a `--demo`-only **Load Sample Thread** helper for immediate inspection.

## User Stories

1. As a frequent email replier, I want to trim deep nested `> > >` quote history down to 1 level in one click while keeping my newly typed reply untouched.
2. As a corporate user, I want repeated English and Chinese confidentiality footers removed from quoted thread tails without manually hunting through 200 lines.
3. As a cautious writer, I want to preview exactly what blocks and how many lines will be removed before applying, and undo in one click if I change my mind.
4. As a bilingual user, I want all labels, badges, omission notes, and tooltips localized in both EN and ZH-Hans.

## Architecture & File Constraints

- Pure Swift, zero third-party Swift dependencies, zero Rust changes.
- Only modifies `ComposeWindowView+Toolbar.swift` (477 lines → ~491 lines, well under 800); does NOT touch `ComposeWindowView+Header.swift` or `ComposeWindowView.swift`.
- `ComposeQuoteCleanerButton` holds its own local popover & last-cleanup snapshot state cleanly, matching `ComposeMeetingTimesButton` / `ComposeMailMergeButton`.
- Self-contained `ComposeQuoteCleanerL10n` with 100% EN/ZH-Hans key & placeholder parity.

## Out of Scope

- Cloud/LLM rewriting of the user's reply prose.
- Modifying incoming emails stored in SQLite (only edits the active compose draft buffer).
- HTML DOM stripping beyond the plain-text/Markdown compose buffer.
