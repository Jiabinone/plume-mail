import Foundation

public enum OutboundLinkRiskLevel: String, Codable, Sendable, CaseIterable, Hashable {
    case high
    case caution
    case clean

    public var severityRank: Int {
        switch self {
        case .high: 2
        case .caution: 1
        case .clean: 0
        }
    }
}

public enum OutboundLinkRiskReason: String, Codable, Sendable, Hashable {
    case mismatchedDisplayHost
    case punycodeHost
    case urlShortener
    case insecureHttp
}

public struct InspectedOutboundLink: Identifiable, Sendable, Hashable {
    public let id: String
    public let rawUrl: String
    public let cleanUrl: String
    public let anchorText: String
    public let targetHost: String
    public let displayHost: String?
    public let strippedParams: [String]
    public let riskLevel: OutboundLinkRiskLevel
    public let riskReasons: [OutboundLinkRiskReason]
    public let occurrenceCount: Int

    public init(
        id: String,
        rawUrl: String,
        cleanUrl: String,
        anchorText: String,
        targetHost: String,
        displayHost: String? = nil,
        strippedParams: [String] = [],
        riskLevel: OutboundLinkRiskLevel = .clean,
        riskReasons: [OutboundLinkRiskReason] = [],
        occurrenceCount: Int = 1
    ) {
        self.id = id
        self.rawUrl = rawUrl
        self.cleanUrl = cleanUrl
        self.anchorText = anchorText
        self.targetHost = targetHost
        self.displayHost = displayHost
        self.strippedParams = strippedParams
        self.riskLevel = riskLevel
        self.riskReasons = riskReasons
        self.occurrenceCount = occurrenceCount
    }
}

public struct MessageLinkAuditSummary: Sendable, Equatable {
    public let links: [InspectedOutboundLink]
    public let totalCount: Int
    public let highRiskCount: Int
    public let cautionCount: Int
    public let trackedCount: Int
    public let totalStrippedParams: Int
    public let uniqueDomainCount: Int
    public let highestRisk: OutboundLinkRiskLevel
    public let shouldDisplay: Bool

    public static let empty = MessageLinkAuditSummary(links: [])

    public init(links: [InspectedOutboundLink]) {
        self.links = links
        self.totalCount = links.count
        let high = links.filter { $0.riskLevel == .high }.count
        let caution = links.filter { $0.riskLevel == .caution }.count
        self.highRiskCount = high
        self.cautionCount = caution
        self.trackedCount = links.filter { !$0.strippedParams.isEmpty }.count
        self.totalStrippedParams = links.reduce(0) { $0 + $1.strippedParams.count }
        self.uniqueDomainCount = Set(links.map(\.targetHost).filter { !$0.isEmpty }).count
        if high > 0 {
            self.highestRisk = .high
        } else if caution > 0 {
            self.highestRisk = .caution
        } else {
            self.highestRisk = .clean
        }
        self.shouldDisplay = !links.isEmpty
    }
}

/// Pure-Swift, zero-network engine that extracts, audits, deduplicates,
/// and sanitizes outbound HTTP(S) links in email messages.
public enum MessageLinkInspectorEngine: Sendable {
    private struct RawOccurrence {
        let rawUrl: String
        let anchorText: String?
        let fromHtml: Bool
    }

    private struct AggregatedEntry {
        let firstOrder: Int
        var rawUrl: String
        let cleanUrl: String
        var anchorText: String
        var anchorIsFallback: Bool
        let targetHost: String
        var displayHost: String?
        var strippedParams: [String]
        var riskLevel: OutboundLinkRiskLevel
        var riskReasons: [OutboundLinkRiskReason]
        var occurrenceCount: Int
    }

    private static let exactTrackingParams: Set<String> = [
        "fbclid", "gclid", "dclid", "msclkid",
        "mc_cid", "mc_eid", "mkt_tok", "igshid",
        "vero_id", "vero_conv", "_hsenc", "_hsmi", "hsctatracking",
        "spm", "si", "ref_src", "ref_url",
        "yclid", "wickedid", "oly_anon_id", "oly_enc_id",
    ]

