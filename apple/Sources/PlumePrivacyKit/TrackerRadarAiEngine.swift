import Foundation
import PlumeModels

/// Pure, deterministic forensic auditor, prompt & digest builder, resilient JSON parser,
/// SQLite KV cache codec, Evidence Fact Guard, and offline `--demo` / 7-language opt-out engine.
public enum TrackerRadarAiEngine: Sendable {
    public static let maxDigestHosts = 16
    public static let maxDigestVendors = 10

    // MARK: - FNV-1a Hashing & SQLite Cache Keys

    public static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        let prime: UInt64 = 0x100000001b3
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* prime
        }
        return hash
    }

    public static func reportFingerprint(report: TrackerRadarReport) -> String {
        var lines: [String] = [
            "meta|\(report.totalTrackersBlocked)|\(report.messagesScanned)|\(report.messagesWithTrackers)|\(report.grade.rawValue)"
        ]
        for host in report.hosts.prefix(maxDigestHosts) {
            let policyRaw = host.currentPolicyLevel?.rawValue ?? "none"
            lines.append("h|\(host.host)|\(host.vendorName)|\(host.category.rawValue)|\(host.risk.rawValue)|\(host.blockedCount)|\(host.messageCount)|\(policyRaw)")
        }
        for vendor in report.vendorRollups.prefix(maxDigestVendors) {
            lines.append("v|\(vendor.vendorName)|\(vendor.category.rawValue)|\(vendor.blockedCount)|\(vendor.hostCount)")
        }
        return String(format: "%016llx", fnv1a64(lines.joined(separator: "\n")))
    }

    public static func auditCacheKey(
        report: TrackerRadarReport,
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        "tracker_radar_ai:\(reportFingerprint(report: report)):\(targetLanguage.rawValue)"
    }

    public static func optOutCacheKey(
        host: String,
        vendorName: String,
        blockedCount: Int,
        framework: TrackerOptOutFramework,
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        let seed = "\(TrackerRadarEngine.normalizeHost(host))|\(vendorName)|\(blockedCount)"
        let hash = String(format: "%016llx", fnv1a64(seed))
        return "tracker_optout_ai:\(hash):\(targetLanguage.rawValue):\(framework.rawValue)"
    }

    public static func encodeAuditReport(_ report: TrackerAiAuditReport) -> String? {
        encodeJSON(report)
    }

    public static func decodeAuditReport(from json: String) -> TrackerAiAuditReport? {
        guard var report: TrackerAiAuditReport = decodeJSON(json) else { return nil }
        report.fromCache = true
        return report
    }

    public static func encodeOptOutDraft(_ draft: TrackerAiOptOutDraft) -> String? {
        encodeJSON(draft)
    }

    public static func decodeOptOutDraft(from json: String) -> TrackerAiOptOutDraft? {
        guard var draft: TrackerAiOptOutDraft = decodeJSON(json) else { return nil }
        draft.fromCache = true
        return draft
    }

    private static func encodeJSON<T: Encodable>(_ value: T) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(value)).flatMap { String(data: $0, encoding: .utf8) }
    }

    private static func decodeJSON<T: Decodable>(_ json: String) -> T? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    // MARK: - Domain & Privacy Contact Helpers

    public static func registrableDomain(for rawHost: String) -> String {
        if let root = TrackerRadarEngine.domainLookupCandidates(for: rawHost).last, !root.isEmpty {
            return root
        }
        return TrackerRadarEngine.normalizeHost(rawHost)
    }

    public static func suggestedPrivacyRecipient(host: String, vendorName: String) -> String {
        let reg = registrableDomain(for: host)
        let vendorKey = vendorName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let knownMap: [String: String] = [
            "sendgrid": "privacy@twilio.com", "mailgun": "privacy@sinch.com",
            "postmark": "privacy@postmarkapp.com", "hubspot": "privacy@hubspot.com",
            "klaviyo": "privacy@klaviyo.com", "mailchimp": "privacy@mailchimp.com",
            "mailchimp / mandrill": "privacy@mailchimp.com", "yesware": "privacy@yesware.com",
            "mailtrack": "privacy@mailtrack.io", "liveintent": "privacy@liveintent.com",
            "salesloft": "privacy@salesloft.com", "outreach": "privacy@outreach.io",
            "apollo": "privacy@apollo.io", "mixmax": "privacy@mixmax.com",
            "braze": "privacy@braze.com", "litmus": "privacy@litmus.com",
            "criteo": "dpo@criteo.com", "google analytics": "data-protection-office@google.com",
            "meta pixel": "privacy@meta.com",
        ]
        if let known = knownMap[vendorKey] { return known }
        return reg.isEmpty ? "privacy@example.com" : "privacy@\(reg)"
    }

    public static func defaultTargetLanguage(for localeCode: String) -> TranslationTargetLanguage {
        AppLanguage.from(code: localeCode) == .zhHans ? .zhHans : .en
    }

    // MARK: - Compact Digest & Prompt Builders

    public static func buildCompactDigest(report: TrackerRadarReport) -> String {
        var lines: [String] = [
            "Summary: grade=\(report.grade.rawValue), totalBlocked=\(report.totalTrackersBlocked), messagesWithTrackers=\(report.messagesWithTrackers), messagesScanned=\(report.messagesScanned), exposureRate=\(report.exposurePercentText), uniqueNetworks=\(report.uniqueNetworks)",
            "Categories: esp=\(report.count(for: .espDelivery)), marketing=\(report.count(for: .marketingAutomation)), salesSpy=\(report.count(for: .salesSpyPixel)), analyticsAd=\(report.count(for: .analyticsAd)), unknown=\(report.count(for: .unknown))",
            "TopVendors:"
        ]
        for vendor in report.vendorRollups.prefix(maxDigestVendors) {
            lines.append("- \(vendor.vendorName) [category=\(vendor.category.rawValue), risk=\(vendor.risk.rawValue), hits=\(vendor.blockedCount), hosts=\(vendor.hostCount), msgs=\(vendor.messageCount)]")
        }
        lines.append("TopHosts:")
        for host in report.hosts.prefix(maxDigestHosts) {
            let pol = host.currentPolicyLevel?.rawValue ?? "none"
            lines.append("- \(host.host) [vendor=\(host.vendorName), category=\(host.category.rawValue), risk=\(host.risk.rawValue), hits=\(host.blockedCount), msgs=\(host.messageCount), policy=\(pol)]")
        }
        return lines.joined(separator: "\n")
    }

    public static func buildAuditPrompt(
        report: TrackerRadarReport,
        targetLanguage: TranslationTargetLanguage,
        includeBilingualSummary: Bool
    ) -> String {
        let digest = buildCompactDigest(report: report)
        let companionLang = targetLanguage == .zhHans ? "English (en)" : "Simplified Chinese (zh-Hans)"
        let bilingualRule = includeBilingualSummary
            ? "Also provide `bilingualSummary`: a 1-2 sentence companion summary in \(companionLang)."
            : "Set `bilingualSummary` to null."

        return """
        You are Plume Mail's Privacy Forensics Auditor. Analyze the telemetry below and return ONLY valid JSON (no markdown fences).
        Write `headline`, `executiveSummary`, vector titles/summaries, policy rationales, and action items in \(targetLanguage.nativeName) (`\(targetLanguage.aiLanguageCode)`).
        \(bilingualRule)
        Rules: (1) Cite ONLY exact hostnames and vendors from TopHosts/TopVendors; (2) `surveillanceRiskScore` is int 0..100; (3) `recommendedLevel` is `blocked|suspicious|trusted`; (4) `severity` is `low|medium|high`.
        Schema: {"surveillanceRiskScore":0,"headline":"","executiveSummary":"","bilingualSummary":null,"profilingVectors":[{"title":"","severity":"high","dataCollectedSummary":"","affectedVendors":[""],"blockedHits":0}],"policyRecommendations":[{"domain":"","vendorName":"","recommendedLevel":"blocked","rationale":"","blockedCount":0}],"topActionItems":[""]}
        Telemetry Digest:
        \(digest)
        """
    }

    public static func buildOptOutPrompt(
        host: String,
        vendorName: String,
        category: TrackerVendorCategory,
        blockedCount: Int,
        messageCount: Int,
        framework: TrackerOptOutFramework,
        targetLanguage: TranslationTargetLanguage,
        backTranslationLanguage: TranslationTargetLanguage,
        userNote: String
    ) -> String {
        let recipient = suggestedPrivacyRecipient(host: host, vendorName: vendorName)
        let cleanNote = userNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let noteLine = cleanNote.isEmpty ? "None" : cleanNote
        let backInstruction = targetLanguage != backTranslationLanguage
            ? "Also translate subject & body into \(backTranslationLanguage.nativeName) (`\(backTranslationLanguage.aiLanguageCode)`) in `backTranslationSubject` and `backTranslationBody`."
            : "Set `backTranslationSubject` and `backTranslationBody` to null."

        return """
        You are Plume Mail's Cross-Language Privacy Counsel. Draft a formal tracking-objection / opt-out email and return ONLY valid JSON (no markdown fences).
        Details: host=\(host) (MUST appear verbatim in body), vendor=\(vendorName) (MUST appear verbatim), category=\(category.rawValue), blockedHits=\(blockedCount) (integer MUST appear verbatim in body), affectedMessages=\(messageCount), framework=\(framework.rawValue), draftLanguage=\(targetLanguage.nativeName) (`\(targetLanguage.aiLanguageCode)`), suggestedRecipient=\(recipient), userNote=\(noteLine).
        \(backInstruction)
        Schema: {"suggestedRecipient":"\(recipient)","subject":"","body":"","backTranslationSubject":null,"backTranslationBody":null}
        """
    }

    // MARK: - Resilient JSON Extraction & Parsing

    public static func extractJSONObject(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            if lines.count >= 2 {
                var collected: [Substring] = []
                for line in lines.dropFirst() {
                    if line.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("```") {
                        break
                    }
                    collected.append(line)
                }
                text = collected.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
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

    public static func parseAuditResponse(
        _ rawText: String,
        report: TrackerRadarReport,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> TrackerAiAuditReport {
        let fallback = heuristicAudit(report: report, targetLanguage: targetLanguage, localeCode: localeCode)
        guard let jsonStr = extractJSONObject(from: rawText),
              let data = jsonStr.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return fallback
        }

        let score = (obj["surveillanceRiskScore"] as? Int)
            ?? Int((obj["surveillanceRiskScore"] as? Double) ?? Double(fallback.surveillanceRiskScore))
        let headline = nonEmpty(obj["headline"] as? String) ?? fallback.headline
        let executiveSummary = nonEmpty(obj["executiveSummary"] as? String) ?? fallback.executiveSummary
        let bilingualSummary = nonEmpty(obj["bilingualSummary"] as? String)

        let rawVectors = obj["profilingVectors"] as? [[String: Any]] ?? []
        let parsedVectors: [TrackerAiProfilingVector] = rawVectors.enumerated().compactMap { idx, item in
            guard let title = nonEmpty(item["title"] as? String),
                  let summary = nonEmpty(item["dataCollectedSummary"] as? String) else { return nil }
            let sevStr = (item["severity"] as? String ?? "medium").lowercased()
            let sev: TrackerVendorRisk = sevStr == "high" ? .high : (sevStr == "low" ? .low : .medium)
            let vendors = (item["affectedVendors"] as? [String])?.filter { !$0.isEmpty } ?? []
            let hits = max(0, (item["blockedHits"] as? Int) ?? 0)
            return TrackerAiProfilingVector(
                id: "vec-\(idx)-\(fnv1a64(title))",
                title: title,
                severity: sev,
                dataCollectedSummary: summary,
                affectedVendors: vendors,
                blockedHits: hits
            )
        }

        let hostsByName = Dictionary(uniqueKeysWithValues: report.hosts.map { ($0.host.lowercased(), $0) })
        let rawRecs = obj["policyRecommendations"] as? [[String: Any]] ?? []
        var seenRecDomains: Set<String> = []
        let parsedRecs: [TrackerAiPolicyRecommendation] = rawRecs.compactMap { item in
            guard let rawDomain = nonEmpty(item["domain"] as? String) else { return nil }
            let norm = TrackerRadarEngine.normalizeHost(rawDomain)
            guard let matchedHost = hostsByName[norm] ?? report.hosts.first(where: { registrableDomain(for: $0.host) == norm }),
                  seenRecDomains.insert(matchedHost.host).inserted else {
                return nil
            }
            let levelRaw = (item["recommendedLevel"] as? String ?? "").lowercased()
            let level = DomainTrustLevel(rawValue: levelRaw) ?? recommendedLevel(for: matchedHost)
            let rationale = nonEmpty(item["rationale"] as? String) ?? defaultRationale(for: matchedHost, level: level, language: targetLanguage)
            return TrackerAiPolicyRecommendation(
                id: "rec-\(matchedHost.host)",
                domain: matchedHost.host,
                vendorName: matchedHost.displayVendorName(localeCode: localeCode),
                recommendedLevel: level,
                rationale: rationale,
                blockedCount: matchedHost.blockedCount
            )
        }

        let rawActions = (obj["topActionItems"] as? [String])?.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty } ?? []

        return TrackerAiAuditReport(
            targetLanguage: targetLanguage,
            surveillanceRiskScore: min(100, max(0, score)),
            headline: headline,
            executiveSummary: executiveSummary,
            bilingualSummary: bilingualSummary,
            profilingVectors: parsedVectors.isEmpty ? fallback.profilingVectors : Array(parsedVectors.prefix(5)),
            policyRecommendations: parsedRecs.isEmpty ? fallback.policyRecommendations : Array(parsedRecs.prefix(6)),
            topActionItems: rawActions.isEmpty ? fallback.topActionItems : Array(rawActions.prefix(4)),
            fromCache: false,
            isHeuristicFallback: false,
            generatedAtIso: isoTimestampNow()
        )
    }

    public static func parseOptOutResponse(
        rawBody: String,
        rawSubject: String?,
        host: String,
        vendorName: String,
        category: TrackerVendorCategory,
        blockedCount: Int,
        messageCount: Int,
        framework: TrackerOptOutFramework,
        targetLanguage: TranslationTargetLanguage,
        backTranslationLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> TrackerAiOptOutDraft {
        let fallback = heuristicOptOutDraft(
            host: host,
            vendorName: vendorName,
            category: category,
            blockedCount: blockedCount,
            messageCount: messageCount,
            framework: framework,
            targetLanguage: targetLanguage,
            backTranslationLanguage: backTranslationLanguage,
            userNote: "",
            localeCode: localeCode,
            isDemo: false
        )

        var recipient = suggestedPrivacyRecipient(host: host, vendorName: vendorName)
        var subject = nonEmpty(rawSubject) ?? fallback.subject
        var body = nonEmpty(rawBody) ?? fallback.body
        var backSub = fallback.backTranslationSubject
        var backBody = fallback.backTranslationBody

        if let jsonStr = extractJSONObject(from: rawBody),
           let data = jsonStr.data(using: .utf8),
           let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            if let r = nonEmpty(obj["suggestedRecipient"] as? String), r.contains("@") {
                recipient = r
            }
            if let s = nonEmpty(obj["subject"] as? String) {
                subject = s
            }
            if let b = nonEmpty(obj["body"] as? String) {
                body = b
            }
            backSub = nonEmpty(obj["backTranslationSubject"] as? String)
            backBody = nonEmpty(obj["backTranslationBody"] as? String)
        }

        let guardReport = verifyEvidencePreservation(
            host: host,
            vendorName: vendorName,
            blockedCount: blockedCount,
            subject: subject,
            body: body,
            localeCode: localeCode
        )

        return TrackerAiOptOutDraft(
            targetHost: host,
            vendorName: vendorName,
            suggestedRecipient: recipient,
            framework: framework,
            targetLanguage: targetLanguage,
            subject: subject,
            body: body,
            backTranslationSubject: backSub,
            backTranslationBody: backBody,
            evidenceGuard: guardReport,
            fromCache: false,
            isHeuristicFallback: false
        )
    }

    // MARK: - Evidence Fact Guard

    public static func verifyEvidencePreservation(
        host: String,
        vendorName: String,
        blockedCount: Int,
        subject: String,
        body: String,
        localeCode: String = "en"
    ) -> TrackerAiEvidenceGuardReport {
        let combined = subject + "\n" + body
        let cleanHost = TrackerRadarEngine.normalizeHost(host)
        let verifiedHost = !cleanHost.isEmpty && combined.localizedCaseInsensitiveContains(cleanHost)

        let cleanVendor = vendorName.trimmingCharacters(in: .whitespacesAndNewlines)
        let regDomain = registrableDomain(for: cleanHost)
        let verifiedVendor: Bool = {
            if cleanVendor.isEmpty || cleanVendor.lowercased() == "unknown" {
                return !regDomain.isEmpty && combined.localizedCaseInsensitiveContains(regDomain)
            }
            return combined.localizedCaseInsensitiveContains(cleanVendor)
        }()

        let countText = String(max(0, blockedCount))
        let verifiedCount = combined.contains(countText)

        var warnings: [String] = []
        if !verifiedHost {
            warnings.append(TrackerRadarAiL10n.format("tracker_ai.guard.missing_host", localeCode: localeCode, cleanHost))
        }
        if !verifiedVendor {
            warnings.append(TrackerRadarAiL10n.format("tracker_ai.guard.missing_vendor", localeCode: localeCode, cleanVendor))
        }
        if !verifiedCount {
            warnings.append(TrackerRadarAiL10n.format("tracker_ai.guard.missing_count", localeCode: localeCode, Int64(max(0, blockedCount))))
        }

        return TrackerAiEvidenceGuardReport(
            verifiedHost: verifiedHost,
            verifiedVendor: verifiedVendor,
            verifiedBlockedCount: verifiedCount,
            warnings: warnings,
            isVerified: verifiedHost && verifiedVendor && verifiedCount
        )
    }

    // MARK: - Deterministic Heuristic Audit & Demo Fixtures

    public static func heuristicAudit(
        report: TrackerRadarReport,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String,
        includeBilingualSummary: Bool = true,
        isDemo: Bool = false
    ) -> TrackerAiAuditReport {
        let isZh = targetLanguage == .zhHans
        let total = max(1, report.totalTrackersBlocked)
        let spyHits = report.count(for: .salesSpyPixel)
        let adHits = report.count(for: .analyticsAd)
        let mktHits = report.count(for: .marketingAutomation)
        let unblockedHighRisk = report.hosts.filter { $0.risk == .high && $0.currentPolicyLevel != .blocked }.count

        let rawScore: Int
        if report.hosts.isEmpty {
            rawScore = 0
        } else {
            let exposureTerm = Int((report.exposureRate * 38.0).rounded())
            let spyTerm = min(30, Int((Double(spyHits) / Double(total) * 45.0).rounded()) + spyHits)
            let adTerm = min(18, Int((Double(adHits) / Double(total) * 28.0).rounded()) + adHits / 2)
            let mktTerm = min(12, Int((Double(mktHits) / Double(total) * 18.0).rounded()))
            let policyTerm = min(12, unblockedHighRisk * 4)
            rawScore = min(98, max(8, exposureTerm + spyTerm + adTerm + mktTerm + policyTerm))
        }

        let headline: String
        let summary: String
        let companion: String?
        if report.hosts.isEmpty {
            headline = isZh ? "未检出高风险追踪网络" : "Clean Inbox — No Active Pixel Networks"
            summary = isZh
                ? "当前扫描范围内未发现被拦截的远程追踪像素域名，您的阅读行为尚未暴露给第三方分析或销售窥探网络。"
                : "No remote tracking pixel hosts were intercepted in the current scan window. Your reading timestamps and IP metadata remain shielded."
            companion = includeBilingualSummary
                ? (isZh ? "No intercepted tracking pixels detected across scanned messages." : "当前扫描范围内未发现被拦截的远程追踪像素。")
                : nil
        } else {
            let topVendor = report.vendorRollups.first?.displayVendorName(localeCode: targetLanguage.rawValue) ?? "Third-party"
            headline = isZh
                ? "共拦截 \(report.totalTrackersBlocked) 次像素追踪 · 风险评分 \(rawScore)/100（主要来源：\(topVendor)）"
                : "\(report.totalTrackersBlocked) Pixel Hits Blocked · Risk \(rawScore)/100 (Led by \(topVendor))"
            summary = isZh
                ? "在 \(report.messagesScanned) 封已扫描邮件中，有 \(report.messagesWithTrackers) 封（\(report.exposurePercentText)）携带远程追踪像素，涉及 \(report.uniqueNetworks) 个网络。其中销售已读窥探（\(spyHits) 次）与广告跨站重定向（\(adHits) 次）可采集您的精确打开时间、出口 IP 地理位置与设备指纹。"
                : "\(report.messagesWithTrackers) of \(report.messagesScanned) scanned emails (\(report.exposurePercentText)) embedded remote tracking pixels across \(report.uniqueNetworks) networks. Sales open-tracking (\(spyHits) hits) and ad retargeting (\(adHits) hits) attempt to harvest exact read timestamps, IP geolocation, and device fingerprints."
            companion = includeBilingualSummary
                ? (isZh
                    ? "\(report.messagesWithTrackers)/\(report.messagesScanned) msgs (\(report.exposurePercentText)) carried pixels across \(report.uniqueNetworks) networks; \(spyHits) sales-spy and \(adHits) ad-retargeting hits blocked."
                    : "在 \(report.messagesScanned) 封邮件中有 \(report.messagesWithTrackers) 封（\(report.exposurePercentText)）含追踪像素；已拦截 \(spyHits) 次销售窥探与 \(adHits) 次广告重定向。")
                : nil
        }

        let vectors = buildProfilingVectors(report: report, targetLanguage: targetLanguage)
        let recs = buildPolicyRecommendations(report: report, targetLanguage: targetLanguage, localeCode: localeCode)
        let actions = buildActionItems(report: report, recs: recs, targetLanguage: targetLanguage)
        return TrackerAiAuditReport(
            targetLanguage: targetLanguage, surveillanceRiskScore: rawScore,
            headline: headline, executiveSummary: summary, bilingualSummary: companion,
            profilingVectors: vectors, policyRecommendations: recs, topActionItems: actions,
            fromCache: false, isHeuristicFallback: !isDemo, generatedAtIso: isoTimestampNow()
        )
    }

    private static func buildProfilingVectors(report: TrackerRadarReport, targetLanguage: TranslationTargetLanguage) -> [TrackerAiProfilingVector] {
        let isZh = targetLanguage == .zhHans
        let order: [TrackerVendorCategory] = [.salesSpyPixel, .analyticsAd, .marketingAutomation, .unknown, .espDelivery]
        return order.compactMap { category in
            let matching = report.hosts.filter { $0.category == category }
            guard !matching.isEmpty else { return nil }
            let hits = matching.reduce(0) { $0 + $1.blockedCount }
            let vendors = Array(NSOrderedSet(array: matching.map { $0.vendorName }).compactMap { $0 as? String }.prefix(4))
            let (title, summary): (String, String) = switch category {
            case .salesSpyPixel: isZh
                ? ("销售已读窥探与开信时间画像", "实时向发件人回传邮件打开次数、精确时间与 IP 城市位置，暴露您的工作作息。")
                : ("Sales Open-Rate & Read-Receipt Spying", "Beacons exact read timestamps, re-open frequency, and IP city back to sales reps.")
            case .analyticsAd: isZh
                ? ("跨站点广告重定向与身份图谱", "通过邮箱哈希与像素标识将您的收件箱活动关联至站外广告竞价网络。")
                : ("Cross-Site Ad Retargeting & Identity Graph", "Links hashed email IDs and device headers to external ad-bidding profiles.")
            case .marketingAutomation: isZh
                ? ("自动化营销漏斗与点击遥测", "追踪通讯订阅活跃度、链接点击偏好并触发自动加频营销序列。")
                : ("Marketing Funnel Engagement Telemetry", "Profiles newsletter engagement velocity and click interest to trigger drip campaigns.")
            case .unknown: isZh
                ? ("自建或未归因远程追踪端点", "存在未知第三方域名回调请求，建议设为「可疑」或「已拦截」以防静默泄漏。")
                : ("Self-Hosted / Unattributed Pixel Callbacks", "Unclassified tracking subdomains contacting external hosts; mark suspicious or block.")
            case .espDelivery: isZh
                ? ("基础投递服务商遥测像素", "多用于事务型邮件送达统计与点击跳转，通常无需强阻断但仍需保持像素拦截。")
                : ("ESP Delivery & Click-Wrap Telemetry", "Used by transactional senders for delivery analytics; keep pixel blocking active.")
            }
            return TrackerAiProfilingVector(id: "vec-\(category.rawValue)", title: title, severity: category.defaultRisk, dataCollectedSummary: summary, affectedVendors: vendors, blockedHits: hits)
        }
    }

    private static func buildPolicyRecommendations(report: TrackerRadarReport, targetLanguage: TranslationTargetLanguage, localeCode: String) -> [TrackerAiPolicyRecommendation] {
        let prioritized = report.hosts.sorted { lhs, rhs in
            let lUnpolicied = lhs.currentPolicyLevel == nil ? 1 : 0
            let rUnpolicied = rhs.currentPolicyLevel == nil ? 1 : 0
            if lhs.risk != rhs.risk { return lhs.risk > rhs.risk }
            if lUnpolicied != rUnpolicied { return lUnpolicied > rUnpolicied }
            return lhs.blockedCount > rhs.blockedCount
        }
        return prioritized.prefix(6).map { host in
            let level = recommendedLevel(for: host)
            return TrackerAiPolicyRecommendation(
                id: "rec-\(host.host)", domain: host.host,
                vendorName: host.displayVendorName(localeCode: localeCode),
                recommendedLevel: level, rationale: defaultRationale(for: host, level: level, language: targetLanguage),
                blockedCount: host.blockedCount
            )
        }
    }

    private static func recommendedLevel(for host: AttributedTrackerHost) -> DomainTrustLevel {
        switch host.category {
        case .salesSpyPixel, .analyticsAd: .blocked
        case .marketingAutomation: host.blockedCount >= 18 ? .blocked : .suspicious
        case .unknown, .espDelivery: .suspicious
        }
    }

    private static func defaultRationale(for host: AttributedTrackerHost, level: DomainTrustLevel, language: TranslationTargetLanguage) -> String {
        let isZh = language == .zhHans
        switch host.category {
        case .salesSpyPixel: return isZh ? "销售已读窥探像素（\(host.blockedCount) 次拦截），建议永久拦截。" : "Sales spy pixel (\(host.blockedCount) hits); block permanently to stop read-receipt leaks."
        case .analyticsAd: return isZh ? "跨站广告与身份图谱追踪（\(host.blockedCount) 次），建议直接拦截。" : "Ad-retargeting identity tracker (\(host.blockedCount) hits); block to prevent cross-site profiling."
        case .marketingAutomation: return isZh ? "高频营销自动化遥测（\(host.blockedCount) 次），建议限制或拦截。" : "High-volume marketing telemetry (\(host.blockedCount) hits); restrict to curb behavioral scoring."
        case .unknown: return isZh ? "未归因远程域名（\(host.blockedCount) 次），建议标记可疑观察。" : "Unattributed remote callback (\(host.blockedCount) hits); mark suspicious until verified."
        case .espDelivery: return isZh ? "ESP 投递遥测域名（\(host.blockedCount) 次），标记可疑以保持远程像素隔离。" : "ESP tracking wrapper (\(host.blockedCount) hits); keep suspicious to strip hidden open pixels."
        }
    }

    private static func buildActionItems(
        report: TrackerRadarReport,
        recs: [TrackerAiPolicyRecommendation],
        targetLanguage: TranslationTargetLanguage
    ) -> [String] {
        let isZh = targetLanguage == .zhHans
        var items: [String] = []
        let highRiskPending = recs.filter { $0.recommendedLevel == .blocked }
        if !highRiskPending.isEmpty {
            items.append(
                isZh
                    ? "一键封锁 \(highRiskPending.count) 个高危销售窥探与广告重定向域名。"
                    : "Block \(highRiskPending.count) high-risk sales-spy and ad-retargeting tracker hosts in one click."
            )
        }
        if let spy = report.hosts.first(where: { $0.category == .salesSpyPixel }) {
            items.append(
                isZh
                    ? "针对 \(spy.vendorName)（\(spy.host)）起草 GDPR/PIPL 反追踪异议函。"
                    : "Send a formal opt-out notice to \(spy.vendorName) citing \(spy.host)."
            )
        }
        if let ad = report.hosts.first(where: { $0.category == .analyticsAd }) {
            items.append(
                isZh
                    ? "向 \(ad.vendorName)（\(ad.host)）提交跨站广告定向数据删除请求。"
                    : "Submit a Do-Not-Share / deletion request to \(ad.vendorName) for \(ad.host)."
            )
        }
        return items
    }

    // MARK: - 7-Language Opt-Out Templates & Back-Translation

    public static func heuristicOptOutDraft(
        host: String,
        vendorName: String,
        category: TrackerVendorCategory,
        blockedCount: Int,
        messageCount: Int,
        framework: TrackerOptOutFramework,
        targetLanguage: TranslationTargetLanguage,
        backTranslationLanguage: TranslationTargetLanguage,
        userNote: String,
        localeCode: String,
        isDemo: Bool = false
    ) -> TrackerAiOptOutDraft {
        let cleanHost = TrackerRadarEngine.normalizeHost(host)
        let recipient = suggestedPrivacyRecipient(host: cleanHost, vendorName: vendorName)
        let (subject, body) = localizedTemplate(
            host: cleanHost,
            vendorName: vendorName,
            blockedCount: blockedCount,
            messageCount: messageCount,
            framework: framework,
            language: targetLanguage,
            userNote: userNote
        )

        let backPair: (String?, String?) = {
            guard targetLanguage != backTranslationLanguage else { return (nil, nil) }
            let pair = localizedTemplate(
                host: cleanHost,
                vendorName: vendorName,
                blockedCount: blockedCount,
                messageCount: messageCount,
                framework: framework,
                language: backTranslationLanguage,
                userNote: userNote
            )
            return (pair.0, pair.1)
        }()

        let guardReport = verifyEvidencePreservation(
            host: cleanHost,
            vendorName: vendorName,
            blockedCount: blockedCount,
            subject: subject,
            body: body,
            localeCode: localeCode
        )

        return TrackerAiOptOutDraft(
            targetHost: cleanHost,
            vendorName: vendorName,
            suggestedRecipient: recipient,
            framework: framework,
            targetLanguage: targetLanguage,
            subject: subject,
            body: body,
            backTranslationSubject: backPair.0,
            backTranslationBody: backPair.1,
            evidenceGuard: guardReport,
            fromCache: false,
            isHeuristicFallback: !isDemo
        )
    }

    private static func localizedTemplate(
        host: String,
        vendorName: String,
        blockedCount: Int,
        messageCount: Int,
        framework: TrackerOptOutFramework,
        language: TranslationTargetLanguage,
        userNote: String
    ) -> (String, String) {
        let cleanNote = userNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let legalBasis = legalBasisLabel(framework: framework, language: language)
        let noteSuffix: (String) -> String = { prefix in cleanNote.isEmpty ? "" : "\n\(prefix)\(cleanNote)\n" }

        switch language {
        case .zhHans:
            let subject = "【隐私异议与反追踪声明】要求停止 \(vendorName)（\(host)）邮件像素追踪"
            let body = "\(vendorName) 隐私保护负责人 / 数据保护官 您好：\n\n本人特此依据【\(legalBasis)】，就贵方及关联发送方在电子邮件中嵌入远程追踪像素的行为提出正式隐私异议与退出请求。\n\n本地邮件客户端取证记录：\n- 归因厂商：\(vendorName)\n- 追踪域名：\(host)\n- 累计拦截请求：\(blockedCount) 次（涉及 \(messageCount) 封邮件）\n\n请贵方立即停止通过 \(host) 采集打开时间、IP 位置及设备指纹，清除关联行为追踪日志，并在后续仅发送无追踪像素邮件。\(noteSuffix("补充说明："))\n请在法定期限内书面确认处理结果。\n\n此致\nPlume Mail 用户"
            return (subject, body)
        case .ja:
            let subject = "[プライバシー異議申立て] \(vendorName)（\(host)）によるメール追跡ピクセルの停止要請"
            let body = "\(vendorName) プライバシー保護ご担当者様\n\n\(legalBasis)に基づき、メール内のトラッキングピクセルによる行動計測の即時停止と記録削除を要請いたします。\n\nローカル検知証跡：事業者 \(vendorName) / ホスト \(host) / ブロック回数 \(blockedCount) 回（\(messageCount) 通）\n\n\(host) を通じた開封時刻・IP・端末情報の収集を停止し、既存プロファイルを削除のうえ書面にてご回答ください。\(noteSuffix("補足："))\n何卒よろしくお願い申し上げます。"
            return (subject, body)
        case .ko:
            let subject = "[개인정보 이의 제기] \(vendorName)(\(host)) 이메일 추적 픽셀 중단 요청"
            let body = "\(vendorName) 개인정보 보호책임자 귀하\n\n\(legalBasis)에 근거하여 추적 도메인(\(host))을 통한 열람 시간, IP 위치 및 행태 프로파일링 중단을 요청합니다.\n\n로컬 탐지 근거: 제공업체 \(vendorName) / 호스트 \(host) / 차단 \(blockedCount)회(메일 \(messageCount)건)\n\n\(host) 관련 추적 로그를 삭제하고 무추적 메일만 발송하도록 조치 후 회신해 주시기 바랍니다.\(noteSuffix("추가 메모: "))\n감사합니다."
            return (subject, body)
        case .fr:
            let subject = "[Opposition Vie Privée] Cessation du suivi par pixels \(vendorName) (\(host))"
            let body = "Madame, Monsieur (DPO \(vendorName)),\n\nConformément à : \(legalBasis), je m'oppose au suivi comportemental par pixels espions liés à \(vendorName).\n\nPreuves locales : Fournisseur \(vendorName) · Domaine \(host) · \(blockedCount) requêtes bloquées sur \(messageCount) messages.\n\nMerci de désactiver tout suivi via \(host), d'effacer les journaux associés et de confirmer par écrit.\(noteSuffix("Note : "))\nCordialement,"
            return (subject, body)
        case .de:
            let subject = "[Datenschutz-Widerspruch] Deaktivierung von Tracking-Pixeln durch \(vendorName) (\(host))"
            let body = "Sehr geehrte Damen und Herren (\(vendorName) Datenschutzteam),\n\ngemäß \(legalBasis) widerspreche ich der Erfassung von Öffnungszeiten und IP-Daten über E-Mail-Tracking-Pixel.\n\nLokale Nachweise: Anbieter \(vendorName) · Host \(host) · \(blockedCount) blockierte Zugriffe in \(messageCount) Nachrichten.\n\nBitte deaktivieren Sie das Tracking über \(host), löschen Sie Profildaten und bestätigen Sie dies schriftlich.\(noteSuffix("Hinweis: "))\nMit freundlichen Grüßen"
            return (subject, body)
        case .es:
            let subject = "[Oposición de Privacidad] Cese de píxeles de rastreo de \(vendorName) (\(host))"
            let body = "Estimado equipo de privacidad de \(vendorName):\n\nDe conformidad con \(legalBasis), me opongo al uso de píxeles de rastreo vinculados a \(vendorName).\n\nEvidencia local: Proveedor \(vendorName) · Host \(host) · \(blockedCount) solicitudes bloqueadas en \(messageCount) mensajes.\n\nSolicito desactivar el rastreo mediante \(host), eliminar registros asociados y confirmar por escrito.\(noteSuffix("Nota: "))\nAtentamente,"
            return (subject, body)
        case .en:
            let tag = framework == .politeTrackingRemoval ? "Privacy Request" : "Formal Privacy Objection"
            let subject = "[\(tag)] Disable \(vendorName) Tracking Pixels (\(host))"
            let body = "Dear \(vendorName) Privacy / Data Protection Team,\n\nPursuant to \(legalBasis), I formally request that you cease behavioral email tracking and delete associated profiling logs tied to my mailbox.\n\nLocally observed evidence:\n- Attributed Vendor: \(vendorName)\n- Tracker Hostname: \(host)\n- Intercepted Pixel Hits: \(blockedCount) across \(messageCount) messages\n\nPlease disable open-tracking pixels, IP geolocation logging, and link telemetry via \(host), purge existing tracking profiles, and confirm completion in writing.\(noteSuffix("Additional context: "))\nSincerely,"
            return (subject, body)
        }
    }

    private static func legalBasisLabel(
        framework: TrackerOptOutFramework,
        language: TranslationTargetLanguage
    ) -> String {
        switch (framework, language) {
        case (.gdprArt21Objection, .zhHans): return "欧盟 GDPR 第21(2)条（反对直接营销与自动化画像）"
        case (.ccpaCpraOptOut, .zhHans): return "加州 CCPA / CPRA §1798.120（停止出售与跨场景共享个人信息）"
        case (.piplConsentWithdrawal, .zhHans): return "《个人信息保护法》第15条及第24条（撤回同意并拒绝自动化画像）"
        case (.politeTrackingRemoval, .zhHans): return "隐私最小化原则（停止隐藏追踪像素采集）"
        case (.gdprArt21Objection, .ja): return "EU GDPR 第21条第2項（ダイレクトマーケティング・プロファイリング異議）"
        case (.ccpaCpraOptOut, .ja): return "カリフォルニア州法 CCPA/CPRA §1798.120（データ共有オプトアウト）"
        case (.piplConsentWithdrawal, .ja): return "個人情報保護法（PIPL）第15条・第24条に基づく同意撤回"
        case (.politeTrackingRemoval, .ja): return "トラッキングピクセル停止のお願い"
        case (.gdprArt21Objection, .ko): return "EU GDPR 제21조 제2항(직접 마케팅 및 프로파일링 거부권)"
        case (.ccpaCpraOptOut, .ko): return "캘리포니아 CCPA/CPRA §1798.120(개인정보 공유 및 추적 거부)"
        case (.piplConsentWithdrawal, .ko): return "개인정보보호법(PIPL) 제15조·제24조 동의 철회"
        case (.politeTrackingRemoval, .ko): return "이메일 열람 추적 픽셀 비활성화 요청"
        case (.gdprArt21Objection, .fr): return "l'article 21(2) du RGPD (opposition au profilage)"
        case (.ccpaCpraOptOut, .fr): return "CCPA / CPRA §1798.120 (retrait du suivi publicitaire)"
        case (.piplConsentWithdrawal, .fr): return "les articles 15 et 24 de la PIPL (retrait du consentement)"
        case (.politeTrackingRemoval, .fr): return "demande courtoise de désactivation des pixels"
        case (.gdprArt21Objection, .de): return "Art. 21 Abs. 2 DSGVO (Widerspruch gegen Direktwerbung & Profiling)"
        case (.ccpaCpraOptOut, .de): return "CCPA / CPRA §1798.120 (Widerspruch gegen Datenweitergabe)"
        case (.piplConsentWithdrawal, .de): return "Art. 15 & 24 PIPL (Widerruf der Einwilligung)"
        case (.politeTrackingRemoval, .de): return "Bitte zur Deaktivierung von Tracking-Pixeln"
        case (.gdprArt21Objection, .es): return "el artículo 21(2) del RGPD (oposición al perfilado)"
        case (.ccpaCpraOptOut, .es): return "CCPA / CPRA §1798.120 (exclusión de rastreo publicitario)"
        case (.piplConsentWithdrawal, .es): return "los artículos 15 y 24 de la PIPL (retiro del consentimiento)"
        case (.politeTrackingRemoval, .es): return "solicitud cordial de desactivación de píxeles"
        case (.gdprArt21Objection, .en): return "GDPR Article 21(2) Right to Object to Direct Marketing & Profiling"
        case (.ccpaCpraOptOut, .en): return "CCPA / CPRA §1798.120 Right to Opt-Out of Sharing & Cross-Context Tracking"
        case (.piplConsentWithdrawal, .en): return "PIPL Articles 15 & 24 Consent Withdrawal & Automated Profiling Opt-Out"
        case (.politeTrackingRemoval, .en): return "Polite Request to Disable Email Open & Click Tracking"
        }
    }

    // MARK: - Markdown Export & Helpers

    public static func buildMarkdownBrief(
        audit: TrackerAiAuditReport,
        report: TrackerRadarReport,
        localeCode: String
    ) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        var lines: [String] = [
            isZh ? "# Plume Mail AI 追踪监控取证简报" : "# Plume Mail AI Surveillance Forensic Brief",
            "",
            "- \(isZh ? "风险评分" : "Surveillance Risk"): **\(audit.surveillanceRiskScore)/100** (\(report.grade.rawValue))",
            "- \(isZh ? "核心结论" : "Headline"): \(audit.headline)",
            "",
            audit.executiveSummary,
        ]
        if let bilingual = audit.bilingualSummary, !bilingual.isEmpty {
            lines.append("")
            lines.append("> \(bilingual)")
        }
        if !audit.profilingVectors.isEmpty {
            lines.append("")
            lines.append(isZh ? "## 行为画像向量" : "## Profiling Vectors")
            for vec in audit.profilingVectors {
                lines.append("- **\(vec.title)** (\(vec.severity.localizedTitle(localeCode: localeCode)) · \(vec.blockedHits)): \(vec.dataCollectedSummary)")
            }
        }
        if !audit.policyRecommendations.isEmpty {
            lines.append("")
            lines.append(isZh ? "## 域名策略建议" : "## Policy Recommendations")
            for rec in audit.policyRecommendations {
                lines.append("- `\(rec.domain)` (\(rec.vendorName)) → **\(rec.recommendedLevel.localizedTitle(localeCode: localeCode))**: \(rec.rationale)")
            }
        }
        return lines.joined(separator: "\n")
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func isoTimestampNow() -> String {
        ISO8601DateFormatter().string(from: Date())
    }
}
