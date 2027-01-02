import Foundation
import PlumeModels

/// Responsible party inferred for an AI-mined per-message action task.
public enum EmailTaskAiOwner: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case me
    case sender
    case colleague

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .me: "person.crop.circle.badge.checkmark"
        case .sender: "clock.arrow.circlepath"
        case .colleague: "person.2.badge.gearshape"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        EmailActionTasksAiL10n.string("action_tasks_ai.owner.\(rawValue)", localeCode: localeCode)
    }
}

/// Filter options for browsing AI-mined tasks in the studio.
public enum EmailTaskAiOwnerFilter: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all
    case me
    case sender
    case colleague

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        EmailActionTasksAiL10n.string("action_tasks_ai.filter.\(rawValue)", localeCode: localeCode)
    }

    public func matches(_ owner: EmailTaskAiOwner) -> Bool {
        switch self {
        case .all: true
        case .me: owner == .me
        case .sender: owner == .sender
        case .colleague: owner == .colleague
        }
    }
}

/// Urgency level assigned by the AI priority strategist.
public enum EmailTaskAiPriority: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case urgent
    case high
    case normal

    public var id: String { rawValue }

    public var sortOrder: Int {
        switch self {
        case .urgent: 0
        case .high: 1
        case .normal: 2
        }
    }

    public var systemImage: String {
        switch self {
        case .urgent: "flame.fill"
        case .high: "exclamationmark.triangle.fill"
        case .normal: "circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        EmailActionTasksAiL10n.string("action_tasks_ai.priority.\(rawValue)", localeCode: localeCode)
    }
}

/// Title formatting choice when adopting AI-extracted tasks into the checklist / Reminders.
public enum EmailTaskAiTitleFormat: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case targetLanguage = "target_language"
    case sourceLanguage = "source_language"
    case bilingualPair = "bilingual_pair"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .targetLanguage: "character.bubble"
        case .sourceLanguage: "doc.plaintext"
        case .bilingualPair: "rectangle.split.2x1"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        EmailActionTasksAiL10n.string("action_tasks_ai.format.\(rawValue)", localeCode: localeCode)
    }
}

/// Cross-language reply drafting mode inside the Studio.
public enum EmailTaskAiReplyMode: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case confirmEta = "confirm_eta"
    case delegateHandoff = "delegate_handoff"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .confirmEta: "calendar.badge.checkmark"
        case .delegateHandoff: "arrow.triangle.branch"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        EmailActionTasksAiL10n.string("action_tasks_ai.reply.mode.\(rawValue)", localeCode: localeCode)
    }

    public var promptGuidance: String {
        switch self {
        case .confirmEta:
            "Reply directly to the sender to confirm action item ownership, concrete ETAs, and clarify any open dependencies."
        case .delegateHandoff:
            "Write a clear colleague handoff note summarizing the required deliverables, deadlines, and exact numbers/dates from the email."
        }
    }
}

/// Tone preset for cross-language confirmation and delegation drafts.
public enum EmailTaskAiTone: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case executive
    case polite
    case collaborative

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executive: "bolt.horizontal"
        case .polite: "briefcase"
        case .collaborative: "hand.wave"
        }
    }

    public var aiToneParam: String {
        switch self {
        case .executive: "formal"
        case .polite: "formal"
        case .collaborative: "natural"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        EmailActionTasksAiL10n.string("action_tasks_ai.reply.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDescription: String {
        switch self {
        case .executive: "Crisp, high-signal executive phrasing with explicit ETAs and minimal filler"
        case .polite: "Polished, courteous, business-formal register with respectful phrasing"
        case .collaborative: "Warm, cooperative, team-oriented phrasing inviting smooth alignment"
        }
    }
}

/// Seven supported languages for cross-language extraction and confirmation/delegation replies.
public enum EmailTaskAiLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"

    public var id: String { rawValue }

    public var nativeName: String {
        switch self {
        case .zhHans: "简体中文"
        case .en: "English"
        case .ja: "日本語"
        case .ko: "한국어"
        case .de: "Deutsch"
        case .fr: "Français"
        case .es: "Español"
        }
    }

    public var aiLanguageCode: String {
        switch self {
        case .zhHans: "zh-CN"
        default: rawValue
        }
    }

    public var translationTarget: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: rawValue)
    }

    public static func from(code: String) -> EmailTaskAiLanguage {
        let norm = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm == "zh" || norm.hasPrefix("zh-hans") || norm.hasPrefix("zh-cn") || norm.hasPrefix("zh-sg") {
            return .zhHans
        }
        if norm == "ja" || norm.hasPrefix("ja-") { return .ja }
        if norm == "ko" || norm.hasPrefix("ko-") { return .ko }
        if norm == "de" || norm.hasPrefix("de-") { return .de }
        if norm == "fr" || norm.hasPrefix("fr-") { return .fr }
        if norm == "es" || norm.hasPrefix("es-") { return .es }
        return .en
    }
}

