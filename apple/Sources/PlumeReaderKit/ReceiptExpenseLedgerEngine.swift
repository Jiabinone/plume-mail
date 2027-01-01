import Foundation
import PlumeModels
import os

public enum ExpenseCategory: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case cloudSaas = "cloud_saas"
    case travelTransport = "travel_transport"
    case diningOffice = "dining_office"
    case utilitiesTelecom = "utilities_telecom"
    case other = "other"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .cloudSaas: "cloud"
        case .travelTransport: "airplane"
        case .diningOffice: "fork.knife"
        case .utilitiesTelecom: "bolt.horizontal"
        case .other: "doc.text"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReceiptExpenseLedgerL10n.string("ledger.category.\(rawValue)", localeCode: localeCode)
    }
}

public enum ExpenseLedgerPeriod: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all = "all"
    case thisMonth = "this_month"
    case lastMonth = "last_month"
    case thisQuarter = "this_quarter"
    case thisYear = "this_year"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ReceiptExpenseLedgerL10n.string("ledger.period.\(rawValue)", localeCode: localeCode)
    }
}

public struct ReceiptLedgerOverride: Codable, Sendable, Equatable, Hashable {
    public var amount: Double?
    public var currency: String?
    public var category: ExpenseCategory?
    public var isIncluded: Bool

    public init(amount: Double? = nil, currency: String? = nil, category: ExpenseCategory? = nil, isIncluded: Bool = true) {
        self.amount = amount
        self.currency = currency
        self.category = category
        self.isIncluded = isIncluded
    }
}

public struct ReceiptLedgerEntry: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: String { "\(messageId)::\(partId)" }

    public let messageId: String
    public let accountId: String
    public let partId: String
    public let filename: String
    public let contentType: String
    public let sizeBytes: UInt64
    public let subject: String
    public let senderName: String
    public let senderAddr: String
    public let messageDateTs: Int64
    public let dateString: String
    public let vendor: String
    public let detectedAmount: Double?
    public let detectedCurrency: String?
    public let detectedCategory: ExpenseCategory
    public var amount: Double?
    public var currency: String?
    public var category: ExpenseCategory
    public var isIncluded: Bool

    public var messageDate: Date { Date(timeIntervalSince1970: TimeInterval(messageDateTs)) }

    public var effectiveCurrency: String {
        ReceiptExpenseLedgerEngine.normalizeCurrencyCode(currency ?? detectedCurrency ?? "USD")
    }

    public var formattedAmount: String? {
        guard let amount else { return nil }
        return ReceiptExpenseLedgerEngine.formatCurrencyAmount(amount, currency: effectiveCurrency)
    }

    public init(
        messageId: String, accountId: String, partId: String, filename: String, contentType: String,
        sizeBytes: UInt64, subject: String, senderName: String, senderAddr: String, messageDateTs: Int64,
        dateString: String, vendor: String, detectedAmount: Double?, detectedCurrency: String?,
        detectedCategory: ExpenseCategory, amount: Double?, currency: String?,
        category: ExpenseCategory, isIncluded: Bool
    ) {
        self.messageId = messageId
        self.accountId = accountId
        self.partId = partId
        self.filename = filename
        self.contentType = contentType
        self.sizeBytes = sizeBytes
        self.subject = subject
        self.senderName = senderName
        self.senderAddr = senderAddr
        self.messageDateTs = messageDateTs
        self.dateString = dateString
        self.vendor = vendor
        self.detectedAmount = detectedAmount
        self.detectedCurrency = detectedCurrency
        self.detectedCategory = detectedCategory
        self.amount = amount
        self.currency = currency
        self.category = category
        self.isIncluded = isIncluded
    }
}

public struct CurrencyTotal: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String { code }
    public let code: String
    public let amount: Double
    public let count: Int

    public init(code: String, amount: Double, count: Int) {
        self.code = code
        self.amount = amount
        self.count = count
    }

    public var formatted: String {
        ReceiptExpenseLedgerEngine.formatCurrencyAmount(amount, currency: code)
    }
}

public struct ReceiptLedgerSummary: Codable, Sendable, Equatable, Hashable {
    public let includedCount: Int
    public let totalCount: Int
    public let parsedCount: Int
    public let currencyTotals: [CurrencyTotal]

