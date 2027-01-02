import Foundation
import PlumeModels

/// Bilingual vs single-target formatting mode for AI-generated calendar invitations.
public enum CalendarInviteAiLanguageLayout: String, CaseIterable, Codable, Sendable, Identifiable, Equatable, Hashable {
    case bilingualDual
    case singleTarget

    public var id: String { rawValue }

    public func localizedLabel(localeCode: String) -> String {
        CalendarInviteAiL10n.string("cal_invite_ai.layout.\(rawValue)", localeCode: localeCode)
    }
}

/// Communication register for synthesized meeting titles, agenda bullets, and pre-read items.
public enum CalendarInviteAiTone: String, CaseIterable, Codable, Sendable, Identifiable, Equatable, Hashable {
    case executive
    case collaborative
    case clientFormal
    case concise

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executive: return "briefcase"
        case .collaborative: return "person.2"
        case .clientFormal: return "building.columns"
        case .concise: return "bolt"
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        CalendarInviteAiL10n.string("cal_invite_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptGuidance: String {
        switch self {
        case .executive:
            return "Executive & decision-oriented: crisp objectives, measurable decisions, minimal fluff."
        case .collaborative:
            return "Collaborative & inclusive: clear shared goals, balanced discussion slots, friendly phrasing."
        case .clientFormal:
            return "Client-facing formal: polite business register (Keigo/Sie/Vous/Usted where appropriate), clear ownership."
        case .concise:
            return "Ultra-concise & scannable: tight timeboxes, short action-oriented agenda titles."
        }
    }
}

/// Comfort classification for an attendee's local meeting window.
public enum CalendarInviteTimezoneHealth: String, Codable, Sendable, Equatable, Hashable {
    case businessHours
    case stretchHours
    case offHours

    public func localizedLabel(localeCode: String) -> String {
        CalendarInviteAiL10n.string("cal_invite_ai.tz.health.\(rawValue)", localeCode: localeCode)
    }
}

/// Deterministic cross-timezone impact entry for one attendee or regional hub timezone.
public struct CalendarInviteTimezoneImpactRow: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let timeZoneId: String
    public let regionLabel: String
    public let abbreviation: String
    public let localTimeRange: String
    public let dayOffsetLabel: String?
    public let health: CalendarInviteTimezoneHealth
    public let attendeeHints: [String]
    public let isPrimaryInviteZone: Bool

    public init(
        timeZoneId: String,
        regionLabel: String,
        abbreviation: String,
        localTimeRange: String,
        dayOffsetLabel: String? = nil,
        health: CalendarInviteTimezoneHealth,
        attendeeHints: [String] = [],
        isPrimaryInviteZone: Bool = false
    ) {
        self.id = timeZoneId
        self.timeZoneId = timeZoneId
        self.regionLabel = regionLabel
        self.abbreviation = abbreviation
        self.localTimeRange = localTimeRange
        self.dayOffsetLabel = dayOffsetLabel
        self.health = health
        self.attendeeHints = attendeeHints
        self.isPrimaryInviteZone = isPrimaryInviteZone
    }
}

/// One timed agenda item inside an AI-synthesized meeting plan.
public struct CalendarInviteAiAgendaItem: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String
    public var minutes: Int
    public var primaryTitle: String
    public var secondaryTitle: String?
    public var ownerHint: String?

    public init(
        id: String = UUID().uuidString,
        minutes: Int,
        primaryTitle: String,
        secondaryTitle: String? = nil,
        ownerHint: String? = nil
    ) {
        self.id = id
        self.minutes = max(5, minutes)
        self.primaryTitle = primaryTitle
        let trimmedSecondary = secondaryTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.secondaryTitle = (trimmedSecondary?.isEmpty == false) ? trimmedSecondary : nil
        let trimmedOwner = ownerHint?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.ownerHint = (trimmedOwner?.isEmpty == false) ? trimmedOwner : nil
    }
}

/// Verification state for an individual schedule fact or glossary guard item.
public enum CalendarInviteTokenGuardStatus: String, Codable, Sendable, Equatable, Hashable {
    case preserved
    case flagged
}

/// Deterministic fact/token verification row displayed in the Architect drawer and verification modal.
public struct CalendarInviteTokenGuardItem: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let label: String
    public let tokenValue: String
    public let status: CalendarInviteTokenGuardStatus

    public init(
        id: String = UUID().uuidString,
        label: String,
        tokenValue: String,
        status: CalendarInviteTokenGuardStatus
    ) {
        self.id = id
        self.label = label
        self.tokenValue = tokenValue
        self.status = status
    }
}

