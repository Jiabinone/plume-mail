# Contacts AI Cross-Language Entity Resolution, Transliteration Deduplication & Safe Merge Studio

## 1. Problem & Opportunity
Global email users constantly accumulate fragmented duplicate contacts across scripts and domains:
- **CJK ↔ Latin / Transliteration pairs**: `张伟 <wei.zhang@acme.com>` vs `Wei Zhang <wzhang@acme-global.com>`, `田中太郎 <t.tanaka@kuroda.jp>` vs `Taro Tanaka <tanaka@kuroda.co.jp>`, `김민수 <ms.kim@hanbit.kr>` vs `Minsoo Kim <minsoo.kim@hanbit.com>`.
- **Diacritics, name-order flips & `+alias` variants**: `Müller, Hans <h.muller@berlin.de>` vs `Hans Mueller <hans.mueller+invoices@berlin.de>`.
- **Homonym traps**: Two genuinely different people sharing a common name (`Wei Zhang` in Finance vs `Wei Zhang` in Legal) who must **never** be merged blindly.

`ContactsDirectorySheetView` currently supports directory browsing, groups, frequent-sender discovery, and signature harvesting, but has no cross-language deduplication or AI entity resolution studio.

## 2. Goals & Non-Goals
### Goals
1. **Cross-Script Candidate Scanner & AI Entity Resolution Engine (`PlumeProductivityKit`)**:
   - Deterministically scan `ContactAutocompleteStore` records + loaded `MessageSummary` signals to form candidate duplicate clusters using:
     - `+alias` base email matching,
     - Latin diacritic folding (`ü→u/ue`, `ö→o/oe`, `ä→a/ae`, `é→e`, `ß→ss`) & name-order reversal (`Last, First` ↔ `First Last`),
     - Email local-part / surname token overlap across corporate domain siblings (`acme.com` / `acme.co.jp` / `acme-global.com`),
     - Built-in CJK/Kana/Hangul transliteration clues (`CFStringTransform` Latin transliteration via Foundation!) so `张伟` ↔ `Wei Zhang` and `田中太郎` ↔ `Taro Tanaka` are discovered deterministically even before calling AI!
   - Provide rich cross-language `--demo` clusters (including a Chinese/Pinyin pair, a Japanese/Romaji pair, a German umlaut + `+alias` pair, and a **Homonym False-Positive Trap** pair) when the current contact list has fewer than 2 natural clusters in demo mode.
   - Call `store.api.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json", glossary:...)` (respecting `localOnly` cloud privacy) to evaluate candidate clusters and return:
     - `verdict`: `.confirmedSamePerson`, `.likelyAliasOrMove`, or `.distinctHomonym`,
     - `confidencePercent` (0–100),
     - Bilingual `rationale` explaining exact identity evidence or homonym risk warning,
     - Recommended `canonicalDisplayName` (e.g., `Wei Zhang (张伟)` / `Taro Tanaka / 田中太郎`), `recommendedPrimaryEmail`, `preservedAliasEmails`, and `shouldInheritVip`,
     - Optional polite bilingual `verificationNoteDraft` when verdict is `.likelyAliasOrMove` (so user can double-check preferred email via Compose).
   - Provide deterministic safe-merge execution + **Undo Last Merge** snapshot + persisted **Distinct Exclusion Pairs** store (`ContactsEntityExclusionStore`, JSON under `PLUME_HOME` / demo temp dir / App Support) so dismissed false positives never resurface.
2. **Modular Atelier Studio UI (`PlumeProductivityUI`)**:
   - Compact trigger button `ContactsEntityResolutionButtonView` in `ContactsDirectorySheetView.headerBar` showing a subtle candidate count badge when cross-language duplicates exist.
   - `ContactsEntityResolutionStudioSheetView` + `ContactsEntityResolutionCardsView`:
     - Summary metrics strip (Candidate Clusters, Safe Merges Ready, Homonym Traps Flagged, Merged This Session),
     - Target Explanation Language selector (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`),
     - Verdict filter pills (`All`, `Safe to Merge`, `Needs Check`, `Homonym Warning`),
     - Per-cluster cards showing side-by-side contact records (email, display name, interaction count, VIP/Pinned badge, script match signals), AI confidence meter, editable Canonical Name & Primary Email picker, **Merge Safely** button, **Mark Distinct** button, and **Copy / Open Check Note in Compose** for uncertain pairs,
     - Reversible **Undo Last Merge** banner restoring exact pre-merge `ContactSuggestion` entries into `ContactAutocompleteStore`.
3. **Full EN/ZH Parity & File-Size Hygiene**:
   - Dedicated `ContactsEntityResolutionL10n` with 100% EN/ZH parity.
   - `ContactsDirectorySheetView.swift` grows by ≤ 12 lines (stays ~679 lines, well under 800).

### Non-Goals
- Does not modify `ContactAutocompleteStore.swift` (uses its existing `allContacts()`, `upsertManualContact(...)`, `removeContact(email:)`, `setPinned(email:isPinned:)` APIs).
- Does not modify Rust backend or `SettingsView+AI.swift`.

## 3. Architecture & File Layout
- `apple/Sources/PlumeProductivityKit/ContactsEntityResolutionModels.swift`: Cluster, match signal, AI verdict, resolution report, merge undo snapshot, and `ContactsEntityExclusionStore`.
- `apple/Sources/PlumeProductivityKit/ContactsEntityResolutionL10n.swift`: Complete EN & ZH-Hans strings + `format(...)`.
- `apple/Sources/PlumeProductivityKit/ContactsEntityResolutionEngine.swift`: Foundation `CFStringTransform` CJK/diacritic transliteration normalizer, deterministic cluster detector, demo seed clusters, AI prompt builder & tolerant JSON parser, deterministic offline evaluator, and safe merge/undo executor.
- `apple/Sources/PlumeProductivityUI/Views/ContactsEntityResolutionButtonView.swift`: Header button with candidate count pill & sheet presentation.
- `apple/Sources/PlumeProductivityUI/Views/ContactsEntityResolutionCardsView.swift`: Summary strip, cluster comparison cards, homonym warning card, and undo merge banner.
- `apple/Sources/PlumeProductivityUI/Views/ContactsEntityResolutionStudioSheetView.swift`: Full sheet managing AI analysis via `store.api.aiCompleteText`, `localOnly` privacy guard, safe merge execution, VIP preservation via `store.saveSenderPreference`, undo, and Compose verification note launch.
- `apple/Sources/PlumeProductivityUI/Views/ContactsDirectorySheetView.swift`: Mount `ContactsEntityResolutionButtonView` inside `headerBar` and refresh `contactsRevision` on merge.
