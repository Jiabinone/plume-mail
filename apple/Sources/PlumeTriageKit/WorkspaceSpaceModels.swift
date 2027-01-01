import Foundation
import PlumeModels

/// Curated Atelier swatch definition for a Workspace Space.
public struct WorkspaceSpaceSwatch: Identifiable, Hashable, Sendable {
    public var id: String { hex }
    public let hex: String
    public let nameKey: String
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(hex: String, nameKey: String, red: Double, green: Double, blue: Double) {
        self.hex = hex
        self.nameKey = nameKey
        self.red = red
        self.green = green
        self.blue = blue
    }

    public func localizedName(localeCode: String) -> String {
        WorkspaceSpaceL10n.string(nameKey, localeCode: localeCode)
    }
}

/// Built-in Workspace Space context presets.
public enum WorkspaceSpacePreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case work
    case personal
    case opsAndReceipts = "ops_receipts"
    case sideProject = "side_project"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .work: return "briefcase.fill"
        case .personal: return "person.fill"
        case .opsAndReceipts: return "tray.full.fill"
        case .sideProject: return "hammer.fill"
        }
    }

    public var colorHex: String {
        switch self {
        case .work: return "#3B5BDB"
        case .personal: return "#0D8A7B"
        case .opsAndReceipts: return "#D48A06"
        case .sideProject: return "#5C4CE6"
        }
    }

    public var focusQuietHint: Bool {
        switch self {
        case .work: return false
        case .personal, .opsAndReceipts: return true
        case .sideProject: return false
        }
    }

    public func localizedName(localeCode: String) -> String {
        WorkspaceSpaceL10n.string("spaces.preset.\(rawValue).name", localeCode: localeCode)
    }

    public func defaultSignatureHint(localeCode: String) -> String {
        WorkspaceSpaceL10n.string("spaces.preset.\(rawValue).sig_hint", localeCode: localeCode)
    }
}

/// Persistent Workspace Space definition grouping mail accounts into a focused context.
public struct WorkspaceSpace: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var iconName: String
    public var colorHex: String
    public var accountIds: [String]
    public var focusQuietHint: Bool
    public var defaultSignatureHint: String?
    public var isPinned: Bool
    public var sortOrder: Int
    public var createdAt: Int64
    public var updatedAt: Int64

    public init(
        id: String = UUID().uuidString,
        name: String,
        iconName: String = WorkspaceSpaceEngine.defaultIconName,
        colorHex: String = WorkspaceSpaceEngine.defaultColorHex,
        accountIds: [String] = [],
        focusQuietHint: Bool = false,
        defaultSignatureHint: String? = nil,
        isPinned: Bool = true,
        sortOrder: Int = 0,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970),
        updatedAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.name = name
        self.iconName = WorkspaceSpaceEngine.normalizeIconName(iconName)
        self.colorHex = WorkspaceSpaceEngine.normalizeColorHex(colorHex)
        self.accountIds = WorkspaceSpaceEngine.normalizeAccountIds(accountIds)
        self.focusQuietHint = focusQuietHint
        let trimmedSig = defaultSignatureHint?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.defaultSignatureHint = (trimmedSig?.isEmpty == false) ? trimmedSig : nil
        self.isPinned = isPinned
        self.sortOrder = max(0, sortOrder)
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// Versioned JSON envelope for exporting and importing Workspace Spaces.
public struct WorkspaceSpaceExportEnvelope: Codable, Equatable, Sendable {
    public static let currentVersion: Int = 1

    public var version: Int
    public var exportedAt: Int64
    public var spaces: [WorkspaceSpace]

    public init(
        version: Int = WorkspaceSpaceExportEnvelope.currentVersion,
        exportedAt: Int64 = Int64(Date().timeIntervalSince1970),
        spaces: [WorkspaceSpace]
    ) {
        self.version = version
        self.exportedAt = exportedAt
        self.spaces = spaces
    }
}

/// Typed validation errors raised during Workspace Space JSON import.
public enum WorkspaceSpaceImportError: Error, Equatable, Sendable {
    case invalidJSON
    case unsupportedVersion(Int)
    case emptySpaces
    case invalidSpace(String)