    private static let shortenerHosts: Set<String> = [
        "bit.ly", "tinyurl.com", "t.co", "goo.gl", "ow.ly",
        "is.gd", "buff.ly", "lnkd.in", "rb.gy", "cutt.ly", "shorturl.at",
    ]

    private static let ignoredFileExtensions: Set<String> = [
        "txt", "md", "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx",
        "png", "jpg", "jpeg", "gif", "svg", "webp", "ico",
        "zip", "tar", "gz", "tgz", "rar", "7z",
        "json", "yaml", "yml", "csv", "ics", "log",
        "swift", "rs", "py", "js", "ts", "tsx", "jsx", "css", "html", "htm", "xml",
        "dmg", "pkg", "exe",
    ]

    private static let ignoredBlockRegex = try! NSRegularExpression(
        pattern: #"<!--[\s\S]*?-->|<style\b[^>]*>[\s\S]*?</style>|<script\b[^>]*>[\s\S]*?</script>|<noscript\b[^>]*>[\s\S]*?</noscript>"#,
        options: [.caseInsensitive]
    )

    private static let anchorTagRegex = try! NSRegularExpression(
        pattern: #"<a\b([^>]*)>([\s\S]*?)</a>"#,
        options: [.caseInsensitive]
    )

    private static let hrefAttrRegex = try! NSRegularExpression(
        pattern: #"(?:^|\s)href\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+))"#,
        options: [.caseInsensitive]
    )

    private static let bareUrlRegex = try! NSRegularExpression(
        pattern: #"https?://[^\s<>"']+"#,
        options: [.caseInsensitive]
    )

    private static let htmlTagRegex = try! NSRegularExpression(
        pattern: #"<[^>]+>"#,
        options: []
    )

    private static let whitespaceCollapseRegex = try! NSRegularExpression(
        pattern: #"\s+"#,
        options: []
    )

    private static let numericEntityRegex = try! NSRegularExpression(
        pattern: #"&#(?:x([0-9a-fA-F]+)|([0-9]+));"#,
        options: []
    )

    private static let namedEntities: [String: String] = [
        "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"",
        "&#39;": "'", "&apos;": "'", "&nbsp;": " ",
        "&mdash;": "—", "&ndash;": "–", "&hellip;": "…",
        "&lsquo;": "‘", "&rsquo;": "’", "&ldquo;": "“", "&rdquo;": "”",
        "&middot;": "·", "&copy;": "©", "&reg;": "®", "&trade;": "™",
    ]

    public static func analyze(
        sanitizedHtml: String?,
        bodyText: String?,
        securityMismatches: [MismatchedLink] = []
    ) -> MessageLinkAuditSummary {
        var occurrences: [RawOccurrence] = []
        var htmlRawKeys: Set<String> = []

        if let html = sanitizedHtml, !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let htmlLinks = extractHtmlLinks(from: html)
            for item in htmlLinks {
                occurrences.append(item)
                htmlRawKeys.insert(normalizedRawUrlKey(item.rawUrl))
            }
        }

