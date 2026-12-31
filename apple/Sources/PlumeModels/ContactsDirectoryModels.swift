import Foundation

public enum ContactsDirectoryFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case vip
    case pinned

    public var id: String { rawValue }
}

public enum ContactsDirectorySort: String, CaseIterable, Identifiable, Sendable {
    case frequency
    case recent
    case name

    public var id: String { rawValue }
}

public enum DirectoryContactSource: String, Codable, Sendable, Equatable, Hashable {
    case mailbox
    case sent
    case pinned
    case manual
    case vipOnly
}

public struct DirectoryContactRecord: Identifiable, Equatable, Sendable, Hashable {
    public var id: String { email }
    public var email: String
    public var displayName: String
    public var interactionCount: Int
    public var lastUsedTs: Int64
    public var isVip: Bool
    public var isPinned: Bool
    public var source: DirectoryContactSource

    public init(
        email: String,
        displayName: String = "",
        interactionCount: Int = 0,
        lastUsedTs: Int64 = 0,
        isVip: Bool = false,
        isPinned: Bool = false,
        source: DirectoryContactSource = .mailbox
    ) {
        let normalized = ContactsDirectoryBuilder.normalizeEmail(email)
        self.email = normalized
        self.displayName = ContactsDirectoryBuilder.cleanDisplayName(displayName, email: normalized)
        self.interactionCount = max(0, interactionCount)
        self.lastUsedTs = lastUsedTs
        self.isVip = isVip
        self.isPinned = isPinned
        self.source = source
    }

    public var domain: String {
        guard let atIdx = email.lastIndex(of: "@") else { return "" }
        return String(email[email.index(after: atIdx)...])
    }

    public var effectiveTitle: String {
        displayName.isEmpty ? email : displayName
    }

    public var formattedRecipient: String {
        ContactSuggestion(
            email: email,
            displayName: displayName,
            interactionCount: max(1, interactionCount),
            lastUsedTs: lastUsedTs,
            isPinned: isPinned,
            source: .mailbox
        ).formattedRecipient
    }
}

