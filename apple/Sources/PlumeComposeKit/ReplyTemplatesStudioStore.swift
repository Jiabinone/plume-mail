import Foundation
import PlumeModels
import Observation

/// Observable local sidecar store for Reply Templates Studio extended metadata
/// (categories, favorites, custom tags) with atomic JSON persistence and strict `--demo` isolation.
@MainActor
@Observable
public final class ReplyTemplatesStudioStore {
    public static let shared = ReplyTemplatesStudioStore()

    private struct PersistedPayload: Codable {
        var version: Int = 1
        var items: [ReplyTemplateMetadata]
    }

    public let storageURL: URL
    public private(set) var isDemoMode: Bool
    private let explicitStorageURL: Bool
    private var hasMutatedDemoState: Bool = false

    public private(set) var metadataById: [String: ReplyTemplateMetadata] = [:]

    /// In `--demo` mode, holds local fallback edits/additions when daemon RPC is unavailable,
    /// and hides deleted synthetic demo templates without touching production storage.
    public private(set) var demoOverlayTemplates: [ReplyTemplate] = []
    public private(set) var dismissedDemoIds: Set<String> = []

    public static func defaultStorageURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isDemoMode: Bool = false,
        commandLineArguments: [String] = CommandLine.arguments
    ) -> URL {
        let effectiveDemo = isDemoMode || commandLineArguments.contains("--demo")
        let filename = effectiveDemo ? "reply-templates-studio-demo.json" : "reply-templates-studio.json"

        if let rawHome = environment["PLUME_HOME"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawHome.isEmpty {
            return URL(fileURLWithPath: rawHome, isDirectory: true)
                .appendingPathComponent(filename)
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("PlumeMail", isDirectory: true)
            .appendingPathComponent(filename)
    }

    public init(
        storageURL: URL? = nil,
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo")
    ) {
        self.explicitStorageURL = storageURL != nil
        self.isDemoMode = isDemoMode
        self.storageURL = storageURL ?? Self.defaultStorageURL(isDemoMode: isDemoMode)

        if explicitStorageURL || !isDemoMode {
            loadFromDisk()
        }
        if isDemoMode {
            seedDemoMetadataIfNeeded()
        }
    }

    /// Switches into in-memory `--demo` mode without reading or mutating production JSON files.
    public func configureDemoModeIfNeeded(isDemo: Bool) {
        guard isDemo else { return }
        if !isDemoMode {
            isDemoMode = true
            hasMutatedDemoState = false
            metadataById = [:]
            demoOverlayTemplates = []
            dismissedDemoIds = []
            seedDemoMetadataIfNeeded()
        } else if !hasMutatedDemoState && metadataById.isEmpty {
            seedDemoMetadataIfNeeded()
        }
    }

    public func metadata(for templateId: String) -> ReplyTemplateMetadata {
        metadataById[templateId] ?? ReplyTemplateMetadata(templateId: templateId)
    }

    public func setCategory(_ category: ReplyTemplateCategory, for templateId: String) {
        var entry = metadata(for: templateId)
        entry.category = category
        upsertMetadata(entry)
    }

    public func setFavorite(_ isFavorite: Bool, for templateId: String) {
        var entry = metadata(for: templateId)
        entry.isFavorite = isFavorite
        upsertMetadata(entry)
    }

    public func toggleFavorite(for templateId: String) {
        var entry = metadata(for: templateId)
        entry.isFavorite.toggle()
        upsertMetadata(entry)
    }

    public func setCustomTags(_ tags: [String], for templateId: String) {
        let cleaned = tags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var entry = metadata(for: templateId)
        entry.customTags = Array(NSOrderedSet(array: cleaned)) as? [String] ?? cleaned
        upsertMetadata(entry)
    }

    public func upsertMetadata(_ metadata: ReplyTemplateMetadata) {
        guard !metadata.templateId.isEmpty else { return }
        metadataById[metadata.templateId] = metadata
        if isDemoMode {
            hasMutatedDemoState = true
        }
        persistIfAllowed()
    }

    public func removeMetadata(for templateId: String) {
        guard metadataById.removeValue(forKey: templateId) != nil else { return }
        if isDemoMode {
            hasMutatedDemoState = true
        }
        persistIfAllowed()
    }

    // MARK: - Demo Mode Composition & Fallback

    public func effectiveTemplates(
        base: [ReplyTemplate],
        isDemoMode: Bool,
        localeCode: String
    ) -> [ReplyTemplate] {
        let seeded = ComposeSnippetEngine.effectiveTemplates(
            base: base,
            isDemoMode: isDemoMode,
            localeCode: localeCode
        )
        guard isDemoMode else { return seeded }

        var result = seeded.filter { !dismissedDemoIds.contains($0.id) }
        for overlay in demoOverlayTemplates {
            if let idx = result.firstIndex(where: { $0.id == overlay.id }) {
                result[idx] = overlay
            } else {
                result.insert(overlay, at: 0)
            }
        }
        return result
    }

    public func saveDemoFallbackTemplate(_ template: ReplyTemplate) -> ReplyTemplate {
        let now = Int64(Date().timeIntervalSince1970)
        var saved = template
        if saved.id.isEmpty {
            saved.id = "demo-tpl-\(UUID().uuidString.lowercased())"
        }
        if saved.createdAtTs == 0 {
            saved.createdAtTs = now
        }
        saved.updatedAtTs = now
        saved.shortcut = ReplyTemplatesStudioEngine.sanitizeShortcut(saved.shortcut)
        dismissedDemoIds.remove(saved.id)

        if let idx = demoOverlayTemplates.firstIndex(where: { $0.id == saved.id }) {
            demoOverlayTemplates[idx] = saved
        } else {
            demoOverlayTemplates.insert(saved, at: 0)
        }
        hasMutatedDemoState = true
        return saved
    }

    public func dismissDemoTemplate(id: String) {
        demoOverlayTemplates.removeAll { $0.id == id }
        dismissedDemoIds.insert(id)
        removeMetadata(for: id)
    }

    public func seedDemoMetadataIfNeeded() {
        guard isDemoMode, !hasMutatedDemoState else { return }
        let defaults: [ReplyTemplateMetadata] = [
            ReplyTemplateMetadata(
                templateId: "demo-var-intro",
                category: .followUp,
                isFavorite: true,
                customTags: ["partnership", "intro"]
            ),
            ReplyTemplateMetadata(
                templateId: "demo-var-quote",
                category: .followUp,
                isFavorite: false,
                customTags: ["pricing", "quote"]
            ),
            ReplyTemplateMetadata(
                templateId: "demo-var-handoff",
                category: .support,
                isFavorite: true,
                customTags: ["release", "qa"]
            ),
        ]
        for item in defaults where metadataById[item.templateId] == nil {
            metadataById[item.templateId] = item
        }
    }

    // MARK: - Persistence

    private func persistIfAllowed() {
        guard explicitStorageURL || !isDemoMode else { return }
        persistToDisk()
    }

    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let payload = try? JSONDecoder().decode(PersistedPayload.self, from: data) else {
            return
        }
        var map: [String: ReplyTemplateMetadata] = [:]
        for item in payload.items {
            map[item.templateId] = item
        }
        metadataById = map
    }

    private func persistToDisk() {
        let dir = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let payload = PersistedPayload(
            items: metadataById.values.sorted { $0.templateId < $1.templateId }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(payload) else { return }
        try? data.write(to: storageURL, options: .atomic)
    }
}
