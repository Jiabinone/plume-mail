import Foundation
import PlumeModels

/// Pure-Swift deterministic pre-send outbound link risk classifier, AI JSON prompt/parser,
/// multilingual Reference Links & Access Guide synthesizer, and undo-safe body rewriter.
public enum ComposeLinkAiEngine: Sendable {
    private static var guideMarkerHeadings: [String] {
        TranslationTargetLanguage.allCases.flatMap { lang in
            let h = ComposeLinkAiL10n.guideHeading(for: lang)
            return ["## \(h)", "\(h):", "\(h)：", "\(h) :"]
        }
    }

    private static let secretParamKeys: Set<String> = [
        "token", "access_token", "refresh_token", "id_token", "auth", "auth_token",
        "key", "api_key", "apikey", "secret", "client_secret", "private_key",
        "sig", "signature", "password", "passwd", "pwd", "session", "session_id",
        "sid", "jwt", "bearer", "credential", "x-amz-signature", "x-amz-security-token",
    ]

    private static let shortenerHosts: Set<String> = [
        "bit.ly", "tinyurl.com", "t.co", "goo.gl", "ow.ly", "rb.gy",
        "is.gd", "buff.ly", "cutt.ly", "shorturl.at", "rebrand.ly", "lnkd.in",
    ]

    private static let accessWallPlatforms: [(suffix: String, name: String)] = [
        ("docs.google.com", "Google Docs"),
        ("drive.google.com", "Google Drive"),
        ("sheets.google.com", "Google Sheets"),
        ("slides.google.com", "Google Slides"),
        ("notion.so", "Notion"),
        ("notion.site", "Notion"),
        ("figma.com", "Figma"),
        ("atlassian.net", "Atlassian / Confluence / Jira"),
        ("linear.app", "Linear"),
        ("github.com", "GitHub"),
        ("gitlab.com", "GitLab"),
        ("sharepoint.com", "SharePoint"),
        ("dropbox.com", "Dropbox"),
        ("airtable.com", "Airtable"),
        ("miro.com", "Miro"),
    ]

    private static let internalHostPrefixes = [
        "staging.", "internal.", "dev.", "preprod.", "uat.", "sandbox.", "intranet.",
    ]

    private static let internalHostSuffixes = [
        ".local", ".internal", ".corp", ".lan", ".intranet", ".home.arpa",
    ]

    // MARK: - URL Extraction & Audience Classification

    /// Extracts deduplicated HTTP/HTTPS URLs from the draft body in order of appearance.
    public static func extractAllUrls(in body: String) -> [String] {
        var seen: Set<String> = []
        var urls: [String] = []
        for occ in OutboundLinkSanitizerEngine.extractOccurrences(in: body) {
            if seen.insert(occ.rawUrl).inserted {
                urls.append(occ.rawUrl)
            }
        }
        return urls
    }

    /// Returns `true` when at least one recipient belongs to a domain outside `senderDomain`,
    /// or when `senderDomain` is a consumer freemail / unspecified domain and recipients exist.
    public static func hasExternalRecipients(
        recipients: [String],
        senderDomain: String?
    ) -> Bool {
        let recipientDomains = recipients.compactMap { ComposeIdentityMatcher.extractDomain(from: $0) }
        guard !recipientDomains.isEmpty else { return false }

        let normalizedSender = senderDomain?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard let sender = normalizedSender,
              !sender.isEmpty,
              !ComposeIdentityMatcher.isFreemailDomain(sender) else {
            return true
        }
        return recipientDomains.contains { $0 != sender }
    }

    // MARK: - Deterministic Pre-Send Link Audit

