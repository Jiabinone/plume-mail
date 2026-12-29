# 03: macOS Search 2.0 Editable Filter Chips, AI Parse & Quick Filters UI

**What to build:** Users on macOS see live editable filter chips parsed from their search bar query, can click any chip to modify its value or remove it with one click, can insert common structured filters from a compact quick-filter menu, and can trigger one-click AI natural-language parsing with a dismissible explanation banner—with full EN/ZH localization parity and `--search` launch flag support for visual QA.

**Blocked by:** 02 (AI Natural-Language Search RPC & Demo Fallback)

**Status:** done

- [x] `PlumeModels` adds `SearchQueryModels.swift` (`StructuredSearchQuery`, `SearchFilterChip`, `SearchQueryParser`, `AiParseSearchResult`) with parity parsing, chip add/edit/remove mutations, canonical serialization, and `--search` (`PLUME_SEARCH`) launch option support.
- [x] `PlumeClient` adds `aiParseSearch(query:locale:todayDate:)` calling `ai.parse_search`, covered by a non-starving `AF_UNIX` socket contract test.
- [x] `AppStore` wires `parseSearchWithAI()`, chip add/update/remove helpers, `aiSearchExplanation`, loading state, and `--search` initial startup routing.
- [x] `MessageListView` renders the upgraded search capsule (inline AI sparkle parse trigger with `.focusEffectDisabled()`), live editable filter chips (click to edit popover + `×` remove), compact quick-filter insertion menu, and dismissible AI explanation pill, preserving Plume Atelier visual craft in dark and light modes.
- [x] All EN/ZH localization keys match 1-to-1 with zero orphaned keys and `swift test --package-path apple` passes completely.
