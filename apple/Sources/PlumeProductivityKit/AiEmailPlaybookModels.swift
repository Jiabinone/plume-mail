import Foundation
import PlumeModels

/// Output language strategy for an individual step in an AI Email Playbook chain.
public enum AiPlaybookLanguageMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case followUi = "follow_ui"
    case matchSender = "match_sender"
    case bilingual = "bilingual"
    case english = "english"
    case chinese = "chinese"
    case japanese = "japanese"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .followUi: "macwindow"
        case .matchSender: "person.wave.2"
        case .bilingual: "character.book.closed"
        case .english: "a.square"
        case .chinese: "character.zh"
        case .japanese: "character.ja"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiEmailPlaybookL10n.string("lang_mode.\(rawValue)", localeCode: localeCode)
    }

    /// Resolves the `output_language` hint passed to `ai.complete_text_stream`.
    /// Returns `nil` for `.bilingual` because the system instruction explicitly mandates side-by-side bilingual output.
    public func resolvedAiLanguageCode(uiLocaleCode: String, senderLanguageCode: String) -> String? {
        switch self {
        case .followUi:
            return TranslationTargetLanguage.from(code: uiLocaleCode).aiLanguageCode
        case .matchSender:
            return TranslationTargetLanguage.from(code: senderLanguageCode).aiLanguageCode
        case .bilingual:
            return nil
        case .english:
            return "en"
        case .chinese:
            return "zh-CN"
        case .japanese:
            return "ja"
        }
    }
}

/// Supported interpolation placeholders that can be inserted into any playbook step prompt.
public enum AiPlaybookVariable: String, CaseIterable, Identifiable, Sendable {
    case subject = "subject"
    case sender = "sender"
    case body = "body"
    case threadContext = "thread_context"
    case prevOutput = "prev_output"
    case step1Output = "step_1_output"
    case step2Output = "step_2_output"
    case step3Output = "step_3_output"
    case uiLanguage = "ui_language"
    case senderLanguage = "sender_language"

    public var id: String { rawValue }

    public var token: String { "{{\(rawValue)}}" }

    public func localizedLabel(localeCode: String) -> String {
        AiEmailPlaybookL10n.string("var.\(rawValue)", localeCode: localeCode)
    }
}

/// A single step inside a multi-step AI bilingual email playbook chain.
public struct AiEmailPlaybookStep: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var localizedTitleKey: String?
    public var icon: String
    public var scenario: AiStreamingScenarioOption
    public var languageMode: AiPlaybookLanguageMode
    public var injectStoredGlossary: Bool
    public var promptTemplate: String
    public var localizedPromptKey: String?
    public var isReplyDraftStep: Bool

    public init(
        id: String = "step-\(UUID().uuidString.lowercased())",
        title: String,
        localizedTitleKey: String? = nil,
        icon: String = "sparkles",
        scenario: AiStreamingScenarioOption = .analysis,
        languageMode: AiPlaybookLanguageMode = .followUi,
        injectStoredGlossary: Bool = true,
        promptTemplate: String,
        localizedPromptKey: String? = nil,
        isReplyDraftStep: Bool = false
    ) {
        self.id = id
        self.title = title
        self.localizedTitleKey = localizedTitleKey
        self.icon = icon
        self.scenario = scenario
        self.languageMode = languageMode
        self.injectStoredGlossary = injectStoredGlossary
        self.promptTemplate = promptTemplate
        self.localizedPromptKey = localizedPromptKey
        self.isReplyDraftStep = isReplyDraftStep
    }

    public func resolvedTitle(localeCode: String) -> String {
        if let key = localizedTitleKey {
            return AiEmailPlaybookL10n.string(key, localeCode: localeCode)
        }
        return title
    }

    public func resolvedPromptTemplate(localeCode: String) -> String {
        if let key = localizedPromptKey {
            return AiEmailPlaybookL10n.string(key, localeCode: localeCode)
        }
        return promptTemplate
    }
}

/// A reusable, ordered 1–4 step AI bilingual email workflow playbook.
public struct AiEmailPlaybook: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var localizedNameKey: String?
    public var summary: String
    public var localizedSummaryKey: String?
    public var icon: String
    public var isBuiltIn: Bool
    public var isPinned: Bool
    public var steps: [AiEmailPlaybookStep]
    public var updatedAtTs: Int64

    public init(
        id: String = "custom-pb-\(UUID().uuidString.lowercased())",
        name: String,
        localizedNameKey: String? = nil,
        summary: String = "",
        localizedSummaryKey: String? = nil,
        icon: String = "flowchart",
        isBuiltIn: Bool = false,
        isPinned: Bool = false,
        steps: [AiEmailPlaybookStep],
        updatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.name = name
        self.localizedNameKey = localizedNameKey
        self.summary = summary
        self.localizedSummaryKey = localizedSummaryKey
        self.icon = icon
        self.isBuiltIn = isBuiltIn
        self.isPinned = isPinned
        self.steps = steps
        self.updatedAtTs = updatedAtTs
    }

    public func resolvedName(localeCode: String) -> String {
        if let key = localizedNameKey {
            return AiEmailPlaybookL10n.string(key, localeCode: localeCode)
        }
        return name
    }

    public func resolvedSummary(localeCode: String) -> String {
        if let key = localizedSummaryKey {
            return AiEmailPlaybookL10n.string(key, localeCode: localeCode)
        }
        return summary
    }
}

/// Normalized email and thread context fed into every step of a playbook run.
public struct AiPlaybookEmailContext: Equatable, Sendable {
    public var messageId: String
    public var subject: String
    public var senderName: String
    public var senderAddress: String
    public var body: String
    public var threadDigest: String
    public var detectedSenderLanguageCode: String
    public var isSampleDemoContext: Bool

