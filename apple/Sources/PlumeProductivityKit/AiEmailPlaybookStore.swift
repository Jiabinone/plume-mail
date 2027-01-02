import Foundation
import Observation
import PlumeModels

/// Observable local store managing built-in and custom Multi-Step AI Bilingual Email Playbooks,
/// persisted to `UserDefaults` (`plume.aiEmailPlaybooks.v1`) and isolated in memory during `--demo` mode.
@MainActor
@Observable
public final class AiEmailPlaybookStore {
    public static let shared = AiEmailPlaybookStore()
    public static let defaultsKey = "plume.aiEmailPlaybooks.v1"

    private let defaults: UserDefaults
    public private(set) var isDemoMode: Bool
    private var hasMutatedDemoState: Bool = false

    public private(set) var playbooks: [AiEmailPlaybook] {
        didSet {
            guard oldValue != playbooks else { return }
            if isDemoMode {
                hasMutatedDemoState = true
            } else {
                Self.savePlaybooks(playbooks, to: defaults)
            }
        }
    }

    public init(
        defaults: UserDefaults = .standard,
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo")
    ) {
        self.defaults = defaults
        self.isDemoMode = isDemoMode
        if isDemoMode {
            self.playbooks = Self.demoDefaultPlaybooks()
        } else {
            self.playbooks = Self.loadAndMergePlaybooks(from: defaults)
        }
    }

    /// Switches into in-memory `--demo` mode without mutating `UserDefaults`.
    public func configureDemoModeIfNeeded(isDemo: Bool) {
        guard isDemo else { return }
        if !isDemoMode {
            isDemoMode = true
            hasMutatedDemoState = false
            playbooks = Self.demoDefaultPlaybooks()
            hasMutatedDemoState = false
        } else if !hasMutatedDemoState && playbooks.isEmpty {
            playbooks = Self.demoDefaultPlaybooks()
            hasMutatedDemoState = false
        }
    }

    public var pinnedPlaybooks: [AiEmailPlaybook] {
        playbooks.filter(\.isPinned)
    }

    public var unpinnedPlaybooks: [AiEmailPlaybook] {
        playbooks.filter { !$0.isPinned }
    }

    /// Creates a new custom playbook or updates an existing playbook with strict bounds validation.
    @discardableResult
    public func savePlaybook(
        _ draft: AiEmailPlaybook,
        localeCode: String = "en"
    ) throws -> AiEmailPlaybook {
        let validated = try Self.validatePlaybook(draft, localeCode: localeCode)

        if let existingIdx = playbooks.firstIndex(where: { $0.id == validated.id }) {
            var updated = validated
            let previous = playbooks[existingIdx]
            updated.isBuiltIn = previous.isBuiltIn
            updated.updatedAtTs = Int64(Date().timeIntervalSince1970)
            playbooks[existingIdx] = updated
            return updated
        }

        if playbooks.count >= AiEmailPlaybookEngine.maxPlaybookCount {
            throw AiPlaybookStoreError.tooManyPlaybooks(AiEmailPlaybookEngine.maxPlaybookCount)
        }
        var inserted = validated
        inserted.isBuiltIn = false
        inserted.updatedAtTs = Int64(Date().timeIntervalSince1970)
        playbooks.insert(inserted, at: 0)
        return inserted
    }

    /// Duplicates an existing built-in or custom playbook into a freely editable custom copy.
    @discardableResult
    public func duplicatePlaybook(id: String, localeCode: String) -> AiEmailPlaybook? {
        guard playbooks.count < AiEmailPlaybookEngine.maxPlaybookCount,
              let source = playbooks.first(where: { $0.id == id })
        else {
            return nil
        }

        let isZh = AiEmailPlaybookL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let suffix = isZh ? "副本" : "Copy"
        let baseName = source.resolvedName(localeCode: localeCode)
        let copyName = String("\(baseName) (\(suffix))".prefix(AiEmailPlaybookEngine.maxNameChars))
        let copySteps = source.steps.map { step in
            AiEmailPlaybookStep(
                id: "step-\(UUID().uuidString.lowercased())",
                title: step.resolvedTitle(localeCode: localeCode),
                localizedTitleKey: nil,
                icon: step.icon,
                scenario: step.scenario,
                languageMode: step.languageMode,
                injectStoredGlossary: step.injectStoredGlossary,
                promptTemplate: step.resolvedPromptTemplate(localeCode: localeCode),
                localizedPromptKey: nil,
                isReplyDraftStep: step.isReplyDraftStep
            )
        }
        let copy = AiEmailPlaybook(
            id: "custom-pb-\(UUID().uuidString.lowercased())",
            name: copyName,
            localizedNameKey: nil,
            summary: source.resolvedSummary(localeCode: localeCode),
            localizedSummaryKey: nil,
            icon: source.icon,
            isBuiltIn: false,
            isPinned: false,
            steps: copySteps,
            updatedAtTs: Int64(Date().timeIntervalSince1970)
        )
        playbooks.insert(copy, at: 0)
        return copy
    }

