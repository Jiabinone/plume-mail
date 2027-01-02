import Foundation
import PlumeModels

// MARK: - Supported Languages

/// Seven-language decode and cross-language concierge target supported by the Structured Entity AI studio.
public enum StructuredEntityAiLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"
    case es = "es"

    public var id: String { rawValue }

    public var code: String { rawValue }

    public var aiLanguageCode: String {
        switch self {
        case .zhHans: "zh-CN"
        default: rawValue
        }
    }

    public var nativeName: String {
        switch self {
        case .zhHans: "简体中文"
        case .en: "English"
        case .ja: "日本語"
        case .ko: "한국어"
        case .fr: "Français"
        case .de: "Deutsch"
        case .es: "Español"
        }
    }

    public var flagBadge: String {
        switch self {
        case .zhHans: "ZH"
        case .en: "EN"
        case .ja: "JA"
        case .ko: "KO"
        case .fr: "FR"
        case .de: "DE"
        case .es: "ES"
        }
    }

    public var translationTargetLanguage: TranslationTargetLanguage {
        switch self {
        case .zhHans: .zhHans
        case .en: .en
        case .ja: .ja
        case .ko: .ko
        case .fr: .fr
        case .de: .de
        case .es: .es
        }
    }

    public static func `default`(forLocale localeCode: String) -> StructuredEntityAiLanguage {
        from(code: localeCode)
    }

    public static func from(code: String) -> StructuredEntityAiLanguage {
        let norm = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm == "zh" || norm.hasPrefix("zh-hans") || norm.hasPrefix("zh-cn") || norm.hasPrefix("zh-sg") {
            return .zhHans
        }
        if norm == "en" || norm.hasPrefix("en-") {
            return .en
        }
        if norm == "ja" || norm.hasPrefix("ja-") {
            return .ja
        }
        if norm == "ko" || norm.hasPrefix("ko-") {
            return .ko
        }
        if norm == "fr" || norm.hasPrefix("fr-") {
            return .fr
        }
        if norm == "de" || norm.hasPrefix("de-") {
            return .de
        }
        if norm == "es" || norm.hasPrefix("es-") {
            return .es
        }
        return .zhHans
    }
}

// MARK: - Action Intents