    public init(includedCount: Int, totalCount: Int, parsedCount: Int, currencyTotals: [CurrencyTotal]) {
        self.includedCount = includedCount
        self.totalCount = totalCount
        self.parsedCount = parsedCount
        self.currencyTotals = currencyTotals
    }

    public var formattedTotalsLine: String {
        currencyTotals.map(\.formatted).joined(separator: " · ")
    }
}

public enum ReceiptExpenseLedgerEngine {
    public static let supportedCurrencies: [String] = ["USD", "CNY", "EUR", "GBP", "HKD", "JPY"]

    private static let receiptKeywordRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\b(?:invoice|invoices|receipt|receipts|bill|billing|statement|reimbursement|expense|tax\s*invoice|itinerary)\b|发票|电子发票|账单|收据|报销|报销单|行程单|水电费)"#
    )
    private static let symbolAmountRegex = try! NSRegularExpression(
        pattern: #"(?i)(HK\$|US\$|[\$¥￥€£])\s*([0-9]{1,3}(?:[.,][0-9]{3})*(?:[.,][0-9]{1,2})?|[0-9]+(?:[.,][0-9]{1,2})?)(?![0-9])(?:\s*(USD|CNY|RMB|EUR|GBP|HKD|JPY)\b)?"#
    )
    private static let codeBeforeAmountRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(USD|CNY|RMB|EUR|GBP|HKD|JPY)\s*[:：]?\s*([0-9]{1,3}(?:[.,][0-9]{3})*(?:[.,][0-9]{1,2})?|[0-9]+(?:[.,][0-9]{1,2})?)(?![0-9])\b"#
    )
    private static let amountBeforeCodeRegex = try! NSRegularExpression(
        pattern: #"(?i)\b([0-9]{1,3}(?:[.,][0-9]{3})*(?:[.,][0-9]{1,2})?|[0-9]+(?:[.,][0-9]{1,2})?)\s*(USD|CNY|RMB|EUR|GBP|HKD|JPY)\b"#
    )
    private static let zhYuanRegex = try! NSRegularExpression(
        pattern: #"([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)(?![0-9])\s*(?:元|人民币)"#
    )
    private static let eligibleSubjectDocExtensions: Set<String> = [
        "pdf", "png", "jpg", "jpeg", "webp", "heic", "doc", "docx", "xls", "xlsx", "csv", "txt"
    ]

    // MARK: - Candidate Detection & Building

    public static func isReceiptCandidate(_ item: IndexedAttachmentItem) -> Bool {
        if item.category == .pdfInvoice { return true }
        if item.isInline { return false }
        if containsReceiptKeyword(item.filename) { return true }
        guard item.category != .archives else { return false }
        let ext = fileExtension(of: item.filename)
        return eligibleSubjectDocExtensions.contains(ext) && containsReceiptKeyword(item.subject)
    }

    public static func buildEntries(
        from items: [IndexedAttachmentItem],
        overrides: [String: ReceiptLedgerOverride],
        calendar: Calendar = .current
    ) -> [ReceiptLedgerEntry] {
        items
            .filter(isReceiptCandidate)
            .map { item in
                let dateStr = formatISODate(item.messageDate, calendar: calendar)
                let vendor = extractVendor(senderName: item.senderName, senderAddr: item.senderAddr, filename: item.filename)
                let parsed = extractCurrencyAndAmount(filename: item.filename, subject: item.subject)
                let detectedCategory = classifyCategory(vendor: vendor, subject: item.subject, filename: item.filename, senderAddr: item.senderAddr)
                let ov = overrides[item.id]

                return ReceiptLedgerEntry(
                    messageId: item.messageId, accountId: item.accountId, partId: item.partId,
                    filename: item.filename, contentType: item.contentType, sizeBytes: item.sizeBytes,
                    subject: item.subject, senderName: item.senderName, senderAddr: item.senderAddr,
                    messageDateTs: item.messageDateTs, dateString: dateStr, vendor: vendor,
                    detectedAmount: parsed.amount, detectedCurrency: parsed.currency, detectedCategory: detectedCategory,
                    amount: ov?.amount ?? parsed.amount,
                    currency: ov?.currency.map(normalizeCurrencyCode) ?? parsed.currency,
                    category: ov?.category ?? detectedCategory,
                    isIncluded: ov?.isIncluded ?? true
                )
            }
            .sorted { lhs, rhs in
                lhs.messageDateTs != rhs.messageDateTs ? lhs.messageDateTs > rhs.messageDateTs : lhs.id < rhs.id
            }
    }

    // MARK: - Filtering & Summarization

    public static func filterEntries(
        _ entries: [ReceiptLedgerEntry],
        period: ExpenseLedgerPeriod,
        category: ExpenseCategory?,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [ReceiptLedgerEntry] {
        entries.filter { entry in
            if let category, entry.category != category { return false }
            return matchesPeriod(entry.messageDate, period: period, referenceDate: referenceDate, calendar: calendar)
        }
    }

    public static func summarize(_ entries: [ReceiptLedgerEntry]) -> ReceiptLedgerSummary {
        var includedCount = 0
        var parsedCount = 0
        var groupedByCurrency: [String: (sum: Decimal, count: Int)] = [:]

        for entry in entries {
            if entry.amount != nil { parsedCount += 1 }
            guard entry.isIncluded else { continue }
            includedCount += 1
            guard let amount = entry.amount else { continue }

            let code = entry.effectiveCurrency
            let decimalAmount = Decimal(string: String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), amount)) ?? Decimal(amount)
            var current = groupedByCurrency[code] ?? (sum: 0, count: 0)
            current.sum += decimalAmount
            current.count += 1
            groupedByCurrency[code] = current
        }

        let totals = groupedByCurrency.keys.sorted().map { code in
            let bucket = groupedByCurrency[code]!
            return CurrencyTotal(code: code, amount: NSDecimalNumber(decimal: bucket.sum).doubleValue, count: bucket.count)
        }
        return ReceiptLedgerSummary(includedCount: includedCount, totalCount: entries.count, parsedCount: parsedCount, currencyTotals: totals)
    }

    // MARK: - CSV & Markdown Rendering

    public static func renderCSV(
        _ entries: [ReceiptLedgerEntry],
        includeUTF8BOM: Bool = true,
        includedOnly: Bool = true
    ) -> String {
        let rowsSource = includedOnly ? entries.filter(\.isIncluded) : entries
        var lines = ["Date,Vendor,Category,Currency,Amount,Filename,Subject,Sender"]

        for entry in rowsSource {
            let amountStr = entry.amount.map { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? ""
            let currencyCell = entry.amount != nil ? entry.effectiveCurrency : (entry.currency ?? "")
            let senderText = entry.senderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? entry.senderAddr
                : "\(entry.senderName) <\(entry.senderAddr)>"

            lines.append([
                csvCell(entry.dateString, neutralizeFormula: false),
                csvCell(entry.vendor, neutralizeFormula: true),
                csvCell(entry.category.localizedTitle(localeCode: "en"), neutralizeFormula: true),
                csvCell(currencyCell, neutralizeFormula: true),
                csvCell(amountStr, neutralizeFormula: false),
                csvCell(entry.filename, neutralizeFormula: true),
                csvCell(entry.subject, neutralizeFormula: true),
                csvCell(senderText, neutralizeFormula: true),
            ].joined(separator: ","))
        }

        let body = lines.joined(separator: "\r\n") + "\r\n"
        return includeUTF8BOM ? "\u{FEFF}" + body : body
    }

    public static func renderMarkdown(
        _ entries: [ReceiptLedgerEntry],
        localeCode: String,
        includedOnly: Bool = true
    ) -> String {
        let rowsSource = includedOnly ? entries.filter(\.isIncluded) : entries
        guard !rowsSource.isEmpty else {
            return ReceiptExpenseLedgerL10n.string("ledger.markdown.no_items", localeCode: localeCode)
        }

        let hDate = ReceiptExpenseLedgerL10n.string("ledger.col.date", localeCode: localeCode)
        let hVendor = ReceiptExpenseLedgerL10n.string("ledger.col.vendor", localeCode: localeCode)
        let hCategory = ReceiptExpenseLedgerL10n.string("ledger.col.category", localeCode: localeCode)
        let hAmount = ReceiptExpenseLedgerL10n.string("ledger.col.amount", localeCode: localeCode)
        let hFile = ReceiptExpenseLedgerL10n.string("ledger.col.file", localeCode: localeCode)

        var lines: [String] = [
            "| \(hDate) | \(hVendor) | \(hCategory) | \(hAmount) | \(hFile) |",
            "| --- | --- | --- | ---: | --- |",
        ]

        let unverified = ReceiptExpenseLedgerL10n.string("ledger.amount.unverified", localeCode: localeCode)
        for entry in rowsSource {
            let amountText = entry.formattedAmount ?? unverified
            let catTitle = entry.category.localizedTitle(localeCode: localeCode)
            let safeName = AttachmentCachePathSanitizer.safeFilename(entry.filename, fallbackPartId: entry.partId)
            lines.append("| \(escapeMarkdown(entry.dateString)) | \(escapeMarkdown(entry.vendor)) | \(escapeMarkdown(catTitle)) | \(escapeMarkdown(amountText)) | \(escapeMarkdown(safeName)) |")
        }

        let summary = summarize(rowsSource)
        let totalsText = summary.currencyTotals.isEmpty
            ? ReceiptExpenseLedgerL10n.string("ledger.summary.no_amounts", localeCode: localeCode)
            : summary.formattedTotalsLine
        lines.append("")
        lines.append(ReceiptExpenseLedgerL10n.format("ledger.markdown.total_summary", localeCode: localeCode, Int64(summary.includedCount), totalsText))
        return lines.joined(separator: "\n")
    }

    // MARK: - Standardized Safe Export Filename

    public static func standardizedExportFilename(
        for entry: ReceiptLedgerEntry,
        existingLowercased: inout Set<String>
    ) -> String {
        let safeDate = sanitizeFilenameToken(entry.dateString, fallback: "0000-00-00", maxLength: 16)
        let safeVendor = sanitizeFilenameToken(entry.vendor, fallback: "Vendor", maxLength: 40)

        let amountPart: String
        if let amount = entry.amount {
            let num = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), amount)
            let cur = sanitizeFilenameToken(entry.effectiveCurrency, fallback: "USD", maxLength: 8).uppercased()
            amountPart = "\(num)\(cur)"
        } else {
            amountPart = "Unverified"
        }

        let safeOriginal = AttachmentCachePathSanitizer.safeFilename(entry.filename, fallbackPartId: entry.partId)
        let rawExt = fileExtension(of: safeOriginal)
        let safeExt = (!rawExt.isEmpty && rawExt.count <= 12 && rawExt.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) })
            ? rawExt.lowercased()
            : "pdf"

        let baseStem = "\(safeDate)_\(safeVendor)_\(amountPart)"
        var candidate = "\(baseStem).\(safeExt)"
        var suffix = 2
        while existingLowercased.contains(candidate.lowercased()) {
            candidate = "\(baseStem)-\(suffix).\(safeExt)"
            suffix += 1
        }
        existingLowercased.insert(candidate.lowercased())
        return candidate
    }

    // MARK: - Formatting & Normalization Helpers

    public static func normalizeCurrencyCode(_ raw: String) -> String {
        let upper = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if upper == "RMB" { return "CNY" }
        return upper.isEmpty ? "USD" : upper
    }

    public static func formatCurrencyAmount(_ amount: Double, currency: String) -> String {
        let code = normalizeCurrencyCode(currency)
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.minimumFractionDigits = (code == "JPY" && amount.rounded() == amount) ? 0 : 2
        formatter.maximumFractionDigits = 2
        let num = formatter.string(from: NSNumber(value: amount)) ?? String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), amount)

        switch code {
        case "USD": return "$\(num)"
        case "CNY": return "¥\(num)"
        case "EUR": return "€\(num)"
        case "GBP": return "£\(num)"
        case "HKD": return "HK$\(num)"
        case "JPY": return "JPY \(num)"
        default: return "\(code) \(num)"
        }
    }

    public static func parseFlexibleAmount(_ raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let compact = trimmed.replacingOccurrences(of: " ", with: "")
        let hasDot = compact.contains(".")
        let hasComma = compact.contains(",")
        let normalized: String

        if hasDot && hasComma {
            if let lc = compact.lastIndex(of: ","), let ld = compact.lastIndex(of: "."), lc > ld {
                normalized = compact.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
            } else {
                normalized = compact.replacingOccurrences(of: ",", with: "")
            }
        } else if hasComma {
            let parts = compact.split(separator: ",", omittingEmptySubsequences: false)
            normalized = (parts.count == 2 && (1...2).contains(parts.last?.count ?? 0))
                ? compact.replacingOccurrences(of: ",", with: ".")
                : compact.replacingOccurrences(of: ",", with: "")
        } else {
            normalized = compact
        }

        guard let value = Double(normalized), value.isFinite, value >= 0 else { return nil }
        return value
    }

    // MARK: - Private Extraction Helpers

    private static func containsReceiptKeyword(_ text: String) -> Bool {
        receiptKeywordRegex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func fileExtension(of filename: String) -> String {
        let trimmed = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let dot = trimmed.lastIndex(of: "."), dot > trimmed.startIndex else { return "" }
        return String(trimmed[trimmed.index(after: dot)...]).lowercased()
    }

    private static func formatISODate(_ date: Date, calendar: Calendar) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", locale: Locale(identifier: "en_US_POSIX"), comps.year ?? 1970, comps.month ?? 1, comps.day ?? 1)
    }

    private static func extractVendor(senderName: String, senderAddr: String, filename: String) -> String {
        var cleaned = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.count >= 2,
           (cleaned.hasPrefix("\"") && cleaned.hasSuffix("\"")) || (cleaned.hasPrefix("'") && cleaned.hasSuffix("'")) {
            cleaned = String(cleaned.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let suffixPatterns = [
            #"\s+(?:Billing|Receipts|Receipt|Invoices|Invoice|Payments|Support|Notifications|No-?Reply)$"#,
            #"(?:账单|发票|账单通知|官方通知)$"#
        ]
        for pattern in suffixPatterns {
            if let stripped = cleaned.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
                let candidate = String(cleaned[..<stripped.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !candidate.isEmpty { cleaned = candidate }
            }
        }

        let genericNames: Set<String> = [
            "billing", "receipt", "receipts", "invoice", "invoices",
            "noreply", "no-reply", "notifications", "support", "payments", "ebill"
        ]
        if !cleaned.isEmpty && !genericNames.contains(cleaned.lowercased()) {
            return cleaned
        }

        if let at = senderAddr.lastIndex(of: "@") {
            let domain = String(senderAddr[senderAddr.index(after: at)...]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let labels = domain.split(separator: ".").map(String.init)
            let noise: Set<String> = ["mail", "billing", "noreply", "notify", "receipts", "em", "e", "accounts", "notice"]
            if let brand = labels.first(where: { !noise.contains($0) }) ?? labels.first, !brand.isEmpty {
                switch brand {
                case "aws", "amazonaws": return "AWS"
                case "gcp": return "GCP"
                case "ana": return "ANA"
                default: return brand.prefix(1).uppercased() + brand.dropFirst()
                }
            }
        }

        let safeFile = AttachmentCachePathSanitizer.safeFilename(filename, fallbackPartId: "receipt")
        if let dot = safeFile.lastIndex(of: ".") {
            let stem = String(safeFile[..<dot]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !stem.isEmpty { return stem }
        }
        return "Unknown"
    }

    private static func extractCurrencyAndAmount(filename: String, subject: String) -> (currency: String?, amount: Double?) {
        matchCurrencyAndAmount(in: filename) ?? matchCurrencyAndAmount(in: subject) ?? (nil, nil)
    }

    private static func matchCurrencyAndAmount(in text: String) -> (currency: String, amount: Double)? {
        let range = NSRange(text.startIndex..., in: text)

        if let m = symbolAmountRegex.firstMatch(in: text, range: range),
           let symRange = Range(m.range(at: 1), in: text),
           let numRange = Range(m.range(at: 2), in: text),
           let amount = parseFlexibleAmount(String(text[numRange])) {
            let rawSym = String(text[symRange]).uppercased()
            let code = Range(m.range(at: 3), in: text).map { normalizeCurrencyCode(String(text[$0])) } ?? currencyCode(forSymbol: rawSym)
            return (code, amount)
        }
        if let m = codeBeforeAmountRegex.firstMatch(in: text, range: range),
           let codeRange = Range(m.range(at: 1), in: text),
           let numRange = Range(m.range(at: 2), in: text),
           let amount = parseFlexibleAmount(String(text[numRange])) {
            return (normalizeCurrencyCode(String(text[codeRange])), amount)
        }
        if let m = amountBeforeCodeRegex.firstMatch(in: text, range: range),
           let numRange = Range(m.range(at: 1), in: text),
           let codeRange = Range(m.range(at: 2), in: text),
           let amount = parseFlexibleAmount(String(text[numRange])) {
            return (normalizeCurrencyCode(String(text[codeRange])), amount)
        }
        if let m = zhYuanRegex.firstMatch(in: text, range: range),
           let numRange = Range(m.range(at: 1), in: text),
           let amount = parseFlexibleAmount(String(text[numRange])) {
            return ("CNY", amount)
        }
        return nil
    }

    private static func currencyCode(forSymbol symbol: String) -> String {
        switch symbol.uppercased() {
        case "HK$": "HKD"
        case "US$", "$": "USD"
        case "¥", "￥": "CNY"
        case "€": "EUR"
        case "£": "GBP"
        default: "USD"
        }
    }

    private static func classifyCategory(vendor: String, subject: String, filename: String, senderAddr: String) -> ExpenseCategory {
        let corpus = "\(vendor) \(subject) \(filename) \(senderAddr)".lowercased()
        let travel = [
            "airline", "flight", "uber", "lyft", "didi", "grab", "railway", "train", "hotel", "airbnb",
            "booking.com", "expedia", "trip.com", "ctrip", "ana", "united", "delta", "lufthansa", "cathay",
            "itinerary", "e-ticket", "滴滴", "机票", "航班", "高铁", "火车", "酒店", "住宿", "差旅", "行程单", "出行"
        ]
        if travel.contains(where: { corpus.contains($0) }) { return .travelTransport }

        let utilities = [
            "verizon", "at&t", "t-mobile", "comcast", "spectrum", "vodafone", "csl", "hkcsl",
            "china mobile", "china unicom", "china telecom", "electric", "water bill", "internet",
            "broadband", "fiber", "telecom", "utility", "mobile bill", "宽带", "话费", "通信", "电信", "联通", "移动", "水费", "电费", "水电", "燃气", "物业"
        ]
        if utilities.contains(where: { corpus.contains($0) }) { return .utilitiesTelecom }

        let dining = [
            "starbucks", "coffee", "cafe", "restaurant", "dining", "lunch", "dinner", "catering",
            "doordash", "uber eats", "meituan", "staples", "ikea", "office supply", "餐饮", "咖啡", "午餐", "晚餐", "办公", "文具"
        ]
        if dining.contains(where: { corpus.contains($0) }) { return .diningOffice }

        let cloud = [
            "aws", "amazon web services", "gcp", "google cloud", "azure", "cloudflare", "vercel", "netlify",
            "heroku", "digitalocean", "linode", "hetzner", "stripe", "github", "gitlab", "figma", "notion",
            "slack", "linear", "openai", "anthropic", "cursor", "jetbrains", "adobe", "dropbox", "cloudops",
            "saas", "hosting", "cloud", "domain", "server", "api", "aliyun", "阿里云", "腾讯云", "云服务", "服务器", "域名", "订阅"
        ]
        if cloud.contains(where: { corpus.contains($0) }) { return .cloudSaas }

        return .other
    }

    private static func matchesPeriod(_ date: Date, period: ExpenseLedgerPeriod, referenceDate: Date, calendar: Calendar) -> Bool {
        switch period {
        case .all: return true
        case .thisMonth: return calendar.isDate(date, equalTo: referenceDate, toGranularity: .month)
        case .lastMonth:
            guard let prev = calendar.date(byAdding: .month, value: -1, to: referenceDate) else { return false }
            return calendar.isDate(date, equalTo: prev, toGranularity: .month)
        case .thisQuarter:
            let rc = calendar.dateComponents([.year, .month], from: referenceDate)
            let dc = calendar.dateComponents([.year, .month], from: date)
            guard let ry = rc.year, let rm = rc.month, let dy = dc.year, let dm = dc.month else { return false }
            return ry == dy && ((rm - 1) / 3) == ((dm - 1) / 3)
        case .thisYear: return calendar.isDate(date, equalTo: referenceDate, toGranularity: .year)
        }
    }

    private static func csvCell(_ raw: String, neutralizeFormula: Bool) -> String {
        var text = raw
        if neutralizeFormula && shouldNeutralizeFormula(text) { text = "'" + text }
        if text.contains(",") || text.contains("\"") || text.contains("\n") || text.contains("\r") {
            return "\"\(text.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return text
    }

    private static func shouldNeutralizeFormula(_ text: String) -> Bool {
        guard let first = text.first else { return false }
        if first == "=" || first == "+" || first == "-" || first == "@" || first == "\t" || first == "\r" { return true }
        if let nonSpace = text.drop(while: { $0 == " " }).first,
           nonSpace == "=" || nonSpace == "+" || nonSpace == "-" || nonSpace == "@" { return true }
        return false
    }

    private static func escapeMarkdown(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "|", with: "\\|")
    }

    private static func sanitizeFilenameToken(_ raw: String, fallback: String, maxLength: Int) -> String {
        let disallowed = CharacterSet(charactersIn: "/\\:*?\"<>|\0")
        var scalars: [UnicodeScalar] = []
        var lastWasDash = false

        for scalar in raw.unicodeScalars {
            if disallowed.contains(scalar) || scalar.value <= 0x1F || scalar.value == 0x7F || CharacterSet.whitespacesAndNewlines.contains(scalar) {
                if !lastWasDash && !scalars.isEmpty {
                    scalars.append("-")
                    lastWasDash = true
                }
            } else if scalar == "." {
                if !lastWasDash && !scalars.isEmpty {
                    scalars.append(scalar)
                    lastWasDash = false
                }
            } else {
                scalars.append(scalar)
                lastWasDash = (scalar == "-")
            }
        }

        var result = String(String.UnicodeScalarView(scalars))
            .replacingOccurrences(of: "..", with: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".-_"))
        if result.count > maxLength {
            result = String(result.prefix(maxLength)).trimmingCharacters(in: CharacterSet(charactersIn: ".-_"))
        }
        return result.isEmpty ? fallback : result
    }
}

// MARK: - Persistent Override Store (with --demo Isolation)

public final class ReceiptLedgerOverrideStore: @unchecked Sendable {
    public static let defaultKey = "plume.receiptExpenseLedgerOverrides.v1"

    private static let sharedDemoStorage = OSAllocatedUnfairLock<[String: ReceiptLedgerOverride]>(initialState: [:])

    private let userDefaults: UserDefaults
    private let key: String
    private let isDemoMode: Bool
    private let useSharedDemoStore: Bool
    private let localDemoStorage = OSAllocatedUnfairLock<[String: ReceiptLedgerOverride]>(initialState: [:])

    public init(
        userDefaults: UserDefaults = .standard,
        key: String = ReceiptLedgerOverrideStore.defaultKey,
        isDemoMode: Bool = false,
        useSharedDemoStore: Bool = true
    ) {
        self.userDefaults = userDefaults
        self.key = key
        self.isDemoMode = isDemoMode
        self.useSharedDemoStore = useSharedDemoStore
    }

    public func load() -> [String: ReceiptLedgerOverride] {
        if isDemoMode {
            return useSharedDemoStore ? Self.sharedDemoStorage.withLock { $0 } : localDemoStorage.withLock { $0 }
        }
        guard let data = userDefaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: ReceiptLedgerOverride].self, from: data) else {
            return [:]
        }
        return decoded
    }

    public func save(_ overrides: [String: ReceiptLedgerOverride]) {
        if isDemoMode {
            if useSharedDemoStore { Self.sharedDemoStorage.withLock { $0 = overrides } }
            else { localDemoStorage.withLock { $0 = overrides } }
            return
        }
        if let data = try? JSONEncoder().encode(overrides) {
            userDefaults.set(data, forKey: key)
        }
    }

    public func update(id: String, override: ReceiptLedgerOverride?) {
        var current = load()
        if let override { current[id] = override } else { current.removeValue(forKey: id) }
        save(current)
    }

    public func reset() {
        if isDemoMode {
            if useSharedDemoStore { Self.sharedDemoStorage.withLock { $0 = [:] } }
            else { localDemoStorage.withLock { $0 = [:] } }
            return
        }
        userDefaults.removeObject(forKey: key)
    }
}
