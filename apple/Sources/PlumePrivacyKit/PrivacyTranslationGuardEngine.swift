import Foundation
import PlumeModels

/// Deterministic local scanner, privacy-safe prompt builder, JSON response parser,
/// and `--demo` / local fallback synthesizer for Privacy × Cloud-Translation Data Boundaries.
public enum PrivacyTranslationGuardEngine: Sendable {
    public static let demoBillingSender = "billing@globalbank.example"
    public static let demoLegalSender = "legal@partner-law.example"
    public static let demoTrackerSender = "promo@tracker-mail.example"

    // MARK: - Domain Sensitivity Classification

    /// Classifies an email address or domain (with optional local subject hint) into a sensitivity category.
    /// Subject hints are strictly evaluated on-device and are never forwarded to AI endpoints.
    public static func classifyDomainCategory(
        addressOrDomain: String,
        subjectHint: String? = nil
    ) -> PrivacyTranslationDomainCategory {
        let normalized = addressOrDomain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let subjectNorm = (subjectHint ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let combined = subjectNorm.isEmpty ? normalized : "\(normalized) \(subjectNorm)"

        if matchesAnyKeyword(in: normalized, keywords: [
            "security", "auth", "otp", "2fa", "mfa", "token", "vault", "sso",
            "iam", "credential", "password", "verify", "passkey", "recovery"
        ]) || matchesAnyKeyword(in: subjectNorm, keywords: ["verification code", "one-time", "password reset", "验证码", "凭据"]) {
            return .securityAuth
        }

        if matchesAnyKeyword(in: combined, keywords: [
            "legal", "law", "counsel", "attorney", "nda", "contract", "compliance",
            "gdpr", "dpo", "court", "patent", "trademark", "arbiter", "litigation"
        ]) || matchesAnyKeyword(in: subjectNorm, keywords: ["confidential", "保密协议", "法务", "合同"]) {
            return .legal
        }

        if matchesAnyKeyword(in: combined, keywords: [
            "bank", "stripe", "paypal", "billing", "invoice", "payment", "treasury",
            "tax", "irs", "audit", "accounting", "wise", "revolut", "chase", "citi",
            "hsbc", "amex", "visa", "mastercard", "fintech", "ledger", "finance", "wire"
        ]) || matchesAnyKeyword(in: subjectNorm, keywords: ["statement", "remittance", "账单", "发票", "汇款"]) {
            return .finance
        }

        if matchesAnyKeyword(in: combined, keywords: [
            "hr", "payroll", "people", "talent", "recruiting", "compensation",
            "salary", "benefits", "workday", "gusto", "rippling", "adp", "bamboohr"
        ]) || matchesAnyKeyword(in: subjectNorm, keywords: ["offer letter", "payslip", "薪资", "人事"]) {
            return .hrPayroll
        }

        if matchesAnyKeyword(in: combined, keywords: [
            "health", "clinic", "hospital", "medical", "patient", "pharma",
            "doctor", "hipaa", "lab", "dental", "radiology"
        ]) || matchesAnyKeyword(in: subjectNorm, keywords: ["diagnosis", "prescription", "病历", "体检"]) {
            return .healthcare
        }

        if matchesAnyKeyword(in: normalized, keywords: [
            "promo", "marketing", "newsletter", "campaign", "tracker", "deals",
            "offers", "digest", "blast", "mailchimp", "sendgrid", "klaviyo",
            "hubspot", "marketo", "braze", "iterable", "constantcontact", "ads",
            "analytics", "telemetry", "tracking", "sale", "coupon"
        ]) {
            return .marketingTracker
        }

        return .general
    }

    private static func matchesAnyKeyword(in haystack: String, keywords: [String]) -> Bool {
        guard !haystack.isEmpty else { return false }
        let tokens = Set(haystack.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty })
        for kw in keywords {
            if kw.contains(" ") {
                if haystack.contains(kw) { return true }
            } else if kw.count <= 3 {
                if tokens.contains(kw) { return true }
            } else if tokens.contains(kw) || haystack.contains(kw) {
                return true
            }
        }
        return false
    }

    /// Extracts domain suffix safely without exposing personal local-parts.
    public static func redactedDomainLabel(for identifier: String) -> String {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed == "global" || trimmed == "compose" { return trimmed }
        if let atIdx = trimmed.lastIndex(of: "@") {
            let domain = String(trimmed[trimmed.index(after: atIdx)...])
            return domain.isEmpty ? "unknown.domain" : domain
        }
        return trimmed.isEmpty ? "unknown.domain" : trimmed
    }

    // MARK: - Deterministic Boundary Scan

