import Foundation
import Observation
import PlumeModels

/// Strategy stance controlling register, length, and assertiveness of AI smart reply chips.
public enum QuickReplyAiStance: String, Codable, Sendable, CaseIterable, Identifiable {
    case concise = "concise"
    case diplomatic = "diplomatic"
    case collaborative = "collaborative"
    case firmBoundary = "firm_boundary"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .concise: "bolt.fill"
        case .diplomatic: "building.columns"
        case .collaborative: "hand.wave.fill"
        case .firmBoundary: "shield.lefthalf.filled"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        QuickReplyAiChipsL10n.string("ai_chips.stance.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        QuickReplyAiChipsL10n.string("ai_chips.stance.\(rawValue).desc", localeCode: localeCode)
    }

    public var aiDirective: String {
        switch self {
        case .concise:
            return "Fast & Concise: crisp 1-3 sentence replies, immediate answer first, zero filler."
        case .diplomatic:
            return "Executive Diplomatic: polished, respectful phrasing, tactful framing, clear commitment."
        case .collaborative:
            return "Warm Collaborative: friendly, appreciative, proactive partnership tone while staying brief."
        case .firmBoundary:
            return "Firm Boundary: polite yet unmistakable limits on scope, timeline, or capacity."
        }
    }

    public static func from(raw: String?) -> QuickReplyAiStance {
        let norm = raw?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_") ?? ""
        if let exact = QuickReplyAiStance(rawValue: norm) {
            return exact
        }
        if norm.contains("diplomat") || norm.contains("executive") || norm.contains("formal") {
            return .diplomatic
        }
        if norm.contains("collab") || norm.contains("warm") || norm.contains("friendly") {
            return .collaborative
        }
        if norm.contains("firm") || norm.contains("boundary") || norm.contains("decline") {
            return .firmBoundary
        }
        return .concise
    }
}

/// High-level communicative intent for a single AI smart reply chip.
public enum QuickReplyAiIntentKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case affirm = "affirm"
    case clarify = "clarify"
    case negotiate = "negotiate"
    case deferReply = "defer"

    public var id: String { rawValue }

    public var defaultIcon: String {
        switch self {
        case .affirm: "checkmark.circle.fill"
        case .clarify: "questionmark.circle.fill"
        case .negotiate: "arrow.left.arrow.right.circle.fill"
        case .deferReply: "clock.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        QuickReplyAiChipsL10n.string("ai_chips.intent.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> QuickReplyAiIntentKind {
        let norm = raw?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_") ?? ""
        if let exact = QuickReplyAiIntentKind(rawValue: norm) {
            return exact
        }
        if norm.contains("clarif") || norm.contains("question") || norm.contains("ask") {
            return .clarify
        }
        if norm.contains("negot") || norm.contains("propose") || norm.contains("counter") || norm.contains("resched") {
            return .negotiate
        }
        if norm.contains("defer") || norm.contains("decline") || norm.contains("delay") || norm.contains("later") {
            return .deferReply
        }
        return .affirm
    }
}

/// A single context-aware bilingual smart reply chip anchored to facts from the email.
public struct QuickReplyAiChip: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let replyBody: String
    public let nativeGloss: String
    public let intent: QuickReplyAiIntentKind
    public let icon: String
    public let preservedFacts: [String]

    public init(
        id: String,
        label: String,
        replyBody: String,
        nativeGloss: String = "",
        intent: QuickReplyAiIntentKind,
        icon: String? = nil,
        preservedFacts: [String] = []
    ) {
        self.id = id
        self.label = label
        self.replyBody = replyBody
        self.nativeGloss = nativeGloss
        self.intent = intent
        self.icon = icon ?? intent.defaultIcon
        self.preservedFacts = preservedFacts
    }
}

/// A generated set of up to 4 bilingual smart reply chips for a specific message, target language, and stance.
public struct QuickReplyAiChipSet: Codable, Equatable, Sendable {
    public let messageId: String
    public let detectedSourceLanguage: TranslationTargetLanguage
    public let targetLanguage: TranslationTargetLanguage
    public let stance: QuickReplyAiStance
    public let chips: [QuickReplyAiChip]
    public let isDemoFallback: Bool
    public let generatedAt: Date

    public init(
        messageId: String,
        detectedSourceLanguage: TranslationTargetLanguage,
        targetLanguage: TranslationTargetLanguage,
        stance: QuickReplyAiStance,
        chips: [QuickReplyAiChip],
        isDemoFallback: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.messageId = messageId
        self.detectedSourceLanguage = detectedSourceLanguage
        self.targetLanguage = targetLanguage
        self.stance = stance
        self.chips = chips
        self.isDemoFallback = isDemoFallback
        self.generatedAt = generatedAt
    }
}

