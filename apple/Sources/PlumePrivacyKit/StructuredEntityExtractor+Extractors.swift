import Foundation
import PlumeModels

extension StructuredEntityExtractor {
    // MARK: - Bill Extraction

    private static let billKeywordRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\b(?:invoice|receipt|billing\s+statement|amount\s+paid|amount\s+due|total\s+due|balance\s+due|total\s+paid|payment\s+(?:receipt|confirmed|received)|tax\s+invoice|subtotal|grand\s+total)\b|账单|发票|电子发票|实付|应付金额|已付金额|收款收据|付款成功|扣款成功|订单金额)"#
    )

    private static let symbolAmountRegex = try! NSRegularExpression(
        pattern: #"(?i)([\$¥￥€£])\s*([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)(?![0-9])(?:\s*(USD|CNY|RMB|EUR|GBP|HKD|JPY))?"#
    )

    private static let codeAmountRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(USD|CNY|RMB|EUR|GBP|HKD|JPY)\s*([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)(?![0-9])\b"#
    )

    private static let zhYuanAmountRegex = try! NSRegularExpression(
        pattern: #"([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)(?![0-9])\s*元"#
    )

    private static let invoiceNumberRegex = try! NSRegularExpression(
        pattern: #"(?:(?i:(?:invoice|receipt|bill)\s*(?:no\.?|number|id)\s*[:：#]?|(?:invoice|receipt|bill)\s*[:：#]|(?:账单(?:编号|号)|发票(?:号码|号)|单号)\s*[:：#]?)\s*#?((?-i:(?=[A-Za-z0-9\-]*\d)[A-Za-z0-9][A-Za-z0-9\-]{3,28}|[A-Z][A-Z0-9\-]{3,28}))|(?i:\b(?:invoice|receipt)\b)\s+#?((?-i:(?=[A-Za-z0-9\-]*\d)[A-Za-z0-9][A-Za-z0-9\-]{3,28})))"#
    )

    private static let amountPriorityRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:amount\s+paid|amount\s+due|total\s+due|total\s+paid|total|subtotal|应付|实付|金额|合计|总计)"#
    )

    private static let strongUnpaidRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\b(?:unpaid|past\s+due|overdue|payment\s+due|pay\s+now)\b|待支付|应付金额|未支付|待付款|请于.*前支付)"#
    )

    private static let dueAmountOrDateRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(?:amount\s+due|total\s+due|balance\s+due|due\s+on|due\s+date)\b"#
    )

    private static let zeroBalanceDueRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\b(?:amount\s+due|total\s+due|balance\s+due)\b|应付金额|待付金额)\s*[:：]?\s*(?:[\$¥￥€£]|USD|CNY|RMB|EUR|GBP|HKD|JPY)?\s*0+(?:\.0{1,2})?(?:\s*元)?(?![0-9.])"#
    )

    private static let explicitPaidRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\b(?:amount\s+paid|date\s+paid|total\s+paid|paid|payment\s+received|payment\s+confirmed|thank\s+you\s+for\s+your\s+payment|settled)\b|已支付|已付款|实付|付款成功|扣款成功|已结清)"#
    )

    private static let weakPaidRegex = try! NSRegularExpression(
        pattern: #"(?i)\breceipt\b"#
    )

    private static let billDateRegex = try! NSRegularExpression(
        pattern: #"(?im)(?:date\s+paid|payment\s+date|due\s+date|invoice\s+date|billing\s+date|bill\s+date|到期日|付款日期|账单日期|开票日期)\s*[:：]\s*([^\n\r,;]{4,36})"#
    )

    static func extractBill(
        subject: String,
        body: String,
        combined: String,
        senderName: String?,
        senderAddress: String
    ) -> BillEntity? {
        guard hasMatch(billKeywordRegex, in: combined) else {
            return nil
        }

        guard let amountMatch = extractAmount(in: body) ?? extractAmount(in: subject) else {
            return nil
        }

        let invoiceNumber = firstNonEmptyCapturedGroup(invoiceNumberRegex, in: combined, groups: [1, 2])?
            .trimmingCharacters(in: CharacterSet(charactersIn: ".,;:()[]"))
        let dateText = firstCapturedGroup(billDateRegex, in: combined)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let status = detectBillStatus(in: combined)
        let merchant = resolveMerchant(senderName: senderName, senderAddress: senderAddress)

        return BillEntity(
            merchant: merchant,
            formattedAmount: amountMatch.formatted,
            copyableAmount: amountMatch.copyable,
            currency: amountMatch.currency,
            invoiceNumber: invoiceNumber,
            dateText: dateText,
            status: status
        )
    }

    private struct AmountMatch {
        let formatted: String
        let copyable: String
        let currency: String?
    }

    private static func extractAmount(in text: String) -> AmountMatch? {
        let lines = text.components(separatedBy: .newlines)
        // Prefer lines explicitly mentioning total/amount/paid/due/应付/实付
        for line in lines where hasMatch(amountPriorityRegex, in: line) {
            if let match = matchAmountInSingleString(line) {
                return match
            }
        }
        return matchAmountInSingleString(text)
    }

    private static func matchAmountInSingleString(_ text: String) -> AmountMatch? {
        let range = NSRange(text.startIndex..., in: text)

        if let m = symbolAmountRegex.firstMatch(in: text, range: range),
           let symRange = Range(m.range(at: 1), in: text),
           let numRange = Range(m.range(at: 2), in: text) {
            let rawSymbol = String(text[symRange])
            let symbol = rawSymbol == "￥" ? "¥" : rawSymbol
            let number = String(text[numRange])
            let code: String?
            if let codeRange = Range(m.range(at: 3), in: text) {
                code = normalizeCurrencyCode(String(text[codeRange]))
            } else {
                code = currencyCode(forSymbol: symbol)
            }
            let copyable = "\(symbol)\(number)"
            let formatted: String
            if let explicitRange = Range(m.range(at: 3), in: text) {
                formatted = "\(symbol)\(number) \(String(text[explicitRange]).uppercased())"
            } else {
                formatted = copyable
            }
            return AmountMatch(formatted: formatted, copyable: copyable, currency: code)
        }

        if let m = codeAmountRegex.firstMatch(in: text, range: range),
           let codeRange = Range(m.range(at: 1), in: text),
           let numRange = Range(m.range(at: 2), in: text) {
            let rawCode = String(text[codeRange]).uppercased()
            let number = String(text[numRange])
            let normCode = normalizeCurrencyCode(rawCode)
            let symbol = currencySymbol(forCode: normCode)
            let copyable = "\(symbol)\(number)"
            return AmountMatch(formatted: "\(rawCode) \(number)", copyable: copyable, currency: normCode)
        }

        if let m = zhYuanAmountRegex.firstMatch(in: text, range: range),
           let numRange = Range(m.range(at: 1), in: text) {
            let number = String(text[numRange])
            return AmountMatch(formatted: "¥\(number)", copyable: "¥\(number)", currency: "CNY")
        }

        return nil
    }

    private static func detectBillStatus(in text: String) -> BillStatus {
        let withoutZeroDue = replacingRegex(zeroBalanceDueRegex, in: text, with: " ")
        let hasStrongUnpaid = hasMatch(strongUnpaidRegex, in: withoutZeroDue)
        let hasExplicitPaid = hasMatch(explicitPaidRegex, in: text)

        if hasExplicitPaid && !hasStrongUnpaid {
            return .paid
        }
        if hasStrongUnpaid {
            return .due
        }

        if hasMatch(dueAmountOrDateRegex, in: withoutZeroDue) {
            return .due
        }
        if hasMatch(weakPaidRegex, in: text) || hasMatch(zeroBalanceDueRegex, in: text) {
            return .paid
        }
        return .unknown
    }

    private static func resolveMerchant(senderName: String?, senderAddress: String) -> String {
        if let senderName {
            let cleaned = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty {
                return cleaned
            }
        }
        let domainPart = senderAddress
            .split(separator: "@")
            .last
            .map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let hostLabel = domainPart.split(separator: ".").first, !hostLabel.isEmpty {
            return hostLabel.prefix(1).uppercased() + hostLabel.dropFirst()
        }
        return senderAddress
    }

    private static func currencyCode(forSymbol symbol: String) -> String {
        switch symbol {
        case "$": return "USD"
        case "¥", "￥": return "CNY"
        case "€": return "EUR"
        case "£": return "GBP"
        default: return "USD"
        }
    }

    private static func normalizeCurrencyCode(_ raw: String) -> String {
        let upper = raw.uppercased()
        return upper == "RMB" ? "CNY" : upper
    }

    private static func currencySymbol(forCode code: String) -> String {
        switch code {
        case "USD": return "$"
        case "CNY", "RMB", "JPY": return "¥"
        case "EUR": return "€"
        case "GBP": return "£"
        default: return ""
        }
    }

    // MARK: - Parcel Extraction

    private static let parcelContextRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\b(?:tracking\s*(?:number|no\.?|#|id)|waybill|shipment|package|parcel|shipped|in\s+transit|out\s+for\s+delivery|delivered|courier|carrier|logistics|estimated\s+delivery)\b|快递|快件|包裹|运单号|快递单号|物流单号|已发货|派送中|运输中|已签收|预计送达|快递员|驿站)"#
    )

    private static let labeledTrackingRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:tracking\s*(?:number|no\.?|#|id)|waybill(?:\s*no\.?)?|awb|运单号|快递单号|物流单号)\s*[:：#]?\s*([A-Z0-9]{8,28})"#
    )

    private static let carrierSpecificTrackingRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(1Z[0-9A-Z]{16}|SF[0-9]{10,15}|JD[A-Z0-9]{10,18}|TBA[0-9]{10,15}|(?:YT|ST|ZT)[0-9]{12,16}|9[2345][0-9]{18,22})\b"#
    )

    private static let parcelEtaRegex = try! NSRegularExpression(
        pattern: #"(?im)(?:estimated\s+delivery(?:\s+date)?|expected\s+delivery|arriving|eta|预计送达(?:时间)?|预计到达)\s*[:：]?\s*([^\n\r;；。.!?]{2,36})"#
    )

    static func extractParcel(
        combined: String,
        senderName: String?,
        senderAddress: String
    ) -> ParcelEntity? {
        let senderMeta = [senderName ?? "", senderAddress, combined].joined(separator: "\n")
        guard let carrier = detectCarrier(in: senderMeta) else {
            return nil
        }
        guard hasMatch(parcelContextRegex, in: combined) else {
            return nil
        }

        let trackingNumber = extractTrackingNumber(in: combined)
        guard let trackingNumber else {
            return nil
        }

        let status = detectParcelStatus(in: combined)
        let etaText = firstCapturedGroup(parcelEtaRegex, in: combined)?
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,:;。"))

        return ParcelEntity(
            carrier: carrier,
            trackingNumber: trackingNumber,
            status: status,
            etaText: etaText
        )
    }

    private static let carrierRules: [(ParcelCarrier, NSRegularExpression)] = [
        (.sfExpress, try! NSRegularExpression(pattern: #"(?i)(?:sf[\s\-]?express|顺丰速运|顺丰)"#)),
        (.jd, try! NSRegularExpression(pattern: #"(?i)(?:jd\s*logistics|京东物流|jd\.com|京东快递|(?:\bJD[A-Z0-9]{10,}\b))"#)),
        (.zto, try! NSRegularExpression(pattern: #"(?i)(?:\bzto\b|中通快递|中通)"#)),
        (.yto, try! NSRegularExpression(pattern: #"(?i)(?:\byto\b|圆通速递|圆通)"#)),
        (.sto, try! NSRegularExpression(pattern: #"(?i)(?:\bsto\b|申通快递|申通)"#)),
        (.cainiao, try! NSRegularExpression(pattern: #"(?i)(?:\bcainiao\b|菜鸟裹裹|菜鸟)"#)),
        (.ups, try! NSRegularExpression(pattern: #"(?i)(?:\bups\b|\b1Z[0-9A-Z]{16}\b)"#)),
        (.fedex, try! NSRegularExpression(pattern: #"(?i)\bfedex\b"#)),
        (.dhl, try! NSRegularExpression(pattern: #"(?i)\bdhl\b"#)),
        (.usps, try! NSRegularExpression(pattern: #"(?i)\busps\b"#)),
        (.amazon, try! NSRegularExpression(pattern: #"(?i)\bamazon\b"#)),
    ]

    private static let trackingRejectRegexes: [NSRegularExpression] = [
        try! NSRegularExpression(pattern: #"^(?:19|20)\d{6}$"#),
        try! NSRegularExpression(pattern: #"^1[3-9]\d{9}$"#),
        try! NSRegularExpression(pattern: #"^(?:400|800)\d{7}$"#),
    ]

    private static let parcelDeliveredRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\bdelivered\b|已签收|已送达|投递成功|已放入.*快递柜|已由.*签收)"#
    )

    private static let parcelOutForDeliveryRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\bout\s+for\s+delivery\b|派送中|已派送|正在派送|即将送达)"#
    )

    private static let parcelInTransitRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\bin\s+transit\b|运输中|正在运输|已发往|已到达.*分拣中心)"#
    )

    private static func detectCarrier(in text: String) -> ParcelCarrier? {
        for (carrier, regex) in carrierRules {
            if hasMatch(regex, in: text) {
                return carrier
            }
        }
        return nil
    }

    private static func extractTrackingNumber(in text: String) -> String? {
        if let candidate = firstCapturedGroup(labeledTrackingRegex, in: text)?.uppercased(),
           isValidTrackingNumber(candidate) {
            return candidate
        }
        if let candidate = firstCapturedGroup(carrierSpecificTrackingRegex, in: text)?.uppercased(),
           isValidTrackingNumber(candidate) {
            return candidate
        }
        return nil
    }

    private static func isValidTrackingNumber(_ candidate: String) -> Bool {
        let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 8 && trimmed.count <= 28 else { return false }

        let digitCount = trimmed.unicodeScalars.filter { CharacterSet.decimalDigits.contains($0) }.count
        guard digitCount >= 6 else { return false }

        // Reject YYYYMMDD dates, Chinese mobile numbers (11 digits starting 13-19), 400/800 service lines
        for regex in trackingRejectRegexes {
            if hasMatch(regex, in: trimmed) {
                return false
            }
        }
        return true
    }

    private static func detectParcelStatus(in text: String) -> ParcelStatus {
        if hasMatch(parcelDeliveredRegex, in: text) {
            return .delivered
        }
        if hasMatch(parcelOutForDeliveryRegex, in: text) {
            return .outForDelivery
        }
        if hasMatch(parcelInTransitRegex, in: text) {
            return .inTransit
        }
        return .shipped
    }

    // MARK: - Travel Extraction

    private static let travelContextRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\b(?:flight|boarding|itinerary|pnr|record\s+locator|confirmation\s+code|airline|departure|airport|passenger|e-?ticket|train\s+(?:ticket|no\.?|number))\b|航班|登机|车次|行程单|检票|高铁|动车|铁路|12306|客票|起飞|出发时间|乘车时间)"#
    )

    private static let trainContextRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\b(?:train|rail|railway)\b|车次|高铁|动车|铁路|12306|检票|客票|火车)"#
    )

    private static let labeledTrainCodeRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:车次|train\s*(?:no\.?|number)?)\s*[:：#]?\s*([GDCZTK]\d{1,4})\b"#
    )

    private static let genericTrainCodeRegex = try! NSRegularExpression(
        pattern: #"\b([GDCZTK]\d{1,4})\b"#
    )

    private static let labeledFlightCodeRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:flight(?:\s*(?:no\.?|number))?|航班(?:号)?)\s*[:：#]?\s*([A-Z]{2}\s?\d{2,4}|[0-9][A-Z]\s?\d{2,4}|[A-Z][0-9]\s?\d{2,4})\b"#
    )

    private static let genericFlightCodeRegex = try! NSRegularExpression(
        pattern: #"\b([A-Z]{2}\d{2,4}|[39][A-Z]\d{2,4})\b"#
    )

    private static let iataRouteRegex = try! NSRegularExpression(
        pattern: #"\b([A-Z]{3})\s*(?:→|->|—|–|-|\bto\b)\s*([A-Z]{3})\b"#
    )

    private static let zhLabeledRouteRegex = try! NSRegularExpression(
        pattern: #"(?m)(?:区间|路线|航线|行程|route)\s*[:：]\s*([^\n\r\-–—>→]{2,18}?)\s*(?:→|->|—|–|-|至)\s*([^\n\r,;。]{2,18})"#
    )

    private static let departureRegex = try! NSRegularExpression(
        pattern: #"(?im)(?:departure(?:\s+time|\s+date)?|departs|出发时间|起飞时间|乘车时间)\s*[:：]\s*([^\n\r,;。]{4,36})"#
    )

    private static let pnrRegex = try! NSRegularExpression(
        pattern: #"(?m)(?:(?i:(?:confirmation\s+(?:code|number|#|no\.?)(?:\s*\(PNR\))?|booking\s+(?:reference|code|id)|record\s+locator|\bPNR\b|订单号|取票号|预订号|确认码))\s*[:：#]\s*((?=[A-Z0-9]*\d)[A-Z0-9]{5,14}|[A-Z]{6})\b|(?i:(?:confirmation\s+(?:code|number|#|no\.?)(?:\s*\(PNR\))?|booking\s+(?:reference|code|id)|record\s+locator|\bPNR\b|订单号|取票号|预订号|确认码))\s+((?=[A-Z0-9]*\d)[A-Z0-9]{5,14})\b)"#
    )

    static func extractTravel(subject: String, combined: String) -> TravelEntity? {
        guard hasMatch(travelContextRegex, in: combined) else {
            return nil
        }

        let isTrain = hasMatch(trainContextRegex, in: combined)
        let mode: TravelMode
        let code: String

        if isTrain,
           let trainCode = (firstCapturedGroup(labeledTrainCodeRegex, in: combined)
                ?? firstCapturedGroup(genericTrainCodeRegex, in: combined))?.uppercased() {
            mode = .train
            code = trainCode
        } else if let flightCode = (firstCapturedGroup(labeledFlightCodeRegex, in: combined)
                ?? firstCapturedGroup(genericFlightCodeRegex, in: subject)
                ?? firstCapturedGroup(genericFlightCodeRegex, in: combined)) {
            let normalized = flightCode.replacingOccurrences(of: " ", with: "").uppercased()
            // Avoid matching SF tracking prefixes or years
            guard !normalized.hasPrefix("SF"), !normalized.hasPrefix("JD") else {
                return nil
            }
            mode = .flight
            code = normalized
        } else {
            return nil
        }

        let route = extractRoute(in: combined)
        let departureText = firstCapturedGroup(departureRegex, in: combined)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let rawPnr = firstNonEmptyCapturedGroup(pnrRegex, in: combined, groups: [1, 2])?.uppercased()
        let pnr = (rawPnr == code) ? nil : rawPnr

        return TravelEntity(
            mode: mode,
            code: code,
            route: route,
            departureText: departureText,
            pnr: pnr
        )
    }

    private static func extractRoute(in text: String) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        if let m = zhLabeledRouteRegex.firstMatch(in: text, range: range),
           let r1 = Range(m.range(at: 1), in: text),
           let r2 = Range(m.range(at: 2), in: text) {
            let from = String(text[r1]).trimmingCharacters(in: .whitespacesAndNewlines)
            let to = String(text[r2]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !from.isEmpty && !to.isEmpty {
                return "\(from) → \(to)"
            }
        }
        if let m = iataRouteRegex.firstMatch(in: text, range: range),
           let r1 = Range(m.range(at: 1), in: text),
           let r2 = Range(m.range(at: 2), in: text) {
            let from = String(text[r1])
            let to = String(text[r2])
            if from != to {
                return "\(from) → \(to)"
            }
        }
        return nil
    }
}