    public static func scan(
        aiConfig: AiConfig,
        autoTranslateForeign: Bool,
        preferredEngine: TranslationEngine,
        composeTranslateLocalOnly: Bool,
        senderPreferences: [SenderPreference],
        trustedSenders: [String],
        messages: [MessageSummary],
        isDemo: Bool,
        localeCode: String,
        resolvedTargets: Set<String> = []
    ) -> PrivacyTranslationGuardSnapshot {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let cloudAiActive = aiConfig.enabled && !aiConfig.isLocalEndpoint
        let endpointLabel = aiConfig.endpointDisplayHost

        var findings: [PrivacyTranslationGuardFinding] = []
        var seenFindingIds = Set<String>()
        var confidentialSenders = Set<String>()
        var guardedSenders = Set<String>()
        var riskyTrustedCount = 0

        let prefByNorm = Dictionary(
            senderPreferences.map { (SenderPreference.normalizedAddress($0.senderAddr), $0) },
            uniquingKeysWith: { first, _ in first }
        )

        // 1. Inspect explicit sender preferences for sensitive cloud auto-translation
        for pref in senderPreferences.sorted(by: { $0.senderAddr.lowercased() < $1.senderAddr.lowercased() }) {
            let norm = SenderPreference.normalizedAddress(pref.senderAddr)
            guard !norm.isEmpty else { continue }
            let matchingMsg = messages.first { SenderPreference.normalizedAddress($0.from.address) == norm }
            let category = classifyDomainCategory(addressOrDomain: norm, subjectHint: matchingMsg?.subject)
            if category.isSensitive { confidentialSenders.insert(norm) }

            let explicitEngine = pref.parsedEngine
            let effectiveEngine = explicitEngine ?? preferredEngine
            if pref.autoTranslate == false || explicitEngine == .system {
                if category.isSensitive { guardedSenders.insert(norm) }
                continue
            }

            if pref.autoTranslate == true && category.isSensitive && (effectiveEngine == .ai || cloudAiActive) {
                let domainLabel = redactedDomainLabel(for: norm)
                let catTitle = category.localizedTitle(localeCode: localeCode)
                let title = isZh
                    ? "敏感发件人开启了云端自动翻译：\(norm)"
                    : "Confidential sender auto-translates via Cloud AI: \(norm)"
                let detail = isZh
                    ? "识别为「\(catTitle)」（\(domainLabel)），当前自动翻译将经由云端模型处理；建议固定为 Apple 本机翻译或永不自动翻译。"
                    : "Classified as \(catTitle) (\(domainLabel)). Auto-translation currently routes via cloud model; pin to Apple On-Device translation or disable auto-translate."
                let finding = PrivacyTranslationGuardFinding(
                    kind: .confidentialCloudAutoTranslate,
                    severity: .high,
                    targetIdentifier: norm,
                    domainCategory: category,
                    title: title,
                    detail: detail,
                    recommendedAction: .pinOnDeviceSystemTranslation
                )
                if seenFindingIds.insert(finding.id).inserted { findings.append(finding) }
            }
        }

        // 2. Inspect inbox messages for sensitive senders exposed by global auto-translate
        var unguardedMessageSenders: [(address: String, category: PrivacyTranslationDomainCategory)] = []
        for msg in messages {
            let norm = SenderPreference.normalizedAddress(msg.from.address)
            guard !norm.isEmpty else { continue }
            let category = classifyDomainCategory(addressOrDomain: norm, subjectHint: msg.subject)
            guard category.isSensitive else { continue }
            confidentialSenders.insert(norm)

            if let pref = prefByNorm[norm] {
                if pref.autoTranslate == false || pref.parsedEngine == .system { guardedSenders.insert(norm) }
                continue
            }

            if autoTranslateForeign && (preferredEngine == .ai || cloudAiActive) {
                if !unguardedMessageSenders.contains(where: { $0.address == norm }) {
                    unguardedMessageSenders.append((norm, category))
                }
            }
        }

        if autoTranslateForeign && (preferredEngine == .ai || cloudAiActive) {
            if !unguardedMessageSenders.isEmpty {
                for item in unguardedMessageSenders.prefix(4) {
                    let catTitle = item.category.localizedTitle(localeCode: localeCode)
                    let finding = PrivacyTranslationGuardFinding(
                        kind: .globalAutoTranslateUnguarded,
                        severity: .high,
                        targetIdentifier: item.address,
                        domainCategory: item.category,
                        title: isZh
                            ? "全局自动翻译覆盖到敏感发件人：\(item.address)"
                            : "Global auto-translate covers sensitive sender: \(item.address)",
                        detail: isZh
                            ? "已开启外语自动翻译且默认引擎为云端 AI，\(catTitle)邮件将在阅读时自动外发云端；建议为其设置本机翻译例外。"
                            : "Global foreign auto-translate with Cloud AI will transmit \(catTitle) emails automatically; pin an on-device exception for this sender.",
                        recommendedAction: .pinOnDeviceSystemTranslation
                    )
                    if seenFindingIds.insert(finding.id).inserted { findings.append(finding) }
                }
            } else if !resolvedTargets.contains("global") {
                let finding = PrivacyTranslationGuardFinding(
                    kind: .globalAutoTranslateUnguarded,
                    severity: .medium,
                    targetIdentifier: "global",
                    domainCategory: .general,
                    title: isZh ? "全局外语自动翻译未配置敏感域隔离" : "Global auto-translate runs on Cloud AI without sensitive exceptions",
                    detail: isZh
                        ? "当前开启了全局外语自动翻译且使用云端模型，但尚未为高敏域名设置本机翻译隔离；建议关闭全局自动翻译或锁定为本机引擎。"
                        : "Global foreign auto-translate uses Cloud AI with no on-device exceptions configured; disable global auto-translate or pin on-device.",
                    recommendedAction: .disableAutoTranslate
                )
                if seenFindingIds.insert(finding.id).inserted { findings.append(finding) }
            }
        }

        // 3. Inspect Compose Cloud-Translation Local-Only safeguard
        if !composeTranslateLocalOnly && (cloudAiActive || !confidentialSenders.isEmpty) && !resolvedTargets.contains("compose") {
            let sev: PrivacyTranslationGuardSeverity = (cloudAiActive && !confidentialSenders.isEmpty) ? .high : .medium
            let finding = PrivacyTranslationGuardFinding(
                kind: .composeCloudExposure,
                severity: sev,
                targetIdentifier: "compose",
                domainCategory: .general,
                title: isZh ? "写信窗口未锁定「仅 Apple 本机翻译」" : "Compose translation is not locked to On-Device",
                detail: isZh
                    ? "撰写发往敏感合作方或外部联系人的草稿时，误触 AI 润色/翻译可能将草稿明文发往云端；建议开启写信仅本机翻译。"
                    : "Compose drafts can currently be sent to cloud translation endpoints; enable Compose Local-Only to enforce on-device translation.",
                recommendedAction: .enableComposeLocalOnly
            )
            if seenFindingIds.insert(finding.id).inserted { findings.append(finding) }
        }

        // 4. Inspect Trusted Remote-Image Senders for marketing/tracker exposure
        for rawSender in trustedSenders.sorted(by: { $0.lowercased() < $1.lowercased() }) {
            let norm = SenderPreference.normalizedAddress(rawSender)
            guard !norm.isEmpty, classifyDomainCategory(addressOrDomain: norm) == .marketingTracker else { continue }
            riskyTrustedCount += 1
            let domainLabel = redactedDomainLabel(for: norm)
            let finding = PrivacyTranslationGuardFinding(
                kind: .trackerTrustedImageSender,
                severity: .medium,
                targetIdentifier: norm,
                domainCategory: .marketingTracker,
                title: isZh ? "高追踪营销域位于远程图片白名单：\(norm)" : "Marketing tracker domain in remote-image whitelist: \(norm)",
                detail: isZh
                    ? "域名 \(domainLabel) 属于营销/追踪类发件人，自动加载远程图片会泄露您的 IP 地址与邮件打开时间。"
                    : "Domain \(domainLabel) belongs to a marketing/tracker sender; auto-loading remote images leaks your IP address and open timestamps.",
                recommendedAction: .revokeTrustedSender
            )
            if seenFindingIds.insert(finding.id).inserted { findings.append(finding) }
        }

        // 5. Demo Showcase Samples when running in `--demo` with no real risk samples yet
        var usingDemoSamples = false
        if isDemo && findings.isEmpty {
            let demoFindings = buildDemoShowcaseFindings(
                prefByNorm: prefByNorm,
                composeTranslateLocalOnly: composeTranslateLocalOnly,
                resolvedTargets: resolvedTargets,
                isZh: isZh
            )
            if !demoFindings.isEmpty {
                usingDemoSamples = true
                findings.append(contentsOf: demoFindings)
                confidentialSenders.insert(demoBillingSender)
                confidentialSenders.insert(demoLegalSender)
                riskyTrustedCount += demoFindings.filter { $0.kind == .trackerTrustedImageSender }.count
            }
        }

        findings.sort {
            if $0.severity.sortRank != $1.severity.sortRank { return $0.severity.sortRank < $1.severity.sortRank }
            return $0.targetIdentifier < $1.targetIdentifier
        }

        let score = computeScore(findings: findings)
        let tier: PrivacyTranslationGuardTier = score >= 85 ? .strong : (score >= 60 ? .moderate : .attention)

        return PrivacyTranslationGuardSnapshot(
            score: score,
            tier: tier,
            cloudAiActive: cloudAiActive,
            cloudEndpointLabel: endpointLabel,
            globalAutoTranslateEnabled: autoTranslateForeign,
            preferredEngine: preferredEngine,
            composeTranslateLocalOnly: composeTranslateLocalOnly,
            confidentialSenderCount: confidentialSenders.count,
            riskyTrustedSenderCount: riskyTrustedCount,
            guardedSenderCount: guardedSenders.count,
            findings: findings,
            usingDemoSamples: usingDemoSamples
        )
    }

