import Foundation
import PlumeModels

public enum RenewalCadence: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case monthly = "monthly"
    case quarterly = "quarterly"
    case annual = "annual"
    case trialEnding = "trial_ending"
    case domainRenewal = "domain_renewal"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .monthly: "calendar.badge.clock"
        case .quarterly: "calendar"
        case .annual: "arrow.triangle.2.circlepath"
        case .trialEnding: "hourglass.bottomhalf.filled"
        case .domainRenewal: "globe"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        RenewalRadarL10n.string("radar.cadence.\(rawValue)", localeCode: localeCode)
    }

    /// Free trials are excluded from recurring Burn Rate until converted to a paid plan.
    public var includesInBurnRate: Bool {
        self != .trialEnding
    }
}

public enum RenewalUrgency: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case urgent = "urgent"
    case upcoming = "upcoming"
    case active = "active"
    case reviewed = "reviewed"
    case cancelled = "cancelled"

    public var id: String { rawValue }

    public var sortPriority: Int {
        switch self {
        case .urgent: 0
        case .upcoming: 1
        case .active: 2
        case .reviewed: 3
        case .cancelled: 4
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        RenewalRadarL10n.string("radar.urgency.\(rawValue)", localeCode: localeCode)
    }
}

public enum RenewalRadarFilter: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all = "all"
    case urgentAndTrials = "urgent_and_trials"
    case upcoming = "upcoming"
    case active = "active"
    case duplicates = "duplicates"
    case handled = "handled"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        RenewalRadarL10n.string("radar.filter.\(rawValue)", localeCode: localeCode)
    }
}

public enum RenewalSourceKind: String, Codable, Sendable, Equatable, Hashable {
    case message = "message"
    case attachment = "attachment"
}

public struct RenewalRadarOverride: Codable, Sendable, Equatable, Hashable {
    public var isReviewed: Bool
    public var isCancelled: Bool
    public var isDismissed: Bool
    public var updatedAtTs: Int64

    public init(
        isReviewed: Bool = false,
        isCancelled: Bool = false,
        isDismissed: Bool = false,
        updatedAtTs: Int64 = 0
    ) {
        self.isReviewed = isReviewed
        self.isCancelled = isCancelled
        self.isDismissed = isDismissed
        self.updatedAtTs = updatedAtTs
    }
}

public struct RenewalRadarItem: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let vendorName: String
    public let planHint: String
    public let amount: Double?
    public let currency: String?
    public let cadence: RenewalCadence
    public let renewalDateTs: Int64
    public let daysUntilRenewal: Int
    public let isDuplicateSuspect: Bool
    public let sourceMessageId: String
    public let sourceSubject: String
    public let sourceSender: String
    public let sourceDateTs: Int64
    public let sourceKind: RenewalSourceKind
    public let isDemoItem: Bool
    public var isReviewed: Bool
    public var isCancelled: Bool
    public var isDismissed: Bool

    public init(
        id: String,
        vendorName: String,
        planHint: String,
        amount: Double?,
        currency: String?,
        cadence: RenewalCadence,
        renewalDateTs: Int64,
        daysUntilRenewal: Int,
        isDuplicateSuspect: Bool = false,
        sourceMessageId: String,
        sourceSubject: String,
        sourceSender: String,
        sourceDateTs: Int64,
        sourceKind: RenewalSourceKind,
        isDemoItem: Bool = false,
        isReviewed: Bool = false,
        isCancelled: Bool = false,
        isDismissed: Bool = false
    ) {
        self.id = id
        self.vendorName = vendorName
        self.planHint = planHint
        self.amount = amount
        self.currency = currency
        self.cadence = cadence
        self.renewalDateTs = renewalDateTs
        self.daysUntilRenewal = daysUntilRenewal
        self.isDuplicateSuspect = isDuplicateSuspect
        self.sourceMessageId = sourceMessageId
        self.sourceSubject = sourceSubject
        self.sourceSender = sourceSender
        self.sourceDateTs = sourceDateTs
        self.sourceKind = sourceKind
        self.isDemoItem = isDemoItem
        self.isReviewed = isReviewed
        self.isCancelled = isCancelled
        self.isDismissed = isDismissed
    }

    public var urgency: RenewalUrgency {
        if isCancelled { return .cancelled }
        if isReviewed { return .reviewed }
        if cadence == .trialEnding || daysUntilRenewal <= 3 { return .urgent }
        if (4...14).contains(daysUntilRenewal) { return .upcoming }
        return .active
    }

    public var effectiveCurrency: String {
        ReceiptExpenseLedgerEngine.normalizeCurrencyCode(currency ?? "USD")
    }

    public var formattedAmount: String? {
        guard let amount else { return nil }
        return ReceiptExpenseLedgerEngine.formatCurrencyAmount(amount, currency: effectiveCurrency)
    }

    public var monthlyEquivalent: Double? {
        guard let amount, amount > 0, cadence.includesInBurnRate else { return nil }
        return RenewalRadarEngine.monthlyEquivalent(amount: amount, cadence: cadence)
    }

    public var annualEquivalent: Double? {
        guard let amount, amount > 0, cadence.includesInBurnRate else { return nil }
        return RenewalRadarEngine.annualEquivalent(amount: amount, cadence: cadence)
    }

    public func formattedRenewalDate(calendar: Calendar = .current) -> String {
        RenewalRadarEngine.formatISODate(Date(timeIntervalSince1970: TimeInterval(renewalDateTs)), calendar: calendar)
    }

    public func formattedSourceDate(calendar: Calendar = .current) -> String {
        RenewalRadarEngine.formatISODate(Date(timeIntervalSince1970: TimeInterval(sourceDateTs)), calendar: calendar)
    }
}