    public static func buildDeterministicReport(
        subject: String,
        body: String,
        recipients: [String],
        senderDomain: String?,
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeLinkAiGuideTone = .clientFriendly,
        localeCode: String,
        glossaryAppliedCount: Int = 0
    ) -> ComposeLinkAiAuditReport {
        let occurrences = OutboundLinkSanitizerEngine.extractOccurrences(in: body)
        let isExternal = hasExternalRecipients(recipients: recipients, senderDomain: senderDomain)
        let isZhUi = AppLanguage.from(code: localeCode) == .zhHans

        var order: [String] = []
        var grouped: [String: (occ: OutboundLinkSanitizerEngine.UrlOccurrence, count: Int)] = [:]
        for occ in occurrences {
            if var existing = grouped[occ.rawUrl] {
                existing.count += 1
                grouped[occ.rawUrl] = existing
            } else {
                order.append(occ.rawUrl)
                grouped[occ.rawUrl] = (occ, 1)
            }
        }

        let items: [ComposeLinkAiItemAssessment] = order.compactMap { rawUrl in
            guard let entry = grouped[rawUrl] else { return nil }
            return assessOccurrence(
                entry.occ,
                occurrenceCount: entry.count,
                isExternalAudience: isExternal,
                isZhUi: isZhUi,
                targetLanguage: targetLanguage
            )
        }

        let verdict: ComposeLinkAiVerdict = if items.contains(where: { $0.hasBlockingHazard }) {
            .block
        } else if items.contains(where: { !$0.hazards.isEmpty }) {
            .caution
        } else {
            .ready
        }

        let guideTexts = buildGuideTexts(for: items, targetLanguage: targetLanguage, tone: tone)
        let uiLang: TranslationTargetLanguage = isZhUi ? .zhHans : .en
        let backTranslation: String = if targetLanguage == uiLang {
            guideTexts.markdown
        } else {
            buildGuideTexts(for: items, targetLanguage: uiLang, tone: tone).markdown
        }

        let (summary, secondarySummary) = ComposeLinkAiL10n.auditSummaries(
            verdict: verdict,
            itemCount: items.count,
            blockCount: items.filter(\.hasBlockingHazard).count,
            wallCount: items.filter { $0.hazards.contains(.externalAccessWall) }.count,
            trackedCount: items.filter(\.hasTrackingDiff).count,
            isExternal: isExternal,
            subject: subject,
            isZhUi: isZhUi
        )

        return ComposeLinkAiAuditReport(
            verdict: verdict,
            summary: summary,
            secondarySummary: secondarySummary,
            items: items,
            suggestedGuideMarkdown: guideTexts.markdown,
            suggestedGuidePlainText: guideTexts.plainText,
            backTranslation: backTranslation,
            source: .localFallback,
            targetLanguage: targetLanguage,
            tone: tone,
            hasExternalRecipients: isExternal,
            glossaryAppliedCount: glossaryAppliedCount,
            isFromCache: false
        )
    }

    private static func assessOccurrence(
        _ occ: OutboundLinkSanitizerEngine.UrlOccurrence,
        occurrenceCount: Int,
        isExternalAudience: Bool,
        isZhUi: Bool,
        targetLanguage: TranslationTargetLanguage
    ) -> ComposeLinkAiItemAssessment {
        let host = occ.host.lowercased()
        let secretParams = detectSecretQueryParams(in: occ.rawUrl)
        let platformName = detectAccessWallPlatform(host: host)

        var hazards: [ComposeLinkHazardKind] = []
        if isInternalOrStagingHost(host) { hazards.append(.internalOrStaging) }
        if !secretParams.isEmpty { hazards.append(.secretQueryParam) }
        if isExternalAudience && platformName != nil { hazards.append(.externalAccessWall) }
        if isShortenerHost(host) { hazards.append(.urlShortener) }
        if occ.risks.contains(.insecureHttp) { hazards.append(.insecureHttp) }
        if occ.risks.contains(.punycodeHost) { hazards.append(.punycodeHost) }
        if occ.risks.contains(.trackingParams) { hazards.append(.trackingNoise) }

        let severity: ComposeLinkAiSeverity = hazards
            .map(\.defaultSeverity)
            .min() ?? .low

        let label = defaultDisplayLabel(for: occ.rawUrl, host: host, platformName: platformName, language: targetLanguage)
        let accessNote = ComposeLinkAiL10n.guideAccessNote(
            hazards: hazards,
            platformName: platformName,
            language: isZhUi ? .zhHans : .en
        )
        let recommendation = ComposeLinkAiL10n.defaultRecommendation(
            hazards: hazards,
            secretParams: secretParams,
            platformName: platformName,
            strippedCount: occ.strippedParams.count,
            isZhUi: isZhUi
        )

        return ComposeLinkAiItemAssessment(
            id: occ.rawUrl,
            rawUrl: occ.rawUrl,
            cleanUrl: occ.cleanUrl,
            host: occ.host,
            hazards: hazards,
            severity: severity,
            strippedParams: occ.strippedParams,
            secretParamNames: secretParams,
            platformName: platformName,
            displayLabel: label,
            accessNote: accessNote,
            recommendation: recommendation,
            occurrenceCount: occurrenceCount
        )
    }

