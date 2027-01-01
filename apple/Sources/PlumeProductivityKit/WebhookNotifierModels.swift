import Foundation
import PlumeModels

/// Outbound webhook / push channel target formats.
public enum WebhookChannelKind: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case genericJson = "generic_json"
    case slack
    case discord
    case bark
    case ntfy

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .genericJson: "curlybraces.square.fill"
        case .slack: "number.square.fill"
        case .discord: "bubble.left.and.bubble.right.fill"
        case .bark: "iphone.radiowaves.left.and.right"
        case .ntfy: "bolt.badge.checkmark.fill"
        }
    }

    public var supportsSigningSecret: Bool {
        self == .genericJson
    }

    public var endpointPlaceholder: String {
        switch self {
        case .genericJson: "https://automation.example.com/webhooks/plume"
        case .slack: "https://hooks.slack.com/services/T000/B000/XXXX"
        case .discord: "https://discord.com/api/webhooks/0000/XXXX"
        case .bark: "https://api.day.app/<device-key>/"
        case .ntfy: "https://ntfy.sh/plume-alerts"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        WebhookNotifierL10n.string("webhook.channel.\(rawValue)", localeCode: localeCode)
    }
}

/// Incoming mail events eligible for outbound webhook dispatch.
public enum WebhookEventKind: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case newMessage = "new_message"
    case vipMessage = "vip_message"
    case otpDetected = "otp_detected"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .newMessage: "envelope.fill"
        case .vipMessage: "crown.fill"
        case .otpDetected: "key.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        WebhookNotifierL10n.string("webhook.event.\(rawValue)", localeCode: localeCode)
    }
}

/// User-configured outbound webhook rule with privacy, filtering, and rate-limit settings.
public struct WebhookRule: Codable, Sendable, Identifiable, Equatable, Hashable {
    public static let defaultCooldownSeconds = 10
    public static let cooldownRange = 0...3600

    public var id: String
    public var name: String
    public var enabled: Bool
    public var channel: WebhookChannelKind
    public var endpointUrl: String
    public var allowInsecureLocalHttp: Bool
    public var signingSecret: String
    public var events: Set<WebhookEventKind>
    public var accountIds: Set<String>
    public var categories: Set<MailCategory>
    public var senderDomainFilter: String
    public var subjectKeywordFilter: String
    public var includeSnippet: Bool
    public var maskOtpCode: Bool
    public var cooldownSeconds: Int

    public init(
        id: String = UUID().uuidString,
        name: String,
        enabled: Bool = true,
        channel: WebhookChannelKind = .genericJson,
        endpointUrl: String,
        allowInsecureLocalHttp: Bool = false,
        signingSecret: String = "",
        events: Set<WebhookEventKind> = [.vipMessage, .otpDetected],
        accountIds: Set<String> = [],
        categories: Set<MailCategory> = [],
        senderDomainFilter: String = "",
        subjectKeywordFilter: String = "",
        includeSnippet: Bool = false,
        maskOtpCode: Bool = true,
        cooldownSeconds: Int = WebhookRule.defaultCooldownSeconds
    ) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.channel = channel
        self.endpointUrl = endpointUrl
        self.allowInsecureLocalHttp = allowInsecureLocalHttp
        self.signingSecret = signingSecret
        self.events = events
        self.accountIds = accountIds
        self.categories = categories
        self.senderDomainFilter = senderDomainFilter
        self.subjectKeywordFilter = subjectKeywordFilter
        self.includeSnippet = includeSnippet
        self.maskOtpCode = maskOtpCode
        self.cooldownSeconds = Self.clampedCooldown(cooldownSeconds)
    }

    public static func clampedCooldown(_ raw: Int) -> Int {
        min(cooldownRange.upperBound, max(cooldownRange.lowerBound, raw))
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, enabled, channel, endpointUrl, allowInsecureLocalHttp
        case signingSecret, events, accountIds, categories
        case senderDomainFilter, subjectKeywordFilter
        case includeSnippet, maskOtpCode, cooldownSeconds
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        self.channel = try c.decodeIfPresent(WebhookChannelKind.self, forKey: .channel) ?? .genericJson
        self.endpointUrl = try c.decodeIfPresent(String.self, forKey: .endpointUrl) ?? ""
        self.allowInsecureLocalHttp = try c.decodeIfPresent(Bool.self, forKey: .allowInsecureLocalHttp) ?? false
        self.signingSecret = try c.decodeIfPresent(String.self, forKey: .signingSecret) ?? ""
        self.events = try c.decodeIfPresent(Set<WebhookEventKind>.self, forKey: .events) ?? [.vipMessage, .otpDetected]
        self.accountIds = try c.decodeIfPresent(Set<String>.self, forKey: .accountIds) ?? []
        self.categories = try c.decodeIfPresent(Set<MailCategory>.self, forKey: .categories) ?? []
        self.senderDomainFilter = try c.decodeIfPresent(String.self, forKey: .senderDomainFilter) ?? ""
        self.subjectKeywordFilter = try c.decodeIfPresent(String.self, forKey: .subjectKeywordFilter) ?? ""
        self.includeSnippet = try c.decodeIfPresent(Bool.self, forKey: .includeSnippet) ?? false
        self.maskOtpCode = try c.decodeIfPresent(Bool.self, forKey: .maskOtpCode) ?? true
        let rawCooldown = try c.decodeIfPresent(Int.self, forKey: .cooldownSeconds) ?? Self.defaultCooldownSeconds
        self.cooldownSeconds = Self.clampedCooldown(rawCooldown)
    }
}