    public init(
        messageId: String,
        subject: String,
        senderName: String,
        senderAddress: String,
        body: String,
        threadDigest: String,
        detectedSenderLanguageCode: String,
        isSampleDemoContext: Bool = false
    ) {
        self.messageId = messageId
        self.subject = subject
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.body = body
        self.threadDigest = threadDigest
        self.detectedSenderLanguageCode = detectedSenderLanguageCode
        self.isSampleDemoContext = isSampleDemoContext
    }

    public var senderDisplayLine: String {
        let trimmedName = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAddress = senderAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty && !trimmedAddress.isEmpty && trimmedName.lowercased() != trimmedAddress.lowercased() {
            return "\(trimmedName) <\(trimmedAddress)>"
        }
        if !trimmedName.isEmpty { return trimmedName }
        return trimmedAddress
    }
}

/// Lifecycle state for a single playbook step execution.
public enum AiPlaybookStepRunStatus: Equatable, Sendable {
    case idle
    case queued
    case running
    case completed
    case failed(String)
    case canceled

    public var isRunning: Bool {
        if case .running = self { return true }
        return false
    }

    public var isCompleted: Bool {
        if case .completed = self { return true }
        return false
    }

    public var errorText: String? {
        if case .failed(let msg) = self { return msg }
        return nil
    }
}

/// Live streaming & human-in-the-loop state for one step in a playbook execution session.
public struct AiPlaybookStepRunState: Identifiable, Equatable, Sendable {
    public var id: String { stepId }
    public var stepId: String
    public var status: AiPlaybookStepRunStatus
    public var outputText: String
    public var reasoningText: String
    public var isReasoningActive: Bool
    public var ttftMs: Int?
    public var elapsedMs: Int
    public var charsPerSecond: Double
    public var glossaryInjectedCount: Int
    public var isEditedByUser: Bool

    public init(
        stepId: String,
        status: AiPlaybookStepRunStatus = .idle,
        outputText: String = "",
        reasoningText: String = "",
        isReasoningActive: Bool = false,
        ttftMs: Int? = nil,
        elapsedMs: Int = 0,
        charsPerSecond: Double = 0,
        glossaryInjectedCount: Int = 0,
        isEditedByUser: Bool = false
    ) {
        self.stepId = stepId
        self.status = status
        self.outputText = outputText
        self.reasoningText = reasoningText
        self.isReasoningActive = isReasoningActive
        self.ttftMs = ttftMs
        self.elapsedMs = elapsedMs
        self.charsPerSecond = charsPerSecond
        self.glossaryInjectedCount = glossaryInjectedCount
        self.isEditedByUser = isEditedByUser
    }

    public var hasOutput: Bool {
        !outputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var hasReasoning: Bool {
        !reasoningText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Versioned JSON envelope for exporting and importing playbooks.
public struct AiPlaybookExportPayload: Codable, Sendable, Equatable {
    public var schemaVersion: Int
    public var exportedAtTs: Int64
    public var playbooks: [AiEmailPlaybook]

    public init(
        schemaVersion: Int,
        exportedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        playbooks: [AiEmailPlaybook]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAtTs = exportedAtTs
        self.playbooks = playbooks
    }
}

/// Result summary produced when importing playbooks from JSON.
public struct AiPlaybookImportResult: Equatable, Sendable {
    public var importedCount: Int
    public var skippedCount: Int
    public var playbooks: [AiEmailPlaybook]

    public init(importedCount: Int, skippedCount: Int, playbooks: [AiEmailPlaybook]) {
        self.importedCount = importedCount
        self.skippedCount = skippedCount
        self.playbooks = playbooks
    }
}

/// Validation and persistence error domain for `AiEmailPlaybookStore`.
public enum AiPlaybookStoreError: LocalizedError, Equatable, Sendable {
    case emptyName
    case emptySteps
    case tooManySteps(Int)
    case emptyStepTitle(Int)
    case emptyStepPrompt(Int)
    case tooManyPlaybooks(Int)
    case payloadTooLarge
    case invalidJson
    case unsupportedSchema(Int)
    case noValidPlaybooks

    public func localizedDescription(localeCode: String) -> String {
        switch self {
        case .emptyName:
            return AiEmailPlaybookL10n.string("error.empty_name", localeCode: localeCode)
        case .emptySteps:
            return AiEmailPlaybookL10n.string("error.empty_steps", localeCode: localeCode)
        case .tooManySteps(let maxCount):
            return AiEmailPlaybookL10n.format("error.too_many_steps", localeCode: localeCode, Int64(maxCount))
        case .emptyStepTitle(let idx):
            return AiEmailPlaybookL10n.format("error.empty_step_title", localeCode: localeCode, Int64(idx))
        case .emptyStepPrompt(let idx):
            return AiEmailPlaybookL10n.format("error.empty_step_prompt", localeCode: localeCode, Int64(idx))
        case .tooManyPlaybooks(let maxCount):
            return AiEmailPlaybookL10n.format("error.too_many_playbooks", localeCode: localeCode, Int64(maxCount))
        case .payloadTooLarge:
            return AiEmailPlaybookL10n.string("error.payload_too_large", localeCode: localeCode)
        case .invalidJson:
            return AiEmailPlaybookL10n.string("error.invalid_json", localeCode: localeCode)
        case .unsupportedSchema(let version):
            return AiEmailPlaybookL10n.format("error.unsupported_schema", localeCode: localeCode, Int64(version))
        case .noValidPlaybooks:
            return AiEmailPlaybookL10n.string("error.no_valid_playbooks", localeCode: localeCode)
        }
    }

    public var errorDescription: String? {
        localizedDescription(localeCode: "en")
    }
}
