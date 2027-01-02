import Foundation
import PlumeModels

/// Pure, transport-agnostic snapshot of a daemon-persisted SQLite glossary record.
public struct GlossarySyncRecordSnapshot: Identifiable, Codable, Sendable, Equatable {
    public var id: String
    public var sourceTerm: String
    public var targetTerm: String
    public var preserveOriginal: Bool
    public var note: String
    public var domain: String
    public var isEnabled: Bool
    public var updatedAtTs: Int64

    public init(
        id: String,
        sourceTerm: String,
        targetTerm: String = "",
        preserveOriginal: Bool = false,
        note: String = "",
        domain: String = "general",
        isEnabled: Bool = true,
        updatedAtTs: Int64 = 0
    ) {
        self.id = id
        self.sourceTerm = sourceTerm
        self.targetTerm = targetTerm
        self.preserveOriginal = preserveOriginal
        self.note = note
        self.domain = domain
        self.isEnabled = isEnabled
        self.updatedAtTs = updatedAtTs
    }

    public var effectivePreserveOriginal: Bool {
        preserveOriginal || targetTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func toGlossaryEntry() -> TranslationGlossaryEntry {
        let trimmedSource = sourceTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTarget = targetTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        let preserve = preserveOriginal || trimmedTarget.isEmpty
        return TranslationGlossaryEntry(
            id: UUID(uuidString: id) ?? UUID(),
            source: trimmedSource,
            target: preserve ? "" : trimmedTarget,
            preserveOriginal: preserve,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            isEnabled: isEnabled
        )
    }

    public static func from(
        _ entry: TranslationGlossaryEntry,
        domain: String = "general",
        updatedAtTs: Int64 = 0
    ) -> GlossarySyncRecordSnapshot {
        let trimmedSource = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTarget = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
        let preserve = entry.preserveOriginal || trimmedTarget.isEmpty
        return GlossarySyncRecordSnapshot(
            id: entry.id.uuidString,
            sourceTerm: trimmedSource,
            targetTerm: preserve ? "" : trimmedTarget,
            preserveOriginal: preserve,
            note: entry.note.trimmingCharacters(in: .whitespacesAndNewlines),
            domain: domain,
            isEnabled: entry.isEnabled,
            updatedAtTs: updatedAtTs
        )
    }
}

/// Live synchronization state between macOS local glossary store and Rust SQLite daemon.
public enum GlossarySyncState: Sendable, Equatable {
    case idle
    case syncing
    case synced(daemonCount: Int, enabledCount: Int, isDemoSeeded: Bool, syncedAt: Date)
    case offlineLocalOnly
    case error(String)

    public var isSyncing: Bool {
        if case .syncing = self { return true }
        return false
    }
}

/// Deterministic merge summary combining local `TranslationGlossaryStore` and SQLite daemon records.
public struct GlossaryMergeOutcome: Sendable, Equatable {
    public var mergedEntries: [TranslationGlossaryEntry]
    public var addedFromDaemon: Int
    public var pushedFromLocal: Int
    public var updated: Int

    public init(
        mergedEntries: [TranslationGlossaryEntry],
        addedFromDaemon: Int,
        pushedFromLocal: Int,
        updated: Int
    ) {
        self.mergedEntries = mergedEntries
        self.addedFromDaemon = addedFromDaemon
        self.pushedFromLocal = pushedFromLocal
        self.updated = updated
    }
}

/// Parsed result from a portable CSV or TSV terminology file.
public struct GlossaryCsvImportResult: Sendable, Equatable {
    public var entries: [TranslationGlossaryEntry]
    public var skippedRows: Int
    public var detectedDelimiter: String

    public init(
        entries: [TranslationGlossaryEntry],
        skippedRows: Int,
        detectedDelimiter: String
    ) {
        self.entries = entries
        self.skippedRows = skippedRows
        self.detectedDelimiter = detectedDelimiter
    }
}

/// Live preview of which persisted SQLite glossary rules match a probe text for daemon auto-injection.
public struct GlossaryMatchPreviewSnapshot: Sendable, Equatable {
    public var matchedRecords: [GlossarySyncRecordSnapshot]
    public var totalEnabledInStore: Int
    public var effectiveInjectionCount: Int
    public var isFromDaemon: Bool
    public var isDemoSeeded: Bool

    public init(
        matchedRecords: [GlossarySyncRecordSnapshot],
        totalEnabledInStore: Int,
        effectiveInjectionCount: Int,
        isFromDaemon: Bool,
        isDemoSeeded: Bool = false
    ) {
        self.matchedRecords = matchedRecords
        self.totalEnabledInStore = totalEnabledInStore
        self.effectiveInjectionCount = effectiveInjectionCount
        self.isFromDaemon = isFromDaemon
        self.isDemoSeeded = isDemoSeeded
    }
}
