import Foundation
import PlumeModels

/// Classified authorization action behind an OTP verification email.
public enum OtpAuthActionCategory: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case signIn = "sign_in"
    case passwordReset = "password_reset"
    case paymentOrTransfer = "payment_or_transfer"
    case securityChange = "security_change"
    case suspiciousPhishing = "suspicious_phishing"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .signIn: "person.badge.key.fill"
        case .passwordReset: "key.radiowaves.forward.fill"
        case .paymentOrTransfer: "banknote.fill"
        case .securityChange: "lock.shield.fill"
        case .suspiciousPhishing: "exclamationmark.octagon.fill"
        }
    }

    public var baselineRisk: OtpSecurityRiskLevel {
        switch self {
        case .signIn: .routine
        case .securityChange: .elevated
        case .passwordReset, .paymentOrTransfer, .suspiciousPhishing: .highRisk
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        OtpVaultAiDecoderL10n.string("otp_ai.category.\(rawValue)", localeCode: localeCode)
    }

    public func localizedImpactSummary(localeCode: String) -> String {
        OtpVaultAiDecoderL10n.string("otp_ai.category.\(rawValue).impact", localeCode: localeCode)
    }
}

/// Security risk verdict assigned to an OTP verification request.
public enum OtpSecurityRiskLevel: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case routine = "routine"
    case elevated = "elevated"
    case highRisk = "high_risk"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .routine: "checkmark.shield.fill"
        case .elevated: "exclamationmark.shield.fill"
        case .highRisk: "xmark.shield.fill"
        }
    }

    public var severityRank: Int {
        switch self {
        case .routine: 0
        case .elevated: 1
        case .highRisk: 2
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        OtpVaultAiDecoderL10n.string("otp_ai.risk.\(rawValue)", localeCode: localeCode)
    }
}

/// Queue-wide burst anomaly radar computed locally across active OTP emails.
public struct OtpBurstAnomalyReport: Codable, Sendable, Equatable {
    public let recentBurstCount: Int
    public let distinctServicesCount: Int
    public let isAnomalous: Bool
    public let summaryHeadline: String
    public let flaggedMessageIds: [String]
    public let windowMinutes: Int

    public init(
        recentBurstCount: Int,
        distinctServicesCount: Int,
        isAnomalous: Bool,
        summaryHeadline: String,
        flaggedMessageIds: [String],
        windowMinutes: Int = 15
    ) {
        self.recentBurstCount = recentBurstCount
        self.distinctServicesCount = distinctServicesCount
        self.isAnomalous = isAnomalous
        self.summaryHeadline = summaryHeadline
        self.flaggedMessageIds = flaggedMessageIds
        self.windowMinutes = windowMinutes
    }
}

/// Structured security context extracted from an OTP email.
public struct OtpExtractedSecurityFacts: Codable, Sendable, Equatable {
    public let serviceName: String
    public let senderDomain: String
    public let detectedLanguage: String
    public let ipAddress: String?
    public let location: String?
    public let deviceInfo: String?
    public let amountDisplay: String?
    public let expiryDisplay: String?
    public let domainConsistent: Bool

    public init(
        serviceName: String,
        senderDomain: String,
        detectedLanguage: String,
        ipAddress: String? = nil,
        location: String? = nil,
        deviceInfo: String? = nil,
        amountDisplay: String? = nil,
        expiryDisplay: String? = nil,
        domainConsistent: Bool = true
    ) {
        self.serviceName = serviceName
        self.senderDomain = senderDomain
        self.detectedLanguage = detectedLanguage
        self.ipAddress = ipAddress
        self.location = location
        self.deviceInfo = deviceInfo
        self.amountDisplay = amountDisplay
        self.expiryDisplay = expiryDisplay
        self.domainConsistent = domainConsistent
    }
}

/// Deterministic verification report ensuring critical facts remain intact and
/// raw OTP digits are strictly blocked from leaking into incident drafts.
public struct OtpSecurityFactGuard: Codable, Sendable, Equatable {
    public let checkedFactCount: Int
    public let preservedFactCount: Int
    public let missingFacts: [String]
    public let otpLeakBlocked: Bool
    public let redactedAttemptCount: Int
    public let passed: Bool