/// Entity-adaptive cross-language customer service and internal handover action intents.
public enum StructuredEntityActionIntent: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    // Bill
    case requestVatInvoice = "request_vat_invoice"
    case disputeOrClarifyCharge = "dispute_or_clarify_charge"
    case expenseHandoverBrief = "expense_handover_brief"

    // Parcel
    case customsOrDeliveryInquiry = "customs_or_delivery_inquiry"
    case reportDelayOrMissing = "report_delay_or_missing"
    case recipientHandoverBrief = "recipient_handover_brief"

    // Travel
    case confirmCheckinAndBaggage = "confirm_checkin_and_baggage"
    case requestRescheduleOrRefund = "request_reschedule_or_refund"
    case itineraryTeamBrief = "itinerary_team_brief"

    public var id: String { rawValue }

    public var entityKind: StructuredEntityKind {
        switch self {
        case .requestVatInvoice, .disputeOrClarifyCharge, .expenseHandoverBrief:
            return .bill
        case .customsOrDeliveryInquiry, .reportDelayOrMissing, .recipientHandoverBrief:
            return .parcel
        case .confirmCheckinAndBaggage, .requestRescheduleOrRefund, .itineraryTeamBrief:
            return .travel
        }
    }

    public var isInternalHandover: Bool {
        switch self {
        case .expenseHandoverBrief, .recipientHandoverBrief, .itineraryTeamBrief:
            return true
        default:
            return false
        }
    }

    public var systemImage: String {
        switch self {
        case .requestVatInvoice: return "doc.badge.plus"
        case .disputeOrClarifyCharge: return "exclamationmark.bubble"
        case .expenseHandoverBrief: return "person.2.badge.gearshape"
        case .customsOrDeliveryInquiry: return "shippingbox.and.arrow.backward"
        case .reportDelayOrMissing: return "clock.badge.exclamationmark"
        case .recipientHandoverBrief: return "tray.and.arrow.up"
        case .confirmCheckinAndBaggage: return "suitcase.rolling"
        case .requestRescheduleOrRefund: return "calendar.badge.clock"
        case .itineraryTeamBrief: return "airplane.departure"
        }
    }

    public static func intents(for kind: StructuredEntityKind) -> [StructuredEntityActionIntent] {
        switch kind {
        case .bill:
            return [.requestVatInvoice, .disputeOrClarifyCharge, .expenseHandoverBrief]
        case .parcel:
            return [.customsOrDeliveryInquiry, .reportDelayOrMissing, .recipientHandoverBrief]
        case .travel:
            return [.confirmCheckinAndBaggage, .requestRescheduleOrRefund, .itineraryTeamBrief]
        }
    }

    public static func defaultIntent(for entity: StructuredEntity) -> StructuredEntityActionIntent {
        switch entity {
        case .bill(let bill):
            return bill.status == .due ? .disputeOrClarifyCharge : .requestVatInvoice
        case .parcel(let parcel):
            switch parcel.status {
            case .shipped, .inTransit: return .customsOrDeliveryInquiry
            case .outForDelivery: return .recipientHandoverBrief
            case .delivered: return .recipientHandoverBrief
            }
        case .travel:
            return .confirmCheckinAndBaggage
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        StructuredEntityAiL10n.string("entity_ai.intent.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        StructuredEntityAiL10n.string("entity_ai.intent.\(rawValue).desc", localeCode: localeCode)
    }
}

// MARK: - Risk Level & Source Kind

public enum StructuredEntityRiskLevel: String, Codable, Sendable, CaseIterable, Hashable {
    case clear
    case attention
    case urgent

    public var systemImage: String {
        switch self {
        case .clear: return "checkmark.shield.fill"
        case .attention: return "exclamationmark.triangle.fill"
        case .urgent: return "bell.badge.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        StructuredEntityAiL10n.string("entity_ai.risk.\(rawValue)", localeCode: localeCode)
    }
}

public enum StructuredEntityAiSourceKind: String, Codable, Sendable, Equatable, Hashable {
    case liveAi = "live_ai"
    case cached = "cached"
    case demoFixture = "demo_fixture"
    case heuristic = "heuristic"

    public func localizedBadge(localeCode: String) -> String {
        StructuredEntityAiL10n.string("entity_ai.source.\(rawValue)", localeCode: localeCode)
    }
}

// MARK: - Bilingual Field, Catch Item & Fact-Guard

public struct StructuredEntityBilingualField: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let originalLabel: String
    public let originalValue: String
    public let translatedLabel: String
    public let translatedValue: String
    public let secondaryValue: String
    public let isLockedFact: Bool
    public let isMonospaced: Bool

    public init(
        id: String,
        originalLabel: String,
        originalValue: String,
        translatedLabel: String,
        translatedValue: String,
        secondaryValue: String,
        isLockedFact: Bool = false,
        isMonospaced: Bool = false
    ) {
        self.id = id
        self.originalLabel = originalLabel
        self.originalValue = originalValue
        self.translatedLabel = translatedLabel
        self.translatedValue = translatedValue
        self.secondaryValue = secondaryValue
        self.isLockedFact = isLockedFact
        self.isMonospaced = isMonospaced
    }
}

public struct StructuredEntityCatchItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let severity: StructuredEntityRiskLevel
    public let titlePrimary: String
    public let titleSecondary: String
    public let detailPrimary: String
    public let detailSecondary: String
    public let actionHintPrimary: String
    public let actionHintSecondary: String

    public init(
        id: String,
        severity: StructuredEntityRiskLevel,
        titlePrimary: String,
        titleSecondary: String,
        detailPrimary: String,
        detailSecondary: String,
        actionHintPrimary: String,
        actionHintSecondary: String
    ) {
        self.id = id
        self.severity = severity
        self.titlePrimary = titlePrimary
        self.titleSecondary = titleSecondary
        self.detailPrimary = detailPrimary
        self.detailSecondary = detailSecondary
        self.actionHintPrimary = actionHintPrimary
        self.actionHintSecondary = actionHintSecondary
    }
}

public struct StructuredEntityFactGuardItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let fact: String
    public let preserved: Bool

    public init(fact: String, preserved: Bool) {
        self.id = fact
        self.fact = fact
        self.preserved = preserved
    }
}

public struct StructuredEntityFactGuardReport: Codable, Sendable, Equatable, Hashable {
    public let lockedFacts: [String]
    public let missingFacts: [String]
    public let items: [StructuredEntityFactGuardItem]

    public var totalCount: Int { lockedFacts.count }
    public var matchedCount: Int { max(0, lockedFacts.count - missingFacts.count) }
    public var isAllPreserved: Bool { missingFacts.isEmpty }