    private static func buildDemoShowcaseFindings(
        prefByNorm: [String: SenderPreference],
        composeTranslateLocalOnly: Bool,
        resolvedTargets: Set<String>,
        isZh: Bool
    ) -> [PrivacyTranslationGuardFinding] {
        var samples: [PrivacyTranslationGuardFinding] = []

        let billingGuarded = resolvedTargets.contains(demoBillingSender)
            || prefByNorm[demoBillingSender]?.autoTranslate == false
            || prefByNorm[demoBillingSender]?.parsedEngine == .system
        if !billingGuarded {
            samples.append(PrivacyTranslationGuardFinding(
                kind: .confidentialCloudAutoTranslate,
                severity: .high,
                targetIdentifier: demoBillingSender,
                domainCategory: .finance,
                title: isZh ? "金融账单发件人正在使用云端自动翻译：\(demoBillingSender)" : "Finance sender routes through Cloud Auto-Translate: \(demoBillingSender)",
                detail: isZh
                    ? "银行与对账单域名（globalbank.example）当前允许云端模型自动翻译，存在财务明文外发风险；建议切换为 Apple 本机翻译。"
                    : "Banking & billing domain (globalbank.example) currently auto-translates via Cloud AI; pin to Apple On-Device translation.",
                recommendedAction: .pinOnDeviceSystemTranslation,
                isDemoSample: true
            ))
        }

        let legalGuarded = resolvedTargets.contains(demoLegalSender)
            || prefByNorm[demoLegalSender]?.autoTranslate == false
            || prefByNorm[demoLegalSender]?.parsedEngine == .system
        if !legalGuarded {
            samples.append(PrivacyTranslationGuardFinding(
                kind: .confidentialCloudAutoTranslate,
                severity: .high,
                targetIdentifier: demoLegalSender,
                domainCategory: .legal,
                title: isZh ? "法务保密域名未设置本机翻译隔离：\(demoLegalSender)" : "Legal & NDA sender lacks On-Device boundary: \(demoLegalSender)",
                detail: isZh
                    ? "律所与 NDA 往来域名（partner-law.example）未锁定本机处理，建议切换为 Apple 本机翻译或设为永不自动翻译。"
                    : "Legal counsel domain (partner-law.example) is not isolated on-device; switch to Apple On-Device translation or disable auto-translate.",
                recommendedAction: .pinOnDeviceSystemTranslation,
                isDemoSample: true
            ))
        }

        if !resolvedTargets.contains(demoTrackerSender) {
            samples.append(PrivacyTranslationGuardFinding(
                kind: .trackerTrustedImageSender,
                severity: .medium,
                targetIdentifier: demoTrackerSender,
                domainCategory: .marketingTracker,
                title: isZh ? "追踪营销域名处于远程图片白名单：\(demoTrackerSender)" : "Marketing tracker domain in remote-image whitelist: \(demoTrackerSender)",
                detail: isZh
                    ? "营销群发域名（tracker-mail.example）位于远程图片自动加载白名单，可能回传打开像素与 IP 位置；建议立即撤回。"
                    : "Bulk promotional domain (tracker-mail.example) is whitelisted for remote images, exposing tracking pixels and IP metadata.",
                recommendedAction: .revokeTrustedSender,
                isDemoSample: true
            ))
        }

        if !composeTranslateLocalOnly && !resolvedTargets.contains("compose") {
            samples.append(PrivacyTranslationGuardFinding(
                kind: .composeCloudExposure,
                severity: .medium,
                targetIdentifier: "compose",
                domainCategory: .legal,
                title: isZh ? "写信窗口尚未启用「仅 Apple 本机翻译」" : "Compose window translation is not locked to On-Device",
                detail: isZh
                    ? "对外回复法务/财务邮件时，启用「写信仅本机翻译」可防止草稿内容意外触达云端翻译 API。"
                    : "Enable Compose Local-Only to guarantee outbound drafts to finance/legal contacts never leave your Mac during translation.",
                recommendedAction: .enableComposeLocalOnly,
                isDemoSample: true
            ))
        }

        return samples
    }

