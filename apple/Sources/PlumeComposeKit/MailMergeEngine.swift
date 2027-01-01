import Foundation
import PlumeModels

/// Scheduling pacing mode for Mail Merge outbox dispatch.
public enum MailMergePacing: String, CaseIterable, Codable, Sendable, Identifiable {
    case immediateUndo
    case stagger5s
    case stagger15s
    case stagger30s

    public var id: String { rawValue }

    /// Interval in seconds between consecutive recipients when staggered, or 0 for immediate undo window.
    public var intervalSeconds: Int64 {
        switch self {
        case .immediateUndo: return 0
        case .stagger5s: return 5
        case .stagger15s: return 15
        case .stagger30s: return 30
        }
    }

    public var l10nKey: String {
        switch self {
        case .immediateUndo: return "merge.pacing.immediate_undo"
        case .stagger5s: return "merge.pacing.stagger_5s"
        case .stagger15s: return "merge.pacing.stagger_15s"
        case .stagger30s: return "merge.pacing.stagger_30s"
        }
    }
}

public enum MailMergeInvalidRowReason: String, Codable, Sendable, Equatable, Hashable {
    case emptyEmail
    case invalidEmail
}

public struct MailMergeInvalidRow: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: Int { rowNumber }
    public let rowNumber: Int
    public let rawValue: String
    public let reason: MailMergeInvalidRowReason

    public init(rowNumber: Int, rawValue: String, reason: MailMergeInvalidRowReason) {
        self.rowNumber = rowNumber
        self.rawValue = rawValue
        self.reason = reason
    }
}

public struct MailMergeDuplicateRow: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: Int { rowNumber }
    public let rowNumber: Int
    public let email: String
    public let firstSeenRowNumber: Int

    public init(rowNumber: Int, email: String, firstSeenRowNumber: Int) {
        self.rowNumber = rowNumber
        self.email = email
        self.firstSeenRowNumber = firstSeenRowNumber
    }
}

public struct MailMergeRecipient: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let rowIndex: Int
    public let sourceRowNumber: Int
    public let email: String
    public let displayName: String?
    public let fields: [String: String]

    public init(
        rowIndex: Int,
        sourceRowNumber: Int,
        email: String,
        displayName: String?,
        fields: [String: String]
    ) {
        self.rowIndex = rowIndex
        self.sourceRowNumber = sourceRowNumber
        self.email = email
        self.displayName = displayName
        self.fields = fields
        self.id = "\(rowIndex):\(email)"
    }

    public var emailAddress: EmailAddress {
        let trimmedName = displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        return EmailAddress(
            name: (trimmedName?.isEmpty == false) ? trimmedName : nil,
            address: email
        )
    }
}

public struct MailMergeParseResult: Codable, Sendable, Equatable {
    public let delimiter: String
    public let headers: [String]
    public let emailColumn: String?
    public let recipients: [MailMergeRecipient]
    public let duplicateCount: Int
    public let cappedCount: Int
    public let invalidRows: [MailMergeInvalidRow]
    public let duplicateRows: [MailMergeDuplicateRow]

    public init(
        delimiter: String = ",",
        headers: [String] = [],
        emailColumn: String? = nil,
        recipients: [MailMergeRecipient] = [],
        duplicateCount: Int = 0,
        cappedCount: Int = 0,
        invalidRows: [MailMergeInvalidRow] = [],
        duplicateRows: [MailMergeDuplicateRow] = []
    ) {
        self.delimiter = delimiter
        self.headers = headers
        self.emailColumn = emailColumn
        self.recipients = recipients
        self.duplicateCount = duplicateCount
        self.cappedCount = cappedCount
        self.invalidRows = invalidRows
        self.duplicateRows = duplicateRows
    }

    public var isValid: Bool {
        emailColumn != nil && !recipients.isEmpty
    }
}