    public init(
        lockedFacts: [String],
        missingFacts: [String],
        items: [StructuredEntityFactGuardItem]
    ) {
        self.lockedFacts = lockedFacts
        self.missingFacts = missingFacts
        self.items = items
    }
}

// MARK: - Decode & Draft Results

public struct StructuredEntityAiDecodeResult: Codable, Sendable, Equatable {
    public let entityId: String
    public let entityKind: StructuredEntityKind
    public let sourceLanguage: StructuredEntityAiLanguage
    public let targetLanguage: StructuredEntityAiLanguage
    public let riskLevel: StructuredEntityRiskLevel
    public let summaryPrimary: String
    public let summarySecondary: String
    public let fields: [StructuredEntityBilingualField]
    public let catches: [StructuredEntityCatchItem]
    public let nextStepsPrimary: [String]
    public let nextStepsSecondary: [String]
    public let factGuard: StructuredEntityFactGuardReport
    public let isHeuristicFallback: Bool
    public let isDemoFixture: Bool
    public let sourceKind: StructuredEntityAiSourceKind
    public let cachedAtUnix: Int64
    public let modelNote: String
    public let latencyMs: Int

    public init(
        entityId: String,
        entityKind: StructuredEntityKind,
        sourceLanguage: StructuredEntityAiLanguage,
        targetLanguage: StructuredEntityAiLanguage,
        riskLevel: StructuredEntityRiskLevel,
        summaryPrimary: String,
        summarySecondary: String,
        fields: [StructuredEntityBilingualField],
        catches: [StructuredEntityCatchItem],
        nextStepsPrimary: [String],
        nextStepsSecondary: [String],
        factGuard: StructuredEntityFactGuardReport,
        isHeuristicFallback: Bool,
        isDemoFixture: Bool,
        sourceKind: StructuredEntityAiSourceKind,
        cachedAtUnix: Int64,
        modelNote: String,
        latencyMs: Int
    ) {
        self.entityId = entityId
        self.entityKind = entityKind
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.riskLevel = riskLevel
        self.summaryPrimary = summaryPrimary
        self.summarySecondary = summarySecondary
        self.fields = fields
        self.catches = catches
        self.nextStepsPrimary = nextStepsPrimary
        self.nextStepsSecondary = nextStepsSecondary
        self.factGuard = factGuard
        self.isHeuristicFallback = isHeuristicFallback
        self.isDemoFixture = isDemoFixture
        self.sourceKind = sourceKind
        self.cachedAtUnix = cachedAtUnix
        self.modelNote = modelNote
        self.latencyMs = latencyMs
    }

    public func withSourceKind(_ kind: StructuredEntityAiSourceKind) -> StructuredEntityAiDecodeResult {
        StructuredEntityAiDecodeResult(
            entityId: entityId,
            entityKind: entityKind,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            riskLevel: riskLevel,
            summaryPrimary: summaryPrimary,
            summarySecondary: summarySecondary,
            fields: fields,
            catches: catches,
            nextStepsPrimary: nextStepsPrimary,
            nextStepsSecondary: nextStepsSecondary,
            factGuard: factGuard,
            isHeuristicFallback: isHeuristicFallback,
            isDemoFixture: isDemoFixture,
            sourceKind: kind,
            cachedAtUnix: cachedAtUnix,
            modelNote: modelNote,
            latencyMs: latencyMs
        )
    }
}

public struct StructuredEntityAiDraftResult: Codable, Sendable, Equatable {
    public let entityId: String
    public let intent: StructuredEntityActionIntent
    public let targetLanguage: StructuredEntityAiLanguage
    public let motherTongueLanguage: StructuredEntityAiLanguage
    public let suggestedRecipient: String
    public let subject: String
    public let body: String
    public let backTranslatedSubject: String
    public let backTranslatedBody: String
    public let factGuard: StructuredEntityFactGuardReport
    public let isHeuristicFallback: Bool
    public let isDemoFixture: Bool
    public let generatedAtUnix: Int64