/// Structured mail event payload evaluated against webhook rules.
public struct WebhookEventPayload: Codable, Sendable, Equatable {
    public var kind: WebhookEventKind
    public var messageId: String
    public var accountId: String
    public var senderName: String
    public var senderAddress: String
    public var subject: String
    public var snippet: String
    public var category: MailCategory
    public var isVip: Bool
    public var otpCode: String?
    public var otpService: String?
    public var timestamp: Int64

    public init(
        kind: WebhookEventKind,
        messageId: String,
        accountId: String,
        senderName: String,
        senderAddress: String,
        subject: String,
        snippet: String,
        category: MailCategory = .primary,
        isVip: Bool = false,
        otpCode: String? = nil,
        otpService: String? = nil,
        timestamp: Int64
    ) {
        self.kind = kind
        self.messageId = messageId
        self.accountId = accountId
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.subject = subject
        self.snippet = snippet
        self.category = category
        self.isVip = isVip
        self.otpCode = otpCode
        self.otpService = otpService
        self.timestamp = timestamp
    }
}

/// Bounded audit record for an outbound webhook delivery attempt.
/// Never stores raw signing secrets, URL path/query tokens, or email body content.
public struct WebhookDeliveryRecord: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var ruleId: String
    public var ruleName: String
    public var channel: WebhookChannelKind
    public var eventKind: WebhookEventKind
    public var endpointHost: String
    public var statusCode: Int?
    public var latencyMs: Int
    public var success: Bool
    public var isSimulated: Bool
    public var errorSummary: String?
    public var attemptedAtTs: Int64

    public init(
        id: String = UUID().uuidString,
        ruleId: String,
        ruleName: String,
        channel: WebhookChannelKind,
        eventKind: WebhookEventKind,
        endpointHost: String,
        statusCode: Int? = nil,
        latencyMs: Int,
        success: Bool,
        isSimulated: Bool = false,
        errorSummary: String? = nil,
        attemptedAtTs: Int64
    ) {
        self.id = id
        self.ruleId = ruleId
        self.ruleName = ruleName
        self.channel = channel
        self.eventKind = eventKind
        self.endpointHost = endpointHost
        self.statusCode = statusCode
        self.latencyMs = latencyMs
        self.success = success
        self.isSimulated = isSimulated
        self.errorSummary = errorSummary
        self.attemptedAtTs = attemptedAtTs
    }
}

/// SSRF validation outcome for an outbound webhook endpoint URL.
public enum WebhookUrlValidationResult: Equatable, Sendable {
    case valid(URL)
    case invalid(reasonKey: String)

    public var isValid: Bool {
        if case .valid = self { return true }
        return false
    }

    public func localizedMessage(localeCode: String) -> String {
        switch self {
        case .valid:
            WebhookNotifierL10n.string("webhook.validation.valid", localeCode: localeCode)
        case .invalid(let reasonKey):
            WebhookNotifierL10n.string(reasonKey, localeCode: localeCode)
        }
    }
}

/// Deterministic outbound HTTP request generated for a rule and event.
public struct WebhookBuiltRequest: Equatable, Sendable {
    public var url: URL
    public var method: String
    public var headers: [String: String]
    public var bodyData: Data
    public var bodyPreview: String
    public var maskedEndpointHost: String

    public init(
        url: URL,
        method: String = "POST",
        headers: [String: String],
        bodyData: Data,
        bodyPreview: String,
        maskedEndpointHost: String
    ) {
        self.url = url
        self.method = method
        self.headers = headers
        self.bodyData = bodyData
        self.bodyPreview = bodyPreview
        self.maskedEndpointHost = maskedEndpointHost
    }
}
