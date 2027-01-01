import Foundation
import PlumeModels

// MARK: - Domain Models

public enum StructuredEntityKind: String, Sendable, Equatable, Hashable, CaseIterable, Codable {
    case bill
    case parcel
    case travel
}

public enum BillStatus: String, Sendable, Equatable, Hashable, CaseIterable, Codable {
    case paid
    case due
    case unknown
}

public enum ParcelCarrier: String, Sendable, Equatable, Hashable, CaseIterable, Codable {
    case sfExpress = "sf_express"
    case jd = "jd"
    case zto = "zto"
    case yto = "yto"
    case sto = "sto"
    case cainiao = "cainiao"
    case ups = "ups"
    case fedex = "fedex"
    case dhl = "dhl"
    case usps = "usps"
    case amazon = "amazon"
}

public enum ParcelStatus: String, Sendable, Equatable, Hashable, CaseIterable, Codable {
    case shipped
    case inTransit = "in_transit"
    case outForDelivery = "out_for_delivery"
    case delivered
}

public enum TravelMode: String, Sendable, Equatable, Hashable, CaseIterable, Codable {
    case flight
    case train
}

public struct TravelEntity: Sendable, Equatable, Hashable {
    public let mode: TravelMode
    public let code: String
    public let route: String?
    public let departureText: String?
    public let pnr: String?

    public init(
        mode: TravelMode,
        code: String,
        route: String? = nil,
        departureText: String? = nil,
        pnr: String? = nil
    ) {
        self.mode = mode
        self.code = code
        self.route = route
        self.departureText = departureText
        self.pnr = pnr
    }
}

public struct ParcelEntity: Sendable, Equatable, Hashable {
    public let carrier: ParcelCarrier
    public let trackingNumber: String
    public let status: ParcelStatus
    public let etaText: String?

    public init(
        carrier: ParcelCarrier,
        trackingNumber: String,
        status: ParcelStatus = .shipped,
        etaText: String? = nil
    ) {
        self.carrier = carrier
        self.trackingNumber = trackingNumber
        self.status = status
        self.etaText = etaText
    }
}

public struct BillEntity: Sendable, Equatable, Hashable {
    public let merchant: String
    public let formattedAmount: String
    public let copyableAmount: String
    public let currency: String?
    public let invoiceNumber: String?
    public let dateText: String?
    public let status: BillStatus

    public init(
        merchant: String,
        formattedAmount: String,
        copyableAmount: String? = nil,
        currency: String? = nil,
        invoiceNumber: String? = nil,
        dateText: String? = nil,
        status: BillStatus = .unknown
    ) {
        self.merchant = merchant
        self.formattedAmount = formattedAmount
        self.copyableAmount = copyableAmount ?? formattedAmount
        self.currency = currency
        self.invoiceNumber = invoiceNumber
        self.dateText = dateText
        self.status = status
    }
}

public enum StructuredEntity: Sendable, Equatable, Hashable, Identifiable {
    case bill(BillEntity)
    case parcel(ParcelEntity)
    case travel(TravelEntity)

    public var id: String {
        switch self {
        case .bill(let bill):
            return "bill:\(bill.merchant):\(bill.invoiceNumber ?? bill.formattedAmount)"
        case .parcel(let parcel):
            return "parcel:\(parcel.carrier.rawValue):\(parcel.trackingNumber)"
        case .travel(let travel):
            return "travel:\(travel.mode.rawValue):\(travel.code):\(travel.pnr ?? "")"
        }
    }

    public var kind: StructuredEntityKind {
        switch self {
        case .bill:
            return .bill
        case .parcel:
            return .parcel
        case .travel:
            return .travel
        }
    }
}

// MARK: - Extractor

public enum StructuredEntityExtractor {
    private static let maxScanLength = 32_768
    private static let maxRawHtmlScanLength = maxScanLength * 4

    // MARK: - Precompiled HTML Sanitization Regexes