    public init(
        entityId: String,
        intent: StructuredEntityActionIntent,
        targetLanguage: StructuredEntityAiLanguage,
        motherTongueLanguage: StructuredEntityAiLanguage,
        suggestedRecipient: String,
        subject: String,
        body: String,
        backTranslatedSubject: String,
        backTranslatedBody: String,
        factGuard: StructuredEntityFactGuardReport,
        isHeuristicFallback: Bool,
        isDemoFixture: Bool,
        generatedAtUnix: Int64
    ) {
        self.entityId = entityId
        self.intent = intent
        self.targetLanguage = targetLanguage
        self.motherTongueLanguage = motherTongueLanguage
        self.suggestedRecipient = suggestedRecipient
        self.subject = subject
        self.body = body
        self.backTranslatedSubject = backTranslatedSubject
        self.backTranslatedBody = backTranslatedBody
        self.factGuard = factGuard
        self.isHeuristicFallback = isHeuristicFallback
        self.isDemoFixture = isDemoFixture
        self.generatedAtUnix = generatedAtUnix
    }
}

// MARK: - Demo Fixtures

public struct StructuredEntityEmailContext: Sendable, Equatable {
    public let subject: String
    public let bodySnippet: String
    public let senderName: String
    public let senderAddress: String

    public init(
        subject: String,
        bodySnippet: String,
        senderName: String,
        senderAddress: String
    ) {
        self.subject = subject
        self.bodySnippet = bodySnippet
        self.senderName = senderName
        self.senderAddress = senderAddress
    }
}

public enum StructuredEntityAiDemoFixtures: Sendable {
    public static func context(for entity: StructuredEntity, localeCode: String) -> StructuredEntityEmailContext {
        switch entity {
        case .bill(let bill):
            let inv = bill.invoiceNumber ?? "INV-2026-0418"
            let dateStr = bill.dateText ?? "2026-05-10"
            return StructuredEntityEmailContext(
                subject: "[\(bill.merchant)] Invoice #\(inv) — \(bill.formattedAmount)",
                bodySnippet: "Invoice \(inv) from \(bill.merchant) for \(bill.formattedAmount) dated \(dateStr). VAT/tax invoice requests must be submitted within 14 days of billing cycle close. Late settlement incurs 1.5% monthly fee.",
                senderName: "\(bill.merchant) Billing",
                senderAddress: "billing@\(normalizedDomain(bill.merchant))"
            )
        case .parcel(let parcel):
            let carrierLabel = StructuredEntityL10n.carrierName(parcel.carrier, localeCode: localeCode)
            let eta = parcel.etaText ?? "Tomorrow 18:00"
            return StructuredEntityEmailContext(
                subject: "\(carrierLabel) Shipment \(parcel.trackingNumber) — Customs & Delivery Update",
                bodySnippet: "Tracking \(parcel.trackingNumber) via \(carrierLabel). Estimated delivery \(eta). Cross-border parcels held over 72 hours require recipient commercial invoice or ID verification.",
                senderName: "\(carrierLabel) Tracking",
                senderAddress: "support@\(normalizedDomain(carrierLabel))"
            )
        case .travel(let travel):
            let pnr = travel.pnr ?? "K8M4QX"
            let route = travel.route ?? "PVG → NRT"
            let dep = travel.departureText ?? "09:35"
            return StructuredEntityEmailContext(
                subject: "Booking Confirmation \(travel.code) (\(route)) · PNR \(pnr)",
                bodySnippet: "Itinerary \(travel.code) \(route) departing \(dep). Booking reference \(pnr). International bag drop closes 60 minutes prior to departure; fare rules apply a change fee within 24 hours.",
                senderName: "Reservations Desk",
                senderAddress: "concierge@travel-desk.example.com"
            )
        }
    }

    public static var sampleEntities: [StructuredEntity] {
        [
            .bill(
                BillEntity(
                    merchant: "Sakura Cloud Tokyo",
                    formattedAmount: "¥12,800",
                    copyableAmount: "12800",
                    currency: "JPY",
                    invoiceNumber: "INV-JP-2026-0891",
                    dateText: "2026-05-10",
                    status: .due
                )
            ),
            .parcel(
                ParcelEntity(
                    carrier: .dhl,
                    trackingNumber: "DHL7749203814",
                    status: .inTransit,
                    etaText: "2026-05-04 17:00"
                )
            ),
            .travel(
                TravelEntity(
                    mode: .flight,
                    code: "NH920",
                    route: "PVG → NRT",
                    departureText: "2026-05-08 09:35",
                    pnr: "K8M4QX"
                )
            ),
        ]
    }

    private static func normalizedDomain(_ name: String) -> String {
        let letters = name
            .lowercased()
            .filter { $0.isLetter || $0.isNumber }
        let host = letters.isEmpty ? "merchant" : String(letters.prefix(18))
        return "\(host).example.com"
    }
}