public struct MailMergeRenderedMessage: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { recipient.id }
    public let recipient: MailMergeRecipient
    public let subject: String
    public let textBody: String
    public let missingVariables: [String]
    public let idempotencyKey: String
    public let scheduledSendAtTs: Int64?

    public init(
        recipient: MailMergeRecipient,
        subject: String,
        textBody: String,
        missingVariables: [String],
        idempotencyKey: String,
        scheduledSendAtTs: Int64?
    ) {
        self.recipient = recipient
        self.subject = subject
        self.textBody = textBody
        self.missingVariables = missingVariables
        self.idempotencyKey = idempotencyKey
        self.scheduledSendAtTs = scheduledSendAtTs
    }
}

/// Pure-Swift RFC 4180 CSV/TSV parser, variable template renderer, and staggered
/// idempotent batch planner for Compose Mail Merge Studio.
public enum MailMergeEngine: Sendable {
    public static let defaultMaxRecipients: Int = 100

    private static let priorityEmailHeaders: [String] = [
        "email", "e-mail", "email_address", "mail", "to", "recipient", "address",
        "邮箱", "电子邮箱", "邮件地址", "邮件", "收件人",
    ]

    private static let emailHeaderSubstrings: [String] = [
        "email", "e-mail", "邮箱", "收件人", "邮件",
    ]

    private static let nameHeaderCandidates: [String] = [
        "name", "full_name", "fullname", "display_name", "recipient_name", "contact",
        "姓名", "名字", "联系人",
    ]

    // MARK: - RFC 4180 CSV/TSV Parsing

    public static func parseTable(
        rawText: String,
        maxRecipients: Int = defaultMaxRecipients
    ) -> MailMergeParseResult {
        let clampedMax = max(1, maxRecipients)
        var cleaned = rawText
        if cleaned.hasPrefix("\u{FEFF}") {
            cleaned.removeFirst()
        }
        cleaned = cleaned
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        guard !cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return MailMergeParseResult()
        }

        let delimiter = detectDelimiter(in: cleaned)
        let rows = parseDelimitedRows(cleaned, delimiter: delimiter)
            .filter { row in !row.allSatisfy { $0.isEmpty } }

        guard let rawHeaderRow = rows.first, !rawHeaderRow.isEmpty else {
            return MailMergeParseResult(delimiter: String(delimiter))
        }

        let headers = disambiguateHeaders(rawHeaderRow)
        let dataRows = Array(rows.dropFirst())
        guard let emailColIdx = detectEmailColumnIndex(headers: headers, dataRows: dataRows) else {
            return MailMergeParseResult(
                delimiter: String(delimiter),
                headers: headers,
                emailColumn: nil
            )
        }

        let emailColName = headers[emailColIdx]
        let nameColIdx = detectNameColumnIndex(headers: headers)
        let firstNameIdx = headers.firstIndex { $0.lowercased() == "first_name" || $0.lowercased() == "first" }
        let lastNameIdx = headers.firstIndex { $0.lowercased() == "last_name" || $0.lowercased() == "last" }

        var recipients: [MailMergeRecipient] = []
        var seenEmailFirstRow: [String: Int] = [:]
        var duplicateCount = 0
        var duplicateRows: [MailMergeDuplicateRow] = []
        var cappedCount = 0
        var invalidRows: [MailMergeInvalidRow] = []