    private static let htmlScriptStyleRegex = try! NSRegularExpression(
        pattern: "(?is)<(script|style)[^>]*>.*?</\\1>"
    )
    private static let htmlBlockTagRegex = try! NSRegularExpression(
        pattern: "(?i)<(br|p|div|tr|li|h[1-6])\\b[^>]*>"
    )
    private static let htmlAnyTagRegex = try! NSRegularExpression(
        pattern: "<[^>]+>"
    )
    private static let htmlHorizontalSpaceRegex = try! NSRegularExpression(
        pattern: "[ \\t\\r]+"
    )
    private static let htmlBlankLinesRegex = try! NSRegularExpression(
        pattern: "\\n[ \\t]*\\n+"
    )

    public static func extract(from detail: MessageDetail) -> [StructuredEntity] {
        extract(
            subject: detail.summary.subject,
            senderName: detail.summary.from.name,
            senderAddress: detail.summary.from.address,
            textBody: detail.textBody,
            htmlBody: detail.sanitizedHtml ?? detail.htmlBody
        )
    }

    public static func extract(
        subject: String,
        senderName: String?,
        senderAddress: String,
        textBody: String,
        htmlBody: String? = nil
    ) -> [StructuredEntity] {
        let body = normalizedBody(textBody: textBody, htmlBody: htmlBody)
        let combined = [subject, body].filter { !$0.isEmpty }.joined(separator: "\n")
        guard !combined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }

        var results: [StructuredEntity] = []
        if let bill = extractBill(
            subject: subject,
            body: body,
            combined: combined,
            senderName: senderName,
            senderAddress: senderAddress
        ) {
            results.append(.bill(bill))
        }
        if let parcel = extractParcel(
            combined: combined,
            senderName: senderName,
            senderAddress: senderAddress
        ) {
            results.append(.parcel(parcel))
        }
        if let travel = extractTravel(
            subject: subject,
            combined: combined
        ) {
            results.append(.travel(travel))
        }
        return results
    }

    // MARK: - Text Normalization & HTML Fallback

    static func normalizedBody(textBody: String, htmlBody: String?) -> String {
        let trimmedText = textBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw: String
        if !trimmedText.isEmpty {
            raw = trimmedText
        } else if let htmlBody, !htmlBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let boundedHtml = String(htmlBody.prefix(maxRawHtmlScanLength))
            raw = stripHtmlTags(boundedHtml)
        } else {
            raw = ""
        }
        if raw.count > maxScanLength {
            return String(raw.prefix(maxScanLength))
        }
        return raw
    }

    private static func stripHtmlTags(_ html: String) -> String {
        var text = html
        // Remove style and script blocks completely
        text = replacingRegex(htmlScriptStyleRegex, in: text, with: " ")
        // Preserve line breaks for block tags
        text = replacingRegex(htmlBlockTagRegex, in: text, with: "\n")
        text = replacingRegex(htmlAnyTagRegex, in: text, with: " ")
        text = decodeHtmlEntities(text)
        text = replacingRegex(htmlHorizontalSpaceRegex, in: text, with: " ")
        text = replacingRegex(htmlBlankLinesRegex, in: text, with: "\n")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeHtmlEntities(_ input: String) -> String {
        var output = input
        let named: [(String, String)] = [
            ("&nbsp;", " "),
            ("&amp;", "&"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&quot;", "\""),
            ("&#39;", "'"),
            ("&apos;", "'"),
            ("&yen;", "¥"),
            ("&euro;", "€"),
            ("&pound;", "£"),
        ]
        for (entity, replacement) in named {
            output = output.replacingOccurrences(of: entity, with: replacement)
        }
        return output
    }

    // MARK: - Regex Utilities

    static func hasMatch(_ regex: NSRegularExpression, in text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return regex.firstMatch(in: text, range: range) != nil
    }

    static func firstCapturedGroup(_ regex: NSRegularExpression, in text: String, group: Int = 1) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              group < match.numberOfRanges,
              let swiftRange = Range(match.range(at: group), in: text) else {
            return nil
        }
        let value = String(text[swiftRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    static func firstNonEmptyCapturedGroup(
        _ regex: NSRegularExpression,
        in text: String,
        groups: [Int]
    ) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range) else {
            return nil
        }
        for group in groups where group < match.numberOfRanges {
            let nsRange = match.range(at: group)
            if nsRange.location != NSNotFound,
               let swiftRange = Range(nsRange, in: text) {
                let value = String(text[swiftRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty {
                    return value
                }
            }
        }
        return nil
    }

    static func replacingRegex(_ regex: NSRegularExpression, in text: String, with replacement: String) -> String {
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: replacement)
    }
}

// MARK: - Persisted Preferences

public enum StructuredEntityPreferences {
    public static let enabledKey = "plume.structuredEntities.enabled"
    public static let collapsedKey = "plume.structuredEntities.collapsed"

    public static func isEnabled(defaults: UserDefaults = .standard) -> Bool {
        if defaults.object(forKey: enabledKey) == nil {
            return true
        }
        return defaults.bool(forKey: enabledKey)
    }

    public static func setEnabled(_ enabled: Bool, defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: enabledKey)
    }

    public static func isCollapsed(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: collapsedKey)
    }

    public static func setCollapsed(_ collapsed: Bool, defaults: UserDefaults = .standard) {
        defaults.set(collapsed, forKey: collapsedKey)
    }
}