/// Aggregate schedule token & glossary integrity result for an AI-generated calendar invite plan.
public struct CalendarInviteTokenGuardResult: Codable, Sendable, Equatable, Hashable {
    public let items: [CalendarInviteTokenGuardItem]
    public let preservedCount: Int
    public let flaggedCount: Int

    public var isAllPreserved: Bool {
        flaggedCount == 0
    }

    public init(items: [CalendarInviteTokenGuardItem]) {
        self.items = items
        self.preservedCount = items.filter { $0.status == .preserved }.count
        self.flaggedCount = items.filter { $0.status == .flagged }.count
    }
}

/// Complete AI-synthesized bilingual calendar invitation blueprint ready to preview, verify, and apply.
public struct CalendarInviteAiPlan: Codable, Sendable, Equatable {
    public var titlePrimary: String
    public var titleSecondary: String?
    public var formattedTitle: String
    public var formattedNotes: String
    public var agendaItems: [CalendarInviteAiAgendaItem]
    public var preReadChecklist: [String]
    public var suggestedDuration: CalendarInviteDuration
    public var suggestedTimeZoneId: String
    public var suggestedRecurrence: CalendarInviteRecurrence
    public var suggestedLocationHint: String?
    public var suggestedAttendees: [CalendarInviteAttendee]
    public var targetLanguage: TranslationTargetLanguage
    public var secondaryLanguage: TranslationTargetLanguage
    public var layout: CalendarInviteAiLanguageLayout
    public var tone: CalendarInviteAiTone
    public var backTranslationSummary: String
    public var isHeuristicFallback: Bool
    public var fromCache: Bool
    public var isDemo: Bool

    public var totalAgendaMinutes: Int {
        agendaItems.reduce(0) { $0 + $1.minutes }
    }

    public init(
        titlePrimary: String,
        titleSecondary: String? = nil,
        formattedTitle: String,
        formattedNotes: String,
        agendaItems: [CalendarInviteAiAgendaItem],
        preReadChecklist: [String] = [],
        suggestedDuration: CalendarInviteDuration,
        suggestedTimeZoneId: String,
        suggestedRecurrence: CalendarInviteRecurrence = .none,
        suggestedLocationHint: String? = nil,
        suggestedAttendees: [CalendarInviteAttendee] = [],
        targetLanguage: TranslationTargetLanguage,
        secondaryLanguage: TranslationTargetLanguage,
        layout: CalendarInviteAiLanguageLayout,
        tone: CalendarInviteAiTone,
        backTranslationSummary: String,
        isHeuristicFallback: Bool = false,
        fromCache: Bool = false,
        isDemo: Bool = false
    ) {
        self.titlePrimary = titlePrimary
        self.titleSecondary = titleSecondary
        self.formattedTitle = formattedTitle
        self.formattedNotes = formattedNotes
        self.agendaItems = agendaItems
        self.preReadChecklist = preReadChecklist
        self.suggestedDuration = suggestedDuration
        self.suggestedTimeZoneId = suggestedTimeZoneId
        self.suggestedRecurrence = suggestedRecurrence
        self.suggestedLocationHint = suggestedLocationHint
        self.suggestedAttendees = suggestedAttendees
        self.targetLanguage = targetLanguage
        self.secondaryLanguage = secondaryLanguage
        self.layout = layout
        self.tone = tone
        self.backTranslationSummary = backTranslationSummary
        self.isHeuristicFallback = isHeuristicFallback
        self.fromCache = fromCache
        self.isDemo = isDemo
    }
}

/// Curated one-click starter prompt preset inside the AI Architect drawer.
public struct CalendarInviteAiStarterPrompt: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let titleKey: String
    public let promptKey: String
    public let systemImage: String

    public init(id: String, titleKey: String, promptKey: String, systemImage: String) {
        self.id = id
        self.titleKey = titleKey
        self.promptKey = promptKey
        self.systemImage = systemImage
    }

    public func title(localeCode: String) -> String {
        CalendarInviteAiL10n.string(titleKey, localeCode: localeCode)
    }

    public func promptText(localeCode: String) -> String {
        CalendarInviteAiL10n.string(promptKey, localeCode: localeCode)
    }

    public static let curatedPresets: [CalendarInviteAiStarterPrompt] = [
        CalendarInviteAiStarterPrompt(
            id: "cross_border_qbr",
            titleKey: "cal_invite_ai.preset.qbr.title",
            promptKey: "cal_invite_ai.preset.qbr.prompt",
            systemImage: "chart.bar.doc.horizontal"
        ),
        CalendarInviteAiStarterPrompt(
            id: "client_kickoff",
            titleKey: "cal_invite_ai.preset.kickoff.title",
            promptKey: "cal_invite_ai.preset.kickoff.prompt",
            systemImage: "person.2.fill"
        ),
        CalendarInviteAiStarterPrompt(
            id: "tokyo_us_eng",
            titleKey: "cal_invite_ai.preset.eng_sync.title",
            promptKey: "cal_invite_ai.preset.eng_sync.prompt",
            systemImage: "chevron.left.forwardslash.chevron.right"
        ),
        CalendarInviteAiStarterPrompt(
            id: "contract_signoff",
            titleKey: "cal_invite_ai.preset.contract.title",
            promptKey: "cal_invite_ai.preset.contract.prompt",
            systemImage: "doc.text.magnifyingglass"
        ),
    ]
}

