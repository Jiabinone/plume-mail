# Outbound Link Inspector & Clean-Copy Drawer

## Problem
Email readers routinely receive newsletters, SaaS alerts, and suspicious messages containing 5–20 outbound links embedded with tracking parameters (`utm_*`, `fbclid`, `gclid`, `mc_eid`, `mkt_tok`, etc.), URL shorteners, plain HTTP targets, or mismatched anchor/target domains. Currently Plume Mail only warns when a user clicks an individual link, offering no safe way to inspect all outbound destinations upfront or extract cleaned URLs without clicking.

## Goals
1. Provide a deterministic, zero-dependency Swift engine (`MessageLinkInspectorEngine`) in `PlumeModels` that extracts, deduplicates, audits, and sanitizes all outbound `http(s)` links from `MessageDetail`.
2. Surface a compact, non-intrusive link count pill in the reader metadata strip (`MessageDetailView+Outline.swift`) with a semantic risk badge (red for high risk, amber for caution, neutral when clean).
3. Provide an interactive Popover drawer (`MessageLinkInspectorPopoverView`) with risk/tracking filter pills, per-link clean URL copy, safe open (routing high-risk links through the existing `pendingSuspiciousLink` confirmation alert), and one-click "Copy All Clean Links (Markdown)".
4. Full EN / ZH-Hans localization parity and `--demo` readiness without touching in-flight daemon demo seed files.

## Non-Goals
- No remote HTTP resolution / unshortening requests (100% local, zero network leak).
- No changes to Rust daemon or protocol types.

## Architecture & Data Model (`PlumeModels`)
### `MessageLinkInspectorEngine.swift`
- `OutboundLinkRiskLevel: String, Codable, Sendable, CaseIterable`: `.high`, `.caution`, `.clean` (sorted `.high` → `.caution` → `.clean`).
- `OutboundLinkRiskReason: String, Codable, Sendable, Hashable`:
  - `.mismatchedDisplayHost` (anchor text looks like a URL/domain whose host differs from target host; high)
  - `.punycodeHost` (`xn--` label in target host; high)
  - `.urlShortener` (known shortener/redirect domains: `bit.ly`, `tinyurl.com`, `t.co`, `goo.gl`, `ow.ly`, `is.gd`, `buff.ly`, `lnkd.in`, `rb.gy`, `cutt.ly`, `shorturl.at`; caution)
  - `.insecureHttp` (`http://` scheme for non-localhost hosts; caution)
- `InspectedOutboundLink: Identifiable, Sendable, Hashable`:
  - `id: String` (stable hash/normalized clean URL)
  - `rawUrl: String`
  - `cleanUrl: String`
  - `anchorText: String` (trimmed, HTML-entity-decoded; falls back to host)
  - `targetHost: String`
  - `displayHost: String?` (populated when anchor text contains a host)
  - `strippedParams: [String]` (tracking query keys removed: `utm_*`, `fbclid`, `gclid`, `dclid`, `msclkid`, `mc_cid`, `mc_eid`, `mkt_tok`, `igshid`, `vero_id`, `vero_conv`, `_hsenc`, `_hsmi`, `hsctatracking`, `spm`, `si`, `ref_src`, `ref_url`, `yclid`, `wickedid`, `oly_anon_id`, `oly_enc_id`)
  - `riskLevel: OutboundLinkRiskLevel`
  - `riskReasons: [OutboundLinkRiskReason]`
  - `occurrenceCount: Int`
- `MessageLinkAuditSummary: Sendable, Equatable`:
  - `links: [InspectedOutboundLink]`
  - `totalCount`, `highRiskCount`, `cautionCount`, `trackedCount`, `totalStrippedParams`, `uniqueDomainCount`
  - `highestRisk: OutboundLinkRiskLevel`
  - `shouldDisplay: Bool` (`!links.isEmpty`)
- `MessageLinkInspectorEngine`:
  - `static func analyze(sanitizedHtml: String?, bodyText: String?, securityMismatches: [MismatchedLink] = []) -> MessageLinkAuditSummary`
  - Extracts `<a ... href="...">inner</a>` from HTML (ignoring `mailto:`, `tel:`, `cid:`, `javascript:`, `#` anchors) and bare `https?://` URLs from `bodyText` (deduplicated against HTML links by normalized raw URL).
  - Strips tracking query parameters while preserving non-tracking query params and URL fragments.
  - `static func cleanUrl(_ raw: String) -> (cleanUrl: String, strippedParams: [String])`
  - `static func exportMarkdown(summary: MessageLinkAuditSummary, subject: String, localeCode: String) -> String`

### `MessageLinkInspectorL10n.swift`
- Self-contained EN / ZH-Hans dictionary with `string(_:localeCode:)` and `format(_:localeCode:_:)`, plus parity verification in unit tests.

## UI Design (`PlumeApp`)
### Entry Point (`MessageDetailView+Outline.swift` & `MessageDetailView.swift`)
- Add `@State var showLinkInspectorPopover: Bool = false` in `MessageDetailView.swift` (reset on `store.selectedDetail?.summary.id` change).
- In `MessageDetailView+Outline.swift`, place the link inspector capsule button beside the existing reader outline capsule inside the same horizontal metadata strip (render the strip whenever either `outlineSummary.shouldDisplay` OR `linkSummary.shouldDisplay` is true).
- Capsule shows link icon + count (e.g. `4 links` / `4 个链接`), plus a subtle danger/warning dot or badge when `highRiskCount > 0` or `cautionCount > 0`.

### Popover (`MessageLinkInspectorPopoverView.swift`, width 420pt)
- Header: Title + summary badges (Total / Risky / Trackers Stripped) + "Copy All (MD)" button with brief copied confirmation state.
- Filter bar: `All` / `Risky` (if any) / `Tracked` (if any) compact capsules.
- Scrollable list (max height 340pt):
  - Each row shows risk icon, anchor text (1 line), target host (or `displayHost → targetHost` highlighted in danger tint on mismatch), `−N trackers` pill when `strippedParams.count > 0`, and two compact action buttons: **Copy Clean URL** and **Open**.
  - Clicking **Open** on a `.high` link triggers `onRequestOpenLink(link)` which routes through `pendingSuspiciousLink` confirmation in `MessageDetailView`; non-high links open the cleaned URL via `NSWorkspace.shared.open`.

## Verification
- `swift test --package-path apple --disable-xctest --filter MessageLinkInspectorEngineTests`
- Compile check via `swift build --package-path apple`
- Line count check via `bash scripts/check-file-lines.sh`