    private static func computeScore(findings: [PrivacyTranslationGuardFinding]) -> Int {
        var score = 100
        for item in findings {
            switch item.severity {
            case .high: score -= 18
            case .medium: score -= 11
            case .low: score -= 5
            }
        }
        return max(0, min(100, score))
    }

    // MARK: - Zero-Body Redacted AI Prompt & JSON Parser

    /// Builds a strictly redacted metadata prompt. Never includes email bodies, subjects, or personal local-parts.
    public static func buildAuditPrompt(
        snapshot: PrivacyTranslationGuardSnapshot,
        localeCode: String
    ) -> String {
        var metadataLines: [String] = [
            "guard_score=\(snapshot.score)/100 (tier=\(snapshot.tier.rawValue))",
            "cloud_ai_active=\(snapshot.cloudAiActive)",
            "global_auto_translate=\(snapshot.globalAutoTranslateEnabled)",
            "preferred_engine=\(snapshot.preferredEngine.rawValue)",
            "compose_translate_local_only=\(snapshot.composeTranslateLocalOnly)",
            "confidential_domains_detected=\(snapshot.confidentialSenderCount)",
            "guarded_senders=\(snapshot.guardedSenderCount)",
            "risky_trusted_image_senders=\(snapshot.riskyTrustedSenderCount)"
        ]

        if snapshot.findings.isEmpty {
            metadataLines.append("findings=none (all boundaries hardened)")
        } else {
            metadataLines.append("redacted_findings:")
            for f in snapshot.findings.prefix(12) {
                metadataLines.append(
                    "- target_domain=\(redactedDomainLabel(for: f.targetIdentifier)) | risk=\(f.kind.rawValue) | severity=\(f.severity.rawValue) | category=\(f.domainCategory.rawValue) | recommended=\(f.recommendedAction.rawValue)"
                )
            }
        }

        return """
        ROLE: You are Plume Mail's Privacy & Cloud-Translation Data-Boundary Auditor.
        PRIVACY CONTRACT: You ONLY receive redacted domain suffixes, domain categories, and boolean policy flags (zero email bodies, zero subjects, zero personal local-parts). Never fabricate email contents.
        TASK: Produce a bilingual (English + Simplified Chinese) executive privacy-boundary assessment, prioritized hardening recommendations mapped to exact `target_identifier` domain/setting values from the metadata, and a clean shareable Markdown Policy Brief in both EN and ZH-Hans.
        PREFERRED_UI_LOCALE: \(localeCode)
        OUTPUT FORMAT: Return ONLY one valid JSON object (no markdown fences) matching:
        {"headline_en":"...","headline_zh":"...","summary_en":"2-3 concise sentences","summary_zh":"2-3句精炼中文评估","recommendations":[{"target_identifier":"domain or compose or global","domain_category":"finance|legal|hr_payroll|healthcare|security_auth|marketing_tracker|general","severity":"high|medium|low","recommended_action":"pin_on_device_system_translation|disable_auto_translate|enable_compose_local_only|revoke_trusted_sender","title_en":"...","title_zh":"...","rationale_en":"...","rationale_zh":"..."}],"policy_brief_en":"# AI Translation Data-Boundary Policy\\n...","policy_brief_zh":"# AI 翻译数据边界策略备忘录\\n..."}

        <redacted_boundary_metadata>
        \(metadataLines.joined(separator: "\n"))
        </redacted_boundary_metadata>
        """
    }