    /// Deletes a custom playbook. Built-in playbooks are protected and return `false`.
    @discardableResult
    public func deleteCustomPlaybook(id: String) -> Bool {
        guard let idx = playbooks.firstIndex(where: { $0.id == id }),
              !playbooks[idx].isBuiltIn
        else {
            return false
        }
        playbooks.remove(at: idx)
        return true
    }

    public func togglePin(id: String) {
        guard let idx = playbooks.firstIndex(where: { $0.id == id }) else { return }
        playbooks[idx].isPinned.toggle()
        playbooks[idx].updatedAtTs = Int64(Date().timeIntervalSince1970)
    }

    /// Restores the 4 built-in playbooks to factory defaults while keeping all custom playbooks intact.
    public func resetBuiltIns() {
        let customOnly = playbooks.filter { !$0.isBuiltIn }
        playbooks = AiEmailPlaybookEngine.builtInPlaybooks() + customOnly
    }

    public func exportJSONData() throws -> Data {
        try AiEmailPlaybookEngine.exportJSON(playbooks: playbooks)
    }

    @discardableResult
    public func importPlaybooks(from data: Data, merging: Bool = true) throws -> AiPlaybookImportResult {
        let parsed = try AiEmailPlaybookEngine.importJSON(data: data)
        if !merging {
            let builtIns = AiEmailPlaybookEngine.builtInPlaybooks()
            let customs = parsed.playbooks.filter { !$0.isBuiltIn }
            let combined = builtIns + customs
            if combined.count > AiEmailPlaybookEngine.maxPlaybookCount {
                throw AiPlaybookStoreError.tooManyPlaybooks(AiEmailPlaybookEngine.maxPlaybookCount)
            }
            playbooks = combined
            return parsed
        }

        var updated = playbooks
        for imported in parsed.playbooks {
            if let existingIdx = updated.firstIndex(where: { $0.id == imported.id }) {
                updated[existingIdx] = imported
            } else {
                if updated.count >= AiEmailPlaybookEngine.maxPlaybookCount {
                    throw AiPlaybookStoreError.tooManyPlaybooks(AiEmailPlaybookEngine.maxPlaybookCount)
                }
                updated.append(imported)
            }
        }
        playbooks = updated
        return parsed
    }

    // MARK: - Demo & Persistence Helpers

    public static func demoDefaultPlaybooks() -> [AiEmailPlaybook] {
        var list = AiEmailPlaybookEngine.builtInPlaybooks()
        list.append(
            AiEmailPlaybook(
                id: "demo-custom-partner-brief",
                name: AiEmailPlaybookL10n.string("pb.demo_partner_brief.name", localeCode: "en"),
                localizedNameKey: "pb.demo_partner_brief.name",
                summary: AiEmailPlaybookL10n.string("pb.demo_partner_brief.summary", localeCode: "en"),
                localizedSummaryKey: "pb.demo_partner_brief.summary",
                icon: "handshake",
                isBuiltIn: false,
                isPinned: false,
                steps: [
                    AiEmailPlaybookStep(
                        id: "demo-partner-s1",
                        title: AiEmailPlaybookL10n.string("pb.demo_partner_brief.s1.title", localeCode: "en"),
                        localizedTitleKey: "pb.demo_partner_brief.s1.title",
                        icon: "character.book.closed",
                        scenario: .translation,
                        languageMode: .bilingual,
                        injectStoredGlossary: true,
                        promptTemplate: AiEmailPlaybookL10n.string("pb.demo_partner_brief.s1.prompt", localeCode: "en"),
                        localizedPromptKey: "pb.demo_partner_brief.s1.prompt",
                        isReplyDraftStep: false
                    ),
                    AiEmailPlaybookStep(
                        id: "demo-partner-s2",
                        title: AiEmailPlaybookL10n.string("pb.demo_partner_brief.s2.title", localeCode: "en"),
                        localizedTitleKey: "pb.demo_partner_brief.s2.title",
                        icon: "square.and.pencil",
                        scenario: .compose,
                        languageMode: .matchSender,
                        injectStoredGlossary: true,
                        promptTemplate: AiEmailPlaybookL10n.string("pb.demo_partner_brief.s2.prompt", localeCode: "en"),
                        localizedPromptKey: "pb.demo_partner_brief.s2.prompt",
                        isReplyDraftStep: true
                    ),
                ],
                updatedAtTs: 1_700_000_050
            )
        )
        return list
    }

