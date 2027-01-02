import Foundation
import PlumeModels

// MARK: - AI Notification Rules Bilingual Noise Auditor & NL Matrix Compiler Engine

public enum NotificationRulesAiEngine: Sendable {
    public static let cacheTTLSeconds: Int64 = 21_600 // 6 hours

    private struct CacheEnvelope<T: Codable & Sendable>: Codable, Sendable {
        let storedAtTs: Int64
        let payload: T
    }

    // MARK: - FNV-1a 64-bit SQLite KV Cache Helpers

    public static func fnv1a64Hex(_ input: String) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        let prime: UInt64 = 1_099_511_628_211
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* prime
        }
        return String(format: "%016llx", hash)
    }

    public static func configDigest(_ config: NotificationRulesConfig, accounts: [AccountInfo] = []) -> String {
        let catPart = NotificationRuleCategory.allCases.map { "\($0.rawValue)=\(config.deliveryMode(for: $0).rawValue)" }.joined(separator: ",")
        let acctPart = accounts.sorted { $0.id < $1.id }.map { "\($0.id)=\(config.accountMode(for: $0.id).rawValue)" }.joined(separator: ",")
        let senderPart = config.senderRules.map { "\($0.pattern):\($0.action.rawValue):\($0.isEnabled ? 1 : 0)" }.joined(separator: ",")
        return "\(config.contentPrivacy.rawValue)|[\(catPart)]|[\(acctPart)]|[\(senderPart)]"
    }

    public static func compileCacheKey(
        intent: String,
        currentConfig: NotificationRulesConfig,
        glossaryFingerprint: String,
        outputLocale: String
    ) -> String {
        let lang = NotificationRulesAiL10n.isChineseLocale(outputLocale) ? "zh-Hans" : "en"
        let normalized = intent.trimmingCharacters(in: .whitespacesAndNewlines)
        return "notif_rules_ai_compile_v1_\(fnv1a64Hex("\(lang)|\(glossaryFingerprint)|\(configDigest(currentConfig))|\(normalized)"))"
    }

    public static func auditCacheKey(
        config: NotificationRulesConfig,
        accounts: [AccountInfo],
        glossaryFingerprint: String,
        outputLocale: String
    ) -> String {
        let lang = NotificationRulesAiL10n.isChineseLocale(outputLocale) ? "zh-Hans" : "en"
        return "notif_rules_ai_audit_v1_\(fnv1a64Hex("\(lang)|\(glossaryFingerprint)|\(configDigest(config, accounts: accounts))"))"
    }

    public static func encodeCache<T: Codable & Sendable>(_ payload: T, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> String? {
        guard let data = try? JSONEncoder().encode(CacheEnvelope(storedAtTs: nowTs, payload: payload)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCache<T: Codable & Sendable>(_ type: T.Type, from json: String, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> T? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(CacheEnvelope<T>.self, from: data),
              nowTs - envelope.storedAtTs <= cacheTTLSeconds
        else { return nil }
        return envelope.payload
    }

    // MARK: - Deterministic Noise & Privacy Auditor

    public static func auditLocally(
        config: NotificationRulesConfig,
        accounts: [AccountInfo],
        localeCode: String,
        isDemoFallback: Bool = false
    ) -> NotificationAiAuditReport {
        var findings: [NotificationAiFinding] = []
        let promoMode = config.deliveryMode(for: .promotions)
        let newsletterMode = config.deliveryMode(for: .newsletters)
        let otpMode = config.deliveryMode(for: .otp)
        let vipMode = config.deliveryMode(for: .vip)
        let primaryMode = config.deliveryMode(for: .primary)

        if promoMode != .off || newsletterMode != .off {
            let hasSound = (promoMode == .bannerAndSound || newsletterMode == .bannerAndSound)
            findings.append(NotificationAiFinding(
                id: "finding-noisy-marketing",
                severity: hasSound ? .noisyOrLeaky : .caution,
                kind: .noisyMarketingOrNewsletter,
                titleZh: hasSound ? "营销或订阅邮件仍在响铃打扰" : "营销或订阅邮件仍会弹出横幅",
                titleEn: hasSound ? "Promotions or Newsletters still trigger sound alerts" : "Promotions or Newsletters still show silent banners",
                detailZh: "当前策略中「推广促销」设为 \(promoMode.localizedTitle(localeCode: "zh-Hans"))，「订阅简报」设为 \(newsletterMode.localizedTitle(localeCode: "zh-Hans"))，建议统一关闭以大幅降低高频通知噪音。",
                detailEn: "Promotions is \(promoMode.localizedTitle(localeCode: "en")) and Newsletters is \(newsletterMode.localizedTitle(localeCode: "en")). Setting both to Off cuts recurring alert fatigue.",
                recommendedPatch: .silencePromotionsAndNewsletters
            ))
        }

        if config.contentPrivacy == .full && otpMode != .off {
            findings.append(NotificationAiFinding(
                id: "finding-lock-screen-otp",
                severity: .noisyOrLeaky,
                kind: .lockScreenOtpLeak,
                titleZh: "锁屏处于「完整预览」，验证码与正文有泄露风险",
                titleEn: "Lock-screen Full Preview exposes OTP codes and body snippets",
                detailZh: "「验证码 (OTP)」提醒已开启且锁屏显示完整正文，他人瞥视屏幕即可看到一次性验证码或机密摘要。建议升级为「仅发件人与主题」。",
                detailEn: "OTP alerts are active while lock-screen redaction is Full Preview, exposing codes to shoulder-surfing. Switch to Sender + Subject.",
                recommendedPatch: .hardenLockScreenPrivacy
            ))
        }

        if vipMode == .off {
            findings.append(NotificationAiFinding(
                id: "finding-vip-category-off",
                severity: .noisyOrLeaky,
                kind: .vipSilencedByAccountOverride,
                titleZh: "「VIP 发件人」全局提醒已关闭",
                titleEn: "VIP Senders category alerts are turned Off",
                detailZh: "即使联系人被标记为 VIP，全局矩阵也会静音其来信；建议恢复为「横幅 + 声音」。",
                detailEn: "VIP Senders is currently Off globally, suppressing urgent VIP messages unless overridden by a sender exception.",
                recommendedPatch: .restoreVipAudible
            ))
        }

        let offAccounts = accounts.filter { config.accountMode(for: $0.id) == .off }
        if !offAccounts.isEmpty {
            let names = offAccounts.map { $0.displayName.isEmpty ? $0.email.address : $0.displayName }.joined(separator: ", ")
            findings.append(NotificationAiFinding(
                id: "finding-account-vip-off",
                severity: .noisyOrLeaky,
                kind: .vipSilencedByAccountOverride,
                titleZh: "账号覆盖「全部静音」正在拦截 VIP 来信（\(names)）",
                titleEn: "Account override Off silently drops VIP alerts (\(names))",
                detailZh: "以下账号被设为「全部静音」，优先级高于 VIP 分类策略。建议调整为「仅重要与 VIP」。",
                detailEn: "Accounts set to Off override the VIP category rule. Promote them to Primary & VIP to keep urgent mail audible.",
                recommendedPatch: .promoteAccountOverrideToPrimaryAndVip
            ))
        }

        if primaryMode == .off && vipMode != .bannerAndSound {
            findings.append(NotificationAiFinding(
                id: "finding-primary-muted-no-vip",
                severity: .caution,
                kind: .primaryMutedWithoutVipGuard,
                titleZh: "重要收件箱已静音且 VIP 未开启响铃兜底",
                titleEn: "Primary is Off without an audible VIP guard",
                detailZh: "当重要收件箱关闭提醒时，建议将「VIP 发件人」设为「横幅 + 声音」，避免错过高优回复。",
                detailEn: "While Primary is Off, keeping VIP Senders on Banner + Sound ensures critical threads still reach you.",
                recommendedPatch: .restoreVipAudible
            ))
        }

        let promoKeywords = ["promo", "newsletter", "marketing", "deals", "digest", "ads"]
        let noisyAlwaysRules = config.senderRules.filter { rule in
            rule.isEnabled && rule.action == .always && promoKeywords.contains(where: { rule.pattern.contains($0) })
        }
        if !noisyAlwaysRules.isEmpty && promoMode == .off {
            let patterns = noisyAlwaysRules.map(\.pattern).joined(separator: ", ")
            findings.append(NotificationAiFinding(
                id: "finding-contradictory-sender",
                severity: .caution,
                kind: .contradictorySenderOverride,
                titleZh: "发件人「始终提醒」规则与静音营销策略冲突（\(patterns)）",
                titleEn: "Always-Notify sender rule overrides muted marketing policy (\(patterns))",
                detailZh: "规则 \(patterns) 设为始终提醒，会绕过「推广促销/简报关闭」策略并强行响铃，建议确认或暂停该例外。",
                detailEn: "Active Always-Notify rules (\(patterns)) bypass your muted Promotions/Newsletters matrix.",
                recommendedPatch: nil
            ))
        }

        let disabledRules = config.senderRules.filter { !$0.isEnabled }
        if !disabledRules.isEmpty {
            findings.append(NotificationAiFinding(
                id: "finding-disabled-clutter",
                severity: .caution,
                kind: .disabledExceptionClutter,
                titleZh: "存在 \(disabledRules.count) 条已暂停的发件人例外规则",
                titleEn: "\(disabledRules.count) paused sender exception rule(s) add clutter",
                detailZh: "这些例外规则当前未生效，清理后可减少矩阵维护心智负担。",
                detailEn: "Paused sender rules do not filter notifications; pruning them keeps your matrix clean.",
                recommendedPatch: .pruneDisabledExceptions
            ))
        }

        findings.sort { severityRank($0.severity) > severityRank($1.severity) }

        let audibleCount = NotificationRuleCategory.allCases.filter { config.deliveryMode(for: $0) == .bannerAndSound }.count
        let silencedCount = NotificationRuleCategory.allCases.filter { config.deliveryMode(for: $0) == .off }.count
        let activeExceptionCount = config.senderRules.filter(\.isEnabled).count
        let penalty = findings.reduce(0) { total, item in
            switch item.severity {
            case .noisyOrLeaky: total + 24
            case .caution: total + 10
            case .calm: total + 2
            }
        }
        let calmScore = max(0, min(100, 100 - penalty))
        let overallSeverity: NotificationAiRiskSeverity =
            (findings.contains { $0.severity == .noisyOrLeaky } || calmScore < 60) ? .noisyOrLeaky :
            ((findings.contains { $0.severity == .caution } || calmScore < 88) ? .caution : .calm)

        let summaryZh = findings.isEmpty
            ? "当前矩阵宁静度 \(calmScore)/100：\(audibleCount) 类响铃、\(silencedCount) 类静音、\(activeExceptionCount) 条有效例外，且锁屏隐私已受保护。"
            : "宁静度 \(calmScore)/100（\(audibleCount) 类响铃 / \(silencedCount) 类关闭），共发现 \(findings.count) 项噪音或锁屏隐患，可使用下方「一键加固」快速修复。"
        let summaryEn = findings.isEmpty
            ? "Matrix Calm Score \(calmScore)/100: \(audibleCount) audible categories, \(silencedCount) silenced, \(activeExceptionCount) active exceptions, with lock-screen privacy protected."
            : "Calm Score \(calmScore)/100 (\(audibleCount) audible / \(silencedCount) off) with \(findings.count) noise or privacy finding(s). Apply a 1-click safe patch below."

        return NotificationAiAuditReport(
            calmScore: calmScore,
            overallSeverity: overallSeverity,
            audibleCategoryCount: audibleCount,
            silencedCategoryCount: silencedCount,
            activeExceptionCount: activeExceptionCount,
            findings: findings,
            executiveSummaryZh: summaryZh,
            executiveSummaryEn: summaryEn,
            isDemoFallback: isDemoFallback
        )
    }

    // MARK: - Prompt Builders (Responses API + Glossary Locking)

    public static func buildCompilePrompt(
        intent: String,
        currentConfig: NotificationRulesConfig,
        accounts: [AccountInfo],
        glossary: [TranslationGlossaryParam],
        outputLocale: String
    ) -> String {
        let catSummary = NotificationRuleCategory.allCases.map { "\($0.rawValue)=\(currentConfig.deliveryMode(for: $0).rawValue)" }.joined(separator: ", ")
        let accountSummary = accounts.prefix(6).map { "id=\($0.id) (\($0.displayName) <\($0.email.address)>): \(currentConfig.accountMode(for: $0.id).rawValue)" }.joined(separator: "; ")
        let glossaryBlock = glossary.isEmpty ? "None" : glossary.prefix(12).map { "\($0.source) -> \($0.target ?? $0.source)" }.joined(separator: "; ")

        return """
        You are Plume Mail's AI Notification Rules Matrix Architect.
        Translate the user's Chinese or English notification & lock-screen privacy goal into a structured diff against NotificationRulesConfig.
        Locale: \(outputLocale). Locked glossary terms: \(glossaryBlock).
        Current matrix: categories=[\(catSummary)], content_privacy=\(currentConfig.contentPrivacy.rawValue).
        Accounts: \(accountSummary.isEmpty ? "None" : accountSummary)

        Allowed values:
        - category keys: "primary", "vip", "updates", "newsletters", "promotions", "otp"
        - delivery modes: "banner_and_sound", "silent_banner", "off"
        - content_privacy: "full", "sender_and_subject", "minimal" (or null to keep unchanged)
        - account_overrides keys: exact account id, values: "inherit", "primary_and_vip", "vip_only", "off"
        - sender_rules_to_upsert: [{ "pattern": "user@domain.com or @domain.com", "action": "always" | "muted" }]

        Return STRICT JSON ONLY (no markdown fences):
        {"category_changes":{"promotions":"off"},"content_privacy":"sender_and_subject","account_overrides":{},"sender_rules_to_upsert":[{"pattern":"@stripe.com","action":"always"}],"plain_summary_zh":"2句中文通俗说明","plain_summary_en":"2-sentence English plain summary","impact_note_zh":"中文影响评估","impact_note_en":"English impact note","safety_warnings":[],"reasoning_summary":"concise rationale"}

        User intent:
        \(intent)
        """
    }

    public static func buildAuditPrompt(
        config: NotificationRulesConfig,
        accounts: [AccountInfo],
        localReport: NotificationAiAuditReport,
        glossary: [TranslationGlossaryParam],
        outputLocale: String
    ) -> String {
        let catSummary = NotificationRuleCategory.allCases.map { "\($0.rawValue)=\(config.deliveryMode(for: $0).rawValue)" }.joined(separator: ", ")
        let senderSummary = config.senderRules.prefix(12).map { "\($0.pattern) (\($0.action.rawValue), enabled=\($0.isEnabled))" }.joined(separator: "; ")
        let accountSummary = accounts.prefix(6).map { "\($0.displayName): \(config.accountMode(for: $0.id).rawValue)" }.joined(separator: "; ")
        let glossaryBlock = glossary.isEmpty ? "None" : glossary.prefix(12).map { "\($0.source) -> \($0.target ?? $0.source)" }.joined(separator: "; ")

        return """
        You are Plume Mail's Bilingual Notification Hygiene & Privacy Auditor.
        Review this matrix and deterministic audit (calmScore=\(localReport.calmScore)/100, findings=\(localReport.findings.count)).
        Locale: \(outputLocale). Locked glossary: \(glossaryBlock).
        Categories: \(catSummary) | Privacy: \(config.contentPrivacy.rawValue)
        Account overrides: \(accountSummary.isEmpty ? "None" : accountSummary)
        Sender rules: \(senderSummary.isEmpty ? "None" : senderSummary)

        Return STRICT JSON ONLY:
        {"summary_zh":"2句中文降噪与锁屏隐私总评","summary_en":"2-sentence English noise and lock-screen privacy summary"}
        """
    }

    // MARK: - Resilient JSON Parsers

    public static func extractJsonObject(from raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let lines = text.components(separatedBy: .newlines).dropFirst()
            var body: [String] = []
            for line in lines {
                if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") { break }
                body.append(line)
            }
            text = body.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start <= end {
            return String(text[start...end])
        }
        return text
    }

    private struct RawSenderRulePayload: Decodable { let pattern: String?; let action: String? }

    private struct RawCompiledPatchPayload: Decodable {
        let category_changes: [String: String]?
        let content_privacy: String?
        let account_overrides: [String: String]?
        let sender_rules_to_upsert: [RawSenderRulePayload]?
        let plain_summary_zh: String?
        let plain_summary_en: String?
        let impact_note_zh: String?
        let impact_note_en: String?
        let safety_warnings: [String]?
        let reasoning_summary: String?
    }

    public static func parseCompiledPatch(
        _ rawResponse: String,
        intent: String,
        currentConfig: NotificationRulesConfig,
        accounts: [AccountInfo],
        localeCode: String
    ) -> NotificationAiCompiledPatch? {
        guard let data = extractJsonObject(from: rawResponse).data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawCompiledPatchPayload.self, from: data)
        else { return nil }

        var categoryChanges: [NotificationRuleCategory: NotificationDeliveryMode] = [:]
        for (rawCat, rawMode) in raw.category_changes ?? [:] {
            guard let category = NotificationRuleCategory(rawValue: rawCat.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()),
                  let mode = NotificationDeliveryMode(rawValue: rawMode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            else { continue }
            categoryChanges[category] = mode
        }

        let contentPrivacy = raw.content_privacy.flatMap {
            NotificationContentPrivacy(rawValue: $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        }

        let validAccountIds = Set(accounts.map(\.id))
        var accountOverrides: [String: AccountNotificationMode] = [:]
        for (acctId, rawMode) in raw.account_overrides ?? [:] {
            guard validAccountIds.contains(acctId),
                  let mode = AccountNotificationMode(rawValue: rawMode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            else { continue }
            accountOverrides[acctId] = mode
        }

        var senderRules: [SenderNotificationRule] = []
        for item in raw.sender_rules_to_upsert ?? [] {
            guard let rawPattern = item.pattern,
                  let normalized = SenderNotificationRule.normalizePattern(rawPattern)
            else { continue }
            let action: SenderNotificationAction = (item.action?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "muted") ? .muted : .always
            senderRules.append(SenderNotificationRule(pattern: normalized, action: action, isEnabled: true))
        }

        let fallback = compileLocallyFallback(intent: intent, currentConfig: currentConfig, accounts: accounts, localeCode: localeCode, isDemoFallback: false)
        if categoryChanges.isEmpty && contentPrivacy == nil && accountOverrides.isEmpty && senderRules.isEmpty {
            categoryChanges = fallback.categoryChanges
        }

        let draft = NotificationAiCompiledPatch(
            categoryChanges: categoryChanges,
            contentPrivacy: contentPrivacy,
            accountOverrides: accountOverrides,
            senderRulesToUpsert: senderRules,
            plainSummaryZh: nonEmpty(raw.plain_summary_zh) ?? fallback.plainSummaryZh,
            plainSummaryEn: nonEmpty(raw.plain_summary_en) ?? fallback.plainSummaryEn,
            impactNoteZh: nonEmpty(raw.impact_note_zh) ?? fallback.impactNoteZh,
            impactNoteEn: nonEmpty(raw.impact_note_en) ?? fallback.impactNoteEn,
            safetyWarnings: raw.safety_warnings ?? fallback.safetyWarnings,
            factGuard: NotificationAiFactGuardReport(items: []),
            reasoningSummary: nonEmpty(raw.reasoning_summary) ?? fallback.reasoningSummary,
            isDemoFallback: false
        )

        return withFactGuard(draft, prompt: intent, currentConfig: currentConfig, accounts: accounts, localeCode: localeCode)
    }

    private struct RawAuditSummaryPayload: Decodable { let summary_zh: String?; let summary_en: String? }

    public static func parseAuditEnhancement(_ rawResponse: String, baseReport: NotificationAiAuditReport) -> NotificationAiAuditReport? {
        guard let data = extractJsonObject(from: rawResponse).data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawAuditSummaryPayload.self, from: data)
        else { return nil }

        return NotificationAiAuditReport(
            calmScore: baseReport.calmScore,
            overallSeverity: baseReport.overallSeverity,
            audibleCategoryCount: baseReport.audibleCategoryCount,
            silencedCategoryCount: baseReport.silencedCategoryCount,
            activeExceptionCount: baseReport.activeExceptionCount,
            findings: baseReport.findings,
            executiveSummaryZh: nonEmpty(raw.summary_zh) ?? baseReport.executiveSummaryZh,
            executiveSummaryEn: nonEmpty(raw.summary_en) ?? baseReport.executiveSummaryEn,
            isDemoFallback: false
        )
    }

    // MARK: - Deterministic Fact Guard Verifier

    public static func verifyFactGuard(
        prompt: String,
        patch: NotificationAiCompiledPatch,
        currentConfig: NotificationRulesConfig,
        accounts: [AccountInfo] = [],
        localeCode: String = "en"
    ) -> NotificationAiFactGuardReport {
        let preview = patch.previewConfig(applyingTo: currentConfig)
        let lower = prompt.lowercased()
        var items: [NotificationAiFactGuardItem] = []

        for pattern in extractSenderPatterns(from: prompt) {
            let found = preview.senderRules.first { $0.pattern == pattern && $0.isEnabled }
            items.append(NotificationAiFactGuardItem(
                id: "fact-sender-\(pattern)",
                labelKey: "notif_ai.fact.pattern",
                expectedValue: pattern,
                actualValue: found.map { "\($0.pattern) (\($0.action.rawValue))" } ?? "missing",
                matched: found != nil
            ))
        }

        if containsAny(lower, ["promotions", "promo", "促销", "推广"]) {
            let mode = preview.deliveryMode(for: .promotions)
            let expectsOff = containsAny(lower, ["silence", "mute", "off", "静音", "关闭"])
            items.append(NotificationAiFactGuardItem(
                id: "fact-cat-promotions",
                labelKey: "notif_ai.fact.category",
                expectedValue: expectsOff ? "promotions:off" : "promotions",
                actualValue: "promotions:\(mode.rawValue)",
                matched: expectsOff ? (mode == .off) : true
            ))
        }

        if containsAny(lower, ["newsletter", "newsletters", "新闻通讯", "订阅简报", "简报"]) {
            let mode = preview.deliveryMode(for: .newsletters)
            let expectsOff = containsAny(lower, ["silence", "mute", "off", "静音", "关闭"])
            items.append(NotificationAiFactGuardItem(
                id: "fact-cat-newsletters",
                labelKey: "notif_ai.fact.category",
                expectedValue: expectsOff ? "newsletters:off" : "newsletters",
                actualValue: "newsletters:\(mode.rawValue)",
                matched: expectsOff ? (mode == .off) : true
            ))
        }

        if containsAny(lower, ["vip"]) {
            let vipMode = preview.deliveryMode(for: .vip)
            let expectsAudible = containsAny(lower, ["ring", "sound", "only", "always", "响铃", "只对", "提醒", "keep"])
            items.append(NotificationAiFactGuardItem(
                id: "fact-cat-vip",
                labelKey: "notif_ai.fact.vip",
                expectedValue: "vip:banner_and_sound",
                actualValue: "vip:\(vipMode.rawValue)",
                matched: expectsAudible ? (vipMode == .bannerAndSound) : true
            ))
        }

        if let expectedPrivacy = detectPrivacyIntent(from: lower) {
            items.append(NotificationAiFactGuardItem(
                id: "fact-privacy",
                labelKey: "notif_ai.fact.privacy",
                expectedValue: expectedPrivacy.localizedTitle(localeCode: localeCode),
                actualValue: preview.contentPrivacy.localizedTitle(localeCode: localeCode),
                matched: preview.contentPrivacy == expectedPrivacy
            ))
        }

        return NotificationAiFactGuardReport(items: items)
    }

    // MARK: - Deterministic Demo & Offline Compiler Fallback

    public static func compileLocallyFallback(
        intent: String,
        currentConfig: NotificationRulesConfig,
        accounts: [AccountInfo],
        localeCode: String,
        isDemoFallback: Bool = false
    ) -> NotificationAiCompiledPatch {
        let lower = intent.lowercased()
        let isZh = NotificationRulesAiL10n.isChineseLocale(localeCode)
        var categoryChanges: [NotificationRuleCategory: NotificationDeliveryMode] = [:]

        let vipOnlySignal = containsAny(lower, ["vip-only", "vip only", "only ring for vip", "only vip", "仅限 vip", "只对 vip"])
        let silenceNewsletters = containsAny(lower, ["newsletter", "newsletters", "新闻通讯", "订阅简报", "简报"])
            && containsAny(lower, ["silence", "mute", "off", "静音", "关闭"])
        let silencePromos = containsAny(lower, ["promotions", "promo", "促销", "推广"])
            && containsAny(lower, ["silence", "mute", "off", "静音", "关闭"])

        if vipOnlySignal {
            categoryChanges[.vip] = .bannerAndSound
            if containsAny(lower, ["otp", "验证码"]) { categoryChanges[.otp] = .bannerAndSound }
            if containsAny(lower, ["primary", "重要"]) && containsAny(lower, ["silence", "mute", "静音", "关闭"]) {
                categoryChanges[.primary] = .off
            }
            categoryChanges[.updates] = .off
            categoryChanges[.newsletters] = .off
            categoryChanges[.promotions] = .off
        } else {
            if containsAny(lower, ["vip"]) { categoryChanges[.vip] = .bannerAndSound }
            if containsAny(lower, ["primary", "重要"]) {
                categoryChanges[.primary] = containsAny(lower, ["mute primary", "silence primary", "重要收件箱静音"]) ? .off : .bannerAndSound
            }
            if containsAny(lower, ["updates", "动态通知"]) {
                if containsAny(lower, ["silent", "静默"]) { categoryChanges[.updates] = .silentBanner }
                else if containsAny(lower, ["silence updates", "关闭动态"]) { categoryChanges[.updates] = .off }
            }
            if silenceNewsletters { categoryChanges[.newsletters] = .off }
            if silencePromos { categoryChanges[.promotions] = .off }
            if containsAny(lower, ["otp", "验证码"]) && !containsAny(lower, ["mute otp", "silence otp", "关闭验证码"]) {
                categoryChanges[.otp] = .bannerAndSound
            }
        }

        let targetPrivacy = detectPrivacyIntent(from: lower)
        let patterns = extractSenderPatterns(from: intent)
        let defaultMute = containsAny(lower, ["mute", "silence", "block", "静音", "屏蔽", "关闭"])
            && !containsAny(lower, ["always", "ring", "allow", "响铃", "放行", "提醒"])
        let senderRules = patterns.map { pattern -> SenderNotificationRule in
            let isPromo = pattern.contains("promo") || pattern.contains("deals") || pattern.contains("newsletter")
            return SenderNotificationRule(pattern: pattern, action: (isPromo || defaultMute) ? .muted : .always, isEnabled: true)
        }

        let filteredCategories = categoryChanges.filter { currentConfig.deliveryMode(for: $0.key) != $0.value }
        let filteredPrivacy = (targetPrivacy != nil && targetPrivacy != currentConfig.contentPrivacy) ? targetPrivacy : nil
        let summaryText = buildBilingualCompileSummaries(categoryChanges: filteredCategories, contentPrivacy: filteredPrivacy, senderRules: senderRules)

        var warnings: [String] = []
        if targetPrivacy == .full {
            warnings.append(isZh ? "注意：完整预览将在锁屏展示正文摘要与验证码。" : "Note: Full Preview exposes message bodies and OTP codes on lock screen.")
        }
        if filteredCategories[.primary] == .off && (filteredCategories[.vip] ?? currentConfig.deliveryMode(for: .vip)) == .bannerAndSound {
            warnings.append(isZh ? "重要收件箱已静音，仅 VIP 与放行例外会即时响铃。" : "Primary is muted; only VIPs and Always-Notify rules will trigger sound.")
        }

        let draft = NotificationAiCompiledPatch(
            categoryChanges: filteredCategories,
            contentPrivacy: filteredPrivacy,
            accountOverrides: [:],
            senderRulesToUpsert: senderRules,
            plainSummaryZh: summaryText.zh,
            plainSummaryEn: summaryText.en,
            impactNoteZh: summaryText.impactZh,
            impactNoteEn: summaryText.impactEn,
            safetyWarnings: warnings,
            factGuard: NotificationAiFactGuardReport(items: []),
            reasoningSummary: isZh
                ? "已基于中英自然语言意图提取分类响铃策略、锁屏脱敏级别与发件人例外规则。"
                : "Compiled category delivery policies, lock-screen redaction, and sender/domain rules from your intent.",
            isDemoFallback: isDemoFallback
        )
        return withFactGuard(draft, prompt: intent, currentConfig: currentConfig, accounts: accounts, localeCode: localeCode)
    }

    // MARK: - Bilingual Markdown Policy Brief Exporter

    public static func exportBilingualPolicyBrief(
        config: NotificationRulesConfig,
        accounts: [AccountInfo],
        audit: NotificationAiAuditReport,
        localeCode: String
    ) -> String {
        var lines: [String] = [
            "# Plume Mail — Bilingual Notification Hygiene Policy / 双语通知卫生策略简报",
            "",
            "- **Calm Score / 宁静度评分**: \(audit.calmScore)/100 (\(NotificationRulesAiL10n.string(audit.overallSeverity.l10nKey, localeCode: "en")) / \(NotificationRulesAiL10n.string(audit.overallSeverity.l10nKey, localeCode: "zh-Hans")))",
            "- **Lock-Screen Privacy / 锁屏隐私**: \(config.contentPrivacy.localizedTitle(localeCode: "en")) / \(config.contentPrivacy.localizedTitle(localeCode: "zh-Hans"))",
            "",
            "## Executive Summary / 审计总评",
            "- **ZH**: \(audit.executiveSummaryZh)",
            "- **EN**: \(audit.executiveSummaryEn)",
            "",
            "## Category Matrix / 分类提醒矩阵",
        ]
        for category in NotificationRuleCategory.allCases {
            let mode = config.deliveryMode(for: category)
            lines.append("- **\(category.localizedTitle(localeCode: "en")) (\(category.localizedTitle(localeCode: "zh-Hans")))**: \(mode.localizedTitle(localeCode: "en")) / \(mode.localizedTitle(localeCode: "zh-Hans"))")
        }
        if !accounts.isEmpty {
            lines.append(contentsOf: ["", "## Account Overrides / 账号覆盖策略"])
            for account in accounts {
                let mode = config.accountMode(for: account.id)
                let label = account.displayName.isEmpty ? account.email.address : "\(account.displayName) <\(account.email.address)>"
                lines.append("- **\(label)**: \(mode.localizedTitle(localeCode: "en")) / \(mode.localizedTitle(localeCode: "zh-Hans"))")
            }
        }
        lines.append(contentsOf: ["", "## Sender & Domain Exceptions / 发件人与域名例外"])
        if config.senderRules.isEmpty {
            lines.append("- None / 暂无")
        } else {
            for rule in config.senderRules {
                let state = rule.isEnabled ? "Active / 启用" : "Paused / 暂停"
                lines.append("- `\(rule.pattern)` → \(rule.action.localizedTitle(localeCode: "en")) / \(rule.action.localizedTitle(localeCode: "zh-Hans")) (\(state))")
            }
        }
        if !audit.findings.isEmpty {
            lines.append(contentsOf: ["", "## Open Findings / 待处理隐患"])
            for f in audit.findings { lines.append("- **\(f.titleEn)** | \(f.titleZh)") }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Private Helpers

    private static func withFactGuard(
        _ patch: NotificationAiCompiledPatch,
        prompt: String,
        currentConfig: NotificationRulesConfig,
        accounts: [AccountInfo],
        localeCode: String
    ) -> NotificationAiCompiledPatch {
        let guardReport = verifyFactGuard(prompt: prompt, patch: patch, currentConfig: currentConfig, accounts: accounts, localeCode: localeCode)
        return NotificationAiCompiledPatch(
            categoryChanges: patch.categoryChanges,
            contentPrivacy: patch.contentPrivacy,
            accountOverrides: patch.accountOverrides,
            senderRulesToUpsert: patch.senderRulesToUpsert,
            plainSummaryZh: patch.plainSummaryZh,
            plainSummaryEn: patch.plainSummaryEn,
            impactNoteZh: patch.impactNoteZh,
            impactNoteEn: patch.impactNoteEn,
            safetyWarnings: patch.safetyWarnings,
            factGuard: guardReport,
            reasoningSummary: patch.reasoningSummary,
            isDemoFallback: patch.isDemoFallback
        )
    }

    private static let senderPatternRegex = try! NSRegularExpression(
        pattern: #"(?<![a-z0-9._%+-])([a-z0-9._%+-]*@[a-z0-9.-]+\.[a-z]{2,})"#,
        options: [.caseInsensitive]
    )

    private static func extractSenderPatterns(from text: String) -> [String] {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var seen = Set<String>()
        var result: [String] = []
        for match in senderPatternRegex.matches(in: text, range: range) where match.numberOfRanges >= 2 {
            guard let swiftRange = Range(match.range(at: 1), in: text),
                  let normalized = SenderNotificationRule.normalizePattern(String(text[swiftRange])),
                  seen.insert(normalized).inserted
            else { continue }
            result.append(normalized)
        }
        return result
    }

    private static func detectPrivacyIntent(from lower: String) -> NotificationContentPrivacy? {
        if containsAny(lower, ["minimal", "hide sender", "极简", "隐藏发件人"]) { return .minimal }
        if containsAny(lower, [
            "sender + subject", "sender_and_subject", "hide body", "hide snippet",
            "hide lock-screen", "lock-screen snippets", "shoulder-surfing",
            "不显示正文", "隐藏正文", "仅发件人与主题", "防偷窥", "锁屏隐私", "脱敏"
        ]) { return .senderAndSubject }
        if containsAny(lower, ["full preview", "show full", "完整预览", "显示全部正文"]) { return .full }
        return nil
    }

    private static func buildBilingualCompileSummaries(
        categoryChanges: [NotificationRuleCategory: NotificationDeliveryMode],
        contentPrivacy: NotificationContentPrivacy?,
        senderRules: [SenderNotificationRule]
    ) -> (zh: String, en: String, impactZh: String, impactEn: String) {
        var zhParts: [String] = []
        var enParts: [String] = []
        if !categoryChanges.isEmpty {
            let zhCats = categoryChanges.keys.sorted { $0.rawValue < $1.rawValue }.map {
                "\($0.localizedTitle(localeCode: "zh-Hans"))→\(categoryChanges[$0]!.localizedTitle(localeCode: "zh-Hans"))"
            }.joined(separator: "、")
            let enCats = categoryChanges.keys.sorted { $0.rawValue < $1.rawValue }.map {
                "\($0.localizedTitle(localeCode: "en"))→\(categoryChanges[$0]!.localizedTitle(localeCode: "en"))"
            }.joined(separator: ", ")
            zhParts.append("调整分类策略：\(zhCats)")
            enParts.append("Update categories: \(enCats)")
        }
        if let contentPrivacy {
            zhParts.append("锁屏隐私切换为「\(contentPrivacy.localizedTitle(localeCode: "zh-Hans"))」")
            enParts.append("Set lock-screen privacy to \(contentPrivacy.localizedTitle(localeCode: "en"))")
        }
        if !senderRules.isEmpty {
            let zhRules = senderRules.map { "\($0.pattern)(\($0.action.localizedTitle(localeCode: "zh-Hans")))" }.joined(separator: "、")
            let enRules = senderRules.map { "\($0.pattern) (\($0.action.localizedTitle(localeCode: "en")))" }.joined(separator: ", ")
            zhParts.append("新增或更新发件人例外：\(zhRules)")
            enParts.append("Upsert sender exceptions: \(enRules)")
        }
        let zh = zhParts.isEmpty ? "当前规则矩阵已满足您的策略意图，无需额外修改。" : zhParts.joined(separator: "；") + "。"
        let en = enParts.isEmpty ? "Your current matrix already satisfies this intent with no extra changes." : enParts.joined(separator: "; ") + "."
        let impactZh = "应用后将立即刷新系统横幅过滤逻辑并保留专注模式延迟队列，可随时在工坊微调或还原默认。"
        let impactEn = "Applying updates notification filtering immediately while preserving Focus Mode catch-up; every change remains reversible."
        return (zh, en, impactZh, impactEn)
    }

    private static func severityRank(_ severity: NotificationAiRiskSeverity) -> Int {
        switch severity {
        case .noisyOrLeaky: 3
        case .caution: 2
        case .calm: 1
        }
    }

    private static func containsAny(_ text: String, _ keywords: [String]) -> Bool { keywords.contains { text.contains($0) } }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