    public static func extractJsonObject(from raw: String) -> Data? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNewline = text.firstIndex(of: "\n") { text = String(text[text.index(after: firstNewline)...]) }
            if let lastFence = text.range(of: "```", options: .backwards) { text = String(text[..<lastFence.lowerBound]) }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start <= end else { return nil }
        return String(text[start...end]).data(using: .utf8)
    }

    public static func parseAiReport(
        _ rawText: String,
        snapshot: PrivacyTranslationGuardSnapshot,
        localeCode: String
    ) -> PrivacyTranslationGuardAiReport {
        struct RawTip: Decodable {
            let target_identifier, domain_category, severity, recommended_action: String?
            let title_en, title_zh, rationale_en, rationale_zh: String?
        }
        struct RawReport: Decodable {
            let headline_en, headline_zh, summary_en, summary_zh, policy_brief_en, policy_brief_zh: String?
            let recommendations: [RawTip]?
        }

        let fallback = buildFallbackReport(snapshot: snapshot, localeCode: localeCode, isDemoFallback: false)
        guard let data = extractJsonObject(from: rawText),
              let decoded = try? JSONDecoder().decode(RawReport.self, from: data),
              let hEn = decoded.headline_en?.trimmingCharacters(in: .whitespacesAndNewlines), !hEn.isEmpty,
              let hZh = decoded.headline_zh?.trimmingCharacters(in: .whitespacesAndNewlines), !hZh.isEmpty,
              let sEn = decoded.summary_en?.trimmingCharacters(in: .whitespacesAndNewlines), !sEn.isEmpty,
              let sZh = decoded.summary_zh?.trimmingCharacters(in: .whitespacesAndNewlines), !sZh.isEmpty else {
            return fallback
        }

        let parsedTips: [PrivacyTranslationGuardAiTip] = (decoded.recommendations ?? []).compactMap { tip in
            guard let rawTarget = tip.target_identifier?.trimmingCharacters(in: .whitespacesAndNewlines), !rawTarget.isEmpty,
                  let action = PrivacyTranslationGuardActionKind.parse(tip.recommended_action) else { return nil }
            let resolvedTarget = resolveTargetIdentifier(rawTarget: rawTarget, findings: snapshot.findings)
            let tEn = tip.title_en?.trimmingCharacters(in: .whitespacesAndNewlines) ?? action.localizedTitle(localeCode: "en")
            let tZh = tip.title_zh?.trimmingCharacters(in: .whitespacesAndNewlines) ?? action.localizedTitle(localeCode: "zh-Hans")
            let rEn = tip.rationale_en?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let rZh = tip.rationale_zh?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return PrivacyTranslationGuardAiTip(
                targetIdentifier: resolvedTarget,
                domainCategory: PrivacyTranslationDomainCategory.parse(tip.domain_category),
                severity: PrivacyTranslationGuardSeverity.parse(tip.severity),
                recommendedAction: action,
                titleEn: tEn.isEmpty ? action.localizedTitle(localeCode: "en") : tEn,
                titleZh: tZh.isEmpty ? action.localizedTitle(localeCode: "zh-Hans") : tZh,
                rationaleEn: rEn.isEmpty ? tEn : rEn,
                rationaleZh: rZh.isEmpty ? tZh : rZh
            )
        }

        let briefEn = decoded.policy_brief_en?.trimmingCharacters(in: .whitespacesAndNewlines)
        let briefZh = decoded.policy_brief_zh?.trimmingCharacters(in: .whitespacesAndNewlines)

        return PrivacyTranslationGuardAiReport(
            headlineEn: hEn, headlineZh: hZh, summaryEn: sEn, summaryZh: sZh,
            recommendations: parsedTips.isEmpty ? fallback.recommendations : parsedTips,
            policyBriefEn: (briefEn?.isEmpty == false) ? briefEn! : fallback.policyBriefEn,
            policyBriefZh: (briefZh?.isEmpty == false) ? briefZh! : fallback.policyBriefZh,
            usedDemoFallback: false,
            isHeuristicFallback: false
        )
    }

    private static func resolveTargetIdentifier(rawTarget: String, findings: [PrivacyTranslationGuardFinding]) -> String {
        let lower = rawTarget.lowercased()
        if let exact = findings.first(where: { $0.targetIdentifier.lowercased() == lower }) { return exact.targetIdentifier }
        if let domainMatch = findings.first(where: {
            redactedDomainLabel(for: $0.targetIdentifier) == lower || $0.targetIdentifier.lowercased().hasSuffix("@\(lower)")
        }) {
            return domainMatch.targetIdentifier
        }
        return rawTarget
    }

    // MARK: - Demo & Local Deterministic Report Synthesis

    public static func buildDemoAiReport(snapshot: PrivacyTranslationGuardSnapshot, localeCode: String) -> PrivacyTranslationGuardAiReport {
        buildFallbackReport(snapshot: snapshot, localeCode: localeCode, isDemoFallback: true)
    }

    public static func buildLocalFallbackReport(snapshot: PrivacyTranslationGuardSnapshot, localeCode: String) -> PrivacyTranslationGuardAiReport {
        buildFallbackReport(snapshot: snapshot, localeCode: localeCode, isDemoFallback: false)
    }

    private static func buildFallbackReport(
        snapshot: PrivacyTranslationGuardSnapshot,
        localeCode: String,
        isDemoFallback: Bool
    ) -> PrivacyTranslationGuardAiReport {
        let highCount = snapshot.findings.filter { $0.severity == .high }.count
        let medCount = snapshot.findings.filter { $0.severity == .medium }.count
        let totalCount = snapshot.findings.count

        let (headlineEn, headlineZh, summaryEn, summaryZh): (String, String, String, String) = if totalCount == 0 {
            (
                "Strong Data-Boundary Posture (\(snapshot.score)/100)",
                "翻译数据边界防护稳健（\(snapshot.score)/100）",
                "All detected confidential sender categories remain isolated from cloud auto-translation, compose translation is properly bounded, and no tracking marketing domains appear in your remote-image whitelist.",
                "所有已识别的敏感域名均已隔离在云端自动翻译之外，写信边界受控，且远程图片信任白名单中未发现营销追踪域。"
            )
        } else {
            (
                "\(totalCount) Boundary Exposure(s) Found · Score \(snapshot.score)/100",
                "发现 \(totalCount) 项隐私翻译边界暴露 · 健康分 \(snapshot.score)/100",
                "Zero-body metadata audit flagged \(highCount) high-risk and \(medCount) medium-risk exposures across confidential sender domains, compose settings, or tracker image whitelists. Pin sensitive domains to Apple On-Device translation and revoke marketing image trust.",
                "零正文脱敏审计共发现 \(highCount) 项高风险与 \(medCount) 项中风险边界暴露（涉及敏感域名云端自动翻译、写信隔离或营销追踪白名单）。建议立即将敏感域切换为 Apple 本机翻译并撤回追踪域图片信任。"
            )
        }

        let tips: [PrivacyTranslationGuardAiTip] = snapshot.findings.map { f in
            let redacted = redactedDomainLabel(for: f.targetIdentifier)
            let catEn = f.domainCategory.localizedTitle(localeCode: "en")
            let catZh = f.domainCategory.localizedTitle(localeCode: "zh-Hans")
            switch f.kind {
            case .confidentialCloudAutoTranslate:
                return PrivacyTranslationGuardAiTip(
                    targetIdentifier: f.targetIdentifier, domainCategory: f.domainCategory, severity: f.severity, recommendedAction: f.recommendedAction,
                    titleEn: "Pin \(redacted) (\(catEn)) to On-Device Translation", titleZh: "将 \(redacted)（\(catZh)）锁定为 Apple 本机翻译",
                    rationaleEn: "Prevents confidential \(catEn.lowercased()) correspondence from leaving your Mac during automatic reading translation.",
                    rationaleZh: "避免\(catZh)类敏感往来邮件在阅读时被自动发送至云端模型，实现离线本机闭环。"
                )
            case .composeCloudExposure:
                return PrivacyTranslationGuardAiTip(
                    targetIdentifier: f.targetIdentifier, domainCategory: f.domainCategory, severity: f.severity, recommendedAction: .enableComposeLocalOnly,
                    titleEn: "Enforce Compose Local-Only Translation Lock", titleZh: "强制开启「写信仅使用 Apple 本机翻译」",
                    rationaleEn: "Guarantees outbound drafts and sensitive replies never hit external cloud translation APIs.",
                    rationaleZh: "确保撰写对外回复或保密草稿时，翻译过程绝不触达外部云端 API。"
                )
            case .trackerTrustedImageSender:
                return PrivacyTranslationGuardAiTip(
                    targetIdentifier: f.targetIdentifier, domainCategory: .marketingTracker, severity: f.severity, recommendedAction: .revokeTrustedSender,
                    titleEn: "Revoke Remote-Image Trust for \(redacted)", titleZh: "撤回追踪域 \(redacted) 的远程图片白名单",
                    rationaleEn: "Stops silent tracking pixels from leaking your IP address and message open timestamps.",
                    rationaleZh: "阻断营销追踪像素静默加载，防止泄露真实 IP 与邮件阅读时间。"
                )
            case .globalAutoTranslateUnguarded:
                return PrivacyTranslationGuardAiTip(
                    targetIdentifier: f.targetIdentifier, domainCategory: f.domainCategory, severity: f.severity, recommendedAction: f.recommendedAction,
                    titleEn: "Guard Global Auto-Translate Boundary (\(redacted))", titleZh: "加固全局外语自动翻译边界（\(redacted)）",
                    rationaleEn: "Adds an explicit on-device or never-translate guardrail so global auto-translate cannot leak confidential threads.",
                    rationaleZh: "为全局外语自动翻译补充敏感域本机隔离或停用规则，消除静默外泄隐患。"
                )
            }
        }

        let (briefEn, briefZh) = buildPolicyBriefMarkdown(snapshot: snapshot)
        return PrivacyTranslationGuardAiReport(
            headlineEn: headlineEn, headlineZh: headlineZh, summaryEn: summaryEn, summaryZh: summaryZh,
            recommendations: tips, policyBriefEn: briefEn, policyBriefZh: briefZh,
            usedDemoFallback: isDemoFallback, isHeuristicFallback: !isDemoFallback
        )
    }

    private static func buildPolicyBriefMarkdown(snapshot: PrivacyTranslationGuardSnapshot) -> (en: String, zh: String) {
        let composeStateEn = snapshot.composeTranslateLocalOnly ? "Enforced (Apple On-Device Only)" : "Recommended: Enable Compose Local-Only"
        let composeStateZh = snapshot.composeTranslateLocalOnly ? "已强制启用（仅 Apple 本机翻译）" : "建议立即开启「写信仅本机翻译」"
        let cloudStateEn = snapshot.cloudAiActive ? "Active (\(snapshot.cloudEndpointLabel)) for non-sensitive general mail only" : "Disabled / Local Endpoint"
        let cloudStateZh = snapshot.cloudAiActive ? "已启用（\(snapshot.cloudEndpointLabel)），仅限非涉密常规邮件" : "已禁用或仅连接本地端点"

        let flaggedLinesEn = snapshot.findings.isEmpty
            ? "- None — all observed boundaries comply with local-first policy."
            : snapshot.findings.map { "- `\(redactedDomainLabel(for: $0.targetIdentifier))` (\($0.domainCategory.localizedTitle(localeCode: "en"))): \($0.recommendedAction.localizedTitle(localeCode: "en"))" }.joined(separator: "\n")

        let flaggedLinesZh = snapshot.findings.isEmpty
            ? "- 无未处理项 — 所有已扫描边界均符合本地优先隐私原则。"
            : snapshot.findings.map { "- `\(redactedDomainLabel(for: $0.targetIdentifier))`（\($0.domainCategory.localizedTitle(localeCode: "zh-Hans"))）：\($0.recommendedAction.localizedTitle(localeCode: "zh-Hans"))" }.joined(separator: "\n")

        let en = """
        # AI Translation & Privacy Data-Boundary Policy Brief

        - **Guard Score**: \(snapshot.score)/100 (\(snapshot.tier.localizedTitle(localeCode: "en")))
        - **Cloud AI Translation Scope**: \(cloudStateEn)
        - **Compose Outbound Safeguard**: \(composeStateEn)
        - **Telemetry Principle**: Zero email bodies or personal local-parts leave the device during boundary audits.

        ## 1. Strictly On-Device / Never Cloud-Translated Categories
        - Finance & Banking (`bank`, `billing`, `invoice`, `tax`)
        - Legal & NDA Counsel (`legal`, `law`, `nda`, `compliance`)
        - HR & Payroll (`hr`, `payroll`, `compensation`)
        - Healthcare & Security Credentials (`clinic`, `auth`, `otp`, `sso`)

        ## 2. Cloud-Allowed Scope
        - Public newsletters, open-source digests, and general non-confidential foreign correspondence when explicitly triggered by the user.

        ## 3. Remote-Image & Tracker Whitelist Hygiene
        - Marketing and bulk-relay domains must never retain automatic remote-image trust.

        ## 4. Current Remediations Tracked
        \(flaggedLinesEn)
        """

        let zh = """
        # AI 翻译与隐私数据边界策略备忘录

        - **边界健康分**：\(snapshot.score)/100（\(snapshot.tier.localizedTitle(localeCode: "zh-Hans"))）
        - **云端 AI 翻译范围**：\(cloudStateZh)
        - **写信外发保护**：\(composeStateZh)
        - **零正文审计原则**：边界审计全程不上传任何邮件正文、主题与个人邮箱前缀，仅评估脱敏域名类别与策略开关。

        ## 一、强制本机隔离域（严禁云端自动翻译）
        - 金融与财务账单（`bank` / `billing` / `invoice` / `tax`）
        - 法务与保密协议（`legal` / `law` / `nda` / `compliance`）
        - 人力资源与薪资（`hr` / `payroll` / `compensation`）
        - 医疗健康与安全凭据（`clinic` / `auth` / `otp` / `sso`）

        ## 二、云端翻译允许范围
        - 公开新闻简报、开源技术周刊及不含商业机密/个人隐私的常规外语邮件（建议按需手动触发）。

        ## 三、远程图片白名单卫生规范
        - 营销推广与群发追踪域名严禁保留远程图片自动加载白名单，避免泄露 IP 与阅读时间。

        ## 四、当前待加固与跟踪项
        \(flaggedLinesZh)
        """

        return (en, zh)
    }
}