    public func localizedMessage(localeCode: String) -> String {
        switch self {
        case .invalidJSON:
            return WorkspaceSpaceL10n.string("spaces.error.invalid_json", localeCode: localeCode)
        case .unsupportedVersion(let version):
            return WorkspaceSpaceL10n.format("spaces.error.unsupported_version", localeCode: localeCode, Int64(version))
        case .emptySpaces:
            return WorkspaceSpaceL10n.string("spaces.error.empty_spaces", localeCode: localeCode)
        case .invalidSpace(let detail):
            return WorkspaceSpaceL10n.format("spaces.error.invalid_space", localeCode: localeCode, detail)
        }
    }
}

/// Pure, deterministic engine for Workspace Space filtering, aggregation, demo seeding, and portability.
public enum WorkspaceSpaceEngine: Sendable {
    public static let defaultIconName = "briefcase.fill"
    public static let defaultColorHex = "#3B5BDB"

    public static let paletteSwatches: [WorkspaceSpaceSwatch] = [
        WorkspaceSpaceSwatch(hex: "#3B5BDB", nameKey: "spaces.color.cobalt", red: 0.231, green: 0.357, blue: 0.859),
        WorkspaceSpaceSwatch(hex: "#5C4CE6", nameKey: "spaces.color.indigo", red: 0.361, green: 0.298, blue: 0.902),
        WorkspaceSpaceSwatch(hex: "#0D8A7B", nameKey: "spaces.color.jade", red: 0.051, green: 0.541, blue: 0.482),
        WorkspaceSpaceSwatch(hex: "#15803D", nameKey: "spaces.color.mint", red: 0.082, green: 0.502, blue: 0.239),
        WorkspaceSpaceSwatch(hex: "#D48A06", nameKey: "spaces.color.amber", red: 0.831, green: 0.541, blue: 0.024),
        WorkspaceSpaceSwatch(hex: "#C26D0A", nameKey: "spaces.color.terracotta", red: 0.761, green: 0.427, blue: 0.039),
        WorkspaceSpaceSwatch(hex: "#D6336C", nameKey: "spaces.color.rose", red: 0.839, green: 0.200, blue: 0.424),
        WorkspaceSpaceSwatch(hex: "#475569", nameKey: "spaces.color.slate", red: 0.278, green: 0.333, blue: 0.412),
    ]

    public static let curatedIconNames: [String] = [
        "briefcase.fill",
        "person.fill",
        "tray.full.fill",
        "hammer.fill",
        "sparkles",
        "building.2.fill",
        "house.fill",
        "creditcard.fill",
        "server.rack",
        "airplane",
        "book.fill",
        "bolt.fill",
    ]