    // MARK: - Hazard Classifiers

    public static func isInternalOrStagingHost(_ rawHost: String) -> Bool {
        let host = rawHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !host.isEmpty else { return false }
        if host == "localhost" || host == "127.0.0.1" || host == "0.0.0.0" || host == "::1" || host == "[::1]" {
            return true
        }
        if internalHostSuffixes.contains(where: { host.hasSuffix($0) }) {
            return true
        }
        if internalHostPrefixes.contains(where: { host.hasPrefix($0) })
            || host.contains(".staging.")
            || host.contains("-staging.")
            || host.contains(".internal.") {
            return true
        }
        return isPrivateRFC1918IPv4(host)
    }

    private static func isPrivateRFC1918IPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4, parts.allSatisfy({ (0...255).contains($0) }) else {
            return false
        }
        if parts[0] == 10 { return true }
        if parts[0] == 192 && parts[1] == 168 { return true }
        if parts[0] == 172 && (16...31).contains(parts[1]) { return true }
        return false
    }

    public static func detectSecretQueryParams(in rawUrl: String) -> [String] {
        guard let components = URLComponents(string: rawUrl),
              let items = components.queryItems, !items.isEmpty else {
            return []
        }
        var found: [String] = []
        for item in items {
            let key = item.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty else { continue }
            let isSecret = secretParamKeys.contains(key)
                || key.hasSuffix("_token")
                || key.hasSuffix("_secret")
                || key.hasSuffix("_key")
                || key.hasPrefix("auth_")
            if isSecret, !found.contains(where: { $0.lowercased() == key }) {
                found.append(item.name)
            }
        }
        return found
    }

    public static func detectAccessWallPlatform(host: String) -> String? {
        let lower = host.lowercased()
        for entry in accessWallPlatforms {
            if lower == entry.suffix || lower.hasSuffix("." + entry.suffix) {
                return entry.name
            }
        }
        if lower.hasPrefix("confluence.") || lower.hasPrefix("jira.") {
            return "Atlassian / Confluence / Jira"
        }
        return nil
    }

    public static func isShortenerHost(_ host: String) -> Bool {
        let lower = host.lowercased()
        let bare = lower.hasPrefix("www.") ? String(lower.dropFirst(4)) : lower
        return shortenerHosts.contains(bare)
    }

    /// Strips sensitive auth/secret parameters in addition to tracking params for safe preview/copy.
    public static func stripSecretAndTrackingParams(from rawUrl: String) -> String {
        let baseClean = MessageLinkInspectorEngine.cleanUrl(rawUrl).cleanUrl
        guard var components = URLComponents(string: baseClean),
              let items = components.queryItems, !items.isEmpty else {
            return baseClean
        }
        let secretSet = Set(detectSecretQueryParams(in: baseClean).map { $0.lowercased() })
        guard !secretSet.isEmpty else { return baseClean }
        let remaining = items.filter { !secretSet.contains($0.name.lowercased()) }
        components.queryItems = remaining.isEmpty ? nil : remaining
        return components.string ?? baseClean
    }

    // MARK: - Multilingual Reference Guide Generator

    public static func buildGuideTexts(
        for items: [ComposeLinkAiItemAssessment],
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeLinkAiGuideTone
    ) -> (markdown: String, plainText: String) {
        let safeItems = items.filter(\.isSafeForRecipientGuide)
        let heading = ComposeLinkAiL10n.guideHeading(for: targetLanguage)
        let intro = safeItems.isEmpty ? "" : ComposeLinkAiL10n.guideIntro(for: targetLanguage, tone: tone)

        guard !safeItems.isEmpty else {
            let emptyNote = ComposeLinkAiL10n.guideNoSafeLinksNote(for: targetLanguage)
            return (
                markdown: "## \(heading)\n\n\(emptyNote)",
                plainText: "\(heading):\n\(emptyNote)"
            )
        }

        var mdLines: [String] = ["## \(heading)", "", intro, ""]
        var plainLines: [String] = ["\(heading):", intro, ""]

        for (idx, item) in safeItems.enumerated() {
            let label = item.displayLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            let effectiveLabel = label.isEmpty ? item.host : label
            let note = ComposeLinkAiL10n.guideAccessNote(
                hazards: item.hazards,
                platformName: item.platformName,
                language: targetLanguage
            )
            let url = item.cleanUrl
            mdLines.append("\(idx + 1). [\(effectiveLabel)](\(url)) — \(note)")
            plainLines.append("\(idx + 1). \(effectiveLabel): \(url) (\(note))")
        }

        return (mdLines.joined(separator: "\n"), plainLines.joined(separator: "\n"))
    }

    // MARK: - Live AI Prompt & Response Parser

    public static func buildAuditPrompt(
        subject: String,
        body: String,
        recipients: [String],
        senderDomain: String?,
        baseline: ComposeLinkAiAuditReport,
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeLinkAiGuideTone,
        glossaryEntries: [TranslationGlossaryEntry],
        localeCode: String
    ) -> (system: String, user: String) {
        let uiLang = AppLanguage.from(code: localeCode) == .zhHans ? "Simplified Chinese (zh-Hans)" : "English"
        let glossarySection: String = if glossaryEntries.isEmpty {
            "None"
        } else {
            glossaryEntries.map { entry in
                entry.preserveOriginal
                    ? "- Keep verbatim: \(entry.source)"
                    : "- \(entry.source) -> \(entry.target)"
            }.joined(separator: "\n")
        }

        let itemsJson = baseline.items.map { item in
            """
            {"raw_url": "\(escapeJson(item.rawUrl))", "clean_url": "\(escapeJson(item.cleanUrl))", "host": "\(escapeJson(item.host))", "hazards": [\(item.hazards.map { "\"\($0.rawValue)\"" }.joined(separator: ","))], "platform": "\(escapeJson(item.platformName ?? ""))"}
            """
        }.joined(separator: ",\n  ")

        let system = """
        You are Plume Mail's Outbound Link Pre-Send Auditor & Bilingual Guide Architect.
        Analyze outbound URLs in an email draft for internal/staging leaks, secret query params, external SaaS access walls (Google Docs/Notion/Figma/Confluence/Jira/GitHub), URL shorteners, and tracking parameters.
        Output ONLY a single valid JSON object (no markdown fences, no commentary).
        Never invent URLs not present in the draft. Never include internal/staging or secret-token URLs inside guide_markdown or guide_plain.
        """

        let user = """
        UI Language (for summary & recommendations): \(uiLang)
        Recipient Target Language (for display_label, access_note, guide_markdown, guide_plain): \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode))
        Guide Tone: \(tone.rawValue)
        External Recipients Present: \(baseline.hasExternalRecipients)
        Sender Domain: \(senderDomain ?? "unknown")
        Recipients: \(recipients.isEmpty ? "unspecified" : recipients.joined(separator: ", "))
        Glossary Constraints:
        \(glossarySection)

        Email Subject: \(subject)
        Email Body Excerpt:
        \(String(body.prefix(2400)))

        Deterministic URL Baseline:
        [\(itemsJson)]

        Return strict JSON matching this schema:
        {
          "verdict": "ready" | "caution" | "block",
          "summary": "1 concise sentence in UI Language summarizing overall link risk",
          "secondary_summary": "1 concise sentence in UI Language on recipient access readiness",
          "items": [
            {
              "raw_url": "exact raw_url from baseline",
              "display_label": "clean localized link title in Recipient Target Language",
              "access_note": "concise access guidance in Recipient Target Language (e.g., Public link / Request-free view-only / Shortener warning)",
              "recommendation": "actionable pre-send fix in UI Language"
            }
          ],
          "guide_markdown": "Clean Markdown Reference Links & Access Guide section in Recipient Target Language excluding internal/secret links",
          "guide_plain": "Clean plain-text Reference Links & Access Guide section in Recipient Target Language excluding internal/secret links"
        }
        """
        return (system, user)
    }

    public static func parseAuditResponse(
        rawText: String,
        fallback: ComposeLinkAiAuditReport
    ) -> ComposeLinkAiAuditReport {
        guard let jsonString = extractJsonObjectString(from: rawText),
              let data = jsonString.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(AiAuditJsonPayload.self, from: data) else {
            return fallback
        }

        let aiItemsByUrl = Dictionary(
            uniqueKeysWithValues: (decoded.items ?? []).compactMap { item -> (String, AiAuditJsonItem)? in
                let key = item.rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
                return key.isEmpty ? nil : (key, item)
            }
        )

        let mergedItems = fallback.items.map { item -> ComposeLinkAiItemAssessment in
            guard let aiItem = aiItemsByUrl[item.rawUrl] else { return item }
            var copy = item
            let label = aiItem.displayLabel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let note = aiItem.accessNote?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let rec = aiItem.recommendation?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !label.isEmpty { copy.displayLabel = label }
            if !note.isEmpty { copy.accessNote = note }
            if !rec.isEmpty { copy.recommendation = rec }
            return copy
        }

        // Preserve deterministic blocking verdict so AI can never downgrade a detected secret/internal leak.
        let parsedVerdict = ComposeLinkAiVerdict(rawValue: decoded.verdict ?? "") ?? fallback.verdict
        let finalVerdict: ComposeLinkAiVerdict = if fallback.verdict == .block {
            .block
        } else if fallback.verdict == .caution && parsedVerdict == .ready {
            .caution
        } else {
            parsedVerdict
        }

        let summary = decoded.summary?.trimmingCharacters(in: .whitespacesAndNewlines)
        let secondary = decoded.secondarySummary?.trimmingCharacters(in: .whitespacesAndNewlines)
        let md = decoded.guideMarkdown?.trimmingCharacters(in: .whitespacesAndNewlines)
        let plain = decoded.guidePlain?.trimmingCharacters(in: .whitespacesAndNewlines)

        return ComposeLinkAiAuditReport(
            verdict: finalVerdict,
            summary: (summary?.isEmpty == false) ? summary! : fallback.summary,
            secondarySummary: (secondary?.isEmpty == false) ? secondary! : fallback.secondarySummary,
            items: mergedItems,
            suggestedGuideMarkdown: (md?.isEmpty == false) ? md! : fallback.suggestedGuideMarkdown,
            suggestedGuidePlainText: (plain?.isEmpty == false) ? plain! : fallback.suggestedGuidePlainText,
            backTranslation: fallback.backTranslation,
            source: .ai,
            targetLanguage: fallback.targetLanguage,
            tone: fallback.tone,
            hasExternalRecipients: fallback.hasExternalRecipients,
            glossaryAppliedCount: fallback.glossaryAppliedCount,
            isFromCache: false
        )
    }

    // MARK: - Body Insertion & Link Mutation Helpers

    public static func buildGuideInsertionBody(
        originalBody: String,
        cleanLinks: Bool,
        guideBlock: String?,
        useMarkdown: Bool,
        signature: String? = nil
    ) -> (body: String, cleanedLinks: Int, removedParams: Int) {
        let split = ComposeSignatureHelper.splitBodyAndSignature(originalBody, signature: signature)
        var editable = split.editableBody
        var cleanedLinks = 0
        var removedParams = 0

        if cleanLinks {
            let sanitized = OutboundLinkSanitizerEngine.sanitizeAll(in: editable)
            editable = sanitized.body
            cleanedLinks = sanitized.replacedCount
            removedParams = sanitized.removedParams
        }

        if let rawGuide = guideBlock?.trimmingCharacters(in: .whitespacesAndNewlines), !rawGuide.isEmpty {
            let normalizedGuide = useMarkdown ? rawGuide : rawGuide
            editable = stripExistingGuideSection(in: editable)
            while editable.hasSuffix("\n") { editable.removeLast() }
            if editable.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                editable = normalizedGuide
            } else {
                editable += "\n\n" + normalizedGuide
            }
        }

        let rejoined = ComposeSignatureHelper.rejoin(
            editableBody: editable,
            trailingSignatureBlock: split.trailingSignatureBlock
        )
        return (rejoined, cleanedLinks, removedParams)
    }

    public static func removeLinkOccurrences(
        _ rawUrl: String,
        in body: String
    ) -> (body: String, removedCount: Int) {
        guard !rawUrl.isEmpty else { return (body, 0) }
        let matching = OutboundLinkSanitizerEngine.extractOccurrences(in: body).filter { $0.rawUrl == rawUrl }
        guard !matching.isEmpty else { return (body, 0) }

        var updated = body
        for occ in matching.reversed() {
            updated.replaceSubrange(occ.range, with: "")
        }
        updated = updated.replacingOccurrences(of: "  ", with: " ")
        return (updated, matching.count)
    }

    public static func replaceLinkOccurrences(
        _ rawUrl: String,
        with replacement: String,
        in body: String
    ) -> (body: String, replacedCount: Int) {
        OutboundLinkSanitizerEngine.sanitizeSingle(rawUrl: rawUrl, cleanUrl: replacement, in: body)
    }

    // MARK: - Cache & Demo Helpers

    public static func cacheKey(
        subject: String,
        body: String,
        recipients: [String],
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeLinkAiGuideTone,
        glossaryFingerprint: String,
        localeCode: String
    ) -> String {
        let payload = [
            subject,
            body,
            recipients.sorted().joined(separator: ","),
            targetLanguage.rawValue,
            tone.rawValue,
            glossaryFingerprint,
            localeCode,
        ].joined(separator: "|")
        return "compose_link_ai_v1_\(fnv1a64Hex(payload))"
    }

    public static func encodeCacheEnvelope(_ report: ComposeLinkAiAuditReport) -> String? {
        let envelope = ComposeLinkAiCacheEnvelope(report: report)
        guard let data = try? JSONEncoder().encode(envelope) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCacheEnvelope(from json: String, now: Date = Date()) -> ComposeLinkAiAuditReport? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(ComposeLinkAiCacheEnvelope.self, from: data),
              !envelope.isExpired(now: now),
              envelope.report.source == .ai else {
            return nil
        }
        var copy = envelope.report
        copy.isFromCache = true
        return copy
    }

    /// Rich multilingual demo draft showcasing UTM tracking noise, a Google Docs external access wall,
    /// and a staging URL carrying a sensitive token parameter.
    public static func demoSampleDraftBody(localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh {
            return """
            Alex 你好，

            附上 Q4 合作伙伴方案对齐所需的参考链接：
            1. 对外发布说明：https://docs.acme-partner.com/releases/q4?utm_source=newsletter&utm_medium=email&fbclid=IwAR2Demo
            2. 合作评审纪要：https://docs.google.com/document/d/1Q4PartnerSyncMemo/edit?usp=sharing
            3. 预发环境预览：http://staging.acme-internal.local/preview?token=demo_secret_89a7bc&utm_campaign=q4_launch

            如有访问权限问题请随时告诉我。

            祝好，
            Jiabin
            """
        }
        return """
        Hi Alex,

        Here are the reference links for our Q4 partner rollout sync:
        1. Public release notes: https://docs.acme-partner.com/releases/q4?utm_source=newsletter&utm_medium=email&fbclid=IwAR2Demo
        2. Partner review memo: https://docs.google.com/document/d/1Q4PartnerSyncMemo/edit?usp=sharing
        3. Staging preview build: http://staging.acme-internal.local/preview?token=demo_secret_89a7bc&utm_campaign=q4_launch

        Please let me know if you run into any access permissions.

        Best regards,
        Jiabin
        """
    }

    // MARK: - Private Formatting & JSON Helpers

    private struct AiAuditJsonPayload: Decodable {
        let verdict: String?
        let summary: String?
        let secondarySummary: String?
        let items: [AiAuditJsonItem]?
        let guideMarkdown: String?
        let guidePlain: String?

        enum CodingKeys: String, CodingKey {
            case verdict, summary, items
            case secondarySummary = "secondary_summary"
            case guideMarkdown = "guide_markdown"
            case guidePlain = "guide_plain"
        }
    }

    private struct AiAuditJsonItem: Decodable {
        let rawUrl: String
        let displayLabel: String?
        let accessNote: String?
        let recommendation: String?

        enum CodingKeys: String, CodingKey {
            case rawUrl = "raw_url"
            case displayLabel = "display_label"
            case accessNote = "access_note"
            case recommendation
        }
    }

    private static func defaultDisplayLabel(
        for rawUrl: String,
        host: String,
        platformName: String?,
        language: TranslationTargetLanguage
    ) -> String {
        if let platformName {
            return "\(platformName) Document"
        }
        let cleanHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        if let path = URLComponents(string: rawUrl)?.path,
           let lastSegment = path.split(separator: "/").last,
           !lastSegment.isEmpty,
           lastSegment.count <= 32 {
            let readable = lastSegment
                .replacingOccurrences(of: "-", with: " ")
                .replacingOccurrences(of: "_", with: " ")
            return "\(cleanHost) · \(readable)"
        }
        return language == .zhHans ? "\(cleanHost) 参考链接" : cleanHost
    }

    private static func stripExistingGuideSection(in body: String) -> String {
        for heading in guideMarkerHeadings {
            if let range = body.range(of: heading) {
                return String(body[..<range.lowerBound])
            }
        }
        return body
    }

    private static func extractJsonObjectString(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let thinkEnd = text.range(of: "</think>") {
            text = String(text[thinkEnd.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: nl)...])
            }
            if let closing = text.range(of: "```", options: .backwards) {
                text = String(text[..<closing.lowerBound])
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = text.firstIndex(of: "{") else { return nil }
        var depth = 0
        var inString = false
        var escaped = false
        var idx = start
        while idx < text.endIndex {
            let ch = text[idx]
            if escaped {
                escaped = false
            } else if ch == "\\" && inString {
                escaped = true
            } else if ch == "\"" {
                inString.toggle()
            } else if !inString {
                if ch == "{" { depth += 1 }
                else if ch == "}" {
                    depth -= 1
                    if depth == 0 {
                        return String(text[start...idx])
                    }
                }
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    private static func escapeJson(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    private static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x100000001b3
        }
        return String(format: "%016llx", hash)
    }
}