    public init(
        checkedFactCount: Int,
        preservedFactCount: Int,
        missingFacts: [String],
        otpLeakBlocked: Bool,
        redactedAttemptCount: Int = 0,
        passed: Bool
    ) {
        self.checkedFactCount = checkedFactCount
        self.preservedFactCount = preservedFactCount
        self.missingFacts = missingFacts
        self.otpLeakBlocked = otpLeakBlocked
        self.redactedAttemptCount = redactedAttemptCount
        self.passed = passed
    }

    public static let clean = OtpSecurityFactGuard(
        checkedFactCount: 0,
        preservedFactCount: 0,
        missingFacts: [],
        otpLeakBlocked: true,
        redactedAttemptCount: 0,
        passed: true
    )
}

/// Complete bilingual security decoding result for a single OTP email.
public struct OtpVaultAiDecodeResult: Identifiable, Codable, Sendable, Equatable {
    public var id: String { messageId }
    public let messageId: String
    public let actionCategory: OtpAuthActionCategory
    public let riskLevel: OtpSecurityRiskLevel
    public let plainLanguageWarning: String
    public let bilingualActionSummary: String
    public let originalExcerpt: String
    public let translatedExcerpt: String
    public let facts: OtpExtractedSecurityFacts
    public let safetyChecklist: [String]
    public let factGuard: OtpSecurityFactGuard
    public let glossaryTermCount: Int
    public let usedLiveAi: Bool
    public let isDemo: Bool
    public let cached: Bool
    public let generatedAt: Date

    public init(
        messageId: String,
        actionCategory: OtpAuthActionCategory,
        riskLevel: OtpSecurityRiskLevel,
        plainLanguageWarning: String,
        bilingualActionSummary: String,
        originalExcerpt: String,
        translatedExcerpt: String,
        facts: OtpExtractedSecurityFacts,
        safetyChecklist: [String],
        factGuard: OtpSecurityFactGuard,
        glossaryTermCount: Int = 0,
        usedLiveAi: Bool,
        isDemo: Bool = false,
        cached: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.messageId = messageId
        self.actionCategory = actionCategory
        self.riskLevel = riskLevel
        self.plainLanguageWarning = plainLanguageWarning
        self.bilingualActionSummary = bilingualActionSummary
        self.originalExcerpt = originalExcerpt
        self.translatedExcerpt = translatedExcerpt
        self.facts = facts
        self.safetyChecklist = safetyChecklist
        self.factGuard = factGuard
        self.glossaryTermCount = glossaryTermCount
        self.usedLiveAi = usedLiveAi
        self.isDemo = isDemo
        self.cached = cached
        self.generatedAt = generatedAt
    }

    public func withCachedFlag(_ isCached: Bool) -> OtpVaultAiDecodeResult {
        OtpVaultAiDecodeResult(
            messageId: messageId,
            actionCategory: actionCategory,
            riskLevel: riskLevel,
            plainLanguageWarning: plainLanguageWarning,
            bilingualActionSummary: bilingualActionSummary,
            originalExcerpt: originalExcerpt,
            translatedExcerpt: translatedExcerpt,
            facts: facts,
            safetyChecklist: safetyChecklist,
            factGuard: factGuard,
            glossaryTermCount: glossaryTermCount,
            usedLiveAi: usedLiveAi,
            isDemo: isDemo,
            cached: isCached,
            generatedAt: generatedAt
        )
    }
}

