# Contacts Duplicate Detection, Safe Merge & Group Re-Pointing Studio

## Problem Statement

As users import vCard/CSV lists, auto-ingest sent/received email headers, and harvest contacts from signatures, Plume Mail's Contacts Directory naturally accumulates duplicate entries — e.g. Gmail dot/plus aliases (`alice.chen@gmail.com` vs `alicechen+work@gmail.com`), same-name records across alias/work addresses, and duplicate capitalization/display-name variants. Manually editing, re-pinning, updating `@group` membership lists, and deleting redundant entries one by one is error-prone and risks losing VIP flags or breaking group expansion.

## Solution

Add a native, zero-dependency **Duplicate Contacts & Merge Studio** accessible directly from the Contacts Directory (`ContactsDirectorySheetView`), right in its secondary `controlsBar` (keeping the crowded 740pt `headerBar` untouched). It **reuses existing public APIs on `ContactAutocompleteStore` and `ContactGroupsStore`** without modifying either store file, detects duplicate clusters deterministically, lets users choose the primary record & display name, previews merged stats and affected `@group` memberships, and executes safe atomic-order merges (upsert canonical → re-point groups → remove absorbed emails) with full EN/ZH-Hans parity and `--demo` support.

## Key Requirements

1. **Zero-Dependency Models & Engine (`PlumeModels`)**:
   - `ContactsDuplicateModels.swift`:
     - `DuplicateMatchReason`: `gmailCanonical`, `plusAlias`, `normalizedName`, `sameLocalDomainPattern`.
     - `DuplicateContactCluster`: `id`, `reason`, `canonicalKey`, `contacts: [ContactSuggestion]`, `suggestedPrimaryEmail: String`, `suggestedDisplayName: String`, `combinedInteractions: Int`, `latestUsedTs: Int64`, `willPreservePinned: Bool`, `willPreserveVip: Bool`, `affectedGroupHandles: [String]`.
     - `DuplicateMergePlan`: `primaryEmail`, `mergedDisplayName`, `removedEmails: [String]`, `mergedIsPinned: Bool`, `shouldSetVip: Bool`, `updatedGroupsCount: Int`.
     - `DuplicateMergeExecutionResult`: `mergedClusterCount`, `removedContactCount`, `updatedGroupCount`, `skippedCount`.
   - `ContactsDuplicateEngine.swift`:
     - `canonicalEmailKey(_ email: String) -> String`:
       - Lowercases and trims; strips `+tag` sub-addressing on local part for matching (preserving original email for display/delivery).
       - For `gmail.com` / `googlemail.com`, strips dots in the local part and normalizes `googlemail.com` → `gmail.com`.
     - `normalizedNameKey(_ displayName: String) -> String?`:
       - Trims, folds case & diacritics, collapses whitespace/punctuation; ignores empty names, single-token generic names (`info`, `support`, `admin`, `noreply`, `team`, `sales`, `billing`), and email-identical names to avoid false positives!
     - `detectClusters(contacts: [ContactSuggestion], vipEmails: Set<String>, groups: [ContactGroupRecord]) -> [DuplicateContactCluster]`:
       - Groups contacts using Union-Find / deterministic buckets prioritizing `gmailCanonical` / `plusAlias` first, then `normalizedName` (only when >= 2 meaningful tokens or non-ASCII CJK name >= 2 chars).
       - Computes `suggestedPrimaryEmail` (preferring non-plus address, higher `interactionCount`, VIP/pinned status, latest `lastUsedTs`), `suggestedDisplayName` (preferring richest non-email display name), `affectedGroupHandles` (any group containing an absorbed email), and skips singleton groups.
     - `buildMergePlan(cluster: DuplicateContactCluster, chosenPrimaryEmail: String, chosenDisplayName: String, vipEmails: Set<String>) -> DuplicateMergePlan`.
     - `executeMerge(plan: DuplicateMergePlan, contactStore: ContactAutocompleteStore, groupStore: ContactGroupsStore, now: Int64) -> DuplicateMergeExecutionResult`:
       1. Calls `contactStore.upsertManualContact(email: plan.primaryEmail, displayName: plan.mergedDisplayName, isPinned: plan.mergedIsPinned, now: now)`.
       2. Re-points any `ContactGroupRecord` in `groupStore.allGroups()` whose `members` contain any email in `plan.removedEmails` (replacing removed email with `plan.primaryEmail`, deduplicating via `ContactGroupRecord.normalizeMembers(...)`, and saving via `try? groupStore.save(updated)`).
       3. Removes each email in `plan.removedEmails` via `contactStore.removeContact(email:)`.
       4. Returns summary counts (never silently drops primary email).
     - `makeDemoDuplicateContacts(now: Int64) -> [ContactSuggestion]` (provides a safe button inside the Studio when `--demo` has 0 duplicate clusters so QA can inject realistic duplicate pairs like `alice.chen@gmail.com` + `alicechen+news@gmail.com` and `Bob Miller <bob@acme.io>` + `Bob Miller <b.miller@acme-corp.io>` on demand without mutating default demo seed fixtures).