        for (offset, row) in dataRows.enumerated() {
            let sourceRowNumber = offset + 1
            let rawEmailCell = emailColIdx < row.count ? row[emailColIdx] : ""
            if rawEmailCell.isEmpty {
                invalidRows.append(MailMergeInvalidRow(rowNumber: sourceRowNumber, rawValue: "", reason: .emptyEmail))
                continue
            }

            let parsedAddr = AccountOnboardingHelper.parseRecipientAddress(rawEmailCell)
            let normalizedEmail = (parsedAddr?.address ?? rawEmailCell)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()

            guard AccountOnboardingHelper.isValidEmail(normalizedEmail) else {
                invalidRows.append(
                    MailMergeInvalidRow(rowNumber: sourceRowNumber, rawValue: rawEmailCell, reason: .invalidEmail)
                )
                continue
            }

            if let firstRow = seenEmailFirstRow[normalizedEmail] {
                duplicateCount += 1
                duplicateRows.append(
                    MailMergeDuplicateRow(
                        rowNumber: sourceRowNumber,
                        email: normalizedEmail,
                        firstSeenRowNumber: firstRow
                    )
                )
                continue
            }
            seenEmailFirstRow[normalizedEmail] = sourceRowNumber

            if recipients.count >= clampedMax {
                cappedCount += 1
                continue
            }

            var fields: [String: String] = [:]
            for (colIdx, header) in headers.enumerated() {
                let value = colIdx < row.count ? row[colIdx] : ""
                fields[header] = value
            }

            let resolvedName = resolveDisplayName(
                row: row,
                nameColIdx: nameColIdx,
                firstNameIdx: firstNameIdx,
                lastNameIdx: lastNameIdx,
                parsedAddressName: parsedAddr?.name
            )

            recipients.append(
                MailMergeRecipient(
                    rowIndex: recipients.count,
                    sourceRowNumber: sourceRowNumber,
                    email: normalizedEmail,
                    displayName: resolvedName,
                    fields: fields
                )
            )
        }

