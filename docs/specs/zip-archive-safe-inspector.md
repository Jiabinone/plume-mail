# ZIP Archive Safe Contents Inspector & Threat Radar

## Problem Statement

Users routinely receive `.zip` attachments (release bundles, invoice packs, design assets, or suspicious lures like `receipt.zip`). Today Plume Mail only offers QuickLook or full file download from `AttachmentsHubView+Detail.swift` — users cannot inspect what is inside a `.zip` before saving/opening it, spot Zip-Slip path traversal (`../`, absolute paths), detect Zip-Bomb compression ratios, flag disguised executables (`.command`, `.sh`, `.exe`, `.pdf.exe`) or encrypted/nested archives, or safely extract a single needed file without unpacking the entire archive.

## Solution

Add a zero-dependency, pure-Swift **ZIP Archive Safe Contents Inspector & Threat Radar** mounted directly in `AttachmentsHubView+Detail.swift` alongside the existing `PdfPrivacyInspectorSheetView` flow.

1. **Pure-Swift Central Directory Parser (`PlumeModels`)**: Reads End-of-Central-Directory (EOCD) and Central Directory entries (`PK\x01\x02`) safely with bounds checking, ZIP64 detection, trailing-comment handling, and a hard cap of 5,000 entries. Does not decompress untrusted data merely to inspect contents.
2. **Threat Radar & Safety Verdict**: Flags `zipSlipPath` (`..` segments or backslash traversal), `absolutePath`, `nullByteOrControl`, `zipBombRatio` (warning ≥ 50×, high ≥ 100× when uncompressed ≥ 1 MB), `oversizedUncompressed` (single file ≥ 250 MB or total ≥ 1 GB), `encryptedEntry` (general-purpose bit 0), `dangerousExecutable` (`.sh`, `.command`, `.exe`, `.bat`, `.ps1`, `.dmg`, `.pkg`, `.js`, `.scr`, `.docm`, `.xlsm`, `.apk`, `.msi`), `doubleExtensionLure` (e.g. `invoice.pdf.exe`), `nestedArchive` (`.zip`, `.tar`, `.gz`, `.7z`, `.rar`), and `tooManyEntries`.
3. **Safe Single-File Extraction**: Uses direct slicing for `Stored` (method 0) and Apple's built-in `Compression` framework (`compression_decode_buffer` / `COMPRESSION_ZLIB`) for raw `Deflate` (method 8). Enforces path sanitization (leaf filename only), size cap (50 MB default), rejects encrypted/traversal entries, and never invokes shell commands like `/usr/bin/unzip`.
4. **Atelier Inspector Sheet (`PlumeApp`)**: Presents a 760×540 sheet with safety verdict banner, summary KPI pills (entries / compressed / uncompressed / ratio / risks), search + filter chips (All / Risky / Executables / Nested / Folders), entry list showing method/size/ratio/risk badges, safe **Extract Selected…** (`NSSavePanel`), and **Copy Safety Report (Markdown)**. Works seamlessly in `--demo` with the existing `Q4-Release-Assets.zip` attachment plus a rich fallback sample (`makeDemoInspectionArchive()`) when needed for demo previewing.

## User Stories

1. As a security-conscious user, I want to click **Inspect Archive** on any `.zip` attachment in the Attachments Hub to preview its full contents and risk verdict before saving it to disk.
2. As a developer or ops engineer, I want Zip-Slip paths, Zip-Bomb compression ratios, encrypted entries, nested archives, and disguised executables highlighted clearly with severity badges.
3. As a busy user, I want to filter/search inside a large `.zip` and safely extract just one clean file via `NSSavePanel` without unpacking dozens of files into `~/Downloads`.
4. As a reviewer, I want to copy a concise Markdown safety manifest of the archive to paste into a ticket or chat.
5. As a bilingual user, I want full EN and ZH-Hans UI parity with zero missing keys or mismatched format placeholders.

## Architecture & File Constraints

- Zero third-party Swift dependencies (uses only `Foundation`, `Compression`, `SwiftUI`, `AppKit`, `UniformTypeIdentifiers`).
- Zero Rust changes required (`crates/plume-daemon/src/demo/attachments.rs` already builds a valid `Q4-Release-Assets.zip` for `--demo`).
- `AttachmentsHubView+Detail.swift` currently sits at 661 lines; adding `@State`, the conditional **Inspect Archive** button, and `.sheet(item: $zipInspectorTarget)` adds ~24 lines (~685 lines total, well under 800).
- Self-contained localization table `ZipArchiveInspectorL10n` supporting `en` and `zh-Hans`.

## Out of Scope

- Password cracking or decrypting encrypted ZIP entries.
- Parsing `.rar` or `.7z` binary formats.
- Modifying Rust daemon RPCs or SQLite schema.
