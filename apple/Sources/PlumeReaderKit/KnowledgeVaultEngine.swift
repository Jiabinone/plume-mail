import Foundation
import PlumeModels

/// Pure, deterministic, 100% offline Obsidian Markdown Knowledge Vault compiler and safe disk writer.
public enum KnowledgeVaultEngine {

    // MARK: - Public Compilation API

    /// Compiles a `KnowledgeVaultPlan` from message summaries and optional hydrated `MessageDetail` records.
    public static func compile(
        summaries: [MessageSummary],
        detailsById: [String: MessageDetail] = [:],
        options: KnowledgeVaultOptions = KnowledgeVaultOptions(),
        localeCode: String = "en",
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> KnowledgeVaultPlan {
        let filteredSummaries = filterSummaries(summaries, scope: options.scope)
        guard !filteredSummaries.isEmpty else {
            return .empty
        }

        var usedSnippetFallback = false
        let resolvedItems: [MessageDetail] = filteredSummaries.map { summary in
            if let detail = detailsById[summary.id] {
                return detail
            }
            usedSnippetFallback = true
            return MessageDetail(
                summary: summary,
                cc: [],
                textBody: summary.snippet
            )
        }

        var plan = compile(
            details: resolvedItems,
            options: options,
            localeCode: localeCode,
            now: now,
            calendar: calendar
        )

        if usedSnippetFallback {
            let warning = KnowledgeVaultL10n.string("vault.md.warning.partial_body", localeCode: localeCode)
            if !plan.warnings.contains(warning) {
                plan = KnowledgeVaultPlan(
                    notes: plan.notes,
                    indexNote: plan.indexNote,
                    totalMessages: plan.totalMessages,
                    totalBytes: plan.totalBytes,
                    warnings: plan.warnings + [warning]
                )
            }
        }
        return plan
    }

    /// Compiles a `KnowledgeVaultPlan` directly from `MessageDetail` records.
    public static func compile(
        details: [MessageDetail],
        options: KnowledgeVaultOptions = KnowledgeVaultOptions(),
        localeCode: String = "en",
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> KnowledgeVaultPlan {
        let filteredDetails = filterDetails(details, scope: options.scope)
        guard !filteredDetails.isEmpty else {
            return .empty
        }

        let groups = groupDetails(filteredDetails, mode: options.groupingMode)
        var usedPaths: Set<String> = []
        var notes: [KnowledgeVaultNote] = []
        notes.reserveCapacity(groups.count)

        for group in groups {
            let note = buildNote(
                group: group,
                options: options,
                localeCode: localeCode,
                calendar: calendar,
                usedPaths: &usedPaths
            )
            notes.append(note)
        }

        let indexNote: KnowledgeVaultNote? = options.generateIndexMOC
            ? buildIndexMOC(
                notes: notes,
                totalMessages: filteredDetails.count,
                options: options,
                localeCode: localeCode,
                now: now,
                calendar: calendar
            )
            : nil

        let totalBytes = notes.reduce(0) { $0 + $1.byteCount } + (indexNote?.byteCount ?? 0)
        return KnowledgeVaultPlan(
            notes: notes,
            indexNote: indexNote,
            totalMessages: filteredDetails.count,
            totalBytes: totalBytes,
            warnings: []
        )
    }

    // MARK: - Safe Directory Writer

    /// Writes every file in `plan` as UTF-8 `.md` under `directoryURL`, strictly rejecting any path escape.
    public static func writeVault(
        plan: KnowledgeVaultPlan,
        to directoryURL: URL
    ) throws -> KnowledgeVaultWriteResult {
        guard !plan.isEmpty else {
            throw KnowledgeVaultError.emptyPlan
        }
        guard directoryURL.isFileURL else {
            throw KnowledgeVaultError.invalidDestinationDirectory
        }

        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        } catch {
            throw KnowledgeVaultError.writeFailed(error.localizedDescription)
        }

        let canonicalRoot = directoryURL.standardizedFileURL.resolvingSymlinksInPath()
        var rootIsDir: ObjCBool = false
        guard fileManager.fileExists(atPath: canonicalRoot.path, isDirectory: &rootIsDir), rootIsDir.boolValue else {
            throw KnowledgeVaultError.invalidDestinationDirectory
        }

        let files = plan.allFiles
        var writtenCount = 0
        var totalBytes = 0
        var indexURL: URL? = nil

        for note in files {
            let targetURL = try validatedDestinationURL(
                relativePath: note.relativePath,
                canonicalRoot: canonicalRoot,
                fileManager: fileManager
            )

            let parentURL = targetURL.deletingLastPathComponent()
            do {
                try fileManager.createDirectory(at: parentURL, withIntermediateDirectories: true)
                let resolvedParent = parentURL.resolvingSymlinksInPath()
                guard resolvedParent.path == canonicalRoot.path
                    || resolvedParent.path.hasPrefix(canonicalRoot.path + "/")
                else {
                    throw KnowledgeVaultError.unsafeRelativePath(note.relativePath)
                }

                let data = Data(note.markdownContent.utf8)
                try data.write(to: targetURL, options: .atomic)
                writtenCount += 1
                totalBytes += data.count
                if note.relativePath == "index.md" {
                    indexURL = targetURL
                }
            } catch let vaultError as KnowledgeVaultError {
                throw vaultError
            } catch {
                throw KnowledgeVaultError.writeFailed(error.localizedDescription)
            }
        }

        return KnowledgeVaultWriteResult(
            filesWritten: writtenCount,
            totalBytes: totalBytes,
            rootDirectoryURL: canonicalRoot,
            indexFileURL: indexURL
        )
    }

    /// Validates that `relativePath` is strictly relative and cannot escape `canonicalRoot`.
    static func validatedDestinationURL(
        relativePath: String,
        canonicalRoot: URL,
        fileManager: FileManager = .default
    ) throws -> URL {
        let trimmed = relativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.hasPrefix("/"),
              !trimmed.contains("\\"),
              !trimmed.contains("\0"),
              !trimmed.contains("://")
        else {
            throw KnowledgeVaultError.unsafeRelativePath(relativePath)
        }

        let components = trimmed.split(separator: "/", omittingEmptySubsequences: false)
        guard !components.isEmpty else {
            throw KnowledgeVaultError.unsafeRelativePath(relativePath)
        }
        for component in components {
            if component.isEmpty || component == "." || component == ".." {
                throw KnowledgeVaultError.unsafeRelativePath(relativePath)
            }
        }

        var candidate = canonicalRoot
        for component in components {
            candidate.appendPathComponent(String(component), isDirectory: false)
        }
        let standardized = candidate.standardizedFileURL
        guard standardized.path.hasPrefix(canonicalRoot.path + "/") else {
            throw KnowledgeVaultError.unsafeRelativePath(relativePath)
        }

        if fileManager.fileExists(atPath: standardized.path) {
            let resolvedExisting = standardized.resolvingSymlinksInPath()
            guard resolvedExisting.path.hasPrefix(canonicalRoot.path + "/") else {
                throw KnowledgeVaultError.unsafeRelativePath(relativePath)
            }
        }
        return standardized
    }

    // MARK: - Formatting & Filename Helpers

    /// Escapes a scalar string as a valid YAML double-quoted literal, preserving UTF-8 / CJK text.
    public static func yamlDoubleQuoted(_ raw: String) -> String {
        var out = "\""
        out.reserveCapacity(raw.count + 4)
        for scalar in raw.unicodeScalars {
            switch scalar.value {
            case 0x22: // "
                out.append("\\\"")
            case 0x5C: // \
                out.append("\\\\")
            case 0x0A: // \n
                out.append("\\n")
            case 0x0D: // \r
                out.append("\\r")
            case 0x09: // \t
                out.append("\\t")
            case 0x00..<0x20, 0x7F:
                out.append(String(format: "\\u%04X", scalar.value))
            default:
                out.unicodeScalars.append(scalar)
            }
        }
        out.append("\"")
        return out
    }

    /// Formats a sender as either an Obsidian `[[Wikilink]]` or clean plain text.
    public static func formatSender(
        _ address: EmailAddress,
        style: VaultLinkStyle,
        localeCode: String = "en",
        redactSensitiveData: Bool = false
    ) -> String {
        let effectiveAddress: EmailAddress
        if redactSensitiveData {
            effectiveAddress = EmailAddress(
                name: address.name.map { redactText($0) },
                address: redactText(address.address)
            )
        } else {
            effectiveAddress = address
        }
        let base = cleanSenderDisplayName(effectiveAddress, localeCode: localeCode)
        switch style {
        case .obsidianWikilink:
            let safeTarget = sanitizeWikilinkTarget(base)
            return "[[\(safeTarget)]]"
        case .plainText:
            return base
        }
    }

    /// Generates a deterministic, path-traversal-safe `.md` filename with a 6-hex collision guard.
    public static func safeNoteFilename(
        title: String,
        dateTs: Int64,
        stableSeed: String,
        pattern: VaultFilenamePattern,
        calendar: Calendar = .current
    ) -> String {
        let dateString = formatISODateOnly(ts: dateTs, calendar: calendar)
        let slug = safeSlug(title, maxLength: 52)
        let shortHash = stableShortHash(stableSeed)
        switch pattern {
        case .dateAndSubject:
            return "\(dateString)-\(slug)-\(shortHash).md"
        case .subjectFirst:
            return "\(slug)-\(dateString)-\(shortHash).md"
        }
    }

    // MARK: - Internal Compilation Helpers

    private static func filterSummaries(_ summaries: [MessageSummary], scope: VaultExportScope) -> [MessageSummary] {
        switch scope {
        case .providedSelection, .currentList:
            return summaries
        case .unreadOnly:
            return summaries.filter { !$0.isRead }
        case .starredOnly:
            return summaries.filter(\.isStarred)
        }
    }

    private static func filterDetails(_ details: [MessageDetail], scope: VaultExportScope) -> [MessageDetail] {
        switch scope {
        case .providedSelection, .currentList:
            return details
        case .unreadOnly:
            return details.filter { !$0.summary.isRead }
        case .starredOnly:
            return details.filter(\.summary.isStarred)
        }
    }

    private static func groupDetails(_ details: [MessageDetail], mode: VaultGroupingMode) -> [[MessageDetail]] {
        switch mode {
        case .perMessage:
            return details
                .sorted { lhs, rhs in
                    if lhs.summary.dateTs != rhs.summary.dateTs {
                        return lhs.summary.dateTs > rhs.summary.dateTs
                    }
                    return lhs.id < rhs.id
                }
                .map { [$0] }

        case .perThread:
            var buckets: [String: [MessageDetail]] = [:]
            for detail in details {
                let rawThread = detail.summary.threadId.trimmingCharacters(in: .whitespacesAndNewlines)
                let key = rawThread.isEmpty ? detail.id : rawThread
                buckets[key, default: []].append(detail)
            }
            return buckets.values
                .map { group in
                    group.sorted { lhs, rhs in
                        if lhs.summary.dateTs != rhs.summary.dateTs {
                            return lhs.summary.dateTs < rhs.summary.dateTs
                        }
                        return lhs.id < rhs.id
                    }
                }
                .sorted { lhs, rhs in
                    let lhsLatest = lhs.last?.summary.dateTs ?? 0
                    let rhsLatest = rhs.last?.summary.dateTs ?? 0
                    if lhsLatest != rhsLatest {
                        return lhsLatest > rhsLatest
                    }
                    let lhsKey = lhs.first?.summary.threadId ?? ""
                    let rhsKey = rhs.first?.summary.threadId ?? ""
                    return lhsKey < rhsKey
                }
        }
    }

    private static func buildNote(
        group: [MessageDetail],
        options: KnowledgeVaultOptions,
        localeCode: String,
        calendar: Calendar,
        usedPaths: inout Set<String>
    ) -> KnowledgeVaultNote {
        let first = group[0]
        let last = group[group.count - 1]
        let rawSubject = first.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackSubject = KnowledgeVaultL10n.string("vault.md.no_subject", localeCode: localeCode)
        let baseTitle = rawSubject.isEmpty ? fallbackSubject : rawSubject
        let noteTitle = options.redactSensitiveData ? redactText(baseTitle) : baseTitle

        let threadId = first.summary.threadId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? first.id
            : first.summary.threadId
        let dateStartTs = first.summary.dateTs
        let dateEndTs = last.summary.dateTs
        let stableSeed = options.groupingMode == .perThread ? "thread:\(threadId)" : "msg:\(first.id)"

        let baseFilename = safeNoteFilename(
            title: noteTitle,
            dateTs: dateEndTs,
            stableSeed: stableSeed,
            pattern: options.filenamePattern,
            calendar: calendar
        )
        let relativePath = deduplicatedRelativePath(
            folder: "notes",
            filename: baseFilename,
            usedPaths: &usedPaths
        )

        var uniqueSenders: [String] = []
        var seenSenderKeys: Set<String> = []
        var uniqueTags: [String] = ["plume-mail"]
        var seenTags: Set<String> = ["plume-mail"]

        for detail in group {
            let formattedSender = formatSender(
                detail.summary.from,
                style: options.linkStyle,
                localeCode: localeCode,
                redactSensitiveData: options.redactSensitiveData
            )
            let senderKey = formattedSender.lowercased()
            if !seenSenderKeys.contains(senderKey) {
                seenSenderKeys.insert(senderKey)
                uniqueSenders.append(formattedSender)
            }
            let catTag = sanitizeObsidianTag(detail.summary.category.rawValue)
            if !catTag.isEmpty, seenTags.insert(catTag).inserted {
                uniqueTags.append(catTag)
            }
            for label in detail.summary.labels {
                let tag = sanitizeObsidianTag(label.name)
                if !tag.isEmpty, seenTags.insert(tag).inserted {
                    uniqueTags.append(tag)
                }
            }
        }

        let dateStr = formatISODateOnly(ts: dateStartTs, calendar: calendar)
        let updatedStr = formatISO8601Timestamp(ts: dateEndTs)
        let primaryDeepLink = PlumeDeepLinkBuilder.messageURLString(
            id: last.id,
            accountId: last.summary.accountId
        )

        var lines: [String] = []
        if options.includeFrontmatter {
            lines.append("---")
            lines.append("title: \(yamlDoubleQuoted(noteTitle))")
            lines.append("date: \(yamlDoubleQuoted(dateStr))")
            lines.append("updated: \(yamlDoubleQuoted(updatedStr))")
            lines.append("thread_id: \(yamlDoubleQuoted(threadId))")
            lines.append("message_count: \(group.count)")
            lines.append("senders:")
            for sender in uniqueSenders {
                lines.append("  - \(yamlDoubleQuoted(sender))")
            }
            lines.append("tags:")
            for tag in uniqueTags {
                lines.append("  - \(yamlDoubleQuoted(tag))")
            }
            if options.includeDeepLink {
                lines.append("deep_link: \(yamlDoubleQuoted(primaryDeepLink))")
            }
            lines.append("---")
            lines.append("")
        }

        lines.append("# \(noteTitle)")
        lines.append("")

        let tagLine = uniqueTags.map { "#\($0)" }.joined(separator: " ")
        if !tagLine.isEmpty {
            lines.append(tagLine)
            lines.append("")
        }

        for (index, detail) in group.enumerated() {
            if group.count > 1 {
                let msgSubjectRaw = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
                let msgSubject = options.redactSensitiveData ? redactText(msgSubjectRaw) : msgSubjectRaw
                let headingTitle = msgSubject.isEmpty ? noteTitle : msgSubject
                lines.append("## \(index + 1). \(headingTitle)")
                lines.append("")
            }

            let senderFormatted = formatSender(
                detail.summary.from,
                style: options.linkStyle,
                localeCode: localeCode,
                redactSensitiveData: options.redactSensitiveData
            )
            let toList = detail.summary.to.map {
                formatSender(
                    $0,
                    style: options.linkStyle,
                    localeCode: localeCode,
                    redactSensitiveData: options.redactSensitiveData
                )
            }.joined(separator: ", ")
            let ccList = detail.cc.map {
                formatSender(
                    $0,
                    style: options.linkStyle,
                    localeCode: localeCode,
                    redactSensitiveData: options.redactSensitiveData
                )
            }.joined(separator: ", ")
            let msgTimestamp = formatHumanTimestamp(ts: detail.summary.dateTs, localeCode: localeCode, calendar: calendar)

            lines.append("- **\(KnowledgeVaultL10n.string("vault.md.from", localeCode: localeCode)):** \(senderFormatted)")
            if !toList.isEmpty {
                lines.append("- **\(KnowledgeVaultL10n.string("vault.md.to", localeCode: localeCode)):** \(toList)")
            }
            if !ccList.isEmpty {
                lines.append("- **\(KnowledgeVaultL10n.string("vault.md.cc", localeCode: localeCode)):** \(ccList)")
            }
            lines.append("- **\(KnowledgeVaultL10n.string("vault.md.date", localeCode: localeCode)):** \(msgTimestamp)")
            if options.includeDeepLink {
                let msgDeepLink = PlumeDeepLinkBuilder.messageURLString(
                    id: detail.id,
                    accountId: detail.summary.accountId
                )
                let linkLabel = KnowledgeVaultL10n.string("vault.md.open_in_plume", localeCode: localeCode)
                lines.append("- [\(linkLabel)](\(msgDeepLink))")
            }
            lines.append("")

            let bodyText = resolveBodyMarkdown(
                detail: detail,
                options: options,
                localeCode: localeCode
            )
            lines.append(bodyText)
            lines.append("")

            if options.includeAttachmentsTable, !detail.attachments.isEmpty {
                lines.append("### \(KnowledgeVaultL10n.string("vault.md.attachments_heading", localeCode: localeCode))")
                lines.append("")
                let colFile = KnowledgeVaultL10n.string("vault.md.col_filename", localeCode: localeCode)
                let colType = KnowledgeVaultL10n.string("vault.md.col_type", localeCode: localeCode)
                let colSize = KnowledgeVaultL10n.string("vault.md.col_size", localeCode: localeCode)
                lines.append("| \(colFile) | \(colType) | \(colSize) |")
                lines.append("| --- | --- | --- |")
                for att in detail.attachments {
                    let rawFilename = options.redactSensitiveData ? redactText(att.filename) : att.filename
                    let safeName = escapeMarkdownTableCell(rawFilename)
                    let safeType = escapeMarkdownTableCell(att.contentType)
                    let sizeText = ByteCountFormatter.string(fromByteCount: Int64(att.sizeBytes), countStyle: .file)
                    lines.append("| \(safeName) | \(safeType) | \(sizeText) |")
                }
                lines.append("")
            }

            if index < group.count - 1 {
                lines.append("---")
                lines.append("")
            }
        }

        let content = normalizeParagraphSpacing(lines.joined(separator: "\n")) + "\n"
        return KnowledgeVaultNote(
            relativePath: relativePath,
            title: noteTitle,
            threadId: threadId,
            messageIds: group.map(\.id),
            senders: uniqueSenders,
            labels: uniqueTags,
            dateStartTs: dateStartTs,
            dateEndTs: dateEndTs,
            markdownContent: content
        )
    }

    private static func buildIndexMOC(
        notes: [KnowledgeVaultNote],
        totalMessages: Int,
        options: KnowledgeVaultOptions,
        localeCode: String,
        now: Date,
        calendar: Calendar
    ) -> KnowledgeVaultNote {
        let title = KnowledgeVaultL10n.string("vault.md.moc_title", localeCode: localeCode)
        let nowTs = Int64(now.timeIntervalSince1970)
        let dateStr = formatISODateOnly(ts: nowTs, calendar: calendar)
        let updatedStr = formatISO8601Timestamp(ts: nowTs)
        let humanNow = formatHumanTimestamp(ts: nowTs, localeCode: localeCode, calendar: calendar)

        var senderCounts: [String: Int] = [:]
        var allTags: [String] = []
        var seenTags: Set<String> = []
        for note in notes {
            for sender in note.senders {
                senderCounts[sender, default: 0] += 1
            }
            for tag in note.labels where seenTags.insert(tag).inserted {
                allTags.append(tag)
            }
        }

        let sortedSenders = senderCounts.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.key.localizedCaseInsensitiveCompare(rhs.key) == .orderedAscending
        }

        var lines: [String] = []
        if options.includeFrontmatter {
            lines.append("---")
            lines.append("title: \(yamlDoubleQuoted(title))")
            lines.append("date: \(yamlDoubleQuoted(dateStr))")
            lines.append("updated: \(yamlDoubleQuoted(updatedStr))")
            lines.append("type: \"moc\"")
            lines.append("note_count: \(notes.count)")
            lines.append("message_count: \(totalMessages)")
            lines.append("tags:")
            lines.append("  - \"plume-mail\"")
            lines.append("  - \"moc\"")
            lines.append("---")
            lines.append("")
        }

        lines.append("# \(title)")
        lines.append("")
        lines.append(
            KnowledgeVaultL10n.format(
                "vault.md.moc_summary",
                localeCode: localeCode,
                Int64(notes.count),
                Int64(totalMessages),
                humanNow
            )
        )
        lines.append("")
        lines.append("## \(KnowledgeVaultL10n.string("vault.md.moc_notes_heading", localeCode: localeCode))")
        lines.append("")

        let colDate = KnowledgeVaultL10n.string("vault.md.moc_col_date", localeCode: localeCode)
        let colNote = KnowledgeVaultL10n.string("vault.md.moc_col_note", localeCode: localeCode)
        let colSenders = KnowledgeVaultL10n.string("vault.md.moc_col_senders", localeCode: localeCode)
        let colCount = KnowledgeVaultL10n.string("vault.md.moc_col_count", localeCode: localeCode)
        lines.append("| \(colDate) | \(colNote) | \(colSenders) | \(colCount) |")
        lines.append("| --- | --- | --- | ---: |")

        for note in notes {
            let noteDate = formatISODateOnly(ts: note.dateEndTs, calendar: calendar)
            let noteLink: String
            switch options.linkStyle {
            case .obsidianWikilink:
                let stem = note.relativePath.hasSuffix(".md")
                    ? String(note.relativePath.dropLast(3))
                    : note.relativePath
                let safeTitle = sanitizeWikilinkTarget(note.title)
                noteLink = "[[\(stem)\\|\(safeTitle)]]"
            case .plainText:
                noteLink = "[\(escapeMarkdownTableCell(note.title))](\(note.relativePath))"
            }
            let sendersCell = escapeMarkdownTableCell(note.senders.joined(separator: ", "))
            lines.append("| \(noteDate) | \(noteLink) | \(sendersCell) | \(note.messageIds.count) |")
        }

        if !sortedSenders.isEmpty {
            lines.append("")
            lines.append("## \(KnowledgeVaultL10n.string("vault.md.moc_senders_heading", localeCode: localeCode))")
            lines.append("")
            for (sender, count) in sortedSenders {
                let countText = KnowledgeVaultL10n.format(
                    "vault.md.moc_sender_count",
                    localeCode: localeCode,
                    Int64(count)
                )
                lines.append("- \(sender) — \(countText)")
            }
        }

        if !allTags.isEmpty {
            lines.append("")
            lines.append("## \(KnowledgeVaultL10n.string("vault.md.moc_tags_heading", localeCode: localeCode))")
            lines.append("")
            lines.append(allTags.map { "#\($0)" }.joined(separator: " "))
        }

        let content = normalizeParagraphSpacing(lines.joined(separator: "\n")) + "\n"
        return KnowledgeVaultNote(
            relativePath: "index.md",
            title: title,
            threadId: "moc-index",
            messageIds: notes.flatMap(\.messageIds),
            senders: sortedSenders.map(\.key),
            labels: allTags,
            dateStartTs: notes.map(\.dateStartTs).min() ?? nowTs,
            dateEndTs: notes.map(\.dateEndTs).max() ?? nowTs,
            markdownContent: content
        )
    }

    private static func resolveBodyMarkdown(
        detail: MessageDetail,
        options: KnowledgeVaultOptions,
        localeCode: String
    ) -> String {
        let trimmedPlain = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
        var rawBody: String
        if !trimmedPlain.isEmpty {
            rawBody = detail.textBody
        } else if let html = detail.sanitizedHtml ?? detail.htmlBody,
                  !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            rawBody = htmlToMarkdown(html)
        } else {
            rawBody = detail.summary.snippet
        }

        if options.stripQuotedReplies {
            let stripped = stripQuotedReplies(from: rawBody)
            if !stripped.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                rawBody = stripped
            }
        }

        if options.redactSensitiveData {
            rawBody = redactText(rawBody)
        }

        let normalized = normalizeParagraphSpacing(rawBody)
        if normalized.isEmpty {
            return KnowledgeVaultL10n.string("vault.md.empty_body_fallback", localeCode: localeCode)
        }
        return normalized
    }

    private static func redactText(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        let findings = MessageRedactionEngine.scanText(text, target: .body)
        return MessageRedactionEngine.applyRedaction(to: text, findings: findings)
    }

}