        return MailMergeParseResult(
            delimiter: String(delimiter),
            headers: headers,
            emailColumn: emailColName,
            recipients: recipients,
            duplicateCount: duplicateCount,
            cappedCount: cappedCount,
            invalidRows: invalidRows,
            duplicateRows: duplicateRows
        )
    }

    static func detectDelimiter(in normalizedText: String) -> Character {
        var inQuotes = false
        var commaCount = 0
        var tabCount = 0
        var index = normalizedText.startIndex

        while index < normalizedText.endIndex {
            let ch = normalizedText[index]
            if ch == "\"" {
                let nextIdx = normalizedText.index(after: index)
                if inQuotes, nextIdx < normalizedText.endIndex, normalizedText[nextIdx] == "\"" {
                    index = normalizedText.index(after: nextIdx)
                    continue
                }
                inQuotes.toggle()
            } else if !inQuotes {
                if ch == "\n" {
                    if commaCount > 0 || tabCount > 0 { break }
                } else if ch == "," {
                    commaCount += 1
                } else if ch == "\t" {
                    tabCount += 1
                }
            }
            index = normalizedText.index(after: index)
        }

        return tabCount > commaCount ? "\t" : ","
    }

    static func parseDelimitedRows(_ text: String, delimiter: Character) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false
        var index = text.startIndex

        while index < text.endIndex {
            let ch = text[index]
            if inQuotes {
                if ch == "\"" {
                    let nextIdx = text.index(after: index)
                    if nextIdx < text.endIndex, text[nextIdx] == "\"" {
                        currentField.append("\"")
                        index = text.index(after: nextIdx)
                        continue
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.append(ch)
                }
            } else {
                if ch == "\"" && currentField.trimmingCharacters(in: .whitespaces).isEmpty {
                    currentField = ""
                    inQuotes = true
                } else if ch == delimiter {
                    currentRow.append(currentField.trimmingCharacters(in: .whitespacesAndNewlines))
                    currentField = ""
                } else if ch == "\n" {
                    currentRow.append(currentField.trimmingCharacters(in: .whitespacesAndNewlines))
                    rows.append(currentRow)
                    currentRow = []
                    currentField = ""
                } else {
                    currentField.append(ch)
                }
            }
            index = text.index(after: index)
        }

        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField.trimmingCharacters(in: .whitespacesAndNewlines))
            rows.append(currentRow)
        }

        return rows
    }

    // MARK: - Contacts Integration

    public static func csvFromContacts(_ contacts: [ContactSuggestion]) -> String {
        guard !contacts.isEmpty else { return "" }
        var lines: [String] = ["email,name,first_name"]
        for contact in contacts {
            let email = contact.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard AccountOnboardingHelper.isValidEmail(email) else { continue }
            let cleanName = contact.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = (cleanName.caseInsensitiveCompare(email) == .orderedSame) ? "" : cleanName
            let firstName = name.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? ""
            lines.append("\(escapeCsvField(email)),\(escapeCsvField(name)),\(escapeCsvField(firstName))")
        }
        return lines.count > 1 ? lines.joined(separator: "\n") : ""
    }

    public static func mergeContacts(_ contacts: [ContactSuggestion], intoRawCsv rawCsv: String) -> String {
        let parsed = parseTable(rawText: rawCsv, maxRecipients: 10_000)
        if parsed.headers.isEmpty || parsed.emailColumn == nil {
            return csvFromContacts(contacts)
        }

        let existingEmails = Set(parsed.recipients.map(\.email))
        let headers = parsed.headers
        let emailCol = parsed.emailColumn!
        let nameCol = detectNameColumnIndex(headers: headers).map { headers[$0] }
        let firstCol = headers.first { $0.lowercased() == "first_name" || $0.lowercased() == "first" }

        var newLines: [String] = []
        var seenInBatch = existingEmails
        for contact in contacts {
            let email = contact.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard AccountOnboardingHelper.isValidEmail(email),
                  seenInBatch.insert(email).inserted else {
                continue
            }
            let cleanName = contact.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = (cleanName.caseInsensitiveCompare(email) == .orderedSame) ? "" : cleanName
            let firstName = name.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? ""

            let rowCells = headers.map { header -> String in
                if header == emailCol { return escapeCsvField(email) }
                if header == nameCol { return escapeCsvField(name) }
                if header == firstCol { return escapeCsvField(firstName) }
                return ""
            }
            newLines.append(rowCells.joined(separator: parsed.delimiter))
        }

        guard !newLines.isEmpty else { return rawCsv }
        let trimmedBase = rawCsv.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedBase + "\n" + newLines.joined(separator: "\n")
    }

    // MARK: - Placeholder Extraction & Rendering

    public static func extractPlaceholders(from text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        var seen = Set<String>()
        var result: [String] = []

        for match in findPlaceholderMatches(in: text) {
            let parsed = parsePlaceholderInner(match.inner)
            guard !parsed.key.isEmpty else { continue }
            let norm = parsed.key.lowercased()
            if seen.insert(norm).inserted {
                result.append(parsed.key)
            }
        }
        return result
    }

    public static func renderTemplate(
        _ template: String,
        fields: [String: String]
    ) -> (rendered: String, missingVariables: [String]) {
        guard !template.isEmpty else { return ("", []) }

        var normalizedFields: [String: String] = [:]
        for (rawKey, rawVal) in fields {
            let norm = rawKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !norm.isEmpty else { continue }
            let trimmedVal = rawVal.trimmingCharacters(in: .whitespacesAndNewlines)
            if normalizedFields[norm] == nil || normalizedFields[norm]?.isEmpty == true {
                normalizedFields[norm] = trimmedVal
            }
        }

        let nsTemplate = template as NSString
        let matches = findPlaceholderMatches(in: template)
        guard !matches.isEmpty else { return (template, []) }

        var rendered = ""
        var cursor = 0
        var missingSeen = Set<String>()
        var missing: [String] = []

        for match in matches {
            if match.range.location > cursor {
                rendered += nsTemplate.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            }

            let parsed = parsePlaceholderInner(match.inner)
            if parsed.key.isEmpty {
                rendered += nsTemplate.substring(with: match.range)
            } else {
                let normKey = parsed.key.lowercased()
                if let value = normalizedFields[normKey], !value.isEmpty {
                    rendered += value
                } else if let fallback = parsed.fallback {
                    rendered += fallback
                } else {
                    rendered += "{{\(parsed.key)}}"
                    if missingSeen.insert(normKey).inserted {
                        missing.append(parsed.key)
                    }
                }
            }
            cursor = match.range.location + match.range.length
        }

        if cursor < nsTemplate.length {
            rendered += nsTemplate.substring(from: cursor)
        }
        return (rendered, missing)
    }

    public static func renderBatch(
        batchId: String,
        subjectTemplate: String,
        bodyTemplate: String,
        recipients: [MailMergeRecipient],
        pacing: MailMergePacing,
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [MailMergeRenderedMessage] {
        let cleanBatch = sanitizeBatchId(batchId)
        let interval = pacing.intervalSeconds

        return recipients.enumerated().map { idx, recipient in
            var mergedFields = recipient.fields
            if mergedFields["email"] == nil {
                mergedFields["email"] = recipient.email
            }
            if mergedFields["name"] == nil, let name = recipient.displayName, !name.isEmpty {
                mergedFields["name"] = name
            }

            let subjResult = renderTemplate(subjectTemplate, fields: mergedFields)
            let bodyResult = renderTemplate(bodyTemplate, fields: mergedFields)

            var missingSeen = Set<String>()
            var combinedMissing: [String] = []
            for key in subjResult.missingVariables + bodyResult.missingVariables {
                let norm = key.lowercased()
                if missingSeen.insert(norm).inserted {
                    combinedMissing.append(key)
                }
            }

            let key = "mm-\(cleanBatch)-\(recipient.rowIndex)-\(fnv1a64Hex(recipient.email))"
            let sendAt: Int64? = interval > 0 ? (now + Int64(idx + 1) * interval) : nil

            return MailMergeRenderedMessage(
                recipient: recipient,
                subject: subjResult.rendered,
                textBody: bodyResult.rendered,
                missingVariables: combinedMissing,
                idempotencyKey: key,
                scheduledSendAtTs: sendAt
            )
        }
    }

    // MARK: - Demo Sample Dataset

    public static func demoSampleCsv(localeCode: String) -> String {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return """
            email,name,company,role
            lin.wei@xinghe-ai.cn,林维,星河智能,产品副总裁
            chen.xi@northstar-vc.cn,陈曦,北极星创投,投资总监
            zhao.ming@cloudbridge.io,赵明,云桥科技,联合创始人
            su.yan@horizon-labs.cn,苏妍,地平线实验室,工程负责人
            """
        }
        return """
        email,name,company,role
        alex.chen@acme-partner.com,Alex Chen,Acme Partner,VP of Product
        maya.lin@northstar.vc,Maya Lin,Northstar Ventures,Partner
        david.park@cloudbridge.io,David Park,CloudBridge,Co-Founder
        claire.wu@horizonlabs.ai,Claire Wu,Horizon Labs,Head of Engineering
        """
    }

    public static func demoSampleTemplate(localeCode: String) -> (subject: String, body: String) {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return (
                subject: "写给 {{company}} 的 {{name}}：Plume Mail Q4 路线图同步",
                body: """
                {{name}} 你好，

                感谢你作为 {{company}} 的{{role}}一直关注我们的进展。本周我们刚完成新版本的测试，想和你单独同步下接下来的发布节奏。

                如果你下周方便，我可以顺便安排 15 分钟快速沟通。
                """
            )
        }
        return (
            subject: "Quick Q4 update for {{name}} at {{company}}",
            body: """
            Hi {{name}},

            Hope things are going smoothly in your role as {{role}} at {{company}}. I wanted to share a quick 1-on-1 update on our Q4 launch timeline.

            Let me know if you'd like to grab 15 minutes next week to walk through the new release.
            """
        )
    }

    // MARK: - Private Helpers

    private static func disambiguateHeaders(_ rawHeaders: [String]) -> [String] {
        var counts: [String: Int] = [:]
        var result: [String] = []
        for (idx, raw) in rawHeaders.enumerated() {
            let base = raw.isEmpty ? "col_\(idx + 1)" : raw
            let norm = base.lowercased()
            let count = (counts[norm] ?? 0) + 1
            counts[norm] = count
            result.append(count == 1 ? base : "\(base)_\(count)")
        }
        return result
    }

    private static func detectEmailColumnIndex(headers: [String], dataRows: [[String]]) -> Int? {
        let lowerHeaders = headers.map { $0.lowercased() }
        for target in priorityEmailHeaders {
            if let idx = lowerHeaders.firstIndex(of: target) {
                return idx
            }
        }
        for (idx, h) in lowerHeaders.enumerated() {
            if emailHeaderSubstrings.contains(where: { h.contains($0) }) {
                return idx
            }
        }
        // Fallback: inspect data rows for column with >= 50% valid email cells
        guard !dataRows.isEmpty else { return nil }
        var bestIdx: Int? = nil
        var bestHits = 0
        for colIdx in headers.indices {
            var nonEmpty = 0
            var hits = 0
            for row in dataRows.prefix(25) where colIdx < row.count {
                let cell = row[colIdx]
                guard !cell.isEmpty else { continue }
                nonEmpty += 1
                let addr = AccountOnboardingHelper.parseRecipientAddress(cell)?.address ?? cell
                if AccountOnboardingHelper.isValidEmail(addr) {
                    hits += 1
                }
            }
            if nonEmpty > 0 && hits * 2 >= nonEmpty && hits > bestHits {
                bestHits = hits
                bestIdx = colIdx
            }
        }
        return bestIdx
    }

    private static func detectNameColumnIndex(headers: [String]) -> Int? {
        let lowerHeaders = headers.map { $0.lowercased() }
        for candidate in nameHeaderCandidates {
            if let idx = lowerHeaders.firstIndex(of: candidate) {
                return idx
            }
        }
        return nil
    }

    private static func resolveDisplayName(
        row: [String],
        nameColIdx: Int?,
        firstNameIdx: Int?,
        lastNameIdx: Int?,
        parsedAddressName: String?
    ) -> String? {
        if let idx = nameColIdx, idx < row.count {
            let val = row[idx].trimmingCharacters(in: .whitespacesAndNewlines)
            if !val.isEmpty { return val }
        }
        let first = firstNameIdx.flatMap { $0 < row.count ? row[$0].trimmingCharacters(in: .whitespacesAndNewlines) : nil } ?? ""
        let last = lastNameIdx.flatMap { $0 < row.count ? row[$0].trimmingCharacters(in: .whitespacesAndNewlines) : nil } ?? ""
        let combined = [first, last].filter { !$0.isEmpty }.joined(separator: " ")
        if !combined.isEmpty { return combined }
        if let addrName = parsedAddressName?.trimmingCharacters(in: .whitespacesAndNewlines), !addrName.isEmpty {
            return addrName
        }
        return nil
    }

    private static func escapeCsvField(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\t") {
            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return value
    }

    private struct PlaceholderMatch {
        let range: NSRange
        let inner: String
    }

    private static func findPlaceholderMatches(in text: String) -> [PlaceholderMatch] {
        guard let regex = try? NSRegularExpression(pattern: "\\{\\{([^{}]+?)\\}\\}") else {
            return []
        }
        let nsText = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: nsText.length)).compactMap { match in
            guard match.numberOfRanges >= 2 else { return nil }
            let innerRange = match.range(at: 1)
            guard innerRange.location != NSNotFound else { return nil }
            return PlaceholderMatch(range: match.range, inner: nsText.substring(with: innerRange))
        }
    }

    private static func parsePlaceholderInner(_ inner: String) -> (key: String, fallback: String?) {
        if let pipeIdx = inner.firstIndex(of: "|") {
            let key = String(inner[..<pipeIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
            let fallback = String(inner[inner.index(after: pipeIdx)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return (key, fallback)
        }
        return (inner.trimmingCharacters(in: .whitespacesAndNewlines), nil)
    }

    private static func sanitizeBatchId(_ raw: String) -> String {
        let allowed = raw.unicodeScalars.filter { scalar in
            CharacterSet.alphanumerics.contains(scalar) || scalar == "-" || scalar == "_"
        }
        let cleaned = String(String.UnicodeScalarView(allowed))
        return cleaned.isEmpty ? "batch" : String(cleaned.prefix(40))
    }

    private static func fnv1a64Hex(_ input: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        let prime: UInt64 = 0x0100_0000_01b3
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash &*= prime
        }
        return String(format: "%016llx", hash)
    }
}
