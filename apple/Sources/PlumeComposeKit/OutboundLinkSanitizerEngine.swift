import Foundation
import PlumeModels

/// Pure-Swift, zero-network outbound link privacy scanner and deterministic rewriter
/// for `ComposeWindowView`. Reuses `MessageLinkInspectorEngine.cleanUrl(_:)` directly.
public enum OutboundLinkSanitizerEngine: Sendable {
    public static let excessiveUrlLengthThreshold = 140

    private static let candidateUrlRegex = try! NSRegularExpression(
        pattern: #"https?://[^\s<>"'`。，、；：！？（）【】《》“”‘’]+"#,
        options: [.caseInsensitive]
    )

    private static let trailingSimplePunctuation: Set<Character> = [
        ".", ",", ";", ":", "!", "?", "'", "\"",
        "。", "，", "；", "：", "！", "？", "、",
        "）", "】", "》", "”", "’",
    ]

    struct UrlOccurrence {
        let range: Range<String.Index>
        let rawUrl: String
        let cleanUrl: String
        let host: String
        let strippedParams: [String]
        let risks: [OutboundComposeLinkRisk]
    }

    /// Scans `body` for HTTP(S) URLs and builds a deduplicated audit report containing
    /// only tracked or risky outbound links. Clean drafts yield `shouldDisplay == false`.
    public static func analyze(in body: String) -> OutboundLinkAuditReport {
        let occurrences = extractOccurrences(in: body)
        guard !occurrences.isEmpty else { return .empty }

        var order: [String] = []
        var grouped: [String: (occurrence: UrlOccurrence, count: Int)] = [:]

        for occ in occurrences {
            guard !occ.strippedParams.isEmpty || !occ.risks.isEmpty else {
                continue
            }
            if var existing = grouped[occ.rawUrl] {
                existing.count += 1
                grouped[occ.rawUrl] = existing
            } else {
                order.append(occ.rawUrl)
                grouped[occ.rawUrl] = (occ, 1)
            }
        }

        let items = order.compactMap { key -> OutboundComposeLinkItem? in
            guard let entry = grouped[key] else { return nil }
            let occ = entry.occurrence
            return OutboundComposeLinkItem(
                id: occ.rawUrl,
                rawUrl: occ.rawUrl,
                cleanUrl: occ.cleanUrl,
                host: occ.host,
                strippedParams: occ.strippedParams,
                risks: occ.risks,
                occurrenceCount: entry.count
            )
        }

        return OutboundLinkAuditReport(items: items)
    }

    /// Rewrites all tracked URL occurrences in `body` in reverse index order, preserving
    /// Markdown `[label](url)` delimiters, whitespace, punctuation, and signature blocks.
    /// Returns `(body, replacedCount, removedParams)` where `replacedCount` is the count
    /// of rewritten URL occurrences and `removedParams` is total tracking parameters stripped.
    public static func sanitizeAll(
        in body: String
    ) -> (body: String, replacedCount: Int, removedParams: Int) {
        let occurrences = extractOccurrences(in: body)
            .filter { !$0.strippedParams.isEmpty && $0.cleanUrl != $0.rawUrl }
        guard !occurrences.isEmpty else {
            return (body, 0, 0)
        }

        var updated = body
        var replacedCount = 0
        var removedParams = 0
        for occ in occurrences.reversed() {
            updated.replaceSubrange(occ.range, with: occ.cleanUrl)
            replacedCount += 1
            removedParams += occ.strippedParams.count
        }
        return (updated, replacedCount, removedParams)
    }

    /// Rewrites only exact URL occurrences matching `rawUrl` in `body` with `cleanUrl`,
    /// avoiding prefix collisions with longer URLs sharing the same prefix.
    public static func sanitizeSingle(
        rawUrl: String,
        cleanUrl: String,
        in body: String
    ) -> (body: String, replacedCount: Int) {
        guard !rawUrl.isEmpty, cleanUrl != rawUrl else {
            return (body, 0)
        }
        let matching = extractOccurrences(in: body).filter { $0.rawUrl == rawUrl }
        guard !matching.isEmpty else {
            return (body, 0)
        }

        var updated = body
        for occ in matching.reversed() {
            updated.replaceSubrange(occ.range, with: cleanUrl)
        }
        return (updated, matching.count)
    }

    /// Converts bare occurrences of `url` in `body` into Markdown `[host](cleanUrl)` links,
    /// leaving existing `[label](url)` Markdown links and `<url>` autolinks untouched.
    public static func convertToMarkdownLink(
        url: String,
        in body: String
    ) -> (body: String, convertedCount: Int) {
        guard !url.isEmpty, !body.isEmpty else {
            return (body, 0)
        }
        let matching = extractOccurrences(in: body).filter { occ in
            occ.rawUrl == url && isBareOccurrence(occ, in: body)
        }
        guard !matching.isEmpty else {
            return (body, 0)
        }

        var updated = body
        for occ in matching.reversed() {
            let label = markdownDisplayLabel(forHost: occ.host)
            let replacement = "[\(label)](\(occ.cleanUrl))"
            updated.replaceSubrange(occ.range, with: replacement)
        }
        return (updated, matching.count)
    }

    /// Returns true if `rawUrl` has at least one bare occurrence (not already inside `[label](url)` or `<url>`).
    public static func hasBareOccurrence(of rawUrl: String, in body: String) -> Bool {
        extractOccurrences(in: body).contains { occ in
            occ.rawUrl == rawUrl && isBareOccurrence(occ, in: body)
        }
    }