        if let text = bodyText, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let textLinks = extractPlainTextLinks(from: text)
            for item in textLinks {
                let rawKey = normalizedRawUrlKey(item.rawUrl)
                if !htmlRawKeys.contains(rawKey) {
                    occurrences.append(item)
                }
            }
        }

        guard !occurrences.isEmpty else {
            return .empty
        }

        var entriesByCleanKey: [String: AggregatedEntry] = [:]
        var orderedKeys: [String] = []

        for item in occurrences {
            guard let evaluated = evaluateOccurrence(item, securityMismatches: securityMismatches) else {
                continue
            }
            let cleanKey = normalizedRawUrlKey(evaluated.cleanUrl)
            if var existing = entriesByCleanKey[cleanKey] {
                existing.occurrenceCount += 1
                for param in evaluated.strippedParams where !existing.strippedParams.contains(param) {
                    existing.strippedParams.append(param)
                }
                for reason in evaluated.riskReasons where !existing.riskReasons.contains(reason) {
                    existing.riskReasons.append(reason)
                }
                if evaluated.riskLevel.severityRank > existing.riskLevel.severityRank {
                    existing.riskLevel = evaluated.riskLevel
                }
                if existing.displayHost == nil, let dh = evaluated.displayHost {
                    existing.displayHost = dh
                }
                if existing.anchorIsFallback && !evaluated.anchorIsFallback {
                    existing.anchorText = evaluated.anchorText
                    existing.anchorIsFallback = false
                }
                entriesByCleanKey[cleanKey] = existing
            } else {
                let entry = AggregatedEntry(
                    firstOrder: orderedKeys.count,
                    rawUrl: evaluated.rawUrl,
                    cleanUrl: evaluated.cleanUrl,
                    anchorText: evaluated.anchorText,
                    anchorIsFallback: evaluated.anchorIsFallback,
                    targetHost: evaluated.targetHost,
                    displayHost: evaluated.displayHost,
                    strippedParams: evaluated.strippedParams,
                    riskLevel: evaluated.riskLevel,
                    riskReasons: evaluated.riskReasons,
                    occurrenceCount: 1
                )
                entriesByCleanKey[cleanKey] = entry
                orderedKeys.append(cleanKey)
            }
        }

        let sortedEntries = orderedKeys
            .compactMap { entriesByCleanKey[$0] }
            .sorted { lhs, rhs in
                if lhs.riskLevel.severityRank != rhs.riskLevel.severityRank {
                    return lhs.riskLevel.severityRank > rhs.riskLevel.severityRank
                }
                return lhs.firstOrder < rhs.firstOrder
            }

        let links = sortedEntries.map { entry in
            InspectedOutboundLink(
                id: normalizedRawUrlKey(entry.cleanUrl),
                rawUrl: entry.rawUrl,
                cleanUrl: entry.cleanUrl,
                anchorText: entry.anchorText,
                targetHost: entry.targetHost,
                displayHost: entry.displayHost,
                strippedParams: entry.strippedParams,
                riskLevel: entry.riskLevel,
                riskReasons: entry.riskReasons,
                occurrenceCount: entry.occurrenceCount
            )
        }

        return MessageLinkAuditSummary(links: links)
    }

    public static func cleanUrl(_ raw: String) -> (cleanUrl: String, strippedParams: [String]) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty else {
            return (trimmed, [])
        }

        components.scheme = scheme
        components.host = host.lowercased()

        guard let queryItems = components.percentEncodedQueryItems, !queryItems.isEmpty else {
            return (components.string ?? trimmed, [])
        }

        var kept: [URLQueryItem] = []
        var stripped: [String] = []
        kept.reserveCapacity(queryItems.count)

        for item in queryItems {
            if isTrackingParameter(item.name) {
                if !stripped.contains(item.name) {
                    stripped.append(item.name)
                }
            } else {
                kept.append(item)
            }
        }

        components.percentEncodedQueryItems = kept.isEmpty ? nil : kept
        return (components.string ?? trimmed, stripped)
    }

    public static func exportMarkdown(
        summary: MessageLinkAuditSummary,
        subject: String,
        localeCode: String
    ) -> String {
        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let header = trimmedSubject.isEmpty
            ? MessageLinkInspectorL10n.string("link_inspector.markdown.header_untitled", localeCode: localeCode)
            : MessageLinkInspectorL10n.format("link_inspector.markdown.header", localeCode: localeCode, trimmedSubject)

        let riskyCount = summary.highRiskCount + summary.cautionCount
        let statsLine = MessageLinkInspectorL10n.format(
            "link_inspector.markdown.summary",
            localeCode: localeCode,
            Int64(summary.totalCount),
            Int64(riskyCount),
            Int64(summary.totalStrippedParams)
        )

        var lines: [String] = [header, statsLine, ""]
        for link in summary.links {
            let safeAnchor = link.anchorText
                .replacingOccurrences(of: "[", with: "\\[")
                .replacingOccurrences(of: "]", with: "\\]")
            var badges: [String] = []
            if link.riskLevel == .high {
                let reasonText = link.riskReasons
                    .map { MessageLinkInspectorL10n.reasonLabel(for: $0, localeCode: localeCode) }
                    .joined(separator: ", ")
                let tag = MessageLinkInspectorL10n.string("link_inspector.markdown.tag_high_risk", localeCode: localeCode)
                badges.append(reasonText.isEmpty ? "`\(tag)`" : "`\(tag): \(reasonText)`")
            } else if link.riskLevel == .caution {
                let reasonText = link.riskReasons
                    .map { MessageLinkInspectorL10n.reasonLabel(for: $0, localeCode: localeCode) }
                    .joined(separator: ", ")
                let tag = MessageLinkInspectorL10n.string("link_inspector.markdown.tag_caution", localeCode: localeCode)
                badges.append(reasonText.isEmpty ? "`\(tag)`" : "`\(tag): \(reasonText)`")
            }
            if !link.strippedParams.isEmpty {
                let trackerTag = MessageLinkInspectorL10n.trackersBadge(
                    count: link.strippedParams.count,
                    localeCode: localeCode
                )
                badges.append("`\(trackerTag)`")
            }
            let suffix = badges.isEmpty ? "" : " " + badges.joined(separator: " ")
            lines.append("- [\(safeAnchor)](\(link.cleanUrl))\(suffix)")
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Extraction Helpers

    private static func extractHtmlLinks(from html: String) -> [RawOccurrence] {
        let fullRange = NSRange(html.startIndex..<html.endIndex, in: html)
        let cleanedHtml = ignoredBlockRegex.stringByReplacingMatches(
            in: html,
            options: [],
            range: fullRange,
            withTemplate: " "
        )
        let scanRange = NSRange(cleanedHtml.startIndex..<cleanedHtml.endIndex, in: cleanedHtml)
        let matches = anchorTagRegex.matches(in: cleanedHtml, options: [], range: scanRange)

        var results: [RawOccurrence] = []
        results.reserveCapacity(matches.count)

        for match in matches {
            guard let attrsRange = Range(match.range(at: 1), in: cleanedHtml),
                  let innerRange = Range(match.range(at: 2), in: cleanedHtml) else {
                continue
            }
            let attrs = String(cleanedHtml[attrsRange])
            guard let rawHref = extractHrefAttribute(from: attrs) else {
                continue
            }
            let decodedHref = decodeHtmlEntities(rawHref).trimmingCharacters(in: .whitespacesAndNewlines)
            guard isHttpScheme(decodedHref) else {
                continue
            }

            let innerRaw = String(cleanedHtml[innerRange])
            let innerNoTags = htmlTagRegex.stringByReplacingMatches(
                in: innerRaw,
                options: [],
                range: NSRange(innerRaw.startIndex..<innerRaw.endIndex, in: innerRaw),
                withTemplate: " "
            )
            let anchor = collapseWhitespace(decodeHtmlEntities(innerNoTags))
            results.append(RawOccurrence(
                rawUrl: decodedHref,
                anchorText: anchor.isEmpty ? nil : anchor,
                fromHtml: true
            ))
        }
        return results
    }

    private static func extractHrefAttribute(from attributes: String) -> String? {
        let range = NSRange(attributes.startIndex..<attributes.endIndex, in: attributes)
        guard let match = hrefAttrRegex.firstMatch(in: attributes, options: [], range: range) else {
            return nil
        }
        for group in 1...3 {
            if let r = Range(match.range(at: group), in: attributes) {
                return String(attributes[r])
            }
        }
        return nil
    }

    private static func extractPlainTextLinks(from text: String) -> [RawOccurrence] {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = bareUrlRegex.matches(in: text, options: [], range: range)
        var results: [RawOccurrence] = []
        results.reserveCapacity(matches.count)

        for match in matches {
            guard let r = Range(match.range, in: text) else { continue }
            let trimmed = trimTrailingUrlPunctuation(String(text[r]))
            guard isHttpScheme(trimmed) else { continue }
            results.append(RawOccurrence(rawUrl: trimmed, anchorText: nil, fromHtml: false))
        }
        return results
    }

    private static func trimTrailingUrlPunctuation(_ candidate: String) -> String {
        var result = candidate
        let alwaysTrim: Set<Character> = [".", ",", ";", ":", "!", "?", "'", "\"", ">"]
        while let last = result.last {
            if alwaysTrim.contains(last) {
                result.removeLast()
            } else if last == ")" {
                let openCount = result.filter { $0 == "(" }.count
                let closeCount = result.filter { $0 == ")" }.count
                if closeCount > openCount {
                    result.removeLast()
                } else {
                    break
                }
            } else if last == "]" {
                let openCount = result.filter { $0 == "[" }.count
                let closeCount = result.filter { $0 == "]" }.count
                if closeCount > openCount {
                    result.removeLast()
                } else {
                    break
                }
            } else {
                break
            }
        }
        return result
    }

    // MARK: - Evaluation & Risk Classification

    private struct EvaluatedOccurrence {
        let rawUrl: String
        let cleanUrl: String
        let anchorText: String
        let anchorIsFallback: Bool
        let targetHost: String
        let displayHost: String?
        let strippedParams: [String]
        let riskLevel: OutboundLinkRiskLevel
        let riskReasons: [OutboundLinkRiskReason]
    }

    private static func evaluateOccurrence(
        _ occurrence: RawOccurrence,
        securityMismatches: [MismatchedLink]
    ) -> EvaluatedOccurrence? {
        guard let components = URLComponents(string: occurrence.rawUrl),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let rawAsciiHost = components.host, !rawAsciiHost.isEmpty else {
            return nil
        }

        let urlObj = URL(string: occurrence.rawUrl)
        let decodedHost = urlObj?.host(percentEncoded: false)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetHost = ((decodedHost?.isEmpty == false ? decodedHost : rawAsciiHost) ?? rawAsciiHost).lowercased()
        let asciiHost = rawAsciiHost.lowercased()

        let cleaned = cleanUrl(occurrence.rawUrl)
        let anchorIsFallback = occurrence.anchorText == nil
        let anchorText = occurrence.anchorText ?? targetHost

        var reasons: [OutboundLinkRiskReason] = []
        var displayHost: String? = nil

        // 1. Userinfo spoofing (e.g. https://www.paypal.com@evil.com)
        if let user = components.user, !user.isEmpty {
            reasons.append(.mismatchedDisplayHost)
            displayHost = user.lowercased()
        }

        // 2. Anchor text host mismatch
        if occurrence.fromHtml,
           let extractedAnchorHost = extractDisplayHost(fromAnchorText: anchorText),
           stripWwwPrefix(extractedAnchorHost) != stripWwwPrefix(targetHost)
            && stripWwwPrefix(extractedAnchorHost) != stripWwwPrefix(asciiHost) {
            if !reasons.contains(.mismatchedDisplayHost) {
                reasons.append(.mismatchedDisplayHost)
            }
            displayHost = displayHost ?? extractedAnchorHost
        }

        // 3. Backend-provided security mismatches
        let rawKey = normalizedRawUrlKey(occurrence.rawUrl)
        let cleanKey = normalizedRawUrlKey(cleaned.cleanUrl)
        let targetHostPath = normalizedHostAndPath(from: components)
        for mismatch in securityMismatches {
            let unescapedHref = decodeHtmlEntities(mismatch.href).trimmingCharacters(in: .whitespacesAndNewlines)
            let mismatchKey = normalizedRawUrlKey(unescapedHref)
            let mismatchHostPath = URLComponents(string: unescapedHref).map { normalizedHostAndPath(from: $0) }
            if mismatchKey == rawKey
                || mismatchKey == cleanKey
                || (mismatchHostPath != nil && mismatchHostPath == targetHostPath) {
                if !reasons.contains(.mismatchedDisplayHost) {
                    reasons.append(.mismatchedDisplayHost)
                }
                if displayHost == nil, !mismatch.displayHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    displayHost = mismatch.displayHost.lowercased()
                }
                break
            }
        }

        // 4. Punycode / homograph host
        if SuspiciousLinkInterceptor.isPunycodeOrHomographHost(targetHost)
            || SuspiciousLinkInterceptor.isPunycodeOrHomographHost(asciiHost) {
            reasons.append(.punycodeHost)
        }

        // 5. Known URL shortener
        if shortenerHosts.contains(targetHost) || shortenerHosts.contains(stripWwwPrefix(targetHost)) {
            reasons.append(.urlShortener)
        }

        // 6. Plaintext HTTP (excluding localhost)
        if scheme == "http" && !isLocalhostHost(targetHost) {
            reasons.append(.insecureHttp)
        }

        let riskLevel: OutboundLinkRiskLevel
        if reasons.contains(.mismatchedDisplayHost) || reasons.contains(.punycodeHost) {
            riskLevel = .high
        } else if reasons.contains(.urlShortener) || reasons.contains(.insecureHttp) {
            riskLevel = .caution
        } else {
            riskLevel = .clean
        }

        return EvaluatedOccurrence(
            rawUrl: occurrence.rawUrl,
            cleanUrl: cleaned.cleanUrl,
            anchorText: anchorText,
            anchorIsFallback: anchorIsFallback,
            targetHost: targetHost,
            displayHost: displayHost,
            strippedParams: cleaned.strippedParams,
            riskLevel: riskLevel,
            riskReasons: reasons
        )
    }

    private static func isTrackingParameter(_ name: String) -> Bool {
        let lower = name.lowercased()
        if lower.hasPrefix("utm_") {
            return true
        }
        return exactTrackingParams.contains(lower)
    }

    private static func isHttpScheme(_ urlString: String) -> Bool {
        let lower = urlString.lowercased()
        return lower.hasPrefix("http://") || lower.hasPrefix("https://")
    }

    private static func isLocalhostHost(_ host: String) -> Bool {
        let lower = host.lowercased()
        return lower == "localhost"
            || lower == "127.0.0.1"
            || lower == "::1"
            || lower == "[::1]"
            || lower.hasSuffix(".localhost")
    }

    private static func stripWwwPrefix(_ host: String) -> String {
        let lower = host.lowercased()
        return lower.hasPrefix("www.") ? String(lower.dropFirst(4)) : lower
    }

    private static func extractDisplayHost(fromAnchorText anchor: String) -> String? {
        let trimmed = anchor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else {
            return nil
        }

        if isHttpScheme(trimmed) {
            return URLComponents(string: trimmed)?.host?.lowercased()
        }

        // Bare domain or domain/path without scheme (e.g., "www.paypal.com/verify")
        let hostAndPort = trimmed.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? trimmed
        let hostPart = hostAndPort.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? hostAndPort
        let lowerHost = hostPart.lowercased()
        let labels = lowerHost.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2,
              labels.allSatisfy({ !$0.isEmpty && $0.allSatisfy { ch in ch.isLetter || ch.isNumber || ch == "-" } }),
              let tld = labels.last.map(String.init),
              tld.count >= 2,
              tld.allSatisfy({ $0.isLetter }) else {
            return nil
        }

        if !trimmed.contains("/"), ignoredFileExtensions.contains(tld) {
            return nil
        }

        return lowerHost
    }

    private static func normalizedRawUrlKey(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed) else {
            return trimmed.lowercased()
        }
        components.scheme = components.scheme?.lowercased()
        components.host = components.host?.lowercased()
        if components.path == "/" {
            components.path = ""
        } else if components.path.count > 1 && components.path.hasSuffix("/") {
            components.path = String(components.path.dropLast())
        }
        return components.string ?? trimmed.lowercased()
    }

    private static func normalizedHostAndPath(from components: URLComponents) -> String {
        let host = (components.host ?? "").lowercased()
        var path = components.path
        while path.count > 1 && path.hasSuffix("/") {
            path.removeLast()
        }
        if path == "/" {
            path = ""
        }
        return "\(host)\(path)"
    }

    private static func collapseWhitespace(_ text: String) -> String {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return whitespaceCollapseRegex
            .stringByReplacingMatches(in: text, options: [], range: range, withTemplate: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeHtmlEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = text
        for (entity, replacement) in namedEntities {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }
        let matches = numericEntityRegex.matches(
            in: result,
            options: [],
            range: NSRange(result.startIndex..<result.endIndex, in: result)
        )
        for match in matches.reversed() {
            guard let fullRange = Range(match.range, in: result) else { continue }
            var codePoint: UInt32?
            if let hexRange = Range(match.range(at: 1), in: result) {
                codePoint = UInt32(result[hexRange], radix: 16)
            } else if let decRange = Range(match.range(at: 2), in: result) {
                codePoint = UInt32(result[decRange], radix: 10)
            }
            if let cp = codePoint, let scalar = UnicodeScalar(cp) {
                result.replaceSubrange(fullRange, with: String(scalar))
            }
        }
        return result
    }
}

