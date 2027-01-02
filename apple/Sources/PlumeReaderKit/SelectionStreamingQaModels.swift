import Foundation
import PlumeModels

/// Contextual quick-ask preset chips for the Reader Selection Streaming Q&A Studio.
public enum SelectionQuickAskPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case riskAndObligations = "risk_obligations"
    case compareRegisters = "compare_registers"
    case howToReply = "how_to_reply"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .riskAndObligations: "exclamationmark.shield"
        case .compareRegisters: "text.book.closed"
        case .howToReply: "arrowshape.turn.up.left"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SelectionStreamingQaL10n.string("qa_studio.qa.preset.\(rawValue)", localeCode: localeCode)
    }

    public func localizedQuestion(localeCode: String) -> String {
        SelectionStreamingQaL10n.string("qa_studio.qa.preset.\(rawValue).q", localeCode: localeCode)
    }
}

/// Supported domain tags for quick-locking a selected term into SQLite (`ai.glossary_upsert`).
public enum SelectionGlossaryDomain: String, Codable, Sendable, CaseIterable, Identifiable {
    case general
    case engineering
    case business
    case legal
    case product

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        SelectionStreamingQaL10n.string("qa_studio.glossary.domain.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String) -> SelectionGlossaryDomain {
        SelectionGlossaryDomain(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            ?? .general
    }
}

/// Editable draft for instant glossary-locking from a selected email excerpt.
public struct SelectionGlossaryDraft: Equatable, Sendable {
    public var sourceTerm: String
    public var targetTerm: String
    public var preserveOriginal: Bool
    public var domain: String
    public var note: String

    public init(
        sourceTerm: String,
        targetTerm: String = "",
        preserveOriginal: Bool = false,
        domain: String = SelectionGlossaryDomain.general.rawValue,
        note: String = ""
    ) {
        self.sourceTerm = sourceTerm
        self.targetTerm = targetTerm
        self.preserveOriginal = preserveOriginal
        self.domain = domain
        self.note = note
    }

    public var domainOption: SelectionGlossaryDomain {
        get { SelectionGlossaryDomain.from(raw: domain) }
        set { domain = newValue.rawValue }
    }

    public var trimmedSource: String {
        sourceTerm.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var trimmedTarget: String {
        targetTerm.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var trimmedNote: String {
        note.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var canSave: Bool {
        guard !trimmedSource.isEmpty else { return false }
        return preserveOriginal || !trimmedTarget.isEmpty
    }
}

/// Completed Q&A exchange retained within the current selection session.
public struct SelectionQaHistoryItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let question: String
    public let answer: String
    public let reasoning: String
    public let isDemo: Bool

    public init(
        id: UUID = UUID(),
        question: String,
        answer: String,
        reasoning: String = "",
        isDemo: Bool = false
    ) {
        self.id = id
        self.question = question
        self.answer = answer
        self.reasoning = reasoning
        self.isDemo = isDemo
    }
}