2. **Localization (`ContactsDuplicateL10n.swift`)**:
   - 100% key and format-specifier parity between `en` and `zh-Hans` covering toolbar badge button, sheet title/subtitle, match-reason badges, primary selector, group re-point notice, VIP preservation badge, merge / merge-all buttons, empty clean state, demo loader button, and result toast.
3. **SwiftUI Studio Sheet & Directory Integration**:
   - `ContactsDuplicateStudioSheetView.swift` (`700×520` Atelier sheet):
     - Header with cluster count & total removable contacts badge + "Merge All Safe" (strictly high-confidence `gmailCanonical` / `plusAlias` clusters unless user reviews `normalizedName` clusters) + Close (`Esc`).
     - Clean cluster cards displaying match-reason pill, radio selector for Primary Email, editable Display Name picker/field, badges for preserved Pinned / VIP status and affected `@group` handles that will be automatically re-pointed, and per-cluster **Merge** / **Ignore (Keep Separate)** buttons.
     - Crisp empty state ("No duplicates detected — your directory is clean") with a subtle `--demo` "Load Sample Duplicates" action when running in demo mode.
     - When `plan.shouldSetVip` is true and the chosen primary email is not yet VIP while an absorbed email was VIP, invoke the existing `store.setSenderVip(email: plan.primaryEmail, isVip: true)` (or parent callback) so VIP status is never lost during merge!
   - `ContactsDirectorySheetView.swift` (currently 624 lines — keep `<= 800`):
     - Add `@State private var showDuplicateStudio: Bool = false`, compute duplicate cluster count cleanly from `allRecords` + `groupStore.allGroups()`.
     - Add compact **"Duplicates"** pill button (with count dot when `> 0`) in `controlsBar` beside the sort menu / `Add Contact` button — do **not** crowd `headerBar`.
     - Present `.sheet(isPresented: $showDuplicateStudio)` and bump `contactsRevision` + `groupsRevision` on merge.
4. **Testing (`ContactsDuplicateTests.swift`)**:
   - Gmail dot-stripping & `googlemail.com` canonical matching.
   - `+tag` sub-address matching (selecting clean non-plus address as default primary).
   - Generic role-account exclusion (`info@`, `support@`, `noreply@`) prevents false-positive `normalizedName` clusters.
   - CJK / multi-token normalized name matching.
   - `executeMerge` preserves pinned status, chooses richest display name, deduplicates & re-points `@group` member lists without duplicates, and removes absorbed emails while never deleting primary.
   - `makeDemoDuplicateContacts` produces >= 2 valid clusters and 100% EN/ZH-Hans localization key/placeholder parity.

## Out of Scope

- Modifying `ContactAutocompleteStore.swift` or `ContactGroupsStore.swift`.
- Syncing merges back to remote CardDAV / Google Contacts / iCloud Contacts servers.
- Editing the top `headerBar` layout of `ContactsDirectorySheetView.swift`.