public struct RenewalCurrencyBurnRate: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: String { currency }
    public let currency: String
    public let monthlyTotal: Double
    public let annualTotal: Double
    public let activeCount: Int

    public init(currency: String, monthlyTotal: Double, annualTotal: Double, activeCount: Int) {
        self.currency = currency
        self.monthlyTotal = monthlyTotal
        self.annualTotal = annualTotal
        self.activeCount = activeCount
    }

    public var formattedMonthly: String {
        ReceiptExpenseLedgerEngine.formatCurrencyAmount(monthlyTotal, currency: currency)
    }

    public var formattedAnnual: String {
        ReceiptExpenseLedgerEngine.formatCurrencyAmount(annualTotal, currency: currency)
    }
}

public struct RenewalRadarSummary: Codable, Sendable, Equatable, Hashable {
    public let totalVisible: Int
    public let urgentCount: Int
    public let upcomingCount: Int
    public let duplicateCount: Int
    public let cancelledCount: Int
    public let burnRates: [RenewalCurrencyBurnRate]

    public init(
        totalVisible: Int,
        urgentCount: Int,
        upcomingCount: Int,
        duplicateCount: Int,
        cancelledCount: Int,
        burnRates: [RenewalCurrencyBurnRate]
    ) {
        self.totalVisible = totalVisible
        self.urgentCount = urgentCount
        self.upcomingCount = upcomingCount
        self.duplicateCount = duplicateCount
        self.cancelledCount = cancelledCount
        self.burnRates = burnRates
    }
}

