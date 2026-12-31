import Foundation
import NaturalLanguage

public extension AiConfig {
    private var parsedEndpointURL: URL? {
        let trimmed = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.contains("://") {
            return URL(string: trimmed)
        }
        if trimmed == "::1" {
            return URL(string: "http://[::1]")
        }
        return URL(string: "http://\(trimmed)")
    }

    var isLocalEndpoint: Bool {
        guard backend == .api else { return false }
        guard let rawHost = parsedEndpointURL?.host?.lowercased() else { return false }
        let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        return host == "localhost"
            || host == "127.0.0.1"
            || host == "::1"
            || host.hasSuffix(".local")
    }

    var endpointDisplayHost: String {
        switch backend {
        case .cli:
            return cliPreset.rawValue
        case .api:
            let trimmed = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
            if let host = parsedEndpointURL?.host, !host.isEmpty {
                return host
            }
            return trimmed.isEmpty ? "AI" : trimmed
        }
    }
}

public func detectComposeTargetLanguage(from text: String) -> TranslationTargetLanguage? {
    let sample = String(text.prefix(1500)).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !sample.isEmpty else { return nil }

    let recognizer = NLLanguageRecognizer()
    recognizer.processString(sample)

    let hypotheses = recognizer.languageHypotheses(withMaximum: 2)
    guard let dominant = recognizer.dominantLanguage,
          let confidence = hypotheses[dominant],
          confidence >= 0.5 else {
        return nil
    }

    switch dominant {
    case .simplifiedChinese, .traditionalChinese:
        return .zhHans
    case .english:
        return .en
    case .japanese:
        return .ja
    case .korean:
        return .ko
    case .french:
        return .fr
    case .german:
        return .de
    case .spanish:
        return .es
    default:
        return nil
    }
}

