import Foundation
import PlumeModels

/// Business scenario guiding tone, cadence, and value-add angles across the multi-touch sequence.
public enum FollowUpSequenceGoal: String, Codable, Sendable, CaseIterable, Identifiable {
    case partnershipProposal = "partnership_proposal"
    case vendorEscalation = "vendor_escalation"
    case executiveDecision = "executive_decision"
    case recruitingOutreach = "recruiting_outreach"
    case renewalConfirmation = "renewal_confirmation"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .partnershipProposal: "handshake"
        case .vendorEscalation: "shippingbox.and.arrow.backward"
        case .executiveDecision: "crown"
        case .recruitingOutreach: "person.badge.plus"
        case .renewalConfirmation: "arrow.triangle.2.circlepath.circle"
        }
    }

    public var promptDirective: String {
        switch self {
        case .partnershipProposal:
            "Business partnership or client proposal progression: Day 0 frames core value and numbers; subsequent touches offer concrete case proof, clarify terms, and close gracefully without pressure."
        case .vendorEscalation:
            "Procurement or vendor deliverable follow-up: keep commercial respect intact while progressively tightening SLA, delivery milestone, and PO confirmation asks."
        case .executiveDecision:
            "Executive decision or sign-off request: ultra-concise bottom-line-up-front framing, zero fluff, easy one-line reply triggers, and respectful closure."
        case .recruitingOutreach:
            "Cross-border recruiting or candidate/interviewer scheduling follow-up: warm personal relevance, clear role or slot highlights, and courteous opt-out."
        case .renewalConfirmation:
            "Customer contract renewal or scope confirmation: reinforce continuity ROI, protect quoted pricing/dates verbatim, and offer streamlined sign-off paths."
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeFollowUpSequenceL10n.string("compose_seq.goal.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeFollowUpSequenceL10n.string("compose_seq.goal.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Cultural escalation curve controlling how direct or deferential each subsequent touch feels.
public enum FollowUpEscalationCurve: String, Codable, Sendable, CaseIterable, Identifiable {
    case gentleDeferential = "gentle_deferential"
    case balancedExecutive = "balanced_executive"
    case crispDirect = "crisp_direct"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .gentleDeferential: "leaf"
        case .balancedExecutive: "scale.3d"
        case .crispDirect: "bolt"
        }
    }

    public var promptDirective: String {
        switch self {
        case .gentleDeferential:
            "Gentle & Deferential curve: prioritize relationship preservation, soft indirect nudges, high-context courtesy, and an explicit pressure-free closing option."
        case .balancedExecutive:
            "Balanced Executive curve: warm professional opener, crisp value-add nudge on Day +3, concrete decision bridge on Day +7, and dignified close."
        case .crispDirect:
            "Crisp & Direct curve: brisk, time-respecting clarity from Step 1 onward with unambiguous owner/date asks while remaining culturally polite."
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeFollowUpSequenceL10n.string("compose_seq.curve.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeFollowUpSequenceL10n.string("compose_seq.curve.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Multi-touch cadence length and day-offset schedule.
public enum FollowUpStepCountOption: String, Codable, Sendable, CaseIterable, Identifiable {
    case threeSteps = "three_steps"
    case fourSteps = "four_steps"

    public var id: String { rawValue }

    public var dayOffsets: [Int] {
        switch self {
        case .threeSteps: [0, 3, 7]
        case .fourSteps: [0, 3, 7, 12]
        }
    }

    public var stepCount: Int { dayOffsets.count }

    public func localizedTitle(localeCode: String) -> String {
        ComposeFollowUpSequenceL10n.string("compose_seq.cadence.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeFollowUpSequenceL10n.string("compose_seq.cadence.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Supported target languages for cross-border follow-up sequence generation.
public enum FollowUpTargetLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case en = "en"
    case zhHans = "zh-CN"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"

    public var id: String { rawValue }

    public var shortCode: String {
        switch self {
        case .en: "EN"
        case .zhHans: "ZH-CN"
        case .ja: "JA"
        case .ko: "KO"
        case .de: "DE"
        case .fr: "FR"
        case .es: "ES"
        }
    }

    public var nativeName: String {
        switch self {
        case .en: "English"
        case .zhHans: "简体中文"
        case .ja: "日本語"
        case .ko: "한국어"
        case .de: "Deutsch"
        case .fr: "Français"
        case .es: "Español"
        }
    }

    public var aiLanguageCode: String { rawValue }

    public var translationTargetLanguage: TranslationTargetLanguage {
        switch self {
        case .en: .en
        case .zhHans: .zhHans
        case .ja: .ja
        case .ko: .ko
        case .de: .de
        case .fr: .fr
        case .es: .es
        }
    }

    public var culturalBaseline: String {
        switch self {
        case .en:
            "International Business English: concise, active voice, clear CTA, polite without excessive apology."
        case .zhHans:
            "Simplified Chinese Business: respectful salutation, clear context recap, harmonious yet actionable closing."
        case .ja:
            "Japanese Business Keigo (丁寧語・尊敬語・謙譲語): seasonable/courteous cushion phrases (クッション言葉), avoid blunt demands, use 「何卒よろしくお願い申し上げます」."
        case .ko:
            "Korean Business Honorifics (하십시오체 / 해요체): deferential opening, respectful pacing, clear schedule framing."
        case .de:
            "German Formal Business (Sie-Form): structured, factual, precise dates/amounts, polite 'Vielen Dank im Voraus' / 'Mit freundlichen Grüßen'."
        case .fr:
            "French Formal Business (Vous-Form): diplomatic courtesy, structured transition phrases, refined closing ('Bien cordialement')."
        case .es:
            "Spanish Professional (Usted/formal): warm relational greeting paired with concrete next-step dates."
        }
    }

    public static func from(translationLanguage: TranslationTargetLanguage) -> FollowUpTargetLanguage {
        switch translationLanguage {
        case .en: .en
        case .zhHans: .zhHans
        case .ja: .ja
        case .ko: .ko
        case .de: .de
        case .fr: .fr
        case .es: .es
        }
    }
}

/// Perceived pushiness / cultural urgency level for a single follow-up touch.
public enum FollowUpPressureLevel: String, Codable, Sendable, CaseIterable {
    case low = "low"
    case moderate = "moderate"
    case firm = "firm"

    public var sfSymbol: String {
        switch self {
        case .low: "checkmark.seal"
        case .moderate: "gauge.with.dots.needle.50percent"
        case .firm: "exclamationmark.bubble"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeFollowUpSequenceL10n.string("compose_seq.pressure.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String, fallbackDayOffset: Int) -> FollowUpPressureLevel {
        let norm = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "low", "gentle", "soft", "light", "deferential":
            return .low
        case "moderate", "medium", "balanced", "warm":
            return .moderate
        case "firm", "high", "direct", "clear", "urgent":
            return .firm
        default:
            if fallbackDayOffset <= 0 { return .low }
            if fallbackDayOffset <= 4 { return .moderate }
            return .firm
        }
    }
}

/// Single step in the multi-touch cross-language follow-up sequence.
public struct FollowUpSequenceStep: Identifiable, Equatable, Codable, Sendable {
    public var id: String
    public var stepIndex: Int
    public var dayOffset: Int
    public var roleLabel: String
    public var recommendedWindow: String
    public var subject: String
    public var body: String
    public var backTranslation: String
    public var culturalTip: String
    public var pressureLevel: FollowUpPressureLevel

    public init(
        id: String? = nil,
        stepIndex: Int,
        dayOffset: Int,
        roleLabel: String,
        recommendedWindow: String,
        subject: String,
        body: String,
        backTranslation: String,
        culturalTip: String,
        pressureLevel: FollowUpPressureLevel
    ) {
        self.id = id ?? "step-\(stepIndex)-day-\(dayOffset)"
        self.stepIndex = stepIndex
        self.dayOffset = dayOffset
        self.roleLabel = roleLabel
        self.recommendedWindow = recommendedWindow
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.culturalTip = culturalTip
        self.pressureLevel = pressureLevel
    }
}

/// Verification summary ensuring amounts, dates, percentages, and IDs from Day 0 stay consistent.
public struct FollowUpSequenceFactGuard: Equatable, Codable, Sendable {
    public var sourceAnchors: [String]
    public var preservedAnchors: [String]
    public var missingAnchors: [String]
    public var isConsistent: Bool

    public init(
        sourceAnchors: [String] = [],
        preservedAnchors: [String] = [],
        missingAnchors: [String] = [],
        isConsistent: Bool = true
    ) {
        self.sourceAnchors = sourceAnchors
        self.preservedAnchors = preservedAnchors
        self.missingAnchors = missingAnchors
        self.isConsistent = isConsistent
    }
}

/// Complete parsed follow-up sequence plan ready for review, inline tuning, and draft export.
public struct FollowUpSequencePlan: Equatable, Codable, Sendable {
    public var goal: FollowUpSequenceGoal
    public var curve: FollowUpEscalationCurve
    public var targetLanguage: FollowUpTargetLanguage
    public var stepCountOption: FollowUpStepCountOption
    public var steps: [FollowUpSequenceStep]
    public var reasoningTrace: String
    public var factGuard: FollowUpSequenceFactGuard
    public var deliveryWindowSummary: String
    public var isPartial: Bool

    public init(
        goal: FollowUpSequenceGoal = .partnershipProposal,
        curve: FollowUpEscalationCurve = .balancedExecutive,
        targetLanguage: FollowUpTargetLanguage = .en,
        stepCountOption: FollowUpStepCountOption = .threeSteps,
        steps: [FollowUpSequenceStep] = [],
        reasoningTrace: String = "",
        factGuard: FollowUpSequenceFactGuard = FollowUpSequenceFactGuard(),
        deliveryWindowSummary: String = "",
        isPartial: Bool = false
    ) {
        self.goal = goal
        self.curve = curve
        self.targetLanguage = targetLanguage
        self.stepCountOption = stepCountOption
        self.steps = steps
        self.reasoningTrace = reasoningTrace
        self.factGuard = factGuard
        self.deliveryWindowSummary = deliveryWindowSummary
        self.isPartial = isPartial
    }
}