    private static func validatePlaybook(
        _ draft: AiEmailPlaybook,
        localeCode: String
    ) throws -> AiEmailPlaybook {
        let cleanName = String(
            AiEmailPlaybookEngine.sanitizeControlCharacters(draft.name, preserveNewlines: false)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(AiEmailPlaybookEngine.maxNameChars)
        )
        guard !cleanName.isEmpty else {
            throw AiPlaybookStoreError.emptyName
        }

        let cleanSummary = String(
            AiEmailPlaybookEngine.sanitizeControlCharacters(draft.summary, preserveNewlines: false)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(AiEmailPlaybookEngine.maxSummaryChars)
        )

        guard !draft.steps.isEmpty else {
            throw AiPlaybookStoreError.emptySteps
        }
        if draft.steps.count > AiEmailPlaybookEngine.maxStepsPerPlaybook {
            throw AiPlaybookStoreError.tooManySteps(AiEmailPlaybookEngine.maxStepsPerPlaybook)
        }

        var validatedSteps: [AiEmailPlaybookStep] = []
        for (idx, step) in draft.steps.enumerated() {
            let cleanTitle = String(
                AiEmailPlaybookEngine.sanitizeControlCharacters(step.title, preserveNewlines: false)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .prefix(AiEmailPlaybookEngine.maxStepTitleChars)
            )
            guard !cleanTitle.isEmpty else {
                throw AiPlaybookStoreError.emptyStepTitle(idx + 1)
            }
            let cleanPrompt = String(
                AiEmailPlaybookEngine.sanitizeControlCharacters(step.promptTemplate, preserveNewlines: true)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .prefix(AiEmailPlaybookEngine.maxPromptChars)
            )
            guard !cleanPrompt.isEmpty else {
                throw AiPlaybookStoreError.emptyStepPrompt(idx + 1)
            }
            var copy = step
            if let tKey = copy.localizedTitleKey,
               cleanTitle != AiEmailPlaybookL10n.string(tKey, localeCode: localeCode) {
                copy.localizedTitleKey = nil
            }
            if let pKey = copy.localizedPromptKey,
               cleanPrompt != AiEmailPlaybookL10n.string(pKey, localeCode: localeCode) {
                copy.localizedPromptKey = nil
            }
            copy.title = cleanTitle
            copy.promptTemplate = cleanPrompt
            let cleanStepIcon = AiEmailPlaybookEngine.sanitizeControlCharacters(step.icon, preserveNewlines: false)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            copy.icon = cleanStepIcon.isEmpty ? "sparkles" : String(cleanStepIcon.prefix(48))
            validatedSteps.append(copy)
        }

        var copy = draft
        if let nKey = copy.localizedNameKey,
           cleanName != AiEmailPlaybookL10n.string(nKey, localeCode: localeCode) {
            copy.localizedNameKey = nil
        }
        if let sKey = copy.localizedSummaryKey,
           cleanSummary != AiEmailPlaybookL10n.string(sKey, localeCode: localeCode) {
            copy.localizedSummaryKey = nil
        }
        copy.name = cleanName
        copy.summary = cleanSummary
        let rawIcon = AiEmailPlaybookEngine.sanitizeControlCharacters(draft.icon, preserveNewlines: false)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        copy.icon = rawIcon.isEmpty ? "flowchart" : String(rawIcon.prefix(48))
        copy.steps = validatedSteps
        return copy
    }

    private static func loadAndMergePlaybooks(from defaults: UserDefaults) -> [AiEmailPlaybook] {
        let builtIns = AiEmailPlaybookEngine.builtInPlaybooks()
        guard let data = defaults.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([AiEmailPlaybook].self, from: data),
              !decoded.isEmpty
        else {
            return builtIns
        }

        let existingIds = Set(decoded.map(\.id))
        let missingBuiltIns = builtIns.filter { !existingIds.contains($0.id) }
        return decoded + missingBuiltIns
    }

    private static func savePlaybooks(_ playbooks: [AiEmailPlaybook], to defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(playbooks) else { return }
        defaults.set(data, forKey: defaultsKey)
    }
}
