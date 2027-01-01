import Foundation

// MARK: - Label Merge RPC Result

public struct LabelMergeResult: Codable, Sendable, Equatable {
    public let mergedSourceCount: Int
    public let migratedLinks: Int
    public let targetLabel: MailLabel
    public let labels: [MailLabel]

    enum CodingKeys: String, CodingKey {
        case mergedSourceCount = "merged_source_count"
        case migratedLinks = "migrated_links"
        case targetLabel = "target_label"
        case labels
    }

    public init(
        mergedSourceCount: Int,
        migratedLinks: Int,
        targetLabel: MailLabel,
        labels: [MailLabel]
    ) {
        self.mergedSourceCount = mergedSourceCount
        self.migratedLinks = migratedLinks
        self.targetLabel = targetLabel
        self.labels = labels
    }
}

// MARK: - Health & Consolidation Models

public struct LabelHealthOverview: Sendable, Equatable {
    public let totalLabels: Int
    public let totalAssignments: UInt64
    public let emptyLabelCount: Int
    public let duplicateGroupCount: Int
    public let topLabel: MailLabel?

    public init(
        totalLabels: Int,
        totalAssignments: UInt64,
        emptyLabelCount: Int,
        duplicateGroupCount: Int,
        topLabel: MailLabel?
    ) {
        self.totalLabels = totalLabels
        self.totalAssignments = totalAssignments
        self.emptyLabelCount = emptyLabelCount
        self.duplicateGroupCount = duplicateGroupCount
        self.topLabel = topLabel
    }
}

public struct LabelDuplicateGroup: Identifiable, Sendable, Equatable {
    public let id: String
    public let canonicalKey: String
    public let labels: [MailLabel]

    public init(canonicalKey: String, labels: [MailLabel]) {
        self.id = canonicalKey
        self.canonicalKey = canonicalKey
        self.labels = labels
    }
}

public enum LabelManagerSortOrder: String, CaseIterable, Sendable, Identifiable {
    case manual
    case countDesc
    case nameAsc

    public var id: String { rawValue }
}

// MARK: - JSON Portability Models

public struct LabelExportItem: Codable, Sendable, Equatable {
    public var name: String
    public var color: String
    public var position: Int64

    public init(name: String, color: String, position: Int64) {
        self.name = name
        self.color = color
        self.position = position
    }
}

public struct LabelExportBundle: Codable, Sendable, Equatable {
    public static let currentSchemaVersion: Int = 1

    public var schemaVersion: Int
    public var exportedAtTs: Int64
    public var labels: [LabelExportItem]

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case exportedAtTs = "exported_at_ts"
        case labels
    }

    public init(
        schemaVersion: Int = Self.currentSchemaVersion,
        exportedAtTs: Int64,
        labels: [LabelExportItem]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAtTs = exportedAtTs
        self.labels = labels
    }
}

public struct LabelImportPreview: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let schemaVersion: Int
    public let labelsToImport: [MailLabel]
    public let duplicateSkippedCount: Int
    public let invalidSkippedCount: Int

    public init(
        id: UUID = UUID(),
        schemaVersion: Int,
        labelsToImport: [MailLabel],
        duplicateSkippedCount: Int,
        invalidSkippedCount: Int
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.labelsToImport = labelsToImport
        self.duplicateSkippedCount = duplicateSkippedCount
        self.invalidSkippedCount = invalidSkippedCount
    }
}

public enum LabelBundleError: Error, LocalizedError, Sendable, Equatable {
    case malformedJSON(String)
    case unsupportedSchema(Int)

    public var errorDescription: String? {
        switch self {
        case .malformedJSON(let reason): return reason
        case .unsupportedSchema(let version): return "unsupported schema_version: \(version)"
        }
    }
}

// MARK: - Pure Health Analysis & Demo Simulation Engine