    public static func isValidColorHex(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        guard body.count == 6 else { return false }
        return body.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 48 && scalar.value <= 57) // 0-9
                || (scalar.value >= 65 && scalar.value <= 70) // A-F
                || (scalar.value >= 97 && scalar.value <= 102) // a-f
        }
    }

    public static func normalizeColorHex(_ raw: String, fallback: String = defaultColorHex) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        guard body.count == 6,
              body.unicodeScalars.allSatisfy({
                  ($0.value >= 48 && $0.value <= 57)
                      || ($0.value >= 65 && $0.value <= 70)
                      || ($0.value >= 97 && $0.value <= 102)
              }) else {
            return fallback
        }
        return "#" + body.uppercased()
    }

    public static func rgbComponents(fromHex raw: String) -> (red: Double, green: Double, blue: Double)? {
        let normalized = normalizeColorHex(raw, fallback: "")
        guard normalized.count == 7 else { return nil }
        let hexBody = String(normalized.dropFirst())
        guard let value = UInt32(hexBody, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return (r, g, b)
    }

    public static func normalizeIconName(_ raw: String, fallback: String = defaultIconName) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }

    public static func normalizeAccountIds(_ ids: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        result.reserveCapacity(ids.count)
        for raw in ids {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            result.append(trimmed)
        }
        return result
    }

    public static func validAccountIds(
        for space: WorkspaceSpace,
        availableAccountIds: Set<String>
    ) -> [String] {
        normalizeAccountIds(space.accountIds).filter { availableAccountIds.contains($0) }
    }

    public static func orphanAccountIds(
        for space: WorkspaceSpace,
        availableAccountIds: Set<String>
    ) -> [String] {
        normalizeAccountIds(space.accountIds).filter { !availableAccountIds.contains($0) }
    }

    /// Filters account rollup items for the active space; falls back to all items when `activeSpace`
    /// is `nil` or has no valid matching member accounts.
    public static func filterRollupItems(
        _ items: [AccountUnreadRollupItem],
        for activeSpace: WorkspaceSpace?
    ) -> [AccountUnreadRollupItem] {
        guard let activeSpace else { return items }
        let memberSet = Set(normalizeAccountIds(activeSpace.accountIds))
        guard !memberSet.isEmpty else { return items }
        let matched = items.filter { memberSet.contains($0.accountId) }
        return matched.isEmpty ? items : matched
    }

    /// Computes total unread count across all rollup items or restricted to the given space's valid members.
    public static func unreadCount(
        for space: WorkspaceSpace?,
        rollupItems: [AccountUnreadRollupItem]
    ) -> Int {
        guard let space else {
            return rollupItems.reduce(0) { $0 + max(0, $1.unreadCount) }
        }
        let memberSet = Set(normalizeAccountIds(space.accountIds))
        guard !memberSet.isEmpty else { return 0 }
        return rollupItems.reduce(0) { partial, item in
            memberSet.contains(item.accountId) ? partial + max(0, item.unreadCount) : partial
        }
    }

    /// Target sidebar route returned when switching spaces invalidates a currently selected single-account folder.
    public enum SwitchFallbackTarget: Equatable, Sendable {
        case accountInbox(accountId: String, path: String, displayName: String)
        case unifiedInbox
    }

    /// Resolves a smooth sidebar selection redirect when switching spaces while viewing a single-account folder
    /// outside the target space. Returns `nil` when `currentAccountId` is `nil` or remains valid inside the space.
    public static func preferredTargetAfterSpaceSwitch(
        currentAccountId: String?,
        activeSpace: WorkspaceSpace?,
        rollupItems: [AccountUnreadRollupItem],
        folders: [FolderInfo],
        localeCode: String
    ) -> SwitchFallbackTarget? {
        guard let activeSpace, let currentAccountId else { return nil }

        let visibleRollups = filterRollupItems(rollupItems, for: activeSpace)
        let visibleIds = Set(visibleRollups.map(\.accountId))
        if visibleIds.contains(currentAccountId) {
            return nil
        }

        guard let firstAccount = visibleRollups.first else {
            return .unifiedInbox
        }
        let acctFolders = SidebarFilterEngine.sortedAccountFolders(for: firstAccount.accountId, from: folders)
        let inboxFolder = acctFolders.first(where: { $0.path == firstAccount.inboxFolderPath })
            ?? acctFolders.first(where: { $0.specialUse == .inbox })
            ?? acctFolders.first

        guard let inboxFolder else {
            return .unifiedInbox
        }
        let cleanedName = SidebarFilterEngine.cleanedFolderDisplayName(inboxFolder.displayName)
        let folderLabel = inboxFolder.specialUse.localizedTitle(localeCode: localeCode) ?? cleanedName
        return .accountInbox(accountId: firstAccount.accountId, path: inboxFolder.path, displayName: folderLabel)
    }

    /// Deterministically seeds demo Workspace Spaces adapted to the number of loaded accounts
    /// without ever creating empty spaces.
    public static func seedDemoSpaces(
        accountIds: [String],
        localeCode: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [WorkspaceSpace] {
        let normalizedIds = normalizeAccountIds(accountIds)
        guard !normalizedIds.isEmpty else { return [] }

        func makeSpace(
            id: String,
            preset: WorkspaceSpacePreset,
            members: [String],
            sortOrder: Int
        ) -> WorkspaceSpace {
            WorkspaceSpace(
                id: id,
                name: preset.localizedName(localeCode: localeCode),
                iconName: preset.iconName,
                colorHex: preset.colorHex,
                accountIds: members,
                focusQuietHint: preset.focusQuietHint,
                defaultSignatureHint: preset.defaultSignatureHint(localeCode: localeCode),
                isPinned: true,
                sortOrder: sortOrder,
                createdAt: nowTs,
                updatedAt: nowTs
            )
        }

        switch normalizedIds.count {
        case 1:
            return [
                makeSpace(
                    id: "demo-space-work",
                    preset: .work,
                    members: normalizedIds,
                    sortOrder: 0
                )
            ]
        case 2:
            return [
                makeSpace(
                    id: "demo-space-work",
                    preset: .work,
                    members: [normalizedIds[0]],
                    sortOrder: 0
                ),
                makeSpace(
                    id: "demo-space-personal",
                    preset: .personal,
                    members: [normalizedIds[1]],
                    sortOrder: 1
                ),
            ]
        default:
            return [
                makeSpace(
                    id: "demo-space-work",
                    preset: .work,
                    members: [normalizedIds[0]],
                    sortOrder: 0
                ),
                makeSpace(
                    id: "demo-space-personal",
                    preset: .personal,
                    members: [normalizedIds[1]],
                    sortOrder: 1
                ),
                makeSpace(
                    id: "demo-space-ops",
                    preset: .opsAndReceipts,
                    members: Array(normalizedIds.dropFirst(2)),
                    sortOrder: 2
                ),
            ]
        }
    }

    /// Exports Workspace Spaces in a deterministic, versioned JSON envelope.
    public static func exportJSON(
        spaces: [WorkspaceSpace],
        exportedAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) throws -> Data {
        let sorted = spaces
            .sorted { lhs, rhs in
                if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
                return lhs.id < rhs.id
            }
            .enumerated()
            .map { idx, space in
                var copy = space
                copy.sortOrder = idx
                copy.colorHex = normalizeColorHex(space.colorHex)
                copy.iconName = normalizeIconName(space.iconName)
                copy.accountIds = normalizeAccountIds(space.accountIds)
                return copy
            }

        let envelope = WorkspaceSpaceExportEnvelope(
            version: WorkspaceSpaceExportEnvelope.currentVersion,
            exportedAt: exportedAt,
            spaces: sorted
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(envelope)
    }

    /// Validates and decodes a Workspace Spaces JSON export envelope, deduplicating IDs and
    /// sanitizing hex colors and icons.
    public static func importJSON(data: Data) throws -> [WorkspaceSpace] {
        let envelope: WorkspaceSpaceExportEnvelope
        do {
            envelope = try JSONDecoder().decode(WorkspaceSpaceExportEnvelope.self, from: data)
        } catch {
            throw WorkspaceSpaceImportError.invalidJSON
        }

        guard envelope.version == WorkspaceSpaceExportEnvelope.currentVersion else {
            throw WorkspaceSpaceImportError.unsupportedVersion(envelope.version)
        }
        guard !envelope.spaces.isEmpty else {
            throw WorkspaceSpaceImportError.emptySpaces
        }

        var seenIds: Set<String> = []
        var sanitized: [WorkspaceSpace] = []
        sanitized.reserveCapacity(envelope.spaces.count)

        for raw in envelope.spaces {
            let trimmedId = raw.id.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedName = raw.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedName.isEmpty else {
                throw WorkspaceSpaceImportError.invalidSpace("name")
            }
            let effectiveId = trimmedId.isEmpty ? UUID().uuidString : trimmedId
            guard seenIds.insert(effectiveId).inserted else {
                continue
            }

            let trimmedSig = raw.defaultSignatureHint?.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanSpace = WorkspaceSpace(
                id: effectiveId,
                name: trimmedName,
                iconName: normalizeIconName(raw.iconName),
                colorHex: normalizeColorHex(raw.colorHex),
                accountIds: normalizeAccountIds(raw.accountIds),
                focusQuietHint: raw.focusQuietHint,
                defaultSignatureHint: (trimmedSig?.isEmpty == false) ? trimmedSig : nil,
                isPinned: raw.isPinned,
                sortOrder: sanitized.count,
                createdAt: raw.createdAt,
                updatedAt: raw.updatedAt
            )
            sanitized.append(cleanSpace)
        }

        guard !sanitized.isEmpty else {
            throw WorkspaceSpaceImportError.emptySpaces
        }
        return sanitized
    }
}