// MARK: - Self-Contained Bilingual Localization

public enum StructuredEntityL10nKey: String, CaseIterable, Sendable {
    case billBadge = "structured.bill.badge"
    case parcelBadge = "structured.parcel.badge"
    case travelFlightBadge = "structured.travel.flight_badge"
    case travelTrainBadge = "structured.travel.train_badge"

    case billMerchant = "structured.bill.merchant"
    case billAmount = "structured.bill.amount"
    case billInvoiceNumber = "structured.bill.invoice_number"
    case billDate = "structured.bill.date"
    case billStatusPaid = "structured.bill.status.paid"
    case billStatusDue = "structured.bill.status.due"

    case parcelCarrier = "structured.parcel.carrier"
    case parcelTrackingNumber = "structured.parcel.tracking_number"
    case parcelEta = "structured.parcel.eta"
    case parcelStatusShipped = "structured.parcel.status.shipped"
    case parcelStatusInTransit = "structured.parcel.status.in_transit"
    case parcelStatusOutForDelivery = "structured.parcel.status.out_for_delivery"
    case parcelStatusDelivered = "structured.parcel.status.delivered"

    case travelFlightNumber = "structured.travel.flight_number"
    case travelTrainNumber = "structured.travel.train_number"
    case travelRoute = "structured.travel.route"
    case travelDeparture = "structured.travel.departure"
    case travelPnr = "structured.travel.pnr"

    case actionCopy = "structured.action.copy"
    case actionCopied = "structured.action.copied"
    case actionCollapse = "structured.action.collapse"
    case actionExpand = "structured.action.expand"
    case actionHideCards = "structured.action.hide"
    case actionShowCards = "structured.action.show"
    case toastCopiedValue = "structured.toast.copied_value"
}

public enum StructuredEntityL10n {
    private static func isChinese(_ localeCode: String) -> Bool {
        AppLanguage.from(code: localeCode) == .zhHans
    }

