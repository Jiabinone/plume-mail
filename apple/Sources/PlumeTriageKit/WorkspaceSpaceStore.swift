import Foundation
import PlumeModels
import Observation

/// Observable store managing `WorkspaceSpace` configurations and active selection with
/// injectable `UserDefaults` persistence and strict `--demo` in-memory isolation.
@MainActor
@Observable
public final class WorkspaceSpaceStore {
    public static let shared = WorkspaceSpaceStore()
    public static let spacesDefaultsKey = "plume.workspace_spaces.list.v1"
    public static let activeSpaceDefaultsKey = "plume.workspace_spaces.active_id.v1"

    public private(set) var spaces: [WorkspaceSpace]
    public private(set) var activeSpaceId: String?
    public private(set) var isDemoMode: Bool

    private let defaults: UserDefaults
    private let spacesKey: String
    private let activeSpaceKey: String
    private var hasMutatedDemoState: Bool = false
    private var seededDemoSignature: String? = nil

    public init(
        defaults: UserDefaults = .standard,
        spacesKey: String = WorkspaceSpaceStore.spacesDefaultsKey,
        activeSpaceKey: String = WorkspaceSpaceStore.activeSpaceDefaultsKey,
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo"),
        demoAccountIds: [String] = [],
        localeCode: String = "en"
    ) {
        self.defaults = defaults
        self.spacesKey = spacesKey
        self.activeSpaceKey = activeSpaceKey
        self.isDemoMode = isDemoMode

        if isDemoMode {
            let seeded = WorkspaceSpaceEngine.seedDemoSpaces(accountIds: demoAccountIds, localeCode: localeCode)
            self.spaces = seeded
            self.activeSpaceId = nil
            if !demoAccountIds.isEmpty {
                self.seededDemoSignature = Self.demoSignature(accountIds: demoAccountIds, localeCode: localeCode)
            }
        } else {
            let loaded = Self.loadSpaces(from: defaults, key: spacesKey)
            self.spaces = loaded
            let savedActive = defaults.string(forKey: activeSpaceKey)
            self.activeSpaceId = loaded.contains(where: { $0.id == savedActive }) ? savedActive : nil
        }
    }

    /// Currently active Workspace Space (`nil` represents "All Spaces").
    public var activeSpace: WorkspaceSpace? {
        guard let activeSpaceId else { return nil }
        return spaces.first(where: { $0.id == activeSpaceId })
    }

    /// Spaces pinned to the sidebar switcher strip (preserving sort order).
    public var pinnedSpaces: [WorkspaceSpace] {
        spaces.filter { $0.isPinned || $0.id == activeSpaceId }
    }

    /// Synchronizes demo mode state in memory without reading or writing `UserDefaults`.
    public func syncDemoSession(
        isDemo: Bool,
        accountIds: [String],
        localeCode: String
    ) {
        guard isDemo else { return }
        let sig = Self.demoSignature(accountIds: accountIds, localeCode: localeCode)
        if !isDemoMode {
            isDemoMode = true
            hasMutatedDemoState = false
            spaces = WorkspaceSpaceEngine.seedDemoSpaces(accountIds: accountIds, localeCode: localeCode)
            activeSpaceId = nil
            seededDemoSignature = accountIds.isEmpty ? nil : sig
            return
        }
        if !hasMutatedDemoState && !accountIds.isEmpty && seededDemoSignature != sig {
            spaces = WorkspaceSpaceEngine.seedDemoSpaces(accountIds: accountIds, localeCode: localeCode)
            activeSpaceId = nil
            seededDemoSignature = sig
        }
    }

    public func selectSpace(_ id: String?) {
        let next: String?
        if let id, spaces.contains(where: { $0.id == id }) {
            next = id
        } else {
            next = nil
        }
        guard activeSpaceId != next else { return }
        activeSpaceId = next
        markMutatedAndPersistActiveOnly()
    }