public enum LabelManagerEngine: Sendable {
    /// Normalizes a label name for near-duplicate grouping by lowercasing and
    /// collapsing whitespace and `-`, `_`, `/` separators into a single space.
    public static func canonicalDuplicateKey(_ name: String) -> String {
        let lower = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var tokens: [String] = []
        var current = ""

        for scalar in lower.unicodeScalars {
            if CharacterSet.whitespacesAndNewlines.contains(scalar)
                || scalar == "-"
                || scalar == "_"
                || scalar == "/"
            {
                if !current.isEmpty {
                    tokens.append(current)
                    current = ""
                }
            } else {
                current.unicodeScalars.append(scalar)
            }
        }
        if !current.isEmpty {
            tokens.append(current)
        }
        return tokens.joined(separator: " ")
    }

    public static func detectEmptyLabels(_ labels: [MailLabel]) -> [MailLabel] {
        labels.filter { $0.messageCount == 0 }
    }

    public static func detectNearDuplicateGroups(_ labels: [MailLabel]) -> [LabelDuplicateGroup] {
        var buckets: [String: [MailLabel]] = [:]
        var keyOrder: [String] = []

        for label in labels {
            let key = canonicalDuplicateKey(label.name)
            guard !key.isEmpty else { continue }
            if buckets[key] == nil {
                keyOrder.append(key)
            }
            buckets[key, default: []].append(label)
        }

        return keyOrder.compactMap { key in
            guard let group = buckets[key], group.count >= 2 else { return nil }
            let sorted = group.sorted {
                if $0.messageCount != $1.messageCount {
                    return $0.messageCount > $1.messageCount
                }
                if $0.position != $1.position {
                    return $0.position < $1.position
                }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
            return LabelDuplicateGroup(canonicalKey: key, labels: sorted)
        }
    }

    public static func shareRatio(for label: MailLabel, in labels: [MailLabel]) -> Double {
        let total = labels.reduce(UInt64(0)) { $0 + $1.messageCount }
        guard total > 0 else { return 0.0 }
        return min(1.0, max(0.0, Double(label.messageCount) / Double(total)))
    }

    public static func overview(for labels: [MailLabel]) -> LabelHealthOverview {
        let totalAssignments = labels.reduce(UInt64(0)) { $0 + $1.messageCount }
        let emptyCount = detectEmptyLabels(labels).count
        let dupGroups = detectNearDuplicateGroups(labels)
        let top = labels.max { lhs, rhs in
            if lhs.messageCount != rhs.messageCount {
                return lhs.messageCount < rhs.messageCount
            }
            return lhs.position > rhs.position
        }
        return LabelHealthOverview(
            totalLabels: labels.count,
            totalAssignments: totalAssignments,
            emptyLabelCount: emptyCount,
            duplicateGroupCount: dupGroups.count,
            topLabel: (top?.messageCount ?? 0) > 0 ? top : nil
        )
    }

    public static func sortedLabels(
        _ labels: [MailLabel],
        by order: LabelManagerSortOrder,
        query: String = ""
    ) -> [MailLabel] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = trimmed.isEmpty
            ? labels
            : labels.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }

        switch order {
        case .manual:
            return filtered.sorted {
                if $0.position != $1.position { return $0.position < $1.position }
                let cmp = $0.name.localizedCaseInsensitiveCompare($1.name)
                if cmp != .orderedSame { return cmp == .orderedAscending }
                return $0.id < $1.id
            }
        case .countDesc:
            return filtered.sorted {
                if $0.messageCount != $1.messageCount { return $0.messageCount > $1.messageCount }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
        case .nameAsc:
            return filtered.sorted {
                let cmp = $0.name.localizedCaseInsensitiveCompare($1.name)
                if cmp != .orderedSame { return cmp == .orderedAscending }
                return $0.id < $1.id
            }
        }
    }

    // MARK: - JSON Export / Import Planning

    public static func makeExportBundle(
        from labels: [MailLabel],
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> LabelExportBundle {
        let ordered = sortedLabels(labels, by: .manual)
        let items = ordered.enumerated().map { idx, label in
            LabelExportItem(
                name: label.name,
                color: MailLabel.normalizedColor(label.color),
                position: Int64(idx)
            )
        }
        return LabelExportBundle(
            schemaVersion: LabelExportBundle.currentSchemaVersion,
            exportedAtTs: nowTs,
            labels: items
        )
    }

    public static func encodeExportBundle(_ bundle: LabelExportBundle) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(bundle)
    }