public enum ContactsDirectoryBuilder {
    public static func normalizeEmail(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("mailto:") {
            return String(trimmed.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        if let parsed = AccountOnboardingHelper.parseRecipientAddress(trimmed) {
            return parsed.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        return trimmed.lowercased()
    }

    public static func isValidContactEmail(_ raw: String) -> Bool {
        let norm = normalizeEmail(raw)
        guard !norm.isEmpty else { return false }
        let forbidden = CharacterSet(charactersIn: "<>\",;\r\n\0")
        guard norm.rangeOfCharacter(from: forbidden) == nil else { return false }
        return AccountOnboardingHelper.isValidEmail(norm)
    }

    public static func cleanDisplayName(_ rawName: String?, email: String) -> String {
        guard let rawName else { return "" }
        var cleaned = rawName
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.count >= 2,
           (cleaned.first == "\"" && cleaned.last == "\"")
            || (cleaned.first == "'" && cleaned.last == "'") {
            cleaned = String(cleaned.dropFirst().dropLast())
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !cleaned.isEmpty, cleaned.lowercased() != email.lowercased() else { return "" }
        return cleaned
    }

    public static func merge(
        contacts: [ContactSuggestion],
        vipEmails: Set<String>
    ) -> [DirectoryContactRecord] {
        let normalizedVips = Set(
            vipEmails
                .map(normalizeEmail)
                .filter(isValidContactEmail)
        )

        var byEmail: [String: DirectoryContactRecord] = [:]

        for contact in contacts {
            let norm = normalizeEmail(contact.email)
            guard isValidContactEmail(norm) else { continue }
            let cleanName = cleanDisplayName(contact.displayName, email: norm)
            let isVip = normalizedVips.contains(norm)
            let mappedSource: DirectoryContactSource = switch contact.source {
            case .mailbox: .mailbox
            case .sent: .sent
            case .pinned: .pinned
            case .manual: .manual
            }

            if var existing = byEmail[norm] {
                existing.interactionCount = max(existing.interactionCount, contact.interactionCount)
                existing.lastUsedTs = max(existing.lastUsedTs, contact.lastUsedTs)
                existing.isPinned = existing.isPinned || contact.isPinned
                existing.isVip = existing.isVip || isVip
                if existing.displayName.isEmpty && !cleanName.isEmpty {
                    existing.displayName = cleanName
                } else if cleanName.count > existing.displayName.count {
                    existing.displayName = cleanName
                }
                if existing.isPinned {
                    existing.source = .pinned
                }
                byEmail[norm] = existing
            } else {
                byEmail[norm] = DirectoryContactRecord(
                    email: norm,
                    displayName: cleanName,
                    interactionCount: contact.interactionCount,
                    lastUsedTs: contact.lastUsedTs,
                    isVip: isVip,
                    isPinned: contact.isPinned,
                    source: mappedSource
                )
            }
        }

        for vipEmail in normalizedVips where byEmail[vipEmail] == nil {
            byEmail[vipEmail] = DirectoryContactRecord(
                email: vipEmail,
                displayName: "",
                interactionCount: 0,
                lastUsedTs: 0,
                isVip: true,
                isPinned: false,
                source: .vipOnly
            )
        }

        return Array(byEmail.values)
    }

    public static func demoSeedContacts(now: Int64) -> [ContactSuggestion] {
        [
            ContactSuggestion(email: "zhiyao.lin@studio.example.com", displayName: "Lin Zhiyao", interactionCount: 24, lastUsedTs: now - 1_800, isPinned: true, source: .pinned),
            ContactSuggestion(email: "alex.chen@gmail.com", displayName: "Alex Chen", interactionCount: 18, lastUsedTs: now - 5_400, isPinned: true, source: .pinned),
            ContactSuggestion(email: "david@partner.dev", displayName: "David Wu", interactionCount: 11, lastUsedTs: now - 14_400, isPinned: false, source: .sent),
            ContactSuggestion(email: "team@studio.example.com", displayName: "Plume Studio Team", interactionCount: 9, lastUsedTs: now - 43_200, isPinned: false, source: .mailbox),
            ContactSuggestion(email: "billing@stripe.com", displayName: "Stripe Billing", interactionCount: 4, lastUsedTs: now - 172_800, isPinned: false, source: .mailbox),
            ContactSuggestion(email: "editor@rustdigest.example", displayName: "Rust Digest", interactionCount: 3, lastUsedTs: now - 259_200, isPinned: false, source: .mailbox),
        ]
    }

    public static func filterAndSort(
        _ records: [DirectoryContactRecord],
        filter: ContactsDirectoryFilter,
        sort: ContactsDirectorySort,
        query: String
    ) -> [DirectoryContactRecord] {
        let foldedQuery = query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)

        let filtered = records.filter { record in
            switch filter {
            case .all:
                break
            case .vip:
                guard record.isVip else { return false }
            case .pinned:
                guard record.isPinned else { return false }
            }

            guard !foldedQuery.isEmpty else { return true }
            let emailFolded = record.email.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            let nameFolded = record.displayName.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            let domainFolded = record.domain.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            return emailFolded.contains(foldedQuery)
                || nameFolded.contains(foldedQuery)
                || domainFolded.contains(foldedQuery)
        }

        return filtered.sorted { lhs, rhs in
            switch sort {
            case .frequency:
                if lhs.interactionCount != rhs.interactionCount {
                    return lhs.interactionCount > rhs.interactionCount
                }
                if lhs.isVip != rhs.isVip {
                    return lhs.isVip && !rhs.isVip
                }
                if lhs.isPinned != rhs.isPinned {
                    return lhs.isPinned && !rhs.isPinned
                }
                if lhs.lastUsedTs != rhs.lastUsedTs {
                    return lhs.lastUsedTs > rhs.lastUsedTs
                }
                return lhs.email < rhs.email
            case .recent:
                if lhs.lastUsedTs != rhs.lastUsedTs {
                    return lhs.lastUsedTs > rhs.lastUsedTs
                }
                if lhs.interactionCount != rhs.interactionCount {
                    return lhs.interactionCount > rhs.interactionCount
                }
                return lhs.email < rhs.email
            case .name:
                let lhsName = lhs.effectiveTitle
                let rhsName = rhs.effectiveTitle
                let cmp = lhsName.localizedCaseInsensitiveCompare(rhsName)
                if cmp != .orderedSame {
                    return cmp == .orderedAscending
                }
                return lhs.email < rhs.email
            }
        }
    }
}

public struct ImportedContact: Equatable, Sendable, Hashable {
    public var email: String
    public var displayName: String
    public var isVip: Bool
    public var isPinned: Bool

    public init(
        email: String,
        displayName: String = "",
        isVip: Bool = false,
        isPinned: Bool = false
    ) {
        let normalized = ContactsDirectoryBuilder.normalizeEmail(email)
        self.email = normalized
        self.displayName = ContactsDirectoryBuilder.cleanDisplayName(displayName, email: normalized)
        self.isVip = isVip
        self.isPinned = isPinned
    }
}

public struct ContactsImportPreview: Equatable, Sendable {
    public var valid: [ImportedContact]
    public var skippedCount: Int

    public init(valid: [ImportedContact], skippedCount: Int) {
        self.valid = valid
        self.skippedCount = skippedCount
    }
}

public struct ContactsImportResult: Equatable, Sendable {
    public var addedCount: Int
    public var updatedCount: Int
    public var skippedCount: Int

    public init(addedCount: Int, updatedCount: Int, skippedCount: Int) {
        self.addedCount = addedCount
        self.updatedCount = updatedCount
        self.skippedCount = skippedCount
    }
}

public enum ContactsPortabilityCodec {
    // MARK: - vCard 3.0 / 4.0

    public static func exportVCard(_ records: [DirectoryContactRecord]) -> String {
        var cards: [String] = []
        cards.reserveCapacity(records.count)

        for record in records {
            let email = ContactsDirectoryBuilder.normalizeEmail(record.email)
            guard ContactsDirectoryBuilder.isValidContactEmail(email) else { continue }
            let name = ContactsDirectoryBuilder.cleanDisplayName(record.displayName, email: email)
            let fnValue = escapeVCardText(name.isEmpty ? email : name)
            let nValue = name.isEmpty ? ";;;;" : ";\(escapeVCardText(name));;;"

            var lines = [
                "BEGIN:VCARD",
                "VERSION:3.0",
                "FN:\(fnValue)",
                "N:\(nValue)",
                "EMAIL;TYPE=INTERNET:\(email)",
            ]

            var categories: [String] = []
            if record.isVip { categories.append("VIP") }
            if record.isPinned { categories.append("Pinned") }
            if !categories.isEmpty {
                lines.append("CATEGORIES:\(categories.joined(separator: ","))")
            }

            lines.append("END:VCARD")
            cards.append(lines.joined(separator: "\r\n"))
        }

        guard !cards.isEmpty else { return "" }
        return cards.joined(separator: "\r\n") + "\r\n"
    }

    public static func parseVCard(_ text: String) -> ContactsImportPreview {
        let unfoldedLines = unfoldVCardLines(text)
        var order: [String] = []
        var byEmail: [String: ImportedContact] = [:]
        var skippedCount = 0

        var inCard = false
        var cardFn = ""
        var cardN = ""
        var cardEmails: [String] = []
        var cardIsVip = false
        var cardIsPinned = false

        func flushCard() {
            guard inCard else { return }
            let resolvedName = cardFn.isEmpty ? cardN : cardFn
            if cardEmails.isEmpty {
                skippedCount += 1
            } else {
                for rawEmail in cardEmails {
                    let norm = ContactsDirectoryBuilder.normalizeEmail(rawEmail)
                    guard ContactsDirectoryBuilder.isValidContactEmail(norm) else {
                        skippedCount += 1
                        continue
                    }
                    let candidate = ImportedContact(
                        email: norm,
                        displayName: resolvedName,
                        isVip: cardIsVip,
                        isPinned: cardIsPinned
                    )
                    mergeImported(candidate, into: &byEmail, order: &order)
                }
            }
            inCard = false
            cardFn = ""
            cardN = ""
            cardEmails = []
            cardIsVip = false
            cardIsPinned = false
        }

        for rawLine in unfoldedLines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let upper = line.uppercased()

            if upper == "BEGIN:VCARD" {
                flushCard()
                inCard = true
                continue
            }
            if upper == "END:VCARD" {
                flushCard()
                continue
            }
            guard inCard, let colonIdx = line.firstIndex(of: ":") else { continue }

            let propPart = String(line[..<colonIdx])
            let valuePart = String(line[line.index(after: colonIdx)...])
            let basePropName = extractVCardPropertyName(propPart)

            switch basePropName {
            case "FN":
                let decoded = unescapeVCardText(valuePart).trimmingCharacters(in: .whitespacesAndNewlines)
                if !decoded.isEmpty { cardFn = decoded }
            case "N":
                if cardN.isEmpty {
                    cardN = parseVCardStructuredName(valuePart)
                }
            case "EMAIL":
                let trimmedVal = valuePart.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmedVal.isEmpty {
                    cardEmails.append(trimmedVal)
                }
            case "CATEGORIES":
                let tokens = valuePart
                    .split(separator: ",")
                    .map { unescapeVCardText(String($0)).trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                if tokens.contains("vip") { cardIsVip = true }
                if tokens.contains("pinned") { cardIsPinned = true }
            default:
                break
            }
        }
        flushCard()

        let valid = order.compactMap { byEmail[$0] }
        return ContactsImportPreview(valid: valid, skippedCount: skippedCount)
    }

    // MARK: - CSV (RFC 4180 + Spreadsheet Formula Injection Guard)

    public static func sanitizeCSVFormulaCell(_ value: String) -> String {
        guard let first = value.first else { return value }
        if first == "=" || first == "+" || first == "-" || first == "@" || first == "\t" || first == "\r" {
            return "'" + value
        }
        return value
    }

    public static func exportCSV(_ records: [DirectoryContactRecord]) -> String {
        var rows = ["name,email,vip,pinned"]
        rows.reserveCapacity(records.count + 1)

        for record in records {
            let email = ContactsDirectoryBuilder.normalizeEmail(record.email)
            guard ContactsDirectoryBuilder.isValidContactEmail(email) else { continue }
            let cleanName = ContactsDirectoryBuilder.cleanDisplayName(record.displayName, email: email)
            let safeName = escapeCSVField(sanitizeCSVFormulaCell(cleanName))
            let safeEmail = escapeCSVField(sanitizeCSVFormulaCell(email))
            let vipCell = record.isVip ? "true" : "false"
            let pinnedCell = record.isPinned ? "true" : "false"
            rows.append("\(safeName),\(safeEmail),\(vipCell),\(pinnedCell)")
        }

        return rows.joined(separator: "\n") + "\n"
    }

    public static func parseCSV(_ text: String) -> ContactsImportPreview {
        let stripped = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        let rows = parseRFC4180Rows(stripped)
            .filter { row in !row.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }
        guard !rows.isEmpty else {
            return ContactsImportPreview(valid: [], skippedCount: 0)
        }

        let mapping = resolveCSVHeaderMapping(firstRow: rows[0])
        let dataRows = mapping.hasHeader ? Array(rows.dropFirst()) : rows

        var order: [String] = []
        var byEmail: [String: ImportedContact] = [:]
        var skippedCount = 0

        for row in dataRows {
            guard let rawEmail = cell(row, at: mapping.emailIdx) else {
                skippedCount += 1
                continue
            }
            let norm = ContactsDirectoryBuilder.normalizeEmail(rawEmail)
            guard ContactsDirectoryBuilder.isValidContactEmail(norm) else {
                skippedCount += 1
                continue
            }

            let rawName: String
            if let nameIdx = mapping.nameIdx {
                rawName = cell(row, at: nameIdx) ?? ""
            } else if let firstIdx = mapping.firstNameIdx, let lastIdx = mapping.lastNameIdx {
                let first = (cell(row, at: firstIdx) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let last = (cell(row, at: lastIdx) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                rawName = [first, last].filter { !$0.isEmpty }.joined(separator: " ")
            } else {
                rawName = ""
            }

            let isVip = parseCSVBool(cell(row, at: mapping.vipIdx))
            let isPinned = parseCSVBool(cell(row, at: mapping.pinnedIdx))

            let candidate = ImportedContact(
                email: norm,
                displayName: rawName,
                isVip: isVip,
                isPinned: isPinned
            )
            mergeImported(candidate, into: &byEmail, order: &order)
        }

        let valid = order.compactMap { byEmail[$0] }
        return ContactsImportPreview(valid: valid, skippedCount: skippedCount)
    }

    // MARK: - Helpers

    private static func mergeImported(
        _ candidate: ImportedContact,
        into map: inout [String: ImportedContact],
        order: inout [String]
    ) {
        if var existing = map[candidate.email] {
            if existing.displayName.isEmpty && !candidate.displayName.isEmpty {
                existing.displayName = candidate.displayName
            }
            existing.isVip = existing.isVip || candidate.isVip
            existing.isPinned = existing.isPinned || candidate.isPinned
            map[candidate.email] = existing
        } else {
            map[candidate.email] = candidate
            order.append(candidate.email)
        }
    }

    private static func unfoldVCardLines(_ text: String) -> [String] {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let rawLines = normalized.components(separatedBy: "\n")
        var unfolded: [String] = []
        for raw in rawLines {
            if let first = raw.first, (first == " " || first == "\t"), !unfolded.isEmpty {
                unfolded[unfolded.count - 1].append(String(raw.dropFirst()))
            } else {
                unfolded.append(raw)
            }
        }
        return unfolded
    }

    private static func extractVCardPropertyName(_ rawProp: String) -> String {
        let beforeParams = rawProp.split(separator: ";", maxSplits: 1).first.map(String.init) ?? rawProp
        if let dotIdx = beforeParams.lastIndex(of: ".") {
            return String(beforeParams[beforeParams.index(after: dotIdx)...]).uppercased()
        }
        return beforeParams.uppercased()
    }

    private static func parseVCardStructuredName(_ rawN: String) -> String {
        let parts = rawN.split(separator: ";", omittingEmptySubsequences: false).map {
            unescapeVCardText(String($0)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let given = parts.count > 1 ? parts[1] : ""
        let family = parts.first ?? ""
        return [given, family].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func escapeVCardText(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\r\n", with: "\\n")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\n")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
    }

    private static func unescapeVCardText(_ value: String) -> String {
        var result = ""
        var escaped = false
        for ch in value {
            if escaped {
                switch ch {
                case "n", "N": result.append(" ")
                case "\\", ",", ";": result.append(ch)
                default: result.append(ch)
                }
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else {
                result.append(ch)
            }
        }
        if escaped {
            result.append("\\")
        }
        return result
    }

    private static func escapeCSVField(_ value: String) -> String {
        let needsQuotes = value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r")
        guard needsQuotes else { return value }
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }

    private static func parseRFC4180Rows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false

        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if inQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" {
                        field.append("\"")
                        i += 2
                        continue
                    }
                    inQuotes = false
                } else {
                    field.append(ch)
                }
            } else {
                if ch == "\"" && field.isEmpty {
                    inQuotes = true
                } else if ch == "," {
                    row.append(field)
                    field = ""
                } else if ch == "\r" {
                    if i + 1 < chars.count, chars[i + 1] == "\n" {
                        i += 1
                    }
                    row.append(field)
                    rows.append(row)
                    row = []
                    field = ""
                } else if ch == "\n" {
                    row.append(field)
                    rows.append(row)
                    row = []
                    field = ""
                } else {
                    field.append(ch)
                }
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        return rows
    }

    private struct CSVHeaderMapping {
        let hasHeader: Bool
        let nameIdx: Int?
        let firstNameIdx: Int?
        let lastNameIdx: Int?
        let emailIdx: Int
        let vipIdx: Int?
        let pinnedIdx: Int?
    }

    private static func resolveCSVHeaderMapping(firstRow: [String]) -> CSVHeaderMapping {
        let normalizedHeaders = firstRow.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
                .replacingOccurrences(of: "_", with: " ")
                .replacingOccurrences(of: "-", with: " ")
        }

        let emailAliases: Set<String> = [
            "email", "e mail", "e mail address", "email address", "mail", "address", "邮箱", "电子邮箱",
        ]
        let nameAliases: Set<String> = [
            "name", "display name", "full name", "fn", "姓名", "名称", "昵称",
        ]
        let firstAliases: Set<String> = ["first name", "given name", "名"]
        let lastAliases: Set<String> = ["last name", "family name", "surname", "姓"]
        let vipAliases: Set<String> = ["vip", "is vip", "isvip"]
        let pinnedAliases: Set<String> = ["pinned", "is pinned", "ispinned", "置顶"]

        if let emailIdx = normalizedHeaders.firstIndex(where: { emailAliases.contains($0) }) {
            return CSVHeaderMapping(
                hasHeader: true,
                nameIdx: normalizedHeaders.firstIndex(where: { nameAliases.contains($0) }),
                firstNameIdx: normalizedHeaders.firstIndex(where: { firstAliases.contains($0) }),
                lastNameIdx: normalizedHeaders.firstIndex(where: { lastAliases.contains($0) }),
                emailIdx: emailIdx,
                vipIdx: normalizedHeaders.firstIndex(where: { vipAliases.contains($0) }),
                pinnedIdx: normalizedHeaders.firstIndex(where: { pinnedAliases.contains($0) })
            )
        }

        // Headerless fallback: detect `name,email` vs `email`
        if firstRow.count >= 2, ContactsDirectoryBuilder.isValidContactEmail(firstRow[1]) {
            return CSVHeaderMapping(
                hasHeader: false,
                nameIdx: 0,
                firstNameIdx: nil,
                lastNameIdx: nil,
                emailIdx: 1,
                vipIdx: firstRow.count > 2 ? 2 : nil,
                pinnedIdx: firstRow.count > 3 ? 3 : nil
            )
        }
        if let firstEmailCol = firstRow.firstIndex(where: { ContactsDirectoryBuilder.isValidContactEmail($0) }) {
            return CSVHeaderMapping(
                hasHeader: false,
                nameIdx: nil,
                firstNameIdx: nil,
                lastNameIdx: nil,
                emailIdx: firstEmailCol,
                vipIdx: nil,
                pinnedIdx: nil
            )
        }

        return CSVHeaderMapping(
            hasHeader: true,
            nameIdx: firstRow.count >= 2 ? 0 : nil,
            firstNameIdx: nil,
            lastNameIdx: nil,
            emailIdx: firstRow.count >= 2 ? 1 : 0,
            vipIdx: firstRow.count > 2 ? 2 : nil,
            pinnedIdx: firstRow.count > 3 ? 3 : nil
        )
    }

    private static func cell(_ row: [String], at index: Int?) -> String? {
        guard let index, index >= 0, index < row.count else { return nil }
        return row[index]
    }

    private static func parseCSVBool(_ raw: String?) -> Bool {
        guard let raw else { return false }
        let val = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return val == "true" || val == "1" || val == "yes" || val == "y" || val == "vip" || val == "pinned" || val == "是"
    }
}

