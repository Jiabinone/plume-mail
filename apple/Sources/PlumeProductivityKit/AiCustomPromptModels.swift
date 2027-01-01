import Foundation
import PlumeModels

/// Logical grouping for reusable AI email prompt templates.
public enum AiPromptCategory: String, Codable, Sendable, CaseIterable, Identifiable {
    case reply
    case extract
    case review
    case rewrite
    case custom

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .reply: "arrowshape.turn.up.left"
        case .extract: "tray.and.arrow.down"
        case .review: "checkmark.shield"
        case .rewrite: "wand.and.stars"
        case .custom: "slider.horizontal.3"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiCustomPromptsL10n.string("category.\(rawValue)", localeCode: localeCode)
    }
}

/// Execution mode for a prompt template when triggered from the email reader.
public enum AiPromptActionMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case draftReply = "draft_reply"
    case copyPrompt = "copy_prompt"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .draftReply: "square.and.pencil"
        case .copyPrompt: "doc.on.doc"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiCustomPromptsL10n.string("mode.\(rawValue)", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        AiCustomPromptsL10n.string("mode.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Supported template interpolation placeholders.
public enum AiPromptPlaceholder: String, CaseIterable, Identifiable, Sendable {
    case sender = "sender"
    case subject = "subject"
    case date = "date"
    case outputLanguage = "output_language"
    case snippet = "snippet"

    public var id: String { rawValue }

    public var token: String { "{{\(rawValue)}}" }

    public func localizedTitle(localeCode: String) -> String {
        AiCustomPromptsL10n.string("placeholder.\(rawValue)", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        AiCustomPromptsL10n.string("placeholder.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Reusable prompt template stored locally in `AiCustomPromptStore`.
public struct AiCustomPromptTemplate: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var name: String
    public var localizedNameKey: String?
    public var icon: String
    public var category: AiPromptCategory
    public var mode: AiPromptActionMode
    public var instructionTemplate: String
    public var localizedInstructionKey: String?
    public var isBuiltIn: Bool
    public var isPinned: Bool
    public var usageCount: Int
    public var updatedAtTs: Int64

    public init(
        id: String = UUID().uuidString,
        name: String,
        localizedNameKey: String? = nil,
        icon: String = "sparkles",
        category: AiPromptCategory = .custom,
        mode: AiPromptActionMode = .draftReply,
        instructionTemplate: String,
        localizedInstructionKey: String? = nil,
        isBuiltIn: Bool = false,
        isPinned: Bool = false,
        usageCount: Int = 0,
        updatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.name = name
        self.localizedNameKey = localizedNameKey
        self.icon = icon
        self.category = category
        self.mode = mode
        self.instructionTemplate = instructionTemplate
        self.localizedInstructionKey = localizedInstructionKey
        self.isBuiltIn = isBuiltIn
        self.isPinned = isPinned
        self.usageCount = usageCount
        self.updatedAtTs = updatedAtTs
    }

    /// Resolves template name dynamically for the active locale when a localization key is present.
    public func resolvedName(localeCode: String) -> String {
        if let key = localizedNameKey, !key.isEmpty {
            let localized = AiCustomPromptsL10n.string(key, localeCode: localeCode)
            if localized != key {
                return localized
            }
        }
        return name
    }

    /// Resolves instruction template dynamically for the active locale when a localization key is present.
    public func resolvedInstruction(localeCode: String) -> String {
        if let key = localizedInstructionKey, !key.isEmpty {
            let localized = AiCustomPromptsL10n.string(key, localeCode: localeCode)
            if localized != key {
                return localized
            }
        }
        return instructionTemplate
    }
}

/// Concrete email metadata and body context used for template variable interpolation.
public struct AiPromptRenderContext: Sendable, Equatable {
    public var sender: String
    public var subject: String
    public var dateText: String
    public var outputLanguage: String
    public var bodyText: String

    public init(
        sender: String,
        subject: String,
        dateText: String,
        outputLanguage: String,
        bodyText: String
    ) {
        self.sender = sender
        self.subject = subject
        self.dateText = dateText
        self.outputLanguage = outputLanguage
        self.bodyText = bodyText
    }

    public init(detail: MessageDetail, outputLanguage: String, localeCode: String) {
        let fromName = detail.summary.from.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let fromAddr = detail.summary.from.address.trimmingCharacters(in: .whitespacesAndNewlines)
        let formattedSender: String
        if !fromName.isEmpty && !fromAddr.isEmpty && fromName.caseInsensitiveCompare(fromAddr) != .orderedSame {
            formattedSender = "\(fromName) <\(fromAddr)>"
        } else if !fromName.isEmpty {
            formattedSender = fromName
        } else {
            formattedSender = fromAddr
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: AiCustomPromptsL10n.resolvedLocaleCode(from: localeCode))
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let formattedDate = detail.summary.dateTs > 0 ? formatter.string(from: detail.summary.date) : ""

        let rawBody = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedBody = rawBody.isEmpty ? detail.summary.snippet : detail.textBody

        self.sender = formattedSender
        self.subject = detail.summary.subject
        self.dateText = formattedDate
        self.outputLanguage = AiCustomPromptEngine.resolvedOutputLanguageLabel(
            rawSetting: outputLanguage,
            localeCode: localeCode
        )
        self.bodyText = resolvedBody
    }
}

/// Versioned JSON container for importing and exporting prompt libraries.
public struct AiPromptLibraryExportDocument: Codable, Sendable, Equatable {
    public static let currentSchemaVersion: Int = 1

    public var schemaVersion: Int
    public var exportedAtTs: Int64
    public var templates: [AiCustomPromptTemplate]

    public init(
        schemaVersion: Int = AiPromptLibraryExportDocument.currentSchemaVersion,
        exportedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        templates: [AiCustomPromptTemplate]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAtTs = exportedAtTs
        self.templates = templates
    }
}

/// Result summary for a validated prompt library JSON import.
public struct AiPromptImportResult: Sendable, Equatable {
    public var templates: [AiCustomPromptTemplate]
    public var skippedCount: Int

    public init(templates: [AiCustomPromptTemplate], skippedCount: Int) {
        self.templates = templates
        self.skippedCount = skippedCount
    }
}

/// Validation and serialization errors for prompt template editing and JSON import.
public enum AiPromptLibraryError: Error, LocalizedError, Equatable, Sendable {
    case emptyName
    case emptyInstruction
    case payloadTooLarge
    case invalidJSON
    case unsupportedSchemaVersion(Int)
    case tooManyTemplates(Int)
    case noValidTemplates

    public func localizedMessage(localeCode: String) -> String {
        switch self {
        case .emptyName:
            AiCustomPromptsL10n.string("error.empty_name", localeCode: localeCode)
        case .emptyInstruction:
            AiCustomPromptsL10n.string("error.empty_instruction", localeCode: localeCode)
        case .payloadTooLarge:
            AiCustomPromptsL10n.string("error.payload_too_large", localeCode: localeCode)
        case .invalidJSON:
            AiCustomPromptsL10n.string("error.invalid_json", localeCode: localeCode)
        case .unsupportedSchemaVersion(let version):
            AiCustomPromptsL10n.format("error.unsupported_schema", localeCode: localeCode, Int64(version))
        case .tooManyTemplates:
            AiCustomPromptsL10n.string("error.too_many_templates", localeCode: localeCode)
        case .noValidTemplates:
            AiCustomPromptsL10n.string("error.no_valid_templates", localeCode: localeCode)
        }
    }

    public var errorDescription: String? {
        localizedMessage(localeCode: "en")
    }
}