/// Supported incident escalation templates for suspicious or unauthorized OTP alerts.
public enum OtpIncidentResponseMode: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case unauthorizedAttemptReport = "unauthorized_attempt_report"
    case phishingSpoofReport = "phishing_spoof_report"
    case teamSecurityAlert = "team_security_alert"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .unauthorizedAttemptReport: "hand.raised.shield.fill"
        case .phishingSpoofReport: "ant.fill"
        case .teamSecurityAlert: "person.2.badge.key.fill"
        }
    }

    public var aiTone: String {
        switch self {
        case .unauthorizedAttemptReport, .phishingSpoofReport: "formal"
        case .teamSecurityAlert: "executive"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        OtpVaultAiDecoderL10n.string("otp_ai.incident_mode.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        OtpVaultAiDecoderL10n.string("otp_ai.incident_mode.\(rawValue).desc", localeCode: localeCode)
    }

    public func localizedTemplateDraft(
        language: TranslationTargetLanguage,
        facts: OtpExtractedSecurityFacts,
        timestamp: String,
        ipNote: String,
        locNote: String,
        deviceNote: String,
        originalSubject: String,
        redactedPlaceholder: String
    ) -> (subject: String, body: String) {
        let amtLine = facts.amountDisplay.map { " | Amount: \($0)" } ?? ""
        switch (self, language) {
        case (.unauthorizedAttemptReport, .ja):
            return (
                "【緊急】\(facts.serviceName) 不正アクセス試行の報告・アカウント一時保護のお願い",
                """
                \(facts.serviceName) セキュリティご担当者様

                \(timestamp) 頃に「\(originalSubject)」という確認コード通知を受信しましたが、当方による操作ではありません。
                安全のため、該当ログイン・操作の即時停止およびセッション無効化をご確認いただけますでしょうか。

                ・発信元IP: \(ipNote)（地域: \(locNote)）
                ・端末情報: \(deviceNote)\(amtLine)
                ・認証コード: セキュリティ保護のため非開示（\(redactedPlaceholder)）

                ご確認のほどよろしくお願いいたします。
                """
            )
        case (.unauthorizedAttemptReport, .de):
            return (
                "[DRINGEND] Unbefugter Verifizierungsversuch bei \(facts.serviceName) – Kontoschutz",
                """
                Sehr geehrtes \(facts.serviceName)-Sicherheitsteam,

                um \(timestamp) habe ich eine Verifizierungs-E-Mail („\(originalSubject)“) erhalten, die ich nicht selbst ausgelöst habe.
                Bitte blockieren Sie diesen Vorgang umgehend und prüfen Sie verdächtige Sitzungen.

                - Quell-IP / Standort: \(ipNote) (\(locNote))
                - Gerät: \(deviceNote)\(amtLine)
                - Einmalcode: Geschwärzt (\(redactedPlaceholder))

                Vielen Dank für Ihre schnelle Unterstützung.
                """
            )
        case (.unauthorizedAttemptReport, .zhHans):
            return (
                "【紧急安全申诉】非本人发起的 \(facts.serviceName) 验证码请求与账户保护申请",
                """
                \(facts.serviceName) 安全团队您好：

                本人于 \(timestamp) 收到主题为「\(originalSubject)」的验证码邮件，但该操作并非本人发起。
                请协助立即拦截该次授权请求、排查异常会话并加强账户临时保护。

                - 来源 IP / 地区：\(ipNote)（\(locNote)）
                - 设备信息：\(deviceNote)\(amtLine)
                - 原始验证码：出于安全规则已自动脱敏（\(redactedPlaceholder)）

                烦请尽快核查并回复处理结果，谢谢。
                """
            )
        case (.phishingSpoofReport, .zhHans):
            return (
                "【钓鱼仿冒举报】疑似冒用 \(facts.serviceName) 名义的异常验证码邮件（\(facts.senderDomain)）",
                """
                安全与反欺诈团队您好：

                本人于 \(timestamp) 收到一封疑似冒用 \(facts.serviceName) 名义发送的验证码钓鱼邮件：
                - 发件域名：\(facts.senderDomain)
                - 原邮件主题：\(originalSubject)
                - 来源线索：\(ipNote) / \(locNote)
                - 验证码已脱敏：\(redactedPlaceholder)

                请协助核查该发件域名并封堵潜在仿冒威胁。
                """
            )
        case (.teamSecurityAlert, .zhHans):
            return (
                "【内部安全预警】\(facts.serviceName) 异常/突发验证码事件通报",
                """
                各位 SecOps / IT 同事：

                系统在验证码金库中检测到针对 \(facts.serviceName)（发件域：\(facts.senderDomain)）的异常授权验证请求（\(timestamp)）。
                - 来源 IP / 地区：\(ipNote) / \(locNote)
                - 设备线索：\(deviceNote)\(amtLine)
                - 验证码明文已脱敏：\(redactedPlaceholder)

                请协助核查对应账号登录日志并确认是否需要重置凭据或吊销会话。
                """
            )
        case (.phishingSpoofReport, _):
            return (
                "[Phishing Report] Suspected spoofed \(facts.serviceName) OTP email from \(facts.senderDomain)",
                """
                Hello Security / Abuse Team,

                I received a suspicious verification email impersonating \(facts.serviceName) around \(timestamp).
                - Sender Domain: \(facts.senderDomain)
                - Original Subject: \(originalSubject)
                - Observed IP / Location: \(ipNote) / \(locNote)
                - Verification Code: Omitted (\(redactedPlaceholder))

                Please investigate and block this spoofing source.
                """
            )
        case (.teamSecurityAlert, _):
            return (
                "[SecOps Alert] Suspicious \(facts.serviceName) OTP activity detected",
                """
                Hi Security / IT Team,

                An unexpected \(facts.serviceName) verification email (\(facts.senderDomain)) arrived around \(timestamp).
                - Source IP / Location: \(ipNote) / \(locNote)
                - Device / Client: \(deviceNote)\(amtLine)
                - OTP Code: Withheld per zero-leak policy (\(redactedPlaceholder))

                Please review session logs and advise if credential rotation is required.
                """
            )
        default:
            return (
                "[URGENT] Unauthorized \(facts.serviceName) verification attempt — please freeze & review",
                """
                Hello \(facts.serviceName) Security Team,

                Around \(timestamp), I received a verification email ("\(originalSubject)") that I did NOT initiate.
                Please block this authorization immediately, terminate unrecognized sessions, and secure my account.

                - Observed IP / Location: \(ipNote) (\(locNote))
                - Device / Client: \(deviceNote)\(amtLine)
                - Verification Code: Withheld for security (\(redactedPlaceholder))

                Thank you for your prompt assistance.
                """
            )
        }
    }
}

/// Cross-language security escalation email draft with OTP zero-leak guarantee
/// and instant native-language back-translation.
public struct OtpVaultAiIncidentDraft: Codable, Sendable, Equatable {
    public let messageId: String
    public let mode: OtpIncidentResponseMode
    public let recipientAddress: String
    public let subject: String
    public let body: String
    public let targetLanguage: TranslationTargetLanguage
    public let backTranslationSubject: String
    public let backTranslation: String
    public let factGuard: OtpSecurityFactGuard
    public let usedLiveAi: Bool
    public let isDemo: Bool
    public let generatedAt: Date

    public init(
        messageId: String,
        mode: OtpIncidentResponseMode,
        recipientAddress: String,
        subject: String,
        body: String,
        targetLanguage: TranslationTargetLanguage,
        backTranslationSubject: String,
        backTranslation: String,
        factGuard: OtpSecurityFactGuard,
        usedLiveAi: Bool,
        isDemo: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.messageId = messageId
        self.mode = mode
        self.recipientAddress = recipientAddress
        self.subject = subject
        self.body = body
        self.targetLanguage = targetLanguage
        self.backTranslationSubject = backTranslationSubject
        self.backTranslation = backTranslation
        self.factGuard = factGuard
        self.usedLiveAi = usedLiveAi
        self.isDemo = isDemo
        self.generatedAt = generatedAt
    }
}

/// Lightweight local radar summary for each row in the Studio queue switcher.
public struct OtpQueueSecurityItem: Identifiable, Sendable, Equatable {
    public var id: String { message.id }
    public let message: MessageSummary
    public let serviceName: String
    public let maskedCode: String
    public let detectedLanguage: String
    public let actionCategory: OtpAuthActionCategory
    public let riskLevel: OtpSecurityRiskLevel
    public let isBurstFlagged: Bool

    public init(
        message: MessageSummary,
        serviceName: String,
        maskedCode: String,
        detectedLanguage: String,
        actionCategory: OtpAuthActionCategory,
        riskLevel: OtpSecurityRiskLevel,
        isBurstFlagged: Bool
    ) {
        self.message = message
        self.serviceName = serviceName
        self.maskedCode = maskedCode
        self.detectedLanguage = detectedLanguage
        self.actionCategory = actionCategory
        self.riskLevel = riskLevel
        self.isBurstFlagged = isBurstFlagged
    }
}

/// 6-hour TTL KV cache envelope stored via `translation.cache_set` / `translation.cache_get`.
public struct OtpVaultAiCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public let payload: Payload
    public let cachedAtTs: Int64

    public static var ttlSeconds: Int64 { 6 * 60 * 60 }

    public init(payload: Payload, cachedAtTs: Int64) {
        self.payload = payload
        self.cachedAtTs = cachedAtTs
    }

    public func isExpired(now: Date = Date()) -> Bool {
        let nowTs = Int64(now.timeIntervalSince1970)
        return (nowTs - cachedAtTs) > Self.ttlSeconds
    }
}