    public static func previewImport(
        from data: Data,
        existingLabels: [MailLabel]
    ) throws -> LabelImportPreview {
        let decoder = JSONDecoder()
        let bundle: LabelExportBundle
        do {
            bundle = try decoder.decode(LabelExportBundle.self, from: data)
        } catch {
            throw LabelBundleError.malformedJSON(error.localizedDescription)
        }

        guard bundle.schemaVersion >= 1 && bundle.schemaVersion <= LabelExportBundle.currentSchemaVersion else {
            throw LabelBundleError.unsupportedSchema(bundle.schemaVersion)
        }

        var seenLower = Set(existingLabels.map {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        })
        var nextPosition = (existingLabels.map(\.position).max() ?? -1) + 1
        var toImport: [MailLabel] = []
        var dupSkipped = 0
        var invalidSkipped = 0

        for item in bundle.labels {
            let trimmedName = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard MailLabel.isValidName(trimmedName) else {
                invalidSkipped += 1
                continue
            }
            let lower = trimmedName.lowercased()
            guard seenLower.insert(lower).inserted else {
                dupSkipped += 1
                continue
            }
            let label = MailLabel(
                id: "",
                name: trimmedName,
                color: MailLabel.normalizedColor(item.color),
                position: nextPosition
            )
            toImport.append(label)
            nextPosition += 1
        }

        return LabelImportPreview(
            schemaVersion: bundle.schemaVersion,
            labelsToImport: toImport,
            duplicateSkippedCount: dupSkipped,
            invalidSkippedCount: invalidSkipped
        )
    }

    // MARK: - Demo Mode In-Memory Simulation

    public static func simulateDemoMerge(
        labels: [MailLabel],
        sourceIds: [String],
        targetId: String,
        deleteSources: Bool,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> LabelMergeResult? {
        let cleanTarget = targetId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTarget.isEmpty,
              let targetIndex = labels.firstIndex(where: { $0.id == cleanTarget }) else {
            return nil
        }

        var uniqueSources: [String] = []
        var seen = Set<String>()
        for raw in sourceIds {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if trimmed == cleanTarget { return nil }
            if seen.insert(trimmed).inserted {
                guard labels.contains(where: { $0.id == trimmed }) else { return nil }
                uniqueSources.append(trimmed)
            }
        }
        guard !uniqueSources.isEmpty else { return nil }

        let sourceSet = Set(uniqueSources)
        let migratedCount = labels
            .filter { sourceSet.contains($0.id) }
            .reduce(0) { $0 + Int($1.messageCount) }

        var nextLabels = labels
        nextLabels[targetIndex].messageCount &+= UInt64(migratedCount)
        nextLabels[targetIndex].updatedAtTs = nowTs
        let updatedTarget = nextLabels[targetIndex]

        if deleteSources {
            nextLabels.removeAll { sourceSet.contains($0.id) }
        }

        return LabelMergeResult(
            mergedSourceCount: uniqueSources.count,
            migratedLinks: migratedCount,
            targetLabel: updatedTarget,
            labels: nextLabels
        )
    }

    public static func simulateDemoReorder(
        labels: [MailLabel],
        orderedIds: [String],
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [MailLabel] {
        let byId = Dictionary(uniqueKeysWithValues: labels.map { ($0.id, $0) })
        var seen = Set<String>()
        var ordered: [MailLabel] = []

        for raw in orderedIds {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if let item = byId[trimmed], seen.insert(trimmed).inserted {
                ordered.append(item)
            }
        }
        for item in sortedLabels(labels, by: .manual) where seen.insert(item.id).inserted {
            ordered.append(item)
        }

        return ordered.enumerated().map { idx, item in
            var copy = item
            if copy.position != Int64(idx) {
                copy.position = Int64(idx)
                copy.updatedAtTs = nowTs
            }
            return copy
        }
    }
}