public struct SenderPreference: Codable, Sendable, Equatable, Identifiable {
    public var id: String { senderAddr }
    public var senderAddr: String
    public var autoTranslate: Bool?
    public var displayMode: String?
    public var engine: String?
    public var forceLightPaper: Bool?
    public var defaultCategory: MailCategory?
    public var isVip: Bool?
    public var unsubscribedAtTs: Int64?
    public var updatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case senderAddr = "sender_addr"
        case autoTranslate = "auto_translate"
        case displayMode = "display_mode"
        case engine
        case forceLightPaper = "force_light_paper"
        case defaultCategory = "default_category"
        case isVip = "is_vip"
        case unsubscribedAtTs = "unsubscribed_at_ts"
        case updatedAtTs = "updated_at_ts"
    }

    public init(
        senderAddr: String,
        autoTranslate: Bool? = nil,
        displayMode: String? = nil,
        engine: String? = nil,
        forceLightPaper: Bool? = nil,
        defaultCategory: MailCategory? = nil,
        isVip: Bool? = nil,
        unsubscribedAtTs: Int64? = nil,
        updatedAtTs: Int64 = 0
    ) {
        self.senderAddr = senderAddr
        self.autoTranslate = autoTranslate
        self.displayMode = displayMode
        self.engine = engine
        self.forceLightPaper = forceLightPaper
        self.defaultCategory = defaultCategory
        self.isVip = isVip
        self.unsubscribedAtTs = unsubscribedAtTs
        self.updatedAtTs = updatedAtTs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.senderAddr = try c.decode(String.self, forKey: .senderAddr)
        self.autoTranslate = try c.decodeIfPresent(Bool.self, forKey: .autoTranslate)
        self.displayMode = try c.decodeIfPresent(String.self, forKey: .displayMode)
        self.engine = try c.decodeIfPresent(String.self, forKey: .engine)
        self.forceLightPaper = try c.decodeIfPresent(Bool.self, forKey: .forceLightPaper)
        self.defaultCategory = try c.decodeIfPresent(MailCategory.self, forKey: .defaultCategory)
        self.isVip = try c.decodeIfPresent(Bool.self, forKey: .isVip)
        self.unsubscribedAtTs = try c.decodeIfPresent(Int64.self, forKey: .unsubscribedAtTs)
        self.updatedAtTs = try c.decodeIfPresent(Int64.self, forKey: .updatedAtTs) ?? 0
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(senderAddr, forKey: .senderAddr)
        if let autoTranslate {
            try c.encode(autoTranslate, forKey: .autoTranslate)
        } else {
            try c.encodeNil(forKey: .autoTranslate)
        }
        if let displayMode {
            try c.encode(displayMode, forKey: .displayMode)
        } else {
            try c.encodeNil(forKey: .displayMode)
        }
        if let engine {
            try c.encode(engine, forKey: .engine)
        } else {
            try c.encodeNil(forKey: .engine)
        }
        if let forceLightPaper {
            try c.encode(forceLightPaper, forKey: .forceLightPaper)
        } else {
            try c.encodeNil(forKey: .forceLightPaper)
        }
        if let defaultCategory {
            try c.encode(defaultCategory, forKey: .defaultCategory)
        } else {
            try c.encodeNil(forKey: .defaultCategory)
        }
        if let isVip {
            try c.encode(isVip, forKey: .isVip)
        } else {
            try c.encodeNil(forKey: .isVip)
        }
        if let unsubscribedAtTs {
            try c.encode(unsubscribedAtTs, forKey: .unsubscribedAtTs)
        } else {
            try c.encodeNil(forKey: .unsubscribedAtTs)
        }
        try c.encode(updatedAtTs, forKey: .updatedAtTs)
    }

    public var isEmpty: Bool {
        autoTranslate == nil
            && displayMode == nil
            && engine == nil
            && forceLightPaper == nil
            && defaultCategory == nil
            && isVip == nil
            && unsubscribedAtTs == nil
    }

    public var parsedDisplayMode: TranslationDisplayMode? {
        displayMode.flatMap { TranslationDisplayMode(rawValue: $0) }
    }

    public var parsedEngine: TranslationEngine? {
        engine.flatMap { TranslationEngine(rawValue: $0) }
    }

    public static func normalizedAddress(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

public struct ResolvedReadingBehavior: Sendable, Equatable {
    public let shouldAutoTranslate: Bool
    public let targetLanguage: TranslationTargetLanguage
    public let engine: TranslationEngine
    public let displayMode: TranslationDisplayMode
    public let forceLightPaper: Bool

    public init(
        shouldAutoTranslate: Bool,
        targetLanguage: TranslationTargetLanguage,
        engine: TranslationEngine,
        displayMode: TranslationDisplayMode,
        forceLightPaper: Bool
    ) {
        self.shouldAutoTranslate = shouldAutoTranslate
        self.targetLanguage = targetLanguage
        self.engine = engine
        self.displayMode = displayMode
        self.forceLightPaper = forceLightPaper
    }
}

public enum SenderPreferenceResolver {
    public static func resolve(
        senderPreference: SenderPreference?,
        globalAutoTranslateForeign: Bool,
        globalEngine: TranslationEngine,
        textSample: String,
        nativeTarget: TranslationTargetLanguage,
        sessionManualAutoTranslate: Bool? = nil,
        sessionManualDisplayMode: TranslationDisplayMode? = nil,
        sessionManualEngine: TranslationEngine? = nil,
        sessionManualForceLightPaper: Bool? = nil
    ) -> ResolvedReadingBehavior {
        let targetLanguage = EmailTranslationHelper.smartTargetLanguage(
            for: textSample,
            preferredDefault: nativeTarget
        )

        let shouldAutoTranslate: Bool
        if let manual = sessionManualAutoTranslate {
            shouldAutoTranslate = manual
        } else if let prefAuto = senderPreference?.autoTranslate {
            shouldAutoTranslate = prefAuto
        } else {
            shouldAutoTranslate = globalAutoTranslateForeign
                && EmailTranslationHelper.shouldAutoTranslateForeign(
                    text: textSample,
                    nativeTarget: nativeTarget
                )
        }

        let engine = sessionManualEngine ?? senderPreference?.parsedEngine ?? globalEngine
        let displayMode = sessionManualDisplayMode ?? senderPreference?.parsedDisplayMode ?? .translated
        let forceLightPaper = sessionManualForceLightPaper ?? senderPreference?.forceLightPaper ?? false

        return ResolvedReadingBehavior(
            shouldAutoTranslate: shouldAutoTranslate,
            targetLanguage: targetLanguage,
            engine: engine,
            displayMode: displayMode,
            forceLightPaper: forceLightPaper
        )
    }
}