public extension TranslationTargetLanguage {
    /// Two-letter badge code used in Calendar Invite AI Architect controls.
    var calInviteShortCode: String {
        switch self {
        case .zhHans: return "ZH"
        case .en: return "EN"
        case .ja: return "JA"
        case .ko: return "KO"
        case .fr: return "FR"
        case .de: return "DE"
        case .es: return "ES"
        }
    }
}

extension TranslationTargetLanguage {
    var calInviteDefaultTitle: String {
        switch self {
        case .en: "Cross-Border Project Sync"
        case .zhHans: "跨境项目同步会"
        case .ja: "クロスボーダー定例ミーティング"
        case .ko: "글로벌 프로젝트 동기화 미팅"
        case .fr: "Point de synchronisation international"
        case .de: "Internationales Projekt-Sync-Meeting"
        case .es: "Reunión internacional de seguimiento"
        }
    }

    var calInviteDemoTitle: String {
        switch self {
        case .en: "Q3 Cross-Border Contract & Localization Review"
        case .zhHans: "Q3 跨境合同与本地化排期复盘会"
        case .ja: "Q3 クロスボーダー契約・ローカライズレビュー"
        case .ko: "Q3 글로벌 계약 및 현지화 일정 리뷰"
        case .fr: "Revue contrat Q3 et calendrier de localisation"
        case .de: "Q3 Vertragsprüfung & Lokalisierungs-Zeitplan"
        case .es: "Revisión de contrato Q3 y plan de localización"
        }
    }

    var calInviteDemoAgendaLabels: (String, String, String) {
        switch self {
        case .en: ("Q3 milestones & ARR delivery review", "Payment terms & SLA alignment", "Localization launch window & next owners")
        case .zhHans: ("复盘 Q3 核心里程碑与 ARR 进度", "确认付款条款与 SLA 服务标准", "锁定本地化上线窗口与后续责任人")
        case .ja: ("Q3マイルストーンとARR進捗の振り返り", "支払条件およびSLA基準の合意", "ローカライズ公開スケジュールと担当者確認")
        case .ko: ("Q3 마일스톤 및 ARR 진행 현황 점검", "결제 조건 및 SLA 기준 합의", "현지화 출시 일정 및 담당자 확정")
        case .fr: ("Bilan des jalons Q3 et suivi ARR", "Validation des conditions de paiement et SLA", "Calendrier de localisation et responsables")
        case .de: ("Q3-Meilensteine & ARR-Fortschritt", "Zahlungsbedingungen & SLA-Abstimmung", "Lokalisierungs-Zeitplan & Verantwortliche")
        case .es: ("Revisión de hitos Q3 y avance ARR", "Alineación de condiciones de pago y SLA", "Ventana de localización y responsables")
        }
    }

    var calInviteDemoPreRead: [String] {
        switch self {
        case .en: ["Review Q3 redline contract & SLA appendix before the call", "Confirm Plume Mail Responses API rollout readiness"]
        case .zhHans: ["会前审阅 Q3 合同修订版与 SLA 附件", "确认 Plume Mail Responses API 上线就绪清单"]
        case .ja: ["会議前にQ3契約改訂案とSLA付録を確認", "Plume Mail Responses API の展開準備状況を確認"]
        case .ko: ["회의 전 Q3 계약 수정안 및 SLA 부록 검토", "Plume Mail Responses API 출시 준비 상태 확인"]
        case .fr: ["Relire le contrat Q3 annoté et l'annexe SLA", "Confirmer la préparation au déploiement Plume Mail"]
        case .de: ["Q3-Vertragsentwurf und SLA-Anhang vorab prüfen", "Rollout-Bereitschaft für Plume Mail bestätigen"]
        case .es: ["Revisar el borrador de contrato Q3 y anexo SLA", "Confirmar la preparación de lanzamiento de Plume Mail"]
        }
    }
}
