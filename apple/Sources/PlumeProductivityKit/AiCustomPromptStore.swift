import Foundation
import PlumeModels
import Observation

/// Observable local store managing custom and built-in AI email prompt templates,
/// persisted to `UserDefaults` and strictly isolated in memory during `--demo` mode.
@MainActor
@Observable
public final class AiCustomPromptStore {
    public static let shared = AiCustomPromptStore()
    public static let defaultsKey = "plume.ai.customPrompts.v1"

    private let defaults: UserDefaults
    public private(set) var isDemoMode: Bool
    private var hasMutatedDemoState: Bool = false

    public private(set) var templates: [AiCustomPromptTemplate] {
        didSet {
            guard oldValue != templates else { return }
            if isDemoMode {
                hasMutatedDemoState = true
            } else {
                Self.saveTemplates(templates, to: defaults)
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
            self.templates = Self.demoDefaultTemplates()
        } else {
            self.templates = Self.loadTemplates(from: defaults)
        }
    }

    /// Switches into in-memory `--demo` mode without reading or mutating `UserDefaults`.
    public func configureDemoModeIfNeeded(isDemo: Bool) {
        guard isDemo else { return }
        if !isDemoMode {
            isDemoMode = true
            hasMutatedDemoState = false
            templates = Self.demoDefaultTemplates()
            hasMutatedDemoState = false
        } else if !hasMutatedDemoState && templates.isEmpty {
            templates = Self.demoDefaultTemplates()
            hasMutatedDemoState = false
        }
    }

    public func pinnedTemplates(localeCode: String) -> [AiCustomPromptTemplate] {
        AiCustomPromptEngine.filter(
            templates: templates,
            category: nil,
            query: "",
            pinnedOnly: true,
            localeCode: localeCode
        )
    }

    @discardableResult
    public func addCustomTemplate(
        name: String,
        category: AiPromptCategory,
        mode: AiPromptActionMode,
        icon: String = "sparkles",
        instructionTemplate: String,
        isPinned: Bool = false
    ) throws -> AiCustomPromptTemplate {
        let (cleanName, cleanInstruction, cleanIcon) = try Self.validateFields(
            name: name,
            instructionTemplate: instructionTemplate,
            icon: icon
        )
        if templates.count >= AiCustomPromptEngine.maxTemplateCount {
            throw AiPromptLibraryError.tooManyTemplates(templates.count + 1)
        }
        let created = AiCustomPromptTemplate(
            id: "custom-\(UUID().uuidString.lowercased())",
            name: cleanName,
            localizedNameKey: nil,
            icon: cleanIcon,
            category: category,
            mode: mode,
            instructionTemplate: cleanInstruction,
            localizedInstructionKey: nil,
            isBuiltIn: false,
            isPinned: isPinned,
            usageCount: 0,
            updatedAtTs: Int64(Date().timeIntervalSince1970)
        )
        templates.insert(created, at: 0)
        return created
    }

    @discardableResult
    public func updateTemplate(
        id: String,
        name: String,
        category: AiPromptCategory,
        mode: AiPromptActionMode,
        icon: String,
        instructionTemplate: String,
        isPinned: Bool,
        localeCode: String = "en"
    ) throws -> AiCustomPromptTemplate? {
        guard let idx = templates.firstIndex(where: { $0.id == id }) else {
            return nil
        }
        let (cleanName, cleanInstruction, cleanIcon) = try Self.validateFields(
            name: name,
            instructionTemplate: instructionTemplate,
            icon: icon
        )
        var item = templates[idx]
        if let nameKey = item.localizedNameKey,
           cleanName != AiCustomPromptsL10n.string(nameKey, localeCode: localeCode)
        {
            item.localizedNameKey = nil
        }
        if let instKey = item.localizedInstructionKey,
           cleanInstruction != AiCustomPromptsL10n.string(instKey, localeCode: localeCode)
        {
            item.localizedInstructionKey = nil
        }
        item.name = cleanName
        item.category = category
        item.mode = mode
        item.icon = cleanIcon
        item.instructionTemplate = cleanInstruction
        item.isPinned = isPinned
        item.updatedAtTs = Int64(Date().timeIntervalSince1970)
        templates[idx] = item
        return item
    }

    @discardableResult
    public func duplicateTemplate(id: String, localeCode: String) -> AiCustomPromptTemplate? {
        guard templates.count < AiCustomPromptEngine.maxTemplateCount,
              let source = templates.first(where: { $0.id == id })
        else {
            return nil
        }
        let suffix = AiCustomPromptsL10n.string("fallback.copy_suffix", localeCode: localeCode)
        let baseName = source.resolvedName(localeCode: localeCode)
        let copyName = String("\(baseName) (\(suffix))".prefix(AiCustomPromptEngine.maxNameChars))
        let copy = AiCustomPromptTemplate(
            id: "custom-\(UUID().uuidString.lowercased())",
            name: copyName,
            localizedNameKey: nil,
            icon: source.icon,
            category: source.category == .custom ? .custom : source.category,
            mode: source.mode,
            instructionTemplate: source.resolvedInstruction(localeCode: localeCode),
            localizedInstructionKey: nil,
            isBuiltIn: false,
            isPinned: false,
            usageCount: 0,
            updatedAtTs: Int64(Date().timeIntervalSince1970)
        )
        templates.insert(copy, at: 0)
        return copy
    }

    /// Deletes a custom template. Built-in starter templates are protected and return `false`.
    @discardableResult
    public func deleteCustomTemplate(id: String) -> Bool {
        guard let idx = templates.firstIndex(where: { $0.id == id }),
              !templates[idx].isBuiltIn
        else {
            return false
        }
        templates.remove(at: idx)
        return true
    }

    public func togglePin(id: String) {
        guard let idx = templates.firstIndex(where: { $0.id == id }) else { return }
        templates[idx].isPinned.toggle()
        templates[idx].updatedAtTs = Int64(Date().timeIntervalSince1970)
    }

    public func recordUsage(id: String) {
        guard let idx = templates.firstIndex(where: { $0.id == id }) else { return }
        templates[idx].usageCount += 1
        templates[idx].updatedAtTs = Int64(Date().timeIntervalSince1970)
    }

    /// Restores all 6 built-in starter templates cleanly while preserving custom templates.
    public func restoreBuiltIns() {
        let customs = templates.filter { !$0.isBuiltIn }
        let usageByBuiltInId = Dictionary(
            uniqueKeysWithValues: templates.filter(\.isBuiltIn).map { ($0.id, $0.usageCount) }
        )
        let restoredBuiltIns = AiCustomPromptEngine.builtInTemplates().map { builtin in
            var copy = builtin
            copy.usageCount = usageByBuiltInId[builtin.id] ?? 0
            return copy
        }
        templates = restoredBuiltIns + customs
    }

    @discardableResult
    public func importTemplates(from data: Data, merging: Bool = true) throws -> AiPromptImportResult {
        let parsed = try AiCustomPromptEngine.importJSON(data: data)
        if !merging {
            let existingBuiltIns = AiCustomPromptEngine.builtInTemplates()
            let customOnly = parsed.templates.filter { !$0.isBuiltIn }
            let combined = existingBuiltIns + customOnly
            if combined.count > AiCustomPromptEngine.maxTemplateCount {
                throw AiPromptLibraryError.tooManyTemplates(combined.count)
            }
            templates = combined
            return parsed
        }

        var updated = templates
        for imported in parsed.templates {
            if let existingIdx = updated.firstIndex(where: { $0.id == imported.id }) {
                updated[existingIdx] = imported
            } else {
                if updated.count >= AiCustomPromptEngine.maxTemplateCount {
                    throw AiPromptLibraryError.tooManyTemplates(updated.count + 1)
                }
                updated.append(imported)
            }
        }
        templates = updated
        return parsed
    }

    public func exportJSONData() throws -> Data {
        try AiCustomPromptEngine.exportJSON(templates: templates)
    }

    // MARK: - Demo & Persistence

    public static func demoDefaultTemplates() -> [AiCustomPromptTemplate] {
        var base = AiCustomPromptEngine.builtInTemplates()
        base.append(
            AiCustomPromptTemplate(
                id: "demo-custom-weekly-digest",
                name: AiCustomPromptsL10n.string("demo.custom.weekly_digest.name", localeCode: "en"),
                localizedNameKey: "demo.custom.weekly_digest.name",
                icon: "text.quote",
                category: .custom,
                mode: .copyPrompt,
                instructionTemplate: AiCustomPromptsL10n.string("demo.custom.weekly_digest.instruction", localeCode: "en"),
                localizedInstructionKey: "demo.custom.weekly_digest.instruction",
                isBuiltIn: false,
                isPinned: false,
                usageCount: 2,
                updatedAtTs: 1_700_000_100
            )
        )
        return base
    }

    private static func validateFields(
        name: String,
        instructionTemplate: String,
        icon: String
    ) throws -> (name: String, instruction: String, icon: String) {
        let cleanName = String(
            AiCustomPromptEngine.sanitizeControlCharacters(name, preserveNewlines: false)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(AiCustomPromptEngine.maxNameChars)
        )
        guard !cleanName.isEmpty else {
            throw AiPromptLibraryError.emptyName
        }

        let cleanInstruction = String(
            AiCustomPromptEngine.sanitizeControlCharacters(instructionTemplate, preserveNewlines: true)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(AiCustomPromptEngine.maxInstructionChars)
        )
        guard !cleanInstruction.isEmpty else {
            throw AiPromptLibraryError.emptyInstruction
        }

        let rawIcon = AiCustomPromptEngine.sanitizeControlCharacters(icon, preserveNewlines: false)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanIcon = rawIcon.isEmpty ? "sparkles" : String(rawIcon.prefix(48))
        return (cleanName, cleanInstruction, cleanIcon)
    }

    private static func loadTemplates(from defaults: UserDefaults) -> [AiCustomPromptTemplate] {
        guard let data = defaults.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([AiCustomPromptTemplate].self, from: data),
              !decoded.isEmpty
        else {
            return AiCustomPromptEngine.builtInTemplates()
        }
        return decoded
    }

    private static func saveTemplates(_ templates: [AiCustomPromptTemplate], to defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(templates) else { return }
        defaults.set(data, forKey: defaultsKey)
    }
}