    /// Deterministic bilingual demo draft containing tracked, plaintext HTTP, and long URLs
    /// for `--demo` / `PLUME_DEMO_LINK_SANITIZER=1` verification.
    public static func demoSample(localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let longPath = "release-notes-migration-checklist-q4-2026-engineering-architecture-sync-verification"
        if isZh {
            return """
            Alex 你好，

            以下资料已更新，请查收：
            1. [Q4 发布说明](https://docs.acme-partner.com/releases/q4?utm_source=newsletter&utm_medium=email&fbclid=IwAR2Demo)
            2. 视频回放：https://video.acme-partner.com/watch?v=q4sync&si=demoShareToken99
            3. 测试预览环境：http://staging.acme-partner.com/preview?utm_campaign=q4_launch
            4. 完整迁移指南：https://docs.acme-partner.com/engineering/2026/q4/\(longPath)?gclid=demoGclid77

            祝好，
            Jiabin
            """
        }
        return """
        Hi Alex,

        Here are the updated materials for tomorrow's review:
        1. [Q4 Release Notes](https://docs.acme-partner.com/releases/q4?utm_source=newsletter&utm_medium=email&fbclid=IwAR2Demo)
        2. Session recording: https://video.acme-partner.com/watch?v=q4sync&si=demoShareToken99
        3. Staging preview: http://staging.acme-partner.com/preview?utm_campaign=q4_launch
        4. Full migration guide: https://docs.acme-partner.com/engineering/2026/q4/\(longPath)?gclid=demoGclid77

        Best regards,
        Jiabin
        """
    }

    private static func isBareOccurrence(_ occ: UrlOccurrence, in body: String) -> Bool {
        if occ.range.lowerBound > body.startIndex {
            let prevIdx = body.index(before: occ.range.lowerBound)
            let prevChar = body[prevIdx]
            if prevChar == "<" {
                return false
            }
            if prevChar == "(" && prevIdx > body.startIndex {
                let beforeParen = body[body.index(before: prevIdx)]
                if beforeParen == "]" {
                    return false
                }
            }
        }
        return true
    }

    private static func markdownDisplayLabel(forHost host: String) -> String {
        let stripped = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return stripped.isEmpty ? "link" : stripped
    }

    // MARK: - Internal URL Scanner

    static func extractOccurrences(in body: String) -> [UrlOccurrence] {
        guard !body.isEmpty else { return [] }
        let fullRange = NSRange(body.startIndex..<body.endIndex, in: body)
        let matches = candidateUrlRegex.matches(in: body, options: [], range: fullRange)
        guard !matches.isEmpty else { return [] }

        var results: [UrlOccurrence] = []
        results.reserveCapacity(matches.count)

        for match in matches {
            guard let rawRange = Range(match.range, in: body) else { continue }
            guard let trimmedRange = trimTrailingDelimiters(in: body, range: rawRange) else {
                continue
            }
            let rawUrl = String(body[trimmedRange])
            guard let evaluated = evaluate(rawUrl: rawUrl) else { continue }
            results.append(
                UrlOccurrence(
                    range: trimmedRange,
                    rawUrl: rawUrl,
                    cleanUrl: evaluated.cleanUrl,
                    host: evaluated.host,
                    strippedParams: evaluated.strippedParams,
                    risks: evaluated.risks
                )
            )
        }

        return results
    }

    private static func evaluate(
        rawUrl: String
    ) -> (cleanUrl: String, host: String, strippedParams: [String], risks: [OutboundComposeLinkRisk])? {
        guard let components = URLComponents(string: rawUrl),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let rawHost = (components.encodedHost ?? components.host)?.lowercased(),
              !rawHost.isEmpty else {
            return nil
        }

        let cleaned = MessageLinkInspectorEngine.cleanUrl(rawUrl)
        let effectiveCleanUrl = cleaned.strippedParams.isEmpty ? rawUrl : cleaned.cleanUrl

        var risks: [OutboundComposeLinkRisk] = []
        if !cleaned.strippedParams.isEmpty {
            risks.append(.trackingParams)
        }
        if scheme == "http" {
            risks.append(.insecureHttp)
        }
        if isPunycodeHost(rawHost) || (components.host.map { isPunycodeHost($0.lowercased()) } ?? false) {
            risks.append(.punycodeHost)
        }
        if rawUrl.count > excessiveUrlLengthThreshold {
            risks.append(.excessiveLength)
        }

        return (effectiveCleanUrl, rawHost, cleaned.strippedParams, risks)
    }

    private static func isPunycodeHost(_ host: String) -> Bool {
        host.split(separator: ".").contains { label in
            label.lowercased().hasPrefix("xn--")
        }
    }

    private static func trimTrailingDelimiters(
        in text: String,
        range: Range<String.Index>
    ) -> Range<String.Index>? {
        var end = range.upperBound
        while end > range.lowerBound {
            let prev = text.index(before: end)
            let ch = text[prev]
            if trailingSimplePunctuation.contains(ch) {
                end = prev
                continue
            }
            if ch == ")" && hasUnbalancedClosing(in: text[range.lowerBound..<end], open: "(", close: ")") {
                end = prev
                continue
            }
            if ch == "]" && hasUnbalancedClosing(in: text[range.lowerBound..<end], open: "[", close: "]") {
                end = prev
                continue
            }
            if ch == "}" && hasUnbalancedClosing(in: text[range.lowerBound..<end], open: "{", close: "}") {
                end = prev
                continue
            }
            break
        }
        return end > range.lowerBound ? range.lowerBound..<end : nil
    }

    private static func hasUnbalancedClosing(
        in slice: Substring,
        open: Character,
        close: Character
    ) -> Bool {
        var depth = 0
        for ch in slice {
            if ch == open {
                depth += 1
            } else if ch == close {
                depth -= 1
            }
        }
        return depth < 0
    }
}
