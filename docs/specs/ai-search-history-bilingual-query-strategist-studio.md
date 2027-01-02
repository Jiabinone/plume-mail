# Spec: Search History AI Bilingual Query Strategist, Zero-Hit Rewriter & Smart View Studio

## 1. Background & Problem
Plume Mail's Search History popover (`SearchHistoryPopoverView.swift`, 261 lines in `PlumeTriageUI`, triggered directly from the inbox search bar via `SearchHistoryPopoverButton`) currently displays static quick-operator pills and a flat chronological list of past search strings.

For multilingual power users, real search friction happens right inside this popover:
1. **Cross-Language Query Blindness**: Users search in Chinese ("发票 续费") for emails written in English/Japanese ("invoice renewal" / "請求書 更新") or vice versa, and have to manually translate or guess synonyms when re-running past searches.
2. **Zero-Hit / Over-Constrained Queries**: When the current search returns 0 or very few results (due to tight operators, wrong language, or acronym mismatch), users are stuck editing syntax by hand.
3. **Unorganized Query Memory**: Repeated searches across a week (e.g., vendor quotes, Tokyo contract negotiations, flight receipts) stay as isolated raw strings instead of being synthesized into reusable Smart Views (`SavedSearch`) or natural-language `Ask My Inbox` investigations.

## 2. Goals
1. **AI Bilingual Query Rewriter & Operator Expander (`PlumeTriageKit`)**:
   - Analyzes the active `store.searchText` (or any selected `RecentSearchEntry`) via `client.aiCompleteText` (`AiScenario.search`, `responseFormat: "json"`) with rich deterministic `--demo` / offline fallback.
   - Produces ranked bilingual query rewrites across EN / ZH / JA / DE / FR / KO / ES, domain synonyms, and clean Plume structured operators (`from:`, `has:attachment`, `is:unread`, `after:`), each with a concise bilingual rationale and 1-click Apply (`store.applyRecentSearchQuery(...)`).
2. **Zero-Hit / Narrow Query Doctor**:
   - Automatically detects when the active search yields 0 (or ≤ 2) visible messages (`store.messages.count`), diagnoses likely causes (language mismatch, overly restrictive operator, date window, abbreviation), and surfaces 3 ranked relaxed/bilingual recovery queries with expected recall gain badges.
3. **Bilingual Query Memory Topic Clustering & Smart View / Ask Inbox Bridge**:
   - Synthesizes the user's `recentSearchEntries()` into 2–4 named bilingual research topic clusters (e.g., "Vendor Renewals & Billing", "Cross-Border Contract Review"), each with a combined union query, 1-click **Apply Search**, 1-click **Save as Smart View** (`store.client.upsertSavedSearch(...)` / updating `store.savedSearches` with toast feedback), and 1-click **Copy Query** / **Ask Inbox Question** handoff.
4. **Compact Popover Integration + Full Atelier Studio Sheet (`PlumeTriageUI`)**:
   - Keep `SearchHistoryPopoverView` compact and snappy (340pt width): add a clean AI Strategist pill in the header, an optional collapsible `SearchHistoryAiDrawerView` showing top bilingual suggestions + zero-hit rescue badge, and a 1-click button opening the full `SearchHistoryAiStudioSheetView`.

## 3. Non-Goals & Constraints
- Do NOT touch `CrossLanguageSearchBarView.swift`, `SavedViewEditorSheet.swift`, `AppStore+SearchHistory.swift`, or any `Spotlight*` file (reserved by in-flight tickets).
- Keep all new and edited files strictly ≤ 800 lines; zero third-party Swift packages; full EN/ZH localization parity in `SearchHistoryAiL10n.swift`.
