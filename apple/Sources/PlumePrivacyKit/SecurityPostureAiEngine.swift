import Foundation
import PlumeModels

private struct SecurityAiCacheEnvelope<T: Codable & Sendable>: Codable, Sendable {
    let cachedAtTs: Int64
    let payload: T

    func isExpired(nowTs: Int64, ttlSeconds: Int64) -> Bool {
        nowTs - cachedAtTs > ttlSeconds
    }
}

/// Pure, deterministic mailbox security posture strategist, contradiction detector,
/// Zero-Leak Fact Guard, SQLite 24h KV cache codec, and 7-language `--demo` / AI compliance engine.
public enum SecurityPostureAiEngine: Sendable {
    public static let cacheTtlSeconds: Int64 = 24 * 3600
    public static let maxDigestFindings = 12
    public static let maxDigestPolicies = 20

    // MARK: - FNV-1a Hashing & SQLite 24h Cache

    public static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return hash
    }

    public static func postureFingerprint(
        report: SecurityAuditReport?,
        stats: PrivacyShieldStats,
        policies: [DomainTrustPolicy]
    ) -> String {
        var lines: [String] = [
            "stats|\(stats.totalTrackersBlocked)|\(stats.messagesScanned)|\(stats.trustedPolicyCount)|\(stats.suspiciousPolicyCount)|\(stats.blockedPolicyCount)"
        ]
        if let report {
            lines.append("audit|\(report.grade.rawValue)|\(report.score)|\(report.summary.highRiskCount)|\(report.summary.authFailureCount)|\(report.summary.punycodeCount)")
            for f in report.findings.prefix(maxDigestFindings) {
                lines.append("f|\(f.remediationDomain ?? f.senderAddr)|\(f.category)|\(f.severity.rawValue)|\(f.dateTs)")
            }
        }
        for p in policies.sorted(by: { $0.domain < $1.domain }).prefix(maxDigestPolicies) {
            lines.append("p|\(p.domain.lowercased())|\(p.level.rawValue)")
        }
        return String(format: "%016llx", fnv1a64(lines.joined(separator: "\n")))
    }

    public static func postureCacheKey(
        report: SecurityAuditReport?,
        stats: PrivacyShieldStats,
        policies: [DomainTrustPolicy],
        outputLanguage: TranslationTargetLanguage
    ) -> String {
        let fp = postureFingerprint(report: report, stats: stats, policies: policies)
        return "security_posture_ai:\(fp):\(outputLanguage.rawValue)"
    }

    public static func complianceCacheKey(
        report: SecurityAuditReport?,
        targetDomain: String?,
        intent: SecurityComplianceIntent,
        tone: SecurityComplianceTone,
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        let cleanDom = (targetDomain ?? "all").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let seed = "\(report?.grade.rawValue ?? "none")|\(report?.score ?? 100)|\(report?.findings.count ?? 0)|\(cleanDom)"
        let fp = String(format: "%016llx", fnv1a64(seed))
        return "security_compliance_ai:\(fp):\(targetLanguage.rawValue):\(intent.rawValue):\(tone.rawValue)"
    }

    public static func encodePostureEnvelope(
        _ report: SecurityPostureAiReport,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        guard !report.isDemoSample else { return nil }
        return encodeEnvelope(report, nowTs: nowTs)
    }

    public static func decodePostureEnvelope(
        from json: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        ttlSeconds: Int64 = cacheTtlSeconds
    ) -> SecurityPostureAiReport? {
        guard var r: SecurityPostureAiReport = decodeEnvelope(from: json, nowTs: nowTs, ttlSeconds: ttlSeconds),
              !r.isDemoSample else { return nil }
        r.fromCache = true
        return r
    }

    public static func encodeComplianceEnvelope(
        _ draft: SecurityComplianceDraft,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        guard !draft.isDemoSample else { return nil }
        return encodeEnvelope(draft, nowTs: nowTs)
    }

    public static func decodeComplianceEnvelope(
        from json: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        ttlSeconds: Int64 = cacheTtlSeconds
    ) -> SecurityComplianceDraft? {
        guard var d: SecurityComplianceDraft = decodeEnvelope(from: json, nowTs: nowTs, ttlSeconds: ttlSeconds),
              !d.isDemoSample else { return nil }
        d.fromCache = true
        return d
    }

    private static func encodeEnvelope<T: Codable & Sendable>(_ payload: T, nowTs: Int64) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(SecurityAiCacheEnvelope(cachedAtTs: nowTs, payload: payload)))
            .flatMap { String(data: $0, encoding: .utf8) }
    }

    private static func decodeEnvelope<T: Codable & Sendable>(
        from json: String,
        nowTs: Int64,
        ttlSeconds: Int64
    ) -> T? {
        guard let data = json.data(using: .utf8),
              let env = try? JSONDecoder().decode(SecurityAiCacheEnvelope<T>.self, from: data),
              !env.isExpired(nowTs: nowTs, ttlSeconds: ttlSeconds) else { return nil }
        return env.payload
    }

    // MARK: - Demo Fixtures

    public static func effectiveAuditReportForDemo(report: SecurityAuditReport?, isDemo: Bool) -> SecurityAuditReport? {
        guard isDemo else { return report }
        if let report, !report.findings.isEmpty { return report }
        return demoAuditReportFixture()
    }

    public static func effectivePoliciesForDemo(policies: [DomainTrustPolicy], isDemo: Bool) -> [DomainTrustPolicy] {
        guard isDemo else { return policies }
        if !policies.isEmpty { return policies }
        return [
            DomainTrustPolicy(domain: "partner-logistics.example", level: .trusted, note: "Internal VIP freight contact — verify Q1 invoice bank account"),
            DomainTrustPolicy(domain: "promo-blast.example", level: .suspicious, note: "Repeated unauthenticated marketing relays"),
        ]
    }

    public static func demoAuditReportFixture() -> SecurityAuditReport {
        let now = Int64(Date().timeIntervalSince1970)
        return SecurityAuditReport(
            grade: .c, score: 71, generatedAtTs: now,
            summary: SecurityAuditSummary(
                scannedMessages: 148, highRiskCount: 3, cautionCount: 4,
                authFailureCount: 4, punycodeCount: 1, blockedDomainHits: 2,
                suspiciousDomainHits: 2, trackersBlocked: 164
            ),
            findings: [
                SecurityAuditFinding(
                    severity: .high, category: "dmarc_fail", messageId: "demo-sec-1",
                    subject: "Updated Freight Remittance Schedule", senderAddr: "ap@partner-logistics.example",
                    domain: "partner-logistics.example",
                    detail: "DMARC failed (p=none) and DKIM signature mismatch on trusted partner domain.", dateTs: now - 1800
                ),
                SecurityAuditFinding(
                    severity: .high, category: "spf_fail", messageId: "demo-sec-2",
                    subject: "Bill of Lading Revision #409", senderAddr: "dispatch@partner-logistics.example",
                    domain: "partner-logistics.example",
                    detail: "SPF softfail from unrecognized relay 198.51.100.42.", dateTs: now - 5400
                ),
                SecurityAuditFinding(
                    severity: .high, category: "punycode_homograph", messageId: "demo-sec-3",
                    subject: "Urgent Account Verification Required", senderAddr: "security@xn--paypa1-verify-example.com",
                    domain: "xn--paypa1-verify-example.com",
                    detail: "Internationalized Punycode lookalike domain impersonating payment portal.", dateTs: now - 7200
                ),
                SecurityAuditFinding(
                    severity: .medium, category: "dkim_fail", messageId: "demo-sec-4",
                    subject: "Weekly Partner Catalog Sync", senderAddr: "mailer@relay-vendor.example",
                    domain: "relay-vendor.example",
                    detail: "DKIM selector expired; third-party ESP sending without alignment.", dateTs: now - 14400
                ),
            ]
        )
    }

    // MARK: - Contradiction & Hardening Detection

    public static func detectPolicyContradictions(
        report: SecurityAuditReport?,
        policies: [DomainTrustPolicy],
        localeCode: String = "en"
    ) -> [SecurityPostureAiConflict] {
        guard let report else { return [] }
        let policyByDomain = Dictionary(
            policies.map { ($0.domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var grouped: [String: [SecurityAuditFinding]] = [:]
        for f in report.findings {
            if let dom = f.remediationDomain?.lowercased(), !dom.isEmpty { grouped[dom, default: []].append(f) }
        }
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        var conflicts: [SecurityPostureAiConflict] = []
        for (domain, items) in grouped.sorted(by: { $0.key < $1.key }) {
            guard let policy = policyByDomain[domain], policy.level == .trusted else { continue }
            let relevant = items.filter {
                $0.severity != .low || $0.category.contains("fail") || $0.category.contains("punycode") || $0.category.contains("mismatch")
            }
            guard !relevant.isEmpty else { continue }
            let topCat = relevant.first?.category ?? "auth_failure"
            let catLabel = SecurityAuditL10n.categoryLabel(topCat, localeCode: localeCode)
            let explanation = isZh
                ? "\(domain) 当前被标记为「信任」，但近期触发了 \(relevant.count) 条「\(catLabel)」等安全告警，建议降级复核。"
                : "\(domain) is marked Trusted yet triggered \(relevant.count) alert(s) including \(catLabel); review or downgrade trust."
            conflicts.append(SecurityPostureAiConflict(
                domain: domain, currentPolicyLevel: .trusted,
                findingCategory: topCat, findingCount: relevant.count, explanation: explanation
            ))
        }
        return conflicts
    }

    public static func derivePolicyRecommendations(
        report: SecurityAuditReport?,
        policies: [DomainTrustPolicy],
        localeCode: String = "en"
    ) -> [SecurityPostureAiPolicyAction] {
        guard let report else { return [] }
        let policyByDomain = Dictionary(
            policies.map { ($0.domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var grouped: [String: [SecurityAuditFinding]] = [:]
        for f in report.findings {
            if let dom = f.remediationDomain?.lowercased(), !dom.isEmpty { grouped[dom, default: []].append(f) }
        }
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        var actions: [SecurityPostureAiPolicyAction] = []
        for (domain, items) in grouped {
            let current = policyByDomain[domain]?.level
            let hasHigh = items.contains { $0.severity == .high }
            let hasPunycode = items.contains { $0.category.contains("punycode") }
            let hasAuthFail = items.contains {
                $0.category.contains("dmarc") || $0.category.contains("spf") || $0.category.contains("dkim")
            }
            let recommended: DomainTrustLevel?
            let urgency: SecurityPostureAiUrgency
            let rationale: String
            if current == .blocked {
                (recommended, urgency, rationale) = (nil, .steady, "")
            } else if hasPunycode || (hasHigh && items.count >= 2 && current != .trusted) || (current == nil && hasHigh && !hasAuthFail) {
                recommended = .blocked; urgency = .critical
                rationale = isZh
                    ? "检测到高危仿冒或连续异常（\(items.count) 条），建议直接拉黑拦截。"
                    : "Detected high-risk spoofing or repeated severe alerts (\(items.count)); block domain immediately."
            } else if current == .trusted {
                recommended = .suspicious; urgency = .critical
                rationale = isZh
                    ? "与「信任」规则冲突：近期出现 \(items.count) 条认证/安全异常，建议先降级为可疑并通知对方核验。"
                    : "Conflicts with Trusted policy (\(items.count) alert(s)); downgrade to Suspicious while verifying."
            } else if current == nil && (hasAuthFail || !items.isEmpty) {
                recommended = hasHigh ? .blocked : .suspicious
                urgency = hasHigh ? .critical : .elevated
                rationale = isZh
                    ? "未配置信任规则且出现 \(items.count) 条发件认证异常，建议纳入\(hasHigh ? "拦截" : "可疑观察")名单。"
                    : "Unpolicied domain with \(items.count) authentication/risk alert(s); apply protective rule."
            } else {
                (recommended, urgency, rationale) = (nil, .steady, "")
            }
            if let recommended {
                actions.append(SecurityPostureAiPolicyAction(
                    domain: domain, recommendedLevel: recommended, rationale: rationale,
                    urgency: urgency, affectedFindingsCount: items.count
                ))
            }
        }
        let order: [SecurityPostureAiUrgency: Int] = [.critical: 0, .elevated: 1, .steady: 2]
        return actions.sorted {
            let o1 = order[$0.urgency] ?? 2, o2 = order[$1.urgency] ?? 2
            if o1 != o2 { return o1 < o2 }
            if $0.affectedFindingsCount != $1.affectedFindingsCount { return $0.affectedFindingsCount > $1.affectedFindingsCount }
            return $0.domain < $1.domain
        }
    }

    // MARK: - Privacy-Safe Posture Digest & Prompt Builders

    /// Builds a compact, privacy-safe digest that deliberately excludes `DomainTrustPolicy.note` strings.
    public static func buildPostureDigest(
        report: SecurityAuditReport?,
        stats: PrivacyShieldStats,
        policies: [DomainTrustPolicy]
    ) -> String {
        var lines: [String] = []
        if let report {
            lines.append("Audit: grade=\(report.grade.rawValue), score=\(report.score)/100, scanned=\(report.summary.scannedMessages), highRisk=\(report.summary.highRiskCount), caution=\(report.summary.cautionCount), authFailures=\(report.summary.authFailureCount), punycode=\(report.summary.punycodeCount), blockedHits=\(report.summary.blockedDomainHits), suspiciousHits=\(report.summary.suspiciousDomainHits)")
            lines.append("TopFindings:")
            for f in report.findings.prefix(maxDigestFindings) {
                let dom = f.remediationDomain ?? f.senderAddr
                let cleanDetail = String(f.detail.replacingOccurrences(of: "\n", with: " ").prefix(120))
                lines.append("- domain=\(dom) | sev=\(f.severity.rawValue) | cat=\(f.category) | detail=\(cleanDetail)")
            }
        } else {
            lines.append("Audit: unavailable")
        }
        lines.append("PrivacyShield: trackersBlocked=\(stats.totalTrackersBlocked), scanned=\(stats.messagesScanned), trusted=\(stats.trustedPolicyCount), suspicious=\(stats.suspiciousPolicyCount), blocked=\(stats.blockedPolicyCount)")
        lines.append("Policies (notes redacted):")
        for p in policies.prefix(maxDigestPolicies) {
            lines.append("- domain=\(p.domain) | level=\(p.level.rawValue)")
        }
        return lines.joined(separator: "\n")
    }

    public static func buildAuditInstruction(
        report: SecurityAuditReport?,
        stats: PrivacyShieldStats,
        policies: [DomainTrustPolicy],
        outputLanguage: TranslationTargetLanguage,
        includeSecondaryBilingual: Bool
    ) -> String {
        let digest = buildPostureDigest(report: report, stats: stats, policies: policies)
        let companionLang = outputLanguage == .zhHans ? "English (en)" : "Simplified Chinese (zh-Hans)"
        let secondaryRule = includeSecondaryBilingual
            ? "Also set `secondary_summary` to a concise 1-2 sentence companion summary in \(companionLang)."
            : "Set `secondary_summary` to null."

        return """
        TASK OVERRIDE: Do NOT draft an email reply. Act as Plume Mail's Security Posture & Domain Trust Strategist.
        SECURITY RULE: Only cite exact domains and counts from the digest below. Never invent domains or leak internal notes.
        OUTPUT LANGUAGE: Write `headline`, `executive_summary`, `explanation`, `rationale`, and `plain_language_summary` in \(outputLanguage.nativeName) (`\(outputLanguage.aiLanguageCode)`). \(secondaryRule)
        OUTPUT FORMAT: Return ONLY one valid JSON object (no markdown fences) matching:
        {"urgency":"critical|elevated|steady","headline":"...","executive_summary":"...","secondary_summary":null,"conflicts":[{"domain":"...","current_policy_level":"trusted","finding_category":"...","finding_count":1,"explanation":"..."}],"recommendations":[{"domain":"...","recommended_level":"blocked|suspicious|trusted","rationale":"...","urgency":"critical|elevated|steady","affected_findings_count":1}],"glossary_notes":[{"term":"SPF / DKIM / DMARC","plain_language_summary":"..."}]}

        <mailbox_security_digest>
        \(digest)
        </mailbox_security_digest>
        """
    }

    public static func buildComplianceInstruction(
        report: SecurityAuditReport?,
        stats: PrivacyShieldStats,
        policies: [DomainTrustPolicy],
        targetDomain: String?,
        intent: SecurityComplianceIntent,
        tone: SecurityComplianceTone,
        targetLanguage: TranslationTargetLanguage,
        customContext: String
    ) -> String {
        let digest = buildPostureDigest(report: report, stats: stats, policies: policies)
        let cleanDomain = targetDomain?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanCtx = customContext.trimmingCharacters(in: .whitespacesAndNewlines)
        return """
        TASK OVERRIDE: Draft a professional outbound security/compliance email in \(targetLanguage.nativeName) (`\(targetLanguage.aiLanguageCode)`).
        INTENT: \(intent.rawValue) | TONE: \(tone.rawValue)
        TARGET DOMAIN: \(cleanDomain.isEmpty ? "All flagged domains in digest" : cleanDomain)
        PUBLIC CONTEXT: \(cleanCtx.isEmpty ? "(none)" : cleanCtx)
        FACTUAL GUARD: Preserve the exact target domain(s), audit grade/score (Grade \(report?.grade.rawValue ?? "A"), \(report?.score ?? 100)/100), and observed finding counts (\(report?.findings.count ?? 0)). Do NOT fabricate credentials or include private user notes.
        OUTPUT FORMAT: Return ONLY one valid JSON object (no markdown fences): {"subject":"...","body":"...","suggested_recipient":"..."}

        <mailbox_security_digest>
        \(digest)
        </mailbox_security_digest>
        """
    }

    // MARK: - Tolerant JSON Extraction & Parsers

    public static func extractJsonObject(from raw: String) -> Data? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNl = text.firstIndex(of: "\n") { text = String(text[text.index(after: firstNl)...]) }
            if let lastFence = text.range(of: "```", options: .backwards) { text = String(text[..<lastFence.lowerBound]) }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start <= end else { return nil }
        return String(text[start...end]).data(using: .utf8)
    }

    public static func parsePostureReport(
        rawText: String,
        report: SecurityAuditReport?,
        stats: PrivacyShieldStats,
        policies: [DomainTrustPolicy],
        outputLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> SecurityPostureAiReport {
        struct RawConflict: Decodable { let domain, current_policy_level, finding_category, explanation: String?; let finding_count: Int? }
        struct RawRec: Decodable { let domain, recommended_level, rationale, urgency: String?; let affected_findings_count: Int? }
        struct RawTerm: Decodable { let term, plain_language_summary: String? }
        struct RawReport: Decodable {
            let urgency, headline, executive_summary, secondary_summary: String?
            let conflicts: [RawConflict]?; let recommendations: [RawRec]?; let glossary_notes: [RawTerm]?
        }
        let fallback = heuristicAudit(report: report, stats: stats, policies: policies, outputLanguage: outputLanguage, localeCode: localeCode)
        guard let data = extractJsonObject(from: rawText),
              let decoded = try? JSONDecoder().decode(RawReport.self, from: data),
              let headline = decoded.headline?.trimmingCharacters(in: .whitespacesAndNewlines), !headline.isEmpty,
              let exec = decoded.executive_summary?.trimmingCharacters(in: .whitespacesAndNewlines), !exec.isEmpty else {
            return fallback
        }
        var conflicts: [SecurityPostureAiConflict] = (decoded.conflicts ?? []).compactMap { c in
            guard let dom = c.domain?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !dom.isEmpty else { return nil }
            let lvl = DomainTrustLevel(rawValue: (c.current_policy_level ?? "trusted").lowercased()) ?? .trusted
            return SecurityPostureAiConflict(
                domain: dom, currentPolicyLevel: lvl, findingCategory: c.finding_category ?? "auth_failure",
                findingCount: c.finding_count ?? 1, explanation: c.explanation ?? ""
            )
        }
        for det in detectPolicyContradictions(report: report, policies: policies, localeCode: localeCode) where !conflicts.contains(where: { $0.domain == det.domain }) {
            conflicts.append(det)
        }
        let recs: [SecurityPostureAiPolicyAction] = (decoded.recommendations ?? []).compactMap { r in
            guard let dom = r.domain?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !dom.isEmpty else { return nil }
            let lvl = DomainTrustLevel(rawValue: (r.recommended_level ?? "suspicious").lowercased()) ?? .suspicious
            return SecurityPostureAiPolicyAction(
                domain: dom, recommendedLevel: lvl, rationale: r.rationale ?? "",
                urgency: SecurityPostureAiUrgency.parse(r.urgency), affectedFindingsCount: r.affected_findings_count ?? 1
            )
        }
        let terms: [SecurityPostureAiTermExplanation] = (decoded.glossary_notes ?? []).compactMap { t in
            guard let term = t.term?.trimmingCharacters(in: .whitespacesAndNewlines), !term.isEmpty,
                  let summary = t.plain_language_summary?.trimmingCharacters(in: .whitespacesAndNewlines), !summary.isEmpty else { return nil }
            return SecurityPostureAiTermExplanation(term: term, plainLanguageSummary: summary)
        }
        return SecurityPostureAiReport(
            urgency: SecurityPostureAiUrgency.parse(decoded.urgency),
            headline: headline, executiveSummary: exec,
            secondarySummary: decoded.secondary_summary?.trimmingCharacters(in: .whitespacesAndNewlines),
            conflicts: conflicts, recommendations: recs.isEmpty ? fallback.recommendations : recs,
            glossaryNotes: terms.isEmpty ? fallback.glossaryNotes : terms,
            outputLanguage: outputLanguage, fromCache: false, isHeuristicFallback: false, isDemoSample: false
        )
    }

    public static func parseComplianceDraft(
        rawText: String,
        report: SecurityAuditReport?,
        stats: PrivacyShieldStats,
        policies: [DomainTrustPolicy],
        targetDomain: String?,
        intent: SecurityComplianceIntent,
        tone: SecurityComplianceTone,
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String
    ) -> SecurityComplianceDraft {
        struct RawDraft: Decodable { let subject, body, suggested_recipient: String? }
        let fallback = heuristicComplianceDraft(
            report: report, stats: stats, policies: policies, targetDomain: targetDomain,
            intent: intent, tone: tone, targetLanguage: targetLanguage, uiLocaleCode: uiLocaleCode, isDemo: false
        )
        guard let data = extractJsonObject(from: rawText),
              let decoded = try? JSONDecoder().decode(RawDraft.self, from: data),
              let subj = decoded.subject?.trimmingCharacters(in: .whitespacesAndNewlines), !subj.isEmpty,
              let body = decoded.body?.trimmingCharacters(in: .whitespacesAndNewlines), !body.isEmpty else {
            return fallback
        }
        let recipient = decoded.suggested_recipient?.trimmingCharacters(in: .whitespacesAndNewlines)
        return SecurityComplianceDraft(
            intent: intent, tone: tone, targetLanguage: targetLanguage, targetDomain: targetDomain,
            suggestedRecipient: (recipient?.isEmpty == false) ? recipient! : fallback.suggestedRecipient,
            subject: subj, body: body, fromCache: false, isHeuristicFallback: false, isDemoSample: false
        )
    }

    // MARK: - Zero-Leak Domain & Finding Fact Guard

    /// Verifies that required factual citations (domain, grade/score, finding counts) are preserved
    /// AND guarantees that private `DomainTrustPolicy.note` strings (length >= 6) never leak into outbound text.
    public static func verifyZeroLeakFactGuard(
        targetDomains: [String],
        report: SecurityAuditReport?,
        privateNotes: [String],
        subject: String,
        body: String,
        localeCode: String
    ) -> SecurityComplianceFactGuardReport {
        let lowerCombined = "\(subject)\n\(body)".lowercased()
        var items: [SecurityComplianceFactGuardItem] = []

        let cleanDomains = targetDomains.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.filter { !$0.isEmpty }
        if !cleanDomains.isEmpty {
            items.append(SecurityComplianceFactGuardItem(
                label: SecurityPostureAiL10n.string("posture_ai.guard.fact_domain", localeCode: localeCode),
                token: cleanDomains.first ?? "",
                isPreserved: cleanDomains.contains { lowerCombined.contains($0) }
            ))
        }
        if let report {
            let gradeStr = report.grade.rawValue.lowercased()
            let hasScoreOrGrade = lowerCombined.contains("\(report.score)") || lowerCombined.contains("grade \(gradeStr)") || lowerCombined.contains("评级 \(gradeStr)")
            items.append(SecurityComplianceFactGuardItem(
                label: SecurityPostureAiL10n.string("posture_ai.guard.fact_score", localeCode: localeCode),
                token: "\(report.grade.rawValue) (\(report.score)/100)",
                isPreserved: hasScoreOrGrade
            ))
            let counts = ["\(report.findings.count)", "\(report.summary.authFailureCount)", "\(report.summary.highRiskCount)", "\(report.summary.trackersBlocked)"]
            items.append(SecurityComplianceFactGuardItem(
                label: SecurityPostureAiL10n.string("posture_ai.guard.fact_findings", localeCode: localeCode),
                token: "\(report.findings.count)",
                isPreserved: counts.contains { !$0.isEmpty && lowerCombined.contains($0) }
            ))
        }

        var leaked: [String] = []
        var seen = Set<String>()
        for rawNote in privateNotes {
            let trimmed = rawNote.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 6 else { continue }
            if lowerCombined.contains(trimmed.lowercased()), seen.insert(trimmed).inserted {
                leaked.append(trimmed)
            }
        }
        return SecurityComplianceFactGuardReport(requiredItems: items, leakedPrivateNotes: leaked)
    }

    public static func scrubLeakedNotes(in text: String, privateNotes: [String]) -> String {
        var result = text
        for note in privateNotes {
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 6,
                  let regex = try? NSRegularExpression(pattern: NSRegularExpression.escapedPattern(for: trimmed), options: [.caseInsensitive]) else {
                continue
            }
            let ns = result as NSString
            result = regex.stringByReplacingMatches(in: result, options: [], range: NSRange(location: 0, length: ns.length), withTemplate: "[INTERNAL_NOTE_REDACTED]")
        }
        return result
    }

    // MARK: - Heuristic Posture & Glossary

    public static func heuristicAudit(
        report: SecurityAuditReport?,
        stats: PrivacyShieldStats,
        policies: [DomainTrustPolicy],
        outputLanguage: TranslationTargetLanguage,
        localeCode: String,
        isDemo: Bool = false
    ) -> SecurityPostureAiReport {
        let outIsZh = outputLanguage == .zhHans
        let outLocale = outIsZh ? "zh-Hans" : "en"
        let conflicts = detectPolicyContradictions(report: report, policies: policies, localeCode: outLocale)
        let recs = derivePolicyRecommendations(report: report, policies: policies, localeCode: outLocale)
        let highCount = report?.summary.highRiskCount ?? 0
        let authCount = report?.summary.authFailureCount ?? 0
        let punyCount = report?.summary.punycodeCount ?? 0
        let grade = report?.grade.rawValue ?? "A"
        let score = report?.score ?? 100

        let urgency: SecurityPostureAiUrgency = (!conflicts.isEmpty || punyCount > 0 || highCount >= 2 || score < 75)
            ? .critical
            : ((authCount > 0 || highCount > 0 || score < 90) ? .elevated : .steady)

        let headline = outIsZh
            ? (conflicts.isEmpty ? "当前邮箱安全评级 \(grade)（\(score)/100），发现 \(recs.count) 项域名策略待加固" : "发现 \(conflicts.count) 项信任规则冲突，邮箱安全评级 \(grade)（\(score)/100）")
            : (conflicts.isEmpty ? "Mailbox posture Grade \(grade) (\(score)/100) with \(recs.count) domain hardening action(s)" : "\(conflicts.count) trust-policy contradiction(s) detected · Grade \(grade) (\(score)/100)")

        let scanned = report?.summary.scannedMessages ?? stats.messagesScanned
        let enSummary = "Scanned \(scanned) messages: \(authCount) auth failure(s), \(punyCount) punycode lookalike(s), and \(stats.totalTrackersBlocked) tracker pixels blocked across \(policies.count) domain rules."
        let zhSummary = "共扫描 \(scanned) 封邮件：检出 \(authCount) 次发件认证失败、\(punyCount) 个形似编码域名，并依托 \(policies.count) 条域名规则拦截了 \(stats.totalTrackersBlocked) 次追踪像素。"

        return SecurityPostureAiReport(
            urgency: urgency, headline: headline,
            executiveSummary: outIsZh ? zhSummary : enSummary,
            secondarySummary: outIsZh ? enSummary : zhSummary,
            conflicts: conflicts, recommendations: recs,
            glossaryNotes: buildGlossaryNotes(report: report, conflicts: conflicts, isZh: outIsZh),
            outputLanguage: outputLanguage, fromCache: false, isHeuristicFallback: !isDemo, isDemoSample: isDemo
        )
    }

    private static func buildGlossaryNotes(
        report: SecurityAuditReport?,
        conflicts: [SecurityPostureAiConflict],
        isZh: Bool
    ) -> [SecurityPostureAiTermExplanation] {
        var notes: [SecurityPostureAiTermExplanation] = []
        if (report?.summary.authFailureCount ?? 0) > 0 || report == nil {
            notes.append(SecurityPostureAiTermExplanation(
                term: "SPF / DKIM / DMARC",
                plainLanguageSummary: isZh
                    ? "发件域名数字防伪章：未通过意味着发件服务器未获授权或邮件在途中被篡改，极易被用于冒充供应商改号收款。"
                    : "Email sender anti-forgery checks: failures mean the server wasn't authorized by the domain or content was altered in transit."
            ))
        }
        if (report?.summary.punycodeCount ?? 0) > 0 {
            notes.append(SecurityPostureAiTermExplanation(
                term: isZh ? "Punycode / 同形字仿冒" : "Punycode / Homograph",
                plainLanguageSummary: isZh
                    ? "以 xn-- 开头的国际域名编码，攻击者常用相似字母（如数字 1 冒充 l）伪装成常用收款或登录站点。"
                    : "xn-- encoded domains used to impersonate trusted brands by swapping lookalike characters."
            ))
        }
        if !conflicts.isEmpty {
            notes.append(SecurityPostureAiTermExplanation(
                term: isZh ? "信任规则冲突" : "Policy Conflict",
                plainLanguageSummary: isZh
                    ? "已被人工设为「信任」的域名近期出现认证失败，可能已被盗号中继或遭他人伪造发信，应先降级核验。"
                    : "A domain marked Trusted is failing authentication checks—possibly spoofed or misconfigured—and should be downgraded."
            ))
        }
        return notes
    }

    // MARK: - Compliance Studio Templates (7 Languages)

    public static func suggestedRecipient(for domain: String?, intent: SecurityComplianceIntent) -> String {
        let clean = domain?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        switch intent {
        case .vendorAuthFixRequest: return clean.isEmpty ? "postmaster@vendor-domain.com" : "postmaster@\(clean)"
        case .itSecurityIncidentBrief: return "soc@company.internal"
        case .executiveComplianceAttestation: return "security-audit@company.internal"
        }
    }

    public static func heuristicComplianceDraft(
        report: SecurityAuditReport?,
        stats: PrivacyShieldStats,
        policies: [DomainTrustPolicy],
        targetDomain: String?,
        intent: SecurityComplianceIntent,
        tone: SecurityComplianceTone,
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String,
        isDemo: Bool
    ) -> SecurityComplianceDraft {
        let dom = (targetDomain?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? targetDomain! : (report?.findings.first?.remediationDomain ?? "partner-logistics.example")
        let grade = report?.grade.rawValue ?? "B"
        let score = report?.score ?? 82
        let findingCount = report?.findings.count ?? 0
        let authFail = report?.summary.authFailureCount ?? 0
        let blocked = stats.totalTrackersBlocked
        let (subj, body) = composeLocalizedDraft(
            intent: intent, tone: tone, lang: targetLanguage, domain: dom,
            grade: grade, score: score, findingCount: findingCount, authFail: authFail,
            blockedTrackers: blocked, policyCount: policies.count
        )
        let uiLang = TranslationTargetLanguage.from(code: uiLocaleCode)
        let backPair: (String?, String?) = (uiLang == targetLanguage) ? (nil, nil) : composeLocalizedDraft(
            intent: intent, tone: tone, lang: uiLang, domain: dom,
            grade: grade, score: score, findingCount: findingCount, authFail: authFail,
            blockedTrackers: blocked, policyCount: policies.count
        )
        return SecurityComplianceDraft(
            intent: intent, tone: tone, targetLanguage: targetLanguage, targetDomain: dom,
            suggestedRecipient: suggestedRecipient(for: dom, intent: intent),
            subject: subj, body: body,
            backTranslationSubject: backPair.0, backTranslationBody: backPair.1,
            fromCache: false, isHeuristicFallback: !isDemo, isDemoSample: isDemo
        )
    }

    private static func composeLocalizedDraft(
        intent: SecurityComplianceIntent,
        tone: SecurityComplianceTone,
        lang: TranslationTargetLanguage,
        domain: String,
        grade: String,
        score: Int,
        findingCount: Int,
        authFail: Int,
        blockedTrackers: Int,
        policyCount: Int
    ) -> (String, String) {
        let tag: String = switch (tone, lang) {
        case (.urgent, .zhHans): "【紧急督办】"
        case (.urgent, .ja): "【緊急】"
        case (.urgent, .ko): "[긴급] "
        case (.urgent, _): "[URGENT] "
        default: ""
        }
        switch (intent, lang) {
        case (.vendorAuthFixRequest, .zhHans):
            return ("\(tag)请协助修复发件域名 \(domain) 的 SPF / DKIM / DMARC 认证异常（审计评级 \(grade) · \(score)/100）",
                    "您好：\n\n近期安全审计显示（邮箱整体评级 \(grade)，得分 \(score)/100，共检出 \(findingCount) 条告警，含 \(authFail) 次发件认证异常），来自 \(domain) 的邮件存在 SPF/DKIM/DMARC 对齐失败风险。\n\n为防止商业欺诈仿冒并保障双方邮件正常投递，请贵司邮局管理员核查并补充授权发件 IP（SPF）、重新轮换 DKIM 密钥并启用 DMARC 策略。\n\n完成配置后请回复确认，感谢配合。")
        case (.itSecurityIncidentBrief, .zhHans):
            return ("\(tag)IT 安全升级简报：域名 \(domain) 触发异常告警（评级 \(grade) · \(score)/100）",
                    "安全团队您好：\n\n本地邮件安全策略师在最近审计中（评级 \(grade)，得分 \(score)/100，共 \(findingCount) 条安全发现，\(authFail) 次认证失败）识别出高关注域名 \(domain)。\n\n建议核查邮件网关拦截策略并通知相关业务人员启用带外二次核验。")
        case (.executiveComplianceAttestation, .zhHans):
            return ("邮箱安全与隐私合规执行摘要（评级 \(grade) · \(score)/100）",
                    "各位领导及审计团队：\n\n截至本次本地审计，终端邮箱安全态势评级为 \(grade)（\(score)/100），已识别并记录 \(findingCount) 条发件认证与域名风险（含 \(authFail) 次认证异常），累计通过 \(policyCount) 条域名信任规则拦截 \(blockedTrackers) 次隐藏追踪像素。\n\n所有审计分析均在本地执行，未向第三方泄露通信内容。")
        case (.vendorAuthFixRequest, .ja):
            return ("\(tag)\(domain) の SPF/DKIM/DMARC 認証設定ご確認のお願い（監査評価 \(grade) · \(score)/100）",
                    "ご担当者様\n\nメールセキュリティ監査（評価 \(grade)、スコア \(score)/100、検出件数 \(findingCount) 件、認証エラー \(authFail) 件）において、\(domain) からのメールで SPF/DKIM/DMARC の検証失敗が確認されました。\n\nなりすまし防止および確実な配送のため、DNS レコード（SPF/DKIM/DMARC）の確認・修正をお願いいたします。")
        case (.vendorAuthFixRequest, .ko):
            return ("\(tag)\(domain) 도메인 SPF/DKIM/DMARC 인증 오류 조치 요청 (등급 \(grade) · \(score)/100)",
                    "안녕하세요,\n\n최근 보안 감사 결과(등급 \(grade), 점수 \(score)/100, 탐지 \(findingCount)건, 인증 실패 \(authFail)건) \(domain) 도메인에서 SPF/DKIM/DMARC 정렬 오류가 확인되었습니다.\n\n사칭 메일 차단 및 정상 수신을 위해 DNS 인증 레코드 점검 및 수정을 요청드립니다.")
        case (.vendorAuthFixRequest, .fr):
            return ("\(tag)Correction requise SPF/DKIM/DMARC pour \(domain) (Score \(score)/100 · Grade \(grade))",
                    "Bonjour,\n\nNotre audit de sécurité (Grade \(grade), score \(score)/100, \(findingCount) alerte(s) dont \(authFail) échec(s) d'authentification) signale des anomalies SPF/DKIM/DMARC sur le domaine \(domain).\n\nMerci de vérifier vos enregistrements DNS afin de prévenir toute usurpation d'identité.")
        case (.vendorAuthFixRequest, .de):
            return ("\(tag)SPF/DKIM/DMARC-Korrektur für \(domain) erforderlich (Bewertung \(grade) · \(score)/100)",
                    "Guten Tag,\n\nunser Sicherheitsaudit (Note \(grade), \(score)/100 Punkte, \(findingCount) Befund(e), davon \(authFail) Authentifizierungsfehler) meldet SPF-/DKIM-/DMARC-Abweichungen für \(domain).\n\nBitte prüfen und korrigieren Sie die DNS-Einträge zeitnah.")
        case (.vendorAuthFixRequest, .es):
            return ("\(tag)Solicitud de ajuste SPF/DKIM/DMARC para \(domain) (Grado \(grade) · \(score)/100)",
                    "Hola,\n\nNuestra auditoría de seguridad (Grado \(grade), puntuación \(score)/100, \(findingCount) alerta(s), \(authFail) fallo(s) de autenticación) detectó errores de alineación SPF/DKIM/DMARC en \(domain).\n\nPor favor, revisen sus registros DNS para evitar suplantación de remitente.")
        case (.itSecurityIncidentBrief, _):
            return ("\(tag)IT Security Incident Brief: \(domain) Flagged in Mailbox Audit (Grade \(grade), \(score)/100)",
                    "Hello IT / SOC Team,\n\nOur local mailbox security audit (Grade \(grade), \(score)/100; \(findingCount) finding(s), including \(authFail) authentication failure(s)) flagged domain \(domain) for elevated spoofing/authentication risk.\n\nRecommended action: enforce strict quarantine/block controls on \(domain) and require out-of-band verification for financial or credential requests.")
        case (.executiveComplianceAttestation, _):
            return ("Mailbox Privacy & Domain Trust Compliance Attestation (Grade \(grade), \(score)/100)",
                    "Executive & Audit Summary:\n\nCurrent local mailbox posture is Grade \(grade) (\(score)/100), tracking \(findingCount) security finding(s) (\(authFail) auth anomaly/anomalies) alongside \(policyCount) explicit domain trust policies and \(blockedTrackers) blocked tracking pixels.\n\nAll correlation and domain hardening checks run locally with strict zero-leak outbound controls.")
        default:
            return ("\(tag)Action Requested: Fix SPF/DKIM/DMARC Alignment for \(domain) (Grade \(grade), \(score)/100)",
                    "Hello Postmaster / Security Team,\n\nRecent mailbox security telemetry (Grade \(grade), \(score)/100; \(findingCount) finding(s), \(authFail) authentication failure(s)) shows messages referencing \(domain) failing SPF/DKIM/DMARC alignment.\n\nPlease verify authorized sending IPs in SPF, validate DKIM signing keys, and enforce a DMARC policy to protect mutual recipients against spoofing.")
        }
    }

    public static func exportBilingualComplianceMarkdown(
        draft: SecurityComplianceDraft,
        factGuard: SecurityComplianceFactGuardReport,
        localeCode: String
    ) -> String {
        var lines: [String] = [
            "# \(SecurityPostureAiL10n.string("posture_ai.studio.title", localeCode: localeCode))",
            "- Intent: \(draft.intent.localizedTitle(localeCode: localeCode))",
            "- Domain: \(draft.targetDomain ?? "All Flagged Domains")",
            "- Recipient: \(draft.suggestedRecipient)",
            "- Language: \(draft.targetLanguage.nativeName)",
            "- Zero-Leak Guard: \(factGuard.isClean ? "PASS" : "CHECK") (\(factGuard.preservedCount)/\(factGuard.totalRequiredCount) facts, \(factGuard.leakedPrivateNotes.count) leaked notes)",
            "", "## \(draft.targetLanguage.nativeName)", "**Subject:** \(draft.subject)", "", draft.body,
        ]
        if let backBody = draft.backTranslationBody, !backBody.isEmpty {
            lines.append(contentsOf: ["", "## Back-Translation Verification"])
            if let backSubj = draft.backTranslationSubject, !backSubj.isEmpty { lines.append("**Subject:** \(backSubj)") }
            lines.append(contentsOf: ["", backBody])
        }
        return lines.joined(separator: "\n")
    }
}