public enum RenewalRadarDemoCatalog {
    public static func sampleItems(
        nowTs: Int64,
        localeCode: String,
        calendar: Calendar = .current
    ) -> [RenewalRadarItem] {
        let isZh = RenewalRadarL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let baseStart = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(nowTs)))
        let tsForDaysOffset: (Int) -> Int64 = { days in
            let d = calendar.date(byAdding: .day, value: days, to: baseStart)
                ?? Date(timeIntervalSince1970: TimeInterval(nowTs + Int64(days) * 86_400))
            return Int64(d.timeIntervalSince1970) + 12 * 3600
        }

        return [
            RenewalRadarItem(
                id: "demo-figma-trial", vendorName: "Figma", planHint: "Organization",
                amount: 45.00, currency: "USD", cadence: .trialEnding,
                renewalDateTs: tsForDaysOffset(2), daysUntilRenewal: 2, isDuplicateSuspect: false,
                sourceMessageId: "demo-msg-figma-trial",
                sourceSubject: isZh ? "Figma Organization 免费试用将于 2 天后结束并转为付费" : "Your Figma Organization free trial ends in 2 days ($45.00/mo)",
                sourceSender: "Figma Billing <billing@figma.com>", sourceDateTs: tsForDaysOffset(-1),
                sourceKind: .message, isDemoItem: true
            ),
            RenewalRadarItem(
                id: "demo-cursor-pro", vendorName: "Cursor", planHint: "Pro",
                amount: 192.00, currency: "USD", cadence: .annual,
                renewalDateTs: tsForDaysOffset(5), daysUntilRenewal: 5, isDuplicateSuspect: false,
                sourceMessageId: "demo-msg-cursor-pro",
                sourceSubject: isZh ? "Cursor Pro 年付订阅将于 5 天后自动续费 ($192.00/yr)" : "Cursor Pro annual subscription renews in 5 days ($192.00/yr)",
                sourceSender: "Cursor <billing@cursor.com>", sourceDateTs: tsForDaysOffset(-2),
                sourceKind: .message, isDemoItem: true
            ),
            RenewalRadarItem(
                id: "demo-cloudflare-domain", vendorName: "Cloudflare", planHint: "plumemail.dev",
                amount: 10.44, currency: "USD", cadence: .domainRenewal,
                renewalDateTs: tsForDaysOffset(11), daysUntilRenewal: 11, isDuplicateSuspect: false,
                sourceMessageId: "demo-msg-cloudflare-domain",
                sourceSubject: isZh ? "域名续期提醒：plumemail.dev 将于 11 天后到期" : "Domain renewal notice: plumemail.dev expires in 11 days",
                sourceSender: "Cloudflare Registrar <noreply@cloudflare.com>", sourceDateTs: tsForDaysOffset(-3),
                sourceKind: .message, isDemoItem: true
            ),
            RenewalRadarItem(
                id: "demo-chatgpt-plus", vendorName: "OpenAI", planHint: "ChatGPT Plus",
                amount: 145.00, currency: "CNY", cadence: .monthly,
                renewalDateTs: tsForDaysOffset(19), daysUntilRenewal: 19, isDuplicateSuspect: false,
                sourceMessageId: "demo-msg-chatgpt-plus",
                sourceSubject: isZh ? "OpenAI ChatGPT Plus 月付账单自动扣费 ¥145.00" : "OpenAI ChatGPT Plus monthly billing receipt ¥145.00",
                sourceSender: "OpenAI Billing <billing@openai.com>", sourceDateTs: tsForDaysOffset(-11),
                sourceKind: .attachment, isDemoItem: true
            ),
            RenewalRadarItem(
                id: "demo-linear-seat-a", vendorName: "Linear", planHint: "Team",
                amount: 16.00, currency: "USD", cadence: .monthly,
                renewalDateTs: tsForDaysOffset(9), daysUntilRenewal: 9, isDuplicateSuspect: true,
                sourceMessageId: "demo-msg-linear-a",
                sourceSubject: isZh ? "Linear Team 工作区月付账单 ($16.00/mo)" : "Linear Team workspace monthly invoice ($16.00/mo)",
                sourceSender: "Linear Billing <billing@linear.app>", sourceDateTs: tsForDaysOffset(-4),
                sourceKind: .message, isDemoItem: true
            ),
            RenewalRadarItem(
                id: "demo-linear-seat-b", vendorName: "Linear", planHint: "Team",
                amount: 16.00, currency: "USD", cadence: .monthly,
                renewalDateTs: tsForDaysOffset(12), daysUntilRenewal: 12, isDuplicateSuspect: true,
                sourceMessageId: "demo-msg-linear-b",
                sourceSubject: isZh ? "Linear 另一账号月付订阅续费扣费通知 ($16.00/mo)" : "Linear secondary workspace subscription renewal ($16.00/mo)",
                sourceSender: "Linear Billing <billing@linear.app>", sourceDateTs: tsForDaysOffset(-2),
                sourceKind: .message, isDemoItem: true
            ),
        ]
    }
}