/// Composite cache key identifying a cached AI smart chip set.
public struct QuickReplyAiChipsCacheKey: Hashable, Sendable {
    public let messageId: String
    public let targetLanguage: TranslationTargetLanguage
    public let stance: QuickReplyAiStance

    public init(
        messageId: String,
        targetLanguage: TranslationTargetLanguage,
        stance: QuickReplyAiStance
    ) {
        self.messageId = messageId
        self.targetLanguage = targetLanguage
        self.stance = stance
    }
}

/// Bounded in-memory LRU cache for generated AI smart reply chip sets.
public struct QuickReplyAiChipsCache: Sendable {
    public let capacity: Int
    private var storage: [QuickReplyAiChipsCacheKey: QuickReplyAiChipSet] = [:]
    private var accessOrder: [QuickReplyAiChipsCacheKey] = []

    public init(capacity: Int = 40) {
        self.capacity = max(1, capacity)
    }

    public var count: Int {
        storage.count
    }

    public mutating func value(forKey key: QuickReplyAiChipsCacheKey) -> QuickReplyAiChipSet? {
        guard let existing = storage[key] else { return nil }
        touch(key)
        return existing
    }

    public mutating func setValue(_ value: QuickReplyAiChipSet, forKey key: QuickReplyAiChipsCacheKey) {
        storage[key] = value
        touch(key)
        while accessOrder.count > capacity {
            let evicted = accessOrder.removeFirst()
            storage.removeValue(forKey: evicted)
        }
    }

    public mutating func removeAll() {
        storage.removeAll()
        accessOrder.removeAll()
    }

    private mutating func touch(_ key: QuickReplyAiChipsCacheKey) {
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
    }
}

/// Observable UI state coordinating AI smart reply chips and the Intent Studio popover.
@Observable
@MainActor
public final class QuickReplyAiChipsState {
    public var messageId: String = ""
    public var detectedSourceLanguage: TranslationTargetLanguage = .en
    public var selectedTargetLanguage: TranslationTargetLanguage = .en
    public var selectedStance: QuickReplyAiStance = .concise
    public var activeChipSet: QuickReplyAiChipSet? = nil
    public var isLoading: Bool = false
    public var errorMessage: String? = nil
    public var isCloudBlockedByPrivacy: Bool = false
    public var showStudioPopover: Bool = false
    public var activeRequestToken: UUID? = nil
    public var cache = QuickReplyAiChipsCache(capacity: 40)

    public init() {}

    public var displayedChips: [QuickReplyAiChip] {
        guard let set = activeChipSet,
              set.messageId == messageId,
              set.targetLanguage == selectedTargetLanguage,
              set.stance == selectedStance else {
            return []
        }
        return set.chips
    }

    public var hasAiChipsForCurrentSelection: Bool {
        !displayedChips.isEmpty
    }

    @discardableResult
    public func restoreCachedIfAvailable(
        for messageId: String,
        targetLanguage: TranslationTargetLanguage,
        stance: QuickReplyAiStance
    ) -> Bool {
        let key = QuickReplyAiChipsCacheKey(
            messageId: messageId,
            targetLanguage: targetLanguage,
            stance: stance
        )
        if let cached = cache.value(forKey: key) {
            activeChipSet = cached
            errorMessage = nil
            isCloudBlockedByPrivacy = false
            return true
        }
        if activeChipSet?.messageId != messageId
            || activeChipSet?.targetLanguage != targetLanguage
            || activeChipSet?.stance != stance
        {
            activeChipSet = nil
        }
        return false
    }

    public func store(_ chipSet: QuickReplyAiChipSet) {
        let key = QuickReplyAiChipsCacheKey(
            messageId: chipSet.messageId,
            targetLanguage: chipSet.targetLanguage,
            stance: chipSet.stance
        )
        cache.setValue(chipSet, forKey: key)
        if messageId == chipSet.messageId,
           selectedTargetLanguage == chipSet.targetLanguage,
           selectedStance == chipSet.stance {
            activeChipSet = chipSet
        }
    }

    public func reset(for messageId: String, detectedLanguage: TranslationTargetLanguage) {
        self.messageId = messageId
        self.detectedSourceLanguage = detectedLanguage
        self.selectedTargetLanguage = detectedLanguage
        self.isLoading = false
        self.errorMessage = nil
        self.isCloudBlockedByPrivacy = false
        self.showStudioPopover = false
        self.activeRequestToken = nil
        self.activeChipSet = nil
    }
}