    @discardableResult
    public func createSpace(
        name: String,
        iconName: String = WorkspaceSpaceEngine.defaultIconName,
        colorHex: String = WorkspaceSpaceEngine.defaultColorHex,
        accountIds: [String] = [],
        focusQuietHint: Bool = false,
        defaultSignatureHint: String? = nil,
        isPinned: Bool = true,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> WorkspaceSpace {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let space = WorkspaceSpace(
            name: trimmedName.isEmpty ? "Space \(spaces.count + 1)" : trimmedName,
            iconName: iconName,
            colorHex: colorHex,
            accountIds: accountIds,
            focusQuietHint: focusQuietHint,
            defaultSignatureHint: defaultSignatureHint,
            isPinned: isPinned,
            sortOrder: spaces.count,
            createdAt: nowTs,
            updatedAt: nowTs
        )
        spaces.append(space)
        reindexAndPersist()
        return space
    }

    @discardableResult
    public func createFromPreset(
        _ preset: WorkspaceSpacePreset,
        accountIds: [String],
        localeCode: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> WorkspaceSpace {
        createSpace(
            name: preset.localizedName(localeCode: localeCode),
            iconName: preset.iconName,
            colorHex: preset.colorHex,
            accountIds: accountIds,
            focusQuietHint: preset.focusQuietHint,
            defaultSignatureHint: preset.defaultSignatureHint(localeCode: localeCode),
            isPinned: true,
            nowTs: nowTs
        )
    }

    public func updateSpace(
        id: String,
        name: String? = nil,
        iconName: String? = nil,
        colorHex: String? = nil,
        accountIds: [String]? = nil,
        focusQuietHint: Bool? = nil,
        defaultSignatureHint: String?? = nil,
        isPinned: Bool? = nil,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        guard let idx = spaces.firstIndex(where: { $0.id == id }) else { return }
        var updated = spaces[idx]
        if let name {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                updated.name = trimmed
            }
        }
        if let iconName {
            updated.iconName = WorkspaceSpaceEngine.normalizeIconName(iconName)
        }
        if let colorHex {
            updated.colorHex = WorkspaceSpaceEngine.normalizeColorHex(colorHex)
        }
        if let accountIds {
            updated.accountIds = WorkspaceSpaceEngine.normalizeAccountIds(accountIds)
        }
        if let focusQuietHint {
            updated.focusQuietHint = focusQuietHint
        }
        if let defaultSignatureHint {
            let trimmedSig = defaultSignatureHint?.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.defaultSignatureHint = (trimmedSig?.isEmpty == false) ? trimmedSig : nil
        }
        if let isPinned {
            updated.isPinned = isPinned
        }
        updated.updatedAt = nowTs
        spaces[idx] = updated
        markMutatedAndPersistAll()
    }

    public func deleteSpace(id: String) {
        guard let idx = spaces.firstIndex(where: { $0.id == id }) else { return }
        spaces.remove(at: idx)
        if activeSpaceId == id {
            activeSpaceId = nil
        }
        reindexAndPersist()
    }

    public func moveSpace(from sourceIndex: Int, to destinationIndex: Int) {
        guard spaces.indices.contains(sourceIndex),
              spaces.indices.contains(destinationIndex),
              sourceIndex != destinationIndex else {
            return
        }
        let item = spaces.remove(at: sourceIndex)
        spaces.insert(item, at: destinationIndex)
        reindexAndPersist()
    }

    public func moveSpaceUp(id: String) {
        guard let idx = spaces.firstIndex(where: { $0.id == id }), idx > 0 else { return }
        moveSpace(from: idx, to: idx - 1)
    }

    public func moveSpaceDown(id: String) {
        guard let idx = spaces.firstIndex(where: { $0.id == id }), idx + 1 < spaces.count else { return }
        moveSpace(from: idx, to: idx + 1)
    }

    @discardableResult
    public func pruneOrphanAccounts(
        validAccountIds: Set<String>,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> Int {
        var removedCount = 0
        for idx in spaces.indices {
            let current = spaces[idx].accountIds
            let filtered = current.filter { validAccountIds.contains($0) }
            let diff = current.count - filtered.count
            if diff > 0 {
                removedCount += diff
                spaces[idx].accountIds = filtered
                spaces[idx].updatedAt = nowTs
            }
        }
        if removedCount > 0 {
            markMutatedAndPersistAll()
        }
        return removedCount
    }

    public func resetToDefaults(
        accountIds: [String] = [],
        localeCode: String = "en",
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        activeSpaceId = nil
        if isDemoMode {
            spaces = WorkspaceSpaceEngine.seedDemoSpaces(
                accountIds: accountIds,
                localeCode: localeCode,
                nowTs: nowTs
            )
            hasMutatedDemoState = false
            seededDemoSignature = accountIds.isEmpty ? nil : Self.demoSignature(accountIds: accountIds, localeCode: localeCode)
        } else {
            spaces = []
            persistSpacesAndActive()
        }
    }

    public func exportJSON(exportedAt: Int64 = Int64(Date().timeIntervalSince1970)) throws -> Data {
        try WorkspaceSpaceEngine.exportJSON(spaces: spaces, exportedAt: exportedAt)
    }

    @discardableResult
    public func importJSON(_ data: Data, replaceExisting: Bool = false) throws -> Int {
        let imported = try WorkspaceSpaceEngine.importJSON(data: data)
        if replaceExisting {
            spaces = imported
            if let activeSpaceId, !spaces.contains(where: { $0.id == activeSpaceId }) {
                self.activeSpaceId = nil
            }
        } else {
            var merged = spaces
            for incoming in imported {
                if let existingIdx = merged.firstIndex(where: { $0.id == incoming.id }) {
                    merged[existingIdx] = incoming
                } else {
                    merged.append(incoming)
                }
            }
            spaces = merged
        }
        reindexAndPersist()
        return imported.count
    }

    // MARK: - Persistence Helpers

    private static func demoSignature(accountIds: [String], localeCode: String) -> String {
        "\(localeCode):\(WorkspaceSpaceEngine.normalizeAccountIds(accountIds).joined(separator: ","))"
    }

    private func reindexAndPersist() {
        for idx in spaces.indices {
            spaces[idx].sortOrder = idx
        }
        markMutatedAndPersistAll()
    }

    private func markMutatedAndPersistAll() {
        if isDemoMode {
            hasMutatedDemoState = true
            return
        }
        persistSpacesAndActive()
    }

    private func markMutatedAndPersistActiveOnly() {
        if isDemoMode {
            hasMutatedDemoState = true
            return
        }
        if let activeSpaceId {
            defaults.set(activeSpaceId, forKey: activeSpaceKey)
        } else {
            defaults.removeObject(forKey: activeSpaceKey)
        }
    }

    private func persistSpacesAndActive() {
        if spaces.isEmpty {
            defaults.removeObject(forKey: spacesKey)
        } else if let data = try? JSONEncoder().encode(spaces) {
            defaults.set(data, forKey: spacesKey)
        }
        if let activeSpaceId {
            defaults.set(activeSpaceId, forKey: activeSpaceKey)
        } else {
            defaults.removeObject(forKey: activeSpaceKey)
        }
    }

    private static func loadSpaces(from defaults: UserDefaults, key: String) -> [WorkspaceSpace] {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([WorkspaceSpace].self, from: data) else {
            return []
        }
        return decoded.sorted { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.createdAt < rhs.createdAt
        }
    }
}