/// Studio tab selection.
public enum EmailTaskAiStudioTab: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case mining
    case reply

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .mining: "sparkles.rectangle.stack"
        case .reply: "paperplane.circle"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        EmailActionTasksAiL10n.string("action_tasks_ai.studio.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// Single AI-mined bilingual action item with owner, priority, evidence, and checklist sync flag.
public struct EmailTaskAiExtractedItem: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public var sourceTitle: String
    public var translatedTitle: String
    public var remindersTitle: String
    public var owner: EmailTaskAiOwner
    public var priority: EmailTaskAiPriority
    public var dueHint: String?
    public var timezoneCue: String?
    public var evidenceSnippet: String
    public var blockerNote: String?
    public var isAlreadyInChecklist: Bool

    public init(
        id: String,
        sourceTitle: String,
        translatedTitle: String,
        remindersTitle: String,
        owner: EmailTaskAiOwner,
        priority: EmailTaskAiPriority,
        dueHint: String? = nil,
        timezoneCue: String? = nil,
        evidenceSnippet: String,
        blockerNote: String? = nil,
        isAlreadyInChecklist: Bool = false
    ) {
        self.id = id
        self.sourceTitle = sourceTitle
        self.translatedTitle = translatedTitle
        self.remindersTitle = remindersTitle
        self.owner = owner
        self.priority = priority
        self.dueHint = dueHint
        self.timezoneCue = timezoneCue
        self.evidenceSnippet = evidenceSnippet
        self.blockerNote = blockerNote
        self.isAlreadyInChecklist = isAlreadyInChecklist
    }
}

/// Fact Guard report ensuring dates, amounts, and reference IDs are preserved across translation & drafting.
public struct EmailTaskAiFactCheck: Codable, Sendable, Equatable, Hashable {
    public let sourceFacts: [String]
    public let preservedFacts: [String]
    public let missingFacts: [String]
    public let warnings: [String]

    public var isClean: Bool {
        missingFacts.isEmpty && warnings.isEmpty
    }

    public init(
        sourceFacts: [String] = [],
        preservedFacts: [String] = [],
        missingFacts: [String] = [],
        warnings: [String] = []
    ) {
        self.sourceFacts = sourceFacts
        self.preservedFacts = preservedFacts
        self.missingFacts = missingFacts
        self.warnings = warnings
    }
}

/// Complete AI deep analysis result for a single email message.
public struct EmailTaskAiAnalysis: Codable, Sendable, Equatable, Hashable {
    public let messageId: String
    public let detectedSourceLanguage: EmailTaskAiLanguage
    public let summaryHeadline: String
    public let summaryNarrative: String
    public var items: [EmailTaskAiExtractedItem]
    public var factCheck: EmailTaskAiFactCheck
    public var usedLiveAi: Bool
    public var fromCache: Bool
    public let generatedAtTs: Int64
    public let isDemoData: Bool

    public init(
        messageId: String,
        detectedSourceLanguage: EmailTaskAiLanguage,
        summaryHeadline: String,
        summaryNarrative: String,
        items: [EmailTaskAiExtractedItem],
        factCheck: EmailTaskAiFactCheck,
        usedLiveAi: Bool,
        fromCache: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        isDemoData: Bool = false
    ) {
        self.messageId = messageId
        self.detectedSourceLanguage = detectedSourceLanguage
        self.summaryHeadline = summaryHeadline
        self.summaryNarrative = summaryNarrative
        self.items = items
        self.factCheck = factCheck
        self.usedLiveAi = usedLiveAi
        self.fromCache = fromCache
        self.generatedAtTs = generatedAtTs
        self.isDemoData = isDemoData
    }

    public var newItemsCount: Int {
        items.filter { !$0.isAlreadyInChecklist }.count
    }

    public var myActionCount: Int {
        items.filter { $0.owner == .me }.count
    }

    public var senderWaitCount: Int {
        items.filter { $0.owner == .sender }.count
    }

    public var colleagueCount: Int {
        items.filter { $0.owner == .colleague }.count
    }

    public var urgentOrHighCount: Int {
        items.filter { $0.priority == .urgent || $0.priority == .high }.count
    }

    public var hasNewItems: Bool {
        newItemsCount > 0
    }
}

/// Generated cross-language ETA confirmation or colleague delegation draft with back-translation verification.
public struct EmailTaskAiReplyDraft: Codable, Sendable, Equatable, Hashable {
    public let mode: EmailTaskAiReplyMode
    public let language: EmailTaskAiLanguage
    public let tone: EmailTaskAiTone
    public var subject: String
    public var body: String
    public var backTranslationBody: String
    public var factCheck: EmailTaskAiFactCheck
    public let usedLiveAi: Bool
    public let glossaryAppliedCount: Int
    public let isDemoData: Bool

    public init(
        mode: EmailTaskAiReplyMode,
        language: EmailTaskAiLanguage,
        tone: EmailTaskAiTone,
        subject: String,
        body: String,
        backTranslationBody: String,
        factCheck: EmailTaskAiFactCheck,
        usedLiveAi: Bool,
        glossaryAppliedCount: Int = 0,
        isDemoData: Bool = false
    ) {
        self.mode = mode
        self.language = language
        self.tone = tone
        self.subject = subject
        self.body = body
        self.backTranslationBody = backTranslationBody
        self.factCheck = factCheck
        self.usedLiveAi = usedLiveAi
        self.glossaryAppliedCount = glossaryAppliedCount
        self.isDemoData = isDemoData
    }
}
