import Foundation
import PlumeModels

public struct SenderNoteEntry: Codable, Sendable, Equatable {
    public var email: String
    public var note: String
    public var updatedAtTs: Int64

    public init(email: String, note: String, updatedAtTs: Int64) {
        self.email = email
        self.note = note
        self.updatedAtTs = updatedAtTs
    }
}

/// Thread-safe, 100% local private CRM note store keyed by normalized sender email.
/// Notes are stored atomically in JSON and never sent to any mail server.
public final class SenderNotesStore: @unchecked Sendable {
    private struct PersistedPayload: Codable {
        var version: Int = 1
        var notes: [String: SenderNoteEntry]
    }

    private let lock = NSLock()
    private let storageURL: URL
    private var notesByEmail: [String: SenderNoteEntry] = [:]

    public static func defaultStorageURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isDemoMode: Bool = false,
        commandLineArguments: [String] = CommandLine.arguments,
        pid: Int32 = ProcessInfo.processInfo.processIdentifier
    ) -> URL {
        if let rawHome = environment["PLUME_HOME"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawHome.isEmpty {
            return URL(fileURLWithPath: rawHome, isDirectory: true)
                .appendingPathComponent("sender-notes.json")
        }
        if isDemoMode || commandLineArguments.contains("--demo") {
            return FileManager.default.temporaryDirectory
                .appendingPathComponent("plume-demo-\(pid)", isDirectory: true)
                .appendingPathComponent("sender-notes.json")
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("PlumeMail", isDirectory: true)
            .appendingPathComponent("sender-notes.json")
    }

    public init(storageURL: URL? = nil) {
        self.storageURL = storageURL ?? Self.defaultStorageURL()
        loadFromDisk()
    }

    /// Returns the persisted private note for `email`, or an empty string if none exists.
    public func note(for email: String) -> String {
        let normalized = Self.normalizeEmail(email)
        guard !normalized.isEmpty else { return "" }
        lock.lock()
        defer { lock.unlock() }
        return notesByEmail[normalized]?.note ?? ""
    }

    /// Returns the last update timestamp (epoch seconds) for `email`, if a note exists.
    public func updatedAtTs(for email: String) -> Int64? {
        let normalized = Self.normalizeEmail(email)
        guard !normalized.isEmpty else { return nil }
        lock.lock()
        defer { lock.unlock() }
        return notesByEmail[normalized]?.updatedAtTs
    }

    /// Returns a snapshot of all stored notes keyed by normalized email.
    public func allNotes() -> [String: String] {
        lock.lock()
        defer { lock.unlock() }
        return notesByEmail.mapValues(\.note)
    }

    /// Saves a private note for `email`. Empty or whitespace-only text removes the note.
    @discardableResult
    public func saveNote(
        _ text: String,
        for email: String,
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> Bool {
        let normalized = Self.normalizeEmail(email)
        guard !normalized.isEmpty, ContactsDirectoryBuilder.isValidContactEmail(normalized) else {
            return false
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        lock.lock()
        defer { lock.unlock() }

        if trimmed.isEmpty {
            let removed = notesByEmail.removeValue(forKey: normalized) != nil
            if removed {
                persistLocked()
            }
            return true
        }

        notesByEmail[normalized] = SenderNoteEntry(
            email: normalized,
            note: trimmed,
            updatedAtTs: now
        )
        persistLocked()
        return true
    }

    /// Pre-populates realistic local private notes for demo senders when running in `--demo` mode.
    @discardableResult
    public func seedDemoNotesIfEmpty(
        isDemoMode: Bool,
        localeCode: String = "en",
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> Bool {
        guard isDemoMode else { return false }
        lock.lock()
        defer { lock.unlock() }
        guard notesByEmail.isEmpty else { return false }

        let isZh = localeCode.lowercased().hasPrefix("zh")
        let seeds: [(String, String)] = isZh
            ? [
                ("zhiyao.lin@studio.example.com", "设计评审负责人；偏好简明条列结论与直接附件链接，每周四下午同步版本节奏。"),
                ("alex.chen@gmail.com", "外部产品顾问；通常在工作日晚间回复，沟通聚焦关键体验取舍。"),
                ("david@partner.dev", "合作方工程对接人；涉及联调排期时附带环境版本更高效。"),
                ("team@studio.example.com", "工作室核心项目组别名；发版前需同步变更摘要。"),
            ]
            : [
                ("zhiyao.lin@studio.example.com", "Design review lead; prefers concise bullet takeaways and direct attachment links. Weekly release sync on Thursdays."),
                ("alex.chen@gmail.com", "External product advisor; usually replies in the evening, focuses on UX tradeoffs."),
                ("david@partner.dev", "Partner engineering lead; include build tag when coordinating integration windows."),
                ("team@studio.example.com", "Core studio alias; share release summary before tagging builds."),
            ]

        for (rawEmail, noteText) in seeds {
            let norm = Self.normalizeEmail(rawEmail)
            notesByEmail[norm] = SenderNoteEntry(email: norm, note: noteText, updatedAtTs: now)
        }
        persistLocked()
        return true
    }

    // MARK: - Private Helpers

    private static func normalizeEmail(_ raw: String) -> String {
        ContactsDirectoryBuilder.normalizeEmail(raw)
    }

    private func loadFromDisk() {
        lock.lock()
        defer { lock.unlock() }
        guard FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let payload = try? JSONDecoder().decode(PersistedPayload.self, from: data) else {
            return
        }
        var normalizedMap: [String: SenderNoteEntry] = [:]
        for (rawKey, entry) in payload.notes {
            let norm = Self.normalizeEmail(entry.email.isEmpty ? rawKey : entry.email)
            let trimmedNote = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !norm.isEmpty,
                  ContactsDirectoryBuilder.isValidContactEmail(norm),
                  !trimmedNote.isEmpty else {
                continue
            }
            normalizedMap[norm] = SenderNoteEntry(
                email: norm,
                note: trimmedNote,
                updatedAtTs: entry.updatedAtTs
            )
        }
        notesByEmail = normalizedMap
    }

    private func persistLocked() {
        let dir = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let payload = PersistedPayload(version: 1, notes: notesByEmail)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(payload) else { return }
        try? data.write(to: storageURL, options: [.atomic])
    }
}