/// Curated `--demo` HTML body so promotional/newsletter demo messages showcase
/// tracking parameter stripping, shortener caution, and clean-copy export without
/// modifying daemon fixture files.
public enum MessageLinkInspectorDemoData: Sendable {
    public static func demoHtmlBody(for messageId: String, localeCode: String) -> String? {
        guard messageId == "gmail:INBOX:105" else { return nil }
        let isZh = localeCode.lowercased().hasPrefix("zh")
        return isZh ? promoZhHtml : promoEnHtml
    }

    private static let promoEnHtml = """
    <div style="font-family:-apple-system,sans-serif;max-width:580px;line-height:1.68">
      <h2>Flash Sale — 35% OFF Minimalist Desk Accessories</h2>
      <p>Upgrade your studio setup with machined aluminum trays, wool desk mats, and magnetic cable bars. Use promo code <strong>DESK35</strong> before midnight for complimentary shipping.</p>
      <p>
        <a href="https://ateliergoods.io/collections/desk?currency=USD&amp;utm_source=newsletter&amp;utm_campaign=desk35&amp;fbclid=IwAR0demo123">Shop Desk Collection</a>
        &nbsp;·&nbsp;
        <a href="https://bit.ly/desk35-lookbook?mc_eid=demo99">View Lookbook (Short Link)</a>
      </p>
      <p style="font-size:13px;opacity:0.8">
        Check real-time stock on our <a href="http://legacy-status.ateliergoods.io/inventory">legacy inventory mirror</a>, or <a href="https://ateliergoods.io/unsubscribe?campaign=desk35&amp;utm_medium=email">manage email preferences</a>.
      </p>
    </div>
    """

    private static let promoZhHtml = """
    <div style="font-family:-apple-system,'PingFang SC',sans-serif;max-width:580px;line-height:1.72">
      <h2>闪购特惠 — 极简桌面好物全场 65 折</h2>
      <p>CNC 阳极氧化铝合金托盘、美利奴羊毛桌垫与磁吸理线槽限时立减 35%，结账输入优惠码 <strong>DESK35</strong> 享顺丰包邮。</p>
      <p>
        <a href="https://ateliergoods.io/collections/desk?currency=CNY&amp;utm_source=newsletter&amp;utm_campaign=desk35&amp;fbclid=IwAR0demo123">前往桌面好物专场</a>
        &nbsp;·&nbsp;
        <a href="https://bit.ly/desk35-lookbook?mc_eid=demo99">查看搭配画册（短链）</a>
      </p>
      <p style="font-size:13px;opacity:0.8">
        可在 <a href="http://legacy-status.ateliergoods.io/inventory">旧版库存状态页</a> 查看实时库存，或 <a href="https://ateliergoods.io/unsubscribe?campaign=desk35&amp;utm_medium=email">管理订阅偏好</a>。
      </p>
    </div>
    """
}
