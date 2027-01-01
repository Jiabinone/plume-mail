import Foundation
import PlumeModels

public enum RenewalRadarEngine {
    private static let secondsPerDay: Int64 = 86_400
    private static let duplicateWindowSeconds: Int64 = 35 * 86_400

    private struct CandidateSignal {
        let id: String
        let accountId: String
        let vendorName: String
        let normalizedVendor: String
        let planHint: String
        let amount: Double?
        let currency: String?
        let cadence: RenewalCadence
        let renewalDateTs: Int64
        let sourceMessageId: String
        let sourceSubject: String
        let sourceSender: String
        let sourceDateTs: Int64
        let sourceKind: RenewalSourceKind
        let isDemoItem: Bool
    }

    // MARK: - Regexes

    private static let renewalKeywordRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\b(?:(?:auto-?)?renew(?:al|s|ing)?|renews?\s+on|will\s+renew|billing|subscription|membership|recurring|invoice|receipt)\b|自动续费|续费|续期|会员到期|订阅|月付|年付|季付|定期扣费|扣费|账单)"#
    )
    private static let trialKeywordRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\b(?:trial\s+ends?|trial\s+ending|free\s+trial|trial\s+expir(?:es|ing)|end\s+of\s+your\s+trial)\b|试用将于|试用期即将结束|试用到期|免费试用|转为付费)"#
    )
    private static let domainKeywordRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\b(?:domain\s+renewal|domain\s+expir(?:es|ing)|domains?\s+will\s+renew)\b|域名续期|域名续费|域名即将到期)"#
    )
    private static let cancellationOrCorrectionRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\b(?:has\s+been\s+cancel(?:l)?ed|subscription\s+cancel(?:l)?ed|cancellation\s+confirm(?:ed|ation)|refund\s+issued|credit\s+(?:note|memo)|invoice\s+correction|voided\s+invoice)\b|已取消订阅|退订成功|取消续费成功|已退款|红字发票|发票更正|发票作废)"#
    )
    private static let isoDateRegex = try! NSRegularExpression(
        pattern: #"\b(20[2-9][0-9])[-/](0?[1-9]|1[0-2])[-/](0?[1-9]|[12][0-9]|3[01])\b"#
    )
    private static let zhDateRegex = try! NSRegularExpression(
        pattern: #"(?:(20[2-9][0-9])\s*年\s*)?(1[0-2]|0?[1-9])\s*月\s*(3[01]|[12][0-9]|0?[1-9])\s*日"#
    )
    private static let enMonthDateRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:tember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\s+(0?[1-9]|[12][0-9]|3[01])(?:st|nd|rd|th)?(?:,?\s+(20[2-9][0-9]))?\b"#
    )
    private static let relativeDaysRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:\bin\s+(\d{1,3})\s+days?\b|\b(\d{1,3})\s+days?\s+(?:left|remaining)\b|(\d{1,3})\s*天后|剩余\s*(\d{1,3})\s*天)"#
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

    // MARK: - Public Detection API

    public static func detectItems(
        messages: [MessageSummary],
        attachments: [IndexedAttachmentItem],
        overrides: [String: RenewalRadarOverride],
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        includeDemoFallback: Bool = false,
        localeCode: String = "en",
        calendar: Calendar = .current
    ) -> [RenewalRadarItem] {
        var signalsByMessageId: [String: CandidateSignal] = [:]

        for msg in messages {
            if let signal = detectSignal(from: msg, nowTs: nowTs, calendar: calendar) {
                signalsByMessageId[msg.id] = signal
            }
        }

        for att in attachments where !att.isInline && att.category != .archives {
            if let attSignal = detectSignal(from: att, nowTs: nowTs, calendar: calendar) {
                if let existing = signalsByMessageId[att.messageId] {
                    signalsByMessageId[att.messageId] = mergeSignals(messageSignal: existing, attachmentSignal: attSignal)
                } else {
                    signalsByMessageId[att.messageId] = attSignal
                }
            }
        }

        var signals = Array(signalsByMessageId.values)

        if includeDemoFallback {
            let demoItems = RenewalRadarDemoCatalog.sampleItems(nowTs: nowTs, localeCode: localeCode, calendar: calendar)
            let existingIds = Set(signals.map(\.id))
            for demo in demoItems where !existingIds.contains(demo.id) {
                signals.append(CandidateSignal(
                    id: demo.id,
                    accountId: demo.isDemoItem ? "demo-\(demo.id)" : "demo",
                    vendorName: demo.vendorName,
                    normalizedVendor: normalizeVendorKey(demo.vendorName),
                    planHint: demo.planHint,
                    amount: demo.amount,
                    currency: demo.currency,
                    cadence: demo.cadence,
                    renewalDateTs: demo.renewalDateTs,
                    sourceMessageId: demo.sourceMessageId,
                    sourceSubject: demo.sourceSubject,
                    sourceSender: demo.sourceSender,
                    sourceDateTs: demo.sourceDateTs,
                    sourceKind: demo.sourceKind,
                    isDemoItem: true
                ))
            }
        }

        let duplicateIds = detectDuplicateIds(in: signals, overrides: overrides)

        let items: [RenewalRadarItem] = signals.map { signal in
            let ov = overrides[signal.id]
            let daysLeft = computeDaysUntilRenewal(renewalDateTs: signal.renewalDateTs, nowTs: nowTs, calendar: calendar)
            return RenewalRadarItem(
                id: signal.id,
                vendorName: signal.vendorName,
                planHint: signal.planHint,
                amount: signal.amount,
                currency: signal.currency,
                cadence: signal.cadence,
                renewalDateTs: signal.renewalDateTs,
                daysUntilRenewal: daysLeft,
                isDuplicateSuspect: duplicateIds.contains(signal.id),
                sourceMessageId: signal.sourceMessageId,
                sourceSubject: signal.sourceSubject,
                sourceSender: signal.sourceSender,
                sourceDateTs: signal.sourceDateTs,
                sourceKind: signal.sourceKind,
                isDemoItem: signal.isDemoItem,
                isReviewed: ov?.isReviewed ?? false,
                isCancelled: ov?.isCancelled ?? false,
                isDismissed: ov?.isDismissed ?? false
            )
        }

        return items.sorted { lhs, rhs in
            if lhs.urgency.sortPriority != rhs.urgency.sortPriority {
                return lhs.urgency.sortPriority < rhs.urgency.sortPriority
            }
            if lhs.daysUntilRenewal != rhs.daysUntilRenewal {
                return lhs.daysUntilRenewal < rhs.daysUntilRenewal
            }
            return lhs.vendorName.localizedCaseInsensitiveCompare(rhs.vendorName) == .orderedAscending
        }
    }

    // MARK: - Filtering & Summarization

    public static func filterItems(
        _ items: [RenewalRadarItem],
        filter: RenewalRadarFilter,
        cadence: RenewalCadence? = nil,
        searchQuery: String = ""
    ) -> [RenewalRadarItem] {
        let trimmedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return items.filter { item in
            guard !item.isDismissed else { return false }
            if let cadence, item.cadence != cadence { return false }

            switch filter {
            case .all:
                break
            case .urgentAndTrials:
                guard !item.isCancelled, !item.isReviewed, item.urgency == .urgent else { return false }
            case .upcoming:
                guard !item.isCancelled, !item.isReviewed, item.urgency == .upcoming else { return false }
            case .active:
                guard !item.isCancelled, !item.isReviewed, item.urgency == .active else { return false }
            case .duplicates:
                guard !item.isCancelled, item.isDuplicateSuspect else { return false }
            case .handled:
                guard item.isReviewed || item.isCancelled else { return false }
            }

            if !trimmedQuery.isEmpty {
                let haystack = "\(item.vendorName) \(item.planHint) \(item.sourceSubject) \(item.sourceSender) \(item.effectiveCurrency)"
                    .lowercased()
                if !haystack.contains(trimmedQuery) { return false }
            }
            return true
        }
    }

    public static func summarize(_ items: [RenewalRadarItem]) -> RenewalRadarSummary {
        let visible = items.filter { !$0.isDismissed }
        var urgentCount = 0
        var upcomingCount = 0
        var duplicateCount = 0
        var cancelledCount = 0
        var buckets: [String: (monthly: Decimal, annual: Decimal, count: Int)] = [:]

        for item in visible {
            if item.isCancelled {
                cancelledCount += 1
                continue
            }
            if item.isDuplicateSuspect { duplicateCount += 1 }
            if !item.isReviewed {
                switch item.urgency {
                case .urgent: urgentCount += 1
                case .upcoming: upcomingCount += 1
                default: break
                }
            }

            guard item.cadence.includesInBurnRate, let amount = item.amount, amount > 0 else { continue }
            let code = item.effectiveCurrency
            let decAmount = Decimal(string: String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), amount)) ?? Decimal(amount)
            let (mAdd, aAdd) = decimalEquivalents(amount: decAmount, cadence: item.cadence)

            var bucket = buckets[code] ?? (monthly: 0, annual: 0, count: 0)
            bucket.monthly += mAdd
            bucket.annual += aAdd
            bucket.count += 1
            buckets[code] = bucket
        }

        let burnRates = buckets.keys.sorted().map { code in
            let bucket = buckets[code]!
            return RenewalCurrencyBurnRate(
                currency: code,
                monthlyTotal: roundedDouble(bucket.monthly),
                annualTotal: roundedDouble(bucket.annual),
                activeCount: bucket.count
            )
        }

        return RenewalRadarSummary(
            totalVisible: visible.count,
            urgentCount: urgentCount,
            upcomingCount: upcomingCount,
            duplicateCount: duplicateCount,
            cancelledCount: cancelledCount,
            burnRates: burnRates
        )
    }

    // MARK: - Math Helpers

    public static func monthlyEquivalent(amount: Double, cadence: RenewalCadence) -> Double {
        let dec = Decimal(string: String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), amount)) ?? Decimal(amount)
        return roundedDouble(decimalEquivalents(amount: dec, cadence: cadence).monthly)
    }

    public static func annualEquivalent(amount: Double, cadence: RenewalCadence) -> Double {
        let dec = Decimal(string: String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), amount)) ?? Decimal(amount)
        return roundedDouble(decimalEquivalents(amount: dec, cadence: cadence).annual)
    }

    private static func decimalEquivalents(amount: Decimal, cadence: RenewalCadence) -> (monthly: Decimal, annual: Decimal) {
        switch cadence {
        case .monthly:
            return (amount, amount * 12)
        case .quarterly:
            return (amount / 3, amount * 4)
        case .annual, .domainRenewal:
            return (amount / 12, amount)
        case .trialEnding:
            return (0, 0)
        }
    }

    private static func roundedDouble(_ value: Decimal) -> Double {
        var input = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &input, 2, .plain)
        return NSDecimalNumber(decimal: rounded).doubleValue
    }

    // MARK: - Export & Cancellation Draft

    public static func exportMarkdown(
        items: [RenewalRadarItem],
        summary: RenewalRadarSummary,
        localeCode: String,
        calendar: Calendar = .current
    ) -> String {
        let visible = items.filter { !$0.isDismissed }
        guard !visible.isEmpty else {
            return RenewalRadarL10n.string("radar.markdown.no_items", localeCode: localeCode)
        }

        var lines: [String] = [RenewalRadarL10n.string("radar.markdown.title", localeCode: localeCode), ""]
        if !summary.burnRates.isEmpty {
            lines.append(RenewalRadarL10n.string("radar.markdown.burn_rate_header", localeCode: localeCode))
            let moSuffix = RenewalRadarL10n.string("radar.kpi.per_month", localeCode: localeCode)
            let yrSuffix = RenewalRadarL10n.string("radar.kpi.per_year", localeCode: localeCode)
            for br in summary.burnRates {
                lines.append("- **\(br.currency)**: \(br.formattedMonthly)\(moSuffix) · \(br.formattedAnnual)\(yrSuffix) (\(br.activeCount))")
            }
            lines.append("")
        }

        let hVendor = RenewalRadarL10n.string("radar.markdown.col.vendor", localeCode: localeCode)
        let hPlan = RenewalRadarL10n.string("radar.markdown.col.plan", localeCode: localeCode)
        let hCadence = RenewalRadarL10n.string("radar.markdown.col.cadence", localeCode: localeCode)
        let hDate = RenewalRadarL10n.string("radar.markdown.col.renewal_date", localeCode: localeCode)
        let hCountdown = RenewalRadarL10n.string("radar.markdown.col.countdown", localeCode: localeCode)
        let hAmount = RenewalRadarL10n.string("radar.markdown.col.amount", localeCode: localeCode)
        let hStatus = RenewalRadarL10n.string("radar.markdown.col.status", localeCode: localeCode)

        lines.append("| \(hVendor) | \(hPlan) | \(hCadence) | \(hDate) | \(hCountdown) | \(hAmount) | \(hStatus) |")
        lines.append("| --- | --- | --- | --- | --- | ---: | --- |")

        let unknownAmt = RenewalRadarL10n.string("radar.amount.unknown", localeCode: localeCode)
        for item in visible {
            let statusText = item.isDuplicateSuspect && !item.isCancelled
                ? "\(item.urgency.localizedTitle(localeCode: localeCode)) (\(RenewalRadarL10n.string("radar.badge.duplicate", localeCode: localeCode)))"
                : item.urgency.localizedTitle(localeCode: localeCode)
            lines.append(
                "| \(escapeMarkdown(item.vendorName)) | \(escapeMarkdown(item.planHint)) | \(escapeMarkdown(item.cadence.localizedTitle(localeCode: localeCode))) | \(item.formattedRenewalDate(calendar: calendar)) | \(escapeMarkdown(countdownText(days: item.daysUntilRenewal, localeCode: localeCode))) | \(escapeMarkdown(item.formattedAmount ?? unknownAmt)) | \(escapeMarkdown(statusText)) |"
            )
        }
        return lines.joined(separator: "\n")
    }

    public static func exportCSV(
        items: [RenewalRadarItem],
        localeCode: String,
        includeUTF8BOM: Bool = true,
        calendar: Calendar = .current
    ) -> String {
        let visible = items.filter { !$0.isDismissed }
        var lines = ["Vendor,Plan,Cadence,RenewalDate,DaysRemaining,Currency,Amount,MonthlyEquivalent,AnnualEquivalent,DuplicateSuspect,Status,Subject,Sender"]

        for item in visible {
            let amountStr = item.amount.map { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? ""
            let currencyCell = item.amount != nil ? item.effectiveCurrency : (item.currency ?? "")
            let moStr = item.monthlyEquivalent.map { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? ""
            let yrStr = item.annualEquivalent.map { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? ""
            let statusStr = item.urgency.rawValue

            lines.append([
                csvCell(item.vendorName, neutralizeFormula: true),
                csvCell(item.planHint, neutralizeFormula: true),
                csvCell(item.cadence.localizedTitle(localeCode: localeCode), neutralizeFormula: true),
                csvCell(item.formattedRenewalDate(calendar: calendar), neutralizeFormula: false),
                csvCell(String(item.daysUntilRenewal), neutralizeFormula: false),
                csvCell(currencyCell, neutralizeFormula: true),
                csvCell(amountStr, neutralizeFormula: false),
                csvCell(moStr, neutralizeFormula: false),
                csvCell(yrStr, neutralizeFormula: false),
                csvCell(item.isDuplicateSuspect ? "true" : "false", neutralizeFormula: false),
                csvCell(statusStr, neutralizeFormula: true),
                csvCell(item.sourceSubject, neutralizeFormula: true),
                csvCell(item.sourceSender, neutralizeFormula: true),
            ].joined(separator: ","))
        }

        let body = lines.joined(separator: "\r\n") + "\r\n"
        return includeUTF8BOM ? "\u{FEFF}" + body : body
    }

    public static func cancellationDraft(
        for item: RenewalRadarItem,
        localeCode: String,
        calendar: Calendar = .current
    ) -> String {
        let resolved = RenewalRadarL10n.resolvedLocaleCode(from: localeCode)
        let dateStr = item.formattedRenewalDate(calendar: calendar)
        if resolved == "zh-Hans" {
            return """
            主题：申请取消自动续费 / 核对订阅席位 — \(item.vendorName)（\(item.planHint)）

            您好，\(item.vendorName) 团队：

            我方收到贵司关于「\(item.sourceSubject)」的续费/试用通知（预计扣费日期：\(dateStr)）。
            请协助关闭该订阅（\(item.planHint)）的自动续费功能，并在本周期结束后停止后续扣款。如当前账号下存在重复或冗余付费席位，也请一并告知以便核销。

            谢谢！
            """
        }
        return """
        Subject: Request to Cancel Auto-Renewal / Review Seats — \(item.vendorName) (\(item.planHint))

        Hi \(item.vendorName) Support,

        Regarding your notice "\(item.sourceSubject)" (scheduled renewal/expiry date: \(dateStr)), please disable auto-renewal for our \(item.planHint) subscription so we are not billed for the upcoming cycle.
        If there are duplicate seats or multiple active plans under our domain, please let us know so we can consolidate them.

        Thank you!
        """
    }

    public static func countdownText(days: Int, localeCode: String) -> String {
        if days < 0 {
            return RenewalRadarL10n.format("radar.countdown.overdue", localeCode: localeCode, Int64(abs(days)))
        }
        if days == 0 {
            return RenewalRadarL10n.string("radar.countdown.today", localeCode: localeCode)
        }
        if days == 1 {
            return RenewalRadarL10n.string("radar.countdown.tomorrow", localeCode: localeCode)
        }
        return RenewalRadarL10n.format("radar.countdown.in_days", localeCode: localeCode, Int64(days))
    }

    public static func formatISODate(_ date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            locale: Locale(identifier: "en_US_POSIX"),
            comps.year ?? 1970,
            comps.month ?? 1,
            comps.day ?? 1
        )
    }

    // MARK: - Private Detection Helpers

    private static func detectSignal(
        from msg: MessageSummary,
        nowTs: Int64,
        calendar: Calendar
    ) -> CandidateSignal? {
        let corpus = "\(msg.subject)\n\(msg.snippet)"
        guard !isCancellationOrCorrection(corpus) else { return nil }

        let hasTrial = matchesRegex(trialKeywordRegex, in: corpus)
        let hasDomain = matchesRegex(domainKeywordRegex, in: corpus)
        let hasRenewal = matchesRegex(renewalKeywordRegex, in: corpus)
        guard hasTrial || hasDomain || hasRenewal else { return nil }

        let cadence = detectCadence(in: corpus, hasTrial: hasTrial, hasDomain: hasDomain)
        let money = extractCurrencyAndAmount(in: msg.subject) ?? extractCurrencyAndAmount(in: msg.snippet)
        let renewalDateTs = resolveRenewalDateTs(in: corpus, sourceDateTs: msg.dateTs, nowTs: nowTs, cadence: cadence, calendar: calendar)
        let vendor = extractVendor(senderName: msg.from.name ?? "", senderAddr: msg.from.address, subject: msg.subject)
        let planHint = extractPlanHint(in: corpus, cadence: cadence)
        let senderDisplay = formatSender(name: msg.from.name ?? "", email: msg.from.address)

        return CandidateSignal(
            id: "msg:\(msg.id)",
            accountId: msg.accountId,
            vendorName: vendor,
            normalizedVendor: normalizeVendorKey(vendor),
            planHint: planHint,
            amount: money?.amount,
            currency: money?.currency,
            cadence: cadence,
            renewalDateTs: renewalDateTs,
            sourceMessageId: msg.id,
            sourceSubject: msg.subject,
            sourceSender: senderDisplay,
            sourceDateTs: msg.dateTs,
            sourceKind: .message,
            isDemoItem: false
        )
    }

    private static func detectSignal(
        from att: IndexedAttachmentItem,
        nowTs: Int64,
        calendar: Calendar
    ) -> CandidateSignal? {
        let corpus = "\(att.filename)\n\(att.subject)"
        guard !isCancellationOrCorrection(corpus) else { return nil }

        let hasTrial = matchesRegex(trialKeywordRegex, in: corpus)
        let hasDomain = matchesRegex(domainKeywordRegex, in: corpus)
        let hasRenewal = matchesRegex(renewalKeywordRegex, in: corpus)
        guard hasTrial || hasDomain || hasRenewal else { return nil }

        let cadence = detectCadence(in: corpus, hasTrial: hasTrial, hasDomain: hasDomain)
        let money = extractCurrencyAndAmount(in: att.filename) ?? extractCurrencyAndAmount(in: att.subject)
        let renewalDateTs = resolveRenewalDateTs(in: corpus, sourceDateTs: att.messageDateTs, nowTs: nowTs, cadence: cadence, calendar: calendar)
        let vendor = extractVendor(senderName: att.senderName, senderAddr: att.senderAddr, subject: att.filename)
        let planHint = extractPlanHint(in: corpus, cadence: cadence)
        let senderDisplay = formatSender(name: att.senderName, email: att.senderAddr)

        return CandidateSignal(
            id: "att:\(att.id)",
            accountId: att.accountId,
            vendorName: vendor,
            normalizedVendor: normalizeVendorKey(vendor),
            planHint: planHint,
            amount: money?.amount,
            currency: money?.currency,
            cadence: cadence,
            renewalDateTs: renewalDateTs,
            sourceMessageId: att.messageId,
            sourceSubject: att.subject.isEmpty ? att.filename : att.subject,
            sourceSender: senderDisplay,
            sourceDateTs: att.messageDateTs,
            sourceKind: .attachment,
            isDemoItem: false
        )
    }

    private static func mergeSignals(messageSignal: CandidateSignal, attachmentSignal: CandidateSignal) -> CandidateSignal {
        CandidateSignal(
            id: messageSignal.id,
            accountId: messageSignal.accountId,
            vendorName: messageSignal.vendorName != "Unknown" ? messageSignal.vendorName : attachmentSignal.vendorName,
            normalizedVendor: messageSignal.normalizedVendor,
            planHint: messageSignal.planHint,
            amount: messageSignal.amount ?? attachmentSignal.amount,
            currency: messageSignal.currency ?? attachmentSignal.currency,
            cadence: messageSignal.cadence,
            renewalDateTs: messageSignal.renewalDateTs,
            sourceMessageId: messageSignal.sourceMessageId,
            sourceSubject: messageSignal.sourceSubject,
            sourceSender: messageSignal.sourceSender,
            sourceDateTs: messageSignal.sourceDateTs,
            sourceKind: messageSignal.sourceKind,
            isDemoItem: messageSignal.isDemoItem
        )
    }

    private static func detectDuplicateIds(
        in signals: [CandidateSignal],
        overrides: [String: RenewalRadarOverride]
    ) -> Set<String> {
        var result: Set<String> = []
        let eligible = signals.filter { signal in
            let ov = overrides[signal.id]
            return !(ov?.isCancelled ?? false) && !(ov?.isDismissed ?? false)
        }
        let byVendor = Dictionary(grouping: eligible, by: \.normalizedVendor)

        for (vendorKey, group) in byVendor where !vendorKey.isEmpty && group.count >= 2 {
            for i in 0..<group.count {
                for j in (i + 1)..<group.count {
                    let a = group[i]
                    let b = group[j]
                    guard a.sourceMessageId != b.sourceMessageId else { continue }
                    if abs(a.sourceDateTs - b.sourceDateTs) <= duplicateWindowSeconds {
                        result.insert(a.id)
                        result.insert(b.id)
                    }
                }
            }
        }
        return result
    }

    private static func isCancellationOrCorrection(_ text: String) -> Bool {
        matchesRegex(cancellationOrCorrectionRegex, in: text)
    }

    private static func detectCadence(in text: String, hasTrial: Bool, hasDomain: Bool) -> RenewalCadence {
        if hasTrial { return .trialEnding }
        if hasDomain { return .domainRenewal }
        let lower = text.lowercased()
        let annualHints = ["annual", "annually", "yearly", "/yr", "/year", "per year", "12 months", "年付", "每年", "包年", "年度"]
        if annualHints.contains(where: { lower.contains($0) }) { return .annual }
        let quarterlyHints = ["quarterly", "/qtr", "/quarter", "every 3 months", "per quarter", "季付", "每季", "季度"]
        if quarterlyHints.contains(where: { lower.contains($0) }) { return .quarterly }
        return .monthly
    }

    private static func resolveRenewalDateTs(
        in text: String,
        sourceDateTs: Int64,
        nowTs: Int64,
        cadence: RenewalCadence,
        calendar: Calendar
    ) -> Int64 {
        let range = NSRange(text.startIndex..., in: text)
        let sourceDate = Date(timeIntervalSince1970: TimeInterval(sourceDateTs))
        let sourceYear = calendar.component(.year, from: sourceDate)

        if let m = relativeDaysRegex.firstMatch(in: text, range: range) {
            for idx in 1...4 {
                if let r = Range(m.range(at: idx), in: text), let days = Int64(text[r]) {
                    return sourceDateTs + days * secondsPerDay
                }
            }
        }

        if let m = isoDateRegex.firstMatch(in: text, range: range),
           let yrR = Range(m.range(at: 1), in: text),
           let moR = Range(m.range(at: 2), in: text),
           let dyR = Range(m.range(at: 3), in: text),
           let yr = Int(text[yrR]), let mo = Int(text[moR]), let dy = Int(text[dyR]),
           let d = calendar.date(from: DateComponents(year: yr, month: mo, day: dy, hour: 12)) {
            return Int64(d.timeIntervalSince1970)
        }

        if let m = zhDateRegex.firstMatch(in: text, range: range),
           let moR = Range(m.range(at: 2), in: text),
           let dyR = Range(m.range(at: 3), in: text),
           let mo = Int(text[moR]), let dy = Int(text[dyR]) {
            let yr = Range(m.range(at: 1), in: text).flatMap { Int(text[$0]) } ?? sourceYear
            if let d = calendar.date(from: DateComponents(year: yr, month: mo, day: dy, hour: 12)) {
                return Int64(d.timeIntervalSince1970)
            }
        }

        if let m = enMonthDateRegex.firstMatch(in: text, range: range),
           let moR = Range(m.range(at: 1), in: text),
           let dyR = Range(m.range(at: 2), in: text),
           let mo = monthNumber(from: String(text[moR])),
           let dy = Int(text[dyR]) {
            let yr = Range(m.range(at: 3), in: text).flatMap { Int(text[$0]) } ?? sourceYear
            if let d = calendar.date(from: DateComponents(year: yr, month: mo, day: dy, hour: 12)) {
                return Int64(d.timeIntervalSince1970)
            }
        }

        if cadence == .trialEnding {
            return sourceDateTs + 3 * secondsPerDay
        }

        let stepMonths: Int = switch cadence {
        case .monthly: 1
        case .quarterly: 3
        case .annual, .domainRenewal: 12
        case .trialEnding: 0
        }

        var candidate = sourceDate
        for _ in 0..<60 {
            guard let next = calendar.date(byAdding: .month, value: stepMonths, to: candidate) else { break }
            candidate = next
            if Int64(candidate.timeIntervalSince1970) >= nowTs {
                return Int64(candidate.timeIntervalSince1970)
            }
        }
        return Int64(candidate.timeIntervalSince1970)
    }

    private static func computeDaysUntilRenewal(renewalDateTs: Int64, nowTs: Int64, calendar: Calendar) -> Int {
        let nowStart = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(nowTs)))
        let targetStart = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(renewalDateTs)))
        return calendar.dateComponents([.day], from: nowStart, to: targetStart).day ?? 0
    }

    private static func extractCurrencyAndAmount(in text: String) -> (currency: String, amount: Double)? {
        let range = NSRange(text.startIndex..., in: text)

        if let m = symbolAmountRegex.firstMatch(in: text, range: range),
           let symR = Range(m.range(at: 1), in: text),
           let numR = Range(m.range(at: 2), in: text),
           let amount = ReceiptExpenseLedgerEngine.parseFlexibleAmount(String(text[numR])) {
            let rawSym = String(text[symR]).uppercased()
            let code = Range(m.range(at: 3), in: text)
                .map { ReceiptExpenseLedgerEngine.normalizeCurrencyCode(String(text[$0])) }
                ?? currencyCode(forSymbol: rawSym)
            return (code, amount)
        }
        if let m = codeBeforeAmountRegex.firstMatch(in: text, range: range),
           let codeR = Range(m.range(at: 1), in: text),
           let numR = Range(m.range(at: 2), in: text),
           let amount = ReceiptExpenseLedgerEngine.parseFlexibleAmount(String(text[numR])) {
            return (ReceiptExpenseLedgerEngine.normalizeCurrencyCode(String(text[codeR])), amount)
        }
        if let m = amountBeforeCodeRegex.firstMatch(in: text, range: range),
           let numR = Range(m.range(at: 1), in: text),
           let codeR = Range(m.range(at: 2), in: text),
           let amount = ReceiptExpenseLedgerEngine.parseFlexibleAmount(String(text[numR])) {
            return (ReceiptExpenseLedgerEngine.normalizeCurrencyCode(String(text[codeR])), amount)
        }
        if let m = zhYuanRegex.firstMatch(in: text, range: range),
           let numR = Range(m.range(at: 1), in: text),
           let amount = ReceiptExpenseLedgerEngine.parseFlexibleAmount(String(text[numR])) {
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

    private static func extractVendor(senderName: String, senderAddr: String, subject: String) -> String {
        var cleaned = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.count >= 2,
           (cleaned.hasPrefix("\"") && cleaned.hasSuffix("\"")) || (cleaned.hasPrefix("'") && cleaned.hasSuffix("'")) {
            cleaned = String(cleaned.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let suffixes = [
            #"\s+(?:Billing|Receipts|Receipt|Invoices|Invoice|Payments|Support|Notifications|Team|No-?Reply)$"#,
            #"(?:账单|发票|账单通知|官方通知|团队|支持)$"#
        ]
        for pattern in suffixes {
            if let range = cleaned.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
                let candidate = String(cleaned[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !candidate.isEmpty { cleaned = candidate }
            }
        }
        let generic: Set<String> = ["billing", "receipt", "receipts", "invoice", "invoices", "noreply", "no-reply", "notifications", "support", "payments"]
        if !cleaned.isEmpty && !generic.contains(cleaned.lowercased()) {
            return cleaned
        }

        if let at = senderAddr.lastIndex(of: "@") {
            let domain = String(senderAddr[senderAddr.index(after: at)...]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let labels = domain.split(separator: ".").map(String.init)
            let noise: Set<String> = ["mail", "billing", "noreply", "notify", "receipts", "em", "e", "accounts", "notice"]
            if let brand = labels.first(where: { !noise.contains($0) }) ?? labels.first, !brand.isEmpty {
                switch brand {
                case "aws", "amazonaws": return "AWS"
                case "openai": return "OpenAI"
                case "github": return "GitHub"
                case "jetbrains": return "JetBrains"
                case "cloudflare": return "Cloudflare"
                default: return brand.prefix(1).uppercased() + brand.dropFirst()
                }
            }
        }

        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedSubject.isEmpty ? "Unknown" : String(trimmedSubject.prefix(24))
    }

    private static func normalizeVendorKey(_ vendor: String) -> String {
        vendor
            .lowercased()
            .replacingOccurrences(of: #"\s+(?:inc|llc|ltd|corp|co|pro|plus|team|organization|enterprise)\b"#, with: "", options: .regularExpression)
            .unicodeScalars
            .filter { CharacterSet.alphanumerics.contains($0) }
            .map(String.init)
            .joined()
    }

    private static func extractPlanHint(in corpus: String, cadence: RenewalCadence) -> String {
        let plans = ["Organization", "Enterprise", "Business", "Team", "Pro", "Plus", "Starter", "专业版", "企业版", "团队版", "个人版"]
        for plan in plans where corpus.range(of: plan, options: .caseInsensitive) != nil {
            return plan
        }
        return cadence == .domainRenewal ? "Domain" : (cadence == .trialEnding ? "Trial" : "Subscription")
    }

    private static func formatSender(name: String, email: String) -> String {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanName.isEmpty { return cleanEmail }
        if cleanEmail.isEmpty { return cleanName }
        return "\(cleanName) <\(cleanEmail)>"
    }

    private static func matchesRegex(_ regex: NSRegularExpression, in text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func monthNumber(from token: String) -> Int? {
        switch token.prefix(3).lowercased() {
        case "jan": 1; case "feb": 2; case "mar": 3; case "apr": 4
        case "may": 5; case "jun": 6; case "jul": 7; case "aug": 8
        case "sep": 9; case "oct": 10; case "nov": 11; case "dec": 12
        default: nil
        }
    }

    private static func csvCell(_ raw: String, neutralizeFormula: Bool) -> String {
        var text = raw
        if neutralizeFormula, let first = text.first,
           first == "=" || first == "+" || first == "-" || first == "@" || first == "\t" || first == "\r" ||
            (text.drop(while: { $0 == " " }).first.map { $0 == "=" || $0 == "+" || $0 == "-" || $0 == "@" } ?? false) {
            text = "'" + text
        }
        if text.contains(",") || text.contains("\"") || text.contains("\n") || text.contains("\r") {
            return "\"\(text.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return text
    }

    private static func escapeMarkdown(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "|", with: "\\|")
    }
}
