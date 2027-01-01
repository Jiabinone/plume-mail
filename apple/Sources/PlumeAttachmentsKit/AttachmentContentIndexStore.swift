import Foundation
import PlumeModels

public final class AttachmentContentIndexStore: @unchecked Sendable {
    private struct PersistedPayload: Codable {
        var version: Int = 1
        var records: [AttachmentContentRecord]
    }

    private let lock = NSLock()
    private let storageURL: URL
    private let persistQueue = DispatchQueue(label: "com.plumemail.attachment-content-index.persist", qos: .utility)
    private var recordsById: [String: AttachmentContentRecord] = [:]
    private var isDirty: Bool = false
    private var pendingPersistWorkItem: DispatchWorkItem?

    public static func defaultStorageURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isDemoMode: Bool = false,
        commandLineArguments: [String] = CommandLine.arguments
    ) -> URL {
        let effectiveDemo = isDemoMode || commandLineArguments.contains("--demo")
        let filename = effectiveDemo ? "attachment-content-index-demo.json" : "attachment-content-index.json"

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

    public init(storageURL: URL? = nil) {
        self.storageURL = storageURL ?? Self.defaultStorageURL()
        loadFromDisk()
    }

    public func record(for id: String) -> AttachmentContentRecord? {
        lock.lock()
        defer { lock.unlock() }
        return recordsById[id]
    }

    public func upsert(_ record: AttachmentContentRecord) {
        lock.lock()
        recordsById[record.id] = record
        isDirty = true
        schedulePersistLocked()
        lock.unlock()
    }

    public func remove(id: String) {
        lock.lock()
        if recordsById.removeValue(forKey: id) != nil {
            isDirty = true
            schedulePersistLocked()
        }
        lock.unlock()
    }

    public func flush() {
        lock.lock()
        pendingPersistWorkItem?.cancel()
        pendingPersistWorkItem = nil
        if isDirty {
            persistLocked()
        }
        lock.unlock()
    }

    public func stats() -> AttachmentIndexStats {
        lock.lock()
        defer { lock.unlock() }
        var indexedCount = 0
        var noTextCount = 0
        var totalCharacters = 0
        for record in recordsById.values {
            switch record.status {
            case .indexed:
                indexedCount += 1
                totalCharacters += record.characterCount
            case .noText:
                noTextCount += 1
            case .skippedUnsafe, .skippedUnsupported, .skippedTooLarge, .failed:
                break
            }
        }
        return AttachmentIndexStats(
            indexedCount: indexedCount,
            noTextCount: noTextCount,
            totalCharacters: totalCharacters
        )
    }

    public func search(query: String, among ids: Set<String>? = nil) -> [String: AttachmentContentMatch] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return [:] }

        let tokens = trimmedQuery
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return [:] }

        lock.lock()
        let snapshot: [AttachmentContentRecord]
        if let ids {
            snapshot = ids.compactMap { recordsById[$0] }
        } else {
            snapshot = Array(recordsById.values)
        }
        lock.unlock()

        var results: [String: AttachmentContentMatch] = [:]
        for record in snapshot {
            guard record.status == .indexed, !record.extractedText.isEmpty else { continue }
            if let match = Self.matchRecord(record, fullQuery: trimmedQuery, tokens: tokens) {
                results[record.id] = match
            }
        }
        return results
    }

    @discardableResult
    public func seedDemoExcerptsIfEmpty(
        for items: [IndexedAttachmentItem],
        isDemoMode: Bool,
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> Int {
        guard isDemoMode, !items.isEmpty else { return 0 }

        lock.lock()
        defer { lock.unlock() }
        guard recordsById.isEmpty else { return 0 }

        var inserted = 0
        for item in items {
            guard AttachmentContentExtractor.isSupported(filename: item.filename, contentType: item.contentType) else {
                continue
            }
            let sample = Self.demoExcerpt(for: item)
            let record = AttachmentContentRecord(
                id: item.id,
                filename: item.filename,
                contentType: item.contentType,
                extractedText: sample.text,
                characterCount: sample.text.count,
                pageCount: sample.pageCount,
                status: .indexed,
                indexedAtTs: now
            )
            recordsById[record.id] = record
            inserted += 1
        }
        if inserted > 0 {
            isDirty = true
            persistLocked()
        }
        return inserted
    }

    // MARK: - Search & Snippet Construction

    private static func matchRecord(
        _ record: AttachmentContentRecord,
        fullQuery: String,
        tokens: [String]
    ) -> AttachmentContentMatch? {
        let text = record.extractedText
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]

        if let exactRange = text.range(of: fullQuery, options: options) {
            let count = countOccurrences(of: fullQuery, in: text, options: options)
            return buildMatch(recordId: record.id, in: text, targetRange: exactRange, matchCount: count)
        }

        var earliestRange: Range<String.Index>?
        for token in tokens {
            guard let found = text.range(of: token, options: options) else {
                return nil
            }
            if earliestRange == nil || found.lowerBound < earliestRange!.lowerBound {
                earliestRange = found
            }
        }

        guard let targetRange = earliestRange else { return nil }
        let matchedToken = String(text[targetRange])
        let count = countOccurrences(of: matchedToken, in: text, options: options)
        return buildMatch(recordId: record.id, in: text, targetRange: targetRange, matchCount: count)
    }

    private static func countOccurrences(
        of needle: String,
        in haystack: String,
        options: String.CompareOptions
    ) -> Int {
        guard !needle.isEmpty else { return 0 }
        var count = 0
        var searchStart = haystack.startIndex
        while searchStart < haystack.endIndex,
              let range = haystack.range(of: needle, options: options, range: searchStart..<haystack.endIndex) {
            count += 1
            if count >= 999 || range.upperBound >= haystack.endIndex {
                break
            }
            searchStart = range.upperBound
        }
        return max(1, count)
    }

    private static func buildMatch(
        recordId: String,
        in text: String,
        targetRange: Range<String.Index>,
        matchCount: Int
    ) -> AttachmentContentMatch {
        let maxLen = AttachmentContentLimits.defaultSnippetLength
        let leadingBudget = 50
        let startIndex = text.index(targetRange.lowerBound, offsetBy: -leadingBudget, limitedBy: text.startIndex)
            ?? text.startIndex
        let endIndex = text.index(startIndex, offsetBy: maxLen, limitedBy: text.endIndex)
            ?? text.endIndex

        let adjustedStart: String.Index
        if endIndex == text.endIndex && text.distance(from: startIndex, to: endIndex) < maxLen {
            adjustedStart = text.index(endIndex, offsetBy: -maxLen, limitedBy: text.startIndex) ?? text.startIndex
        } else {
            adjustedStart = startIndex
        }

        let finalStart = min(adjustedStart, targetRange.lowerBound)
        let finalEnd = max(endIndex, targetRange.upperBound)

        let rawSlice = String(text[finalStart..<finalEnd])
        let matchPrefixDist = text.distance(from: finalStart, to: targetRange.lowerBound)
        let matchCharCount = text.distance(from: targetRange.lowerBound, to: targetRange.upperBound)

        let hasPrefixEllipsis = finalStart > text.startIndex
        let hasSuffixEllipsis = finalEnd < text.endIndex

        let cleanedSlice = rawSlice.replacingOccurrences(of: "\n", with: " ")
        let snippet = "\(hasPrefixEllipsis ? "…" : "")\(cleanedSlice)\(hasSuffixEllipsis ? "…" : "")"

        let highlightStartOffset = (hasPrefixEllipsis ? 1 : 0) + matchPrefixDist
        guard let hiStart = snippet.index(snippet.startIndex, offsetBy: highlightStartOffset, limitedBy: snippet.endIndex),
              let hiEnd = snippet.index(hiStart, offsetBy: matchCharCount, limitedBy: snippet.endIndex) else {
            return AttachmentContentMatch(
                recordId: recordId,
                snippet: snippet,
                matchLocation: 0,
                matchLength: 0,
                matchCount: matchCount
            )
        }

        let utf16Location = snippet.utf16.distance(from: snippet.utf16.startIndex, to: hiStart.samePosition(in: snippet.utf16) ?? snippet.utf16.startIndex)
        let utf16Length = snippet.utf16.distance(
            from: hiStart.samePosition(in: snippet.utf16) ?? snippet.utf16.startIndex,
            to: hiEnd.samePosition(in: snippet.utf16) ?? snippet.utf16.startIndex
        )

        return AttachmentContentMatch(
            recordId: recordId,
            snippet: snippet,
            matchLocation: utf16Location,
            matchLength: utf16Length,
            matchCount: matchCount
        )
    }

    // MARK: - Demo Excerpts

    private static func demoExcerpt(for item: IndexedAttachmentItem) -> (text: String, pageCount: Int?) {
        let lowerName = item.filename.lowercased()
        if item.partId == "stripe-receipt-pdf" || lowerName.contains("stripe") {
            return (
                """
                Stripe Billing Receipt — Invoice INV-2026-4419
                Billed to: Jiabin (jiabin@gmail.com)
                Date: December 2026 | Status: Paid in full
                Plan: Plume Cloud Pro (Monthly) — $49.00 USD
                Payment Method: Visa **** 4242
                Reimbursement Note: 差旅报销与云服务月结凭证，可直接纳入本月差旅报销台账。
                """,
                1
            )
        }
        if item.partId == "cloudops-invoice-pdf" || lowerName.contains("cloudops") {
            return (
                """
                CloudOps Q1 Infrastructure Invoice & Master Services Addendum
                Customer: Plume Studio (jiabin@studio.example.com)
                Invoice No: CO-2026-Q1-0092 (Ref INV-2026-4419-B)
                Cluster: Dedicated ARM64 Production Nodes (4x) — Total Due: $1,280.00 USD
                Section 9.2 Termination: Either party may invoke termination for convenience with thirty (30) days prior written notice.
                """,
                2
            )
        }
        if item.partId == "0" || lowerName.contains("hig-checklist") {
            return (
                """
                Plume macOS HIG Checklist:
                1. 3-column NavigationSplitView with native vibrancy
                2. Critically damped springs (dampingFraction: 1.0)
                3. Remote tracking pixels blocked by default
                4. 差旅报销单与收据归档需在每月末前完成校验
                """,
                nil
            )
        }
        if item.partId == "1" || lowerName.contains("shortcuts") {
            return (
                """
                # Plume Keyboard Shortcuts
                - Cmd+N: Compose new email
                - Cmd+K: Command Palette & Quick Jump
                - J / K: Next / Previous Message
                - E: Archive | S: Snooze | /: Focus Search
                """,
                nil
            )
        }
        if item.partId == "invite-ics" || lowerName.hasSuffix(".ics") {
            return (
                """
                BEGIN:VCALENDAR
                SUMMARY:Q1 Design & Architecture Sync
                DESCRIPTION:Review PDF content search & NDA termination for convenience clause.
                LOCATION:Zoom Video Room
                END:VCALENDAR
                """,
                nil
            )
        }
        let isPdf = lowerName.hasSuffix(".pdf") || item.contentType.lowercased().contains("pdf")
        return (
            """
            Demo indexed document for \(item.filename)
            Reference: INV-2026-4419 | Clause: termination for convenience | 差旅报销单据归档示例
            """,
            isPdf ? 1 : nil
        )
    }

    // MARK: - Persistence

    private func schedulePersistLocked() {
        pendingPersistWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.flush()
        }
        pendingPersistWorkItem = workItem
        persistQueue.asyncAfter(deadline: .now() + 0.25, execute: workItem)
    }

    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let payload = try? JSONDecoder().decode(PersistedPayload.self, from: data) else {
            return
        }
        var map: [String: AttachmentContentRecord] = [:]
        for record in payload.records {
            map[record.id] = record
        }
        recordsById = map
    }

    private func persistLocked() {
        let dir = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let payload = PersistedPayload(
            records: recordsById.values.sorted { $0.id < $1.id }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(payload) else { return }
        if (try? data.write(to: storageURL, options: .atomic)) != nil {
            isDirty = false
        }
    }
}