    public static func string(_ key: StructuredEntityL10nKey, localeCode: String) -> String {
        let zh = isChinese(localeCode)
        switch key {
        case .billBadge:
            return zh ? "账单摘要" : "Bill Summary"
        case .parcelBadge:
            return zh ? "物流追踪" : "Package Tracking"
        case .travelFlightBadge:
            return zh ? "航班行程" : "Flight Itinerary"
        case .travelTrainBadge:
            return zh ? "列车行程" : "Train Itinerary"

        case .billMerchant:
            return zh ? "商户" : "Merchant"
        case .billAmount:
            return zh ? "金额" : "Amount"
        case .billInvoiceNumber:
            return zh ? "单号" : "Invoice #"
        case .billDate:
            return zh ? "日期" : "Date"
        case .billStatusPaid:
            return zh ? "已支付" : "Paid"
        case .billStatusDue:
            return zh ? "待支付" : "Due"

        case .parcelCarrier:
            return zh ? "快递公司" : "Carrier"
        case .parcelTrackingNumber:
            return zh ? "运单号" : "Tracking #"
        case .parcelEta:
            return zh ? "预计送达" : "Est. Delivery"
        case .parcelStatusShipped:
            return zh ? "已发货" : "Shipped"
        case .parcelStatusInTransit:
            return zh ? "运输中" : "In Transit"
        case .parcelStatusOutForDelivery:
            return zh ? "派送中" : "Out for Delivery"
        case .parcelStatusDelivered:
            return zh ? "已签收" : "Delivered"

        case .travelFlightNumber:
            return zh ? "航班号" : "Flight"
        case .travelTrainNumber:
            return zh ? "车次" : "Train"
        case .travelRoute:
            return zh ? "行程" : "Route"
        case .travelDeparture:
            return zh ? "出发时间" : "Departure"
        case .travelPnr:
            return zh ? "确认码" : "PNR"

        case .actionCopy:
            return zh ? "复制" : "Copy"
        case .actionCopied:
            return zh ? "已复制" : "Copied"
        case .actionCollapse:
            return zh ? "收起智能卡片" : "Collapse smart card"
        case .actionExpand:
            return zh ? "展开智能卡片" : "Expand smart card"
        case .actionHideCards:
            return zh ? "隐藏智能卡片" : "Hide smart cards"
        case .actionShowCards:
            return zh ? "显示智能卡片" : "Show smart cards"
        case .toastCopiedValue:
            return zh ? "已复制 %@" : "Copied %@"
        }
    }

    public static func format(_ key: StructuredEntityL10nKey, localeCode: String, _ arg: String) -> String {
        String(format: string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arg)
    }

    public static func carrierName(_ carrier: ParcelCarrier, localeCode: String) -> String {
        let zh = isChinese(localeCode)
        switch carrier {
        case .sfExpress: return zh ? "顺丰速运" : "SF Express"
        case .jd: return zh ? "京东物流" : "JD Logistics"
        case .zto: return zh ? "中通快递" : "ZTO Express"
        case .yto: return zh ? "圆通速递" : "YTO Express"
        case .sto: return zh ? "申通快递" : "STO Express"
        case .cainiao: return zh ? "菜鸟裹裹" : "Cainiao"
        case .ups: return "UPS"
        case .fedex: return "FedEx"
        case .dhl: return "DHL"
        case .usps: return "USPS"
        case .amazon: return zh ? "亚马逊物流" : "Amazon Logistics"
        }
    }

    public static func parcelStatusLabel(_ status: ParcelStatus, localeCode: String) -> String {
        switch status {
        case .shipped: return string(.parcelStatusShipped, localeCode: localeCode)
        case .inTransit: return string(.parcelStatusInTransit, localeCode: localeCode)
        case .outForDelivery: return string(.parcelStatusOutForDelivery, localeCode: localeCode)
        case .delivered: return string(.parcelStatusDelivered, localeCode: localeCode)
        }
    }

    public static func billStatusLabel(_ status: BillStatus, localeCode: String) -> String? {
        switch status {
        case .paid: return string(.billStatusPaid, localeCode: localeCode)
        case .due: return string(.billStatusDue, localeCode: localeCode)
        case .unknown: return nil
        }
    }

    public static func travelModeLabel(_ mode: TravelMode, localeCode: String) -> String {
        switch mode {
        case .flight: return string(.travelFlightBadge, localeCode: localeCode)
        case .train: return string(.travelTrainBadge, localeCode: localeCode)
        }
    }
}
