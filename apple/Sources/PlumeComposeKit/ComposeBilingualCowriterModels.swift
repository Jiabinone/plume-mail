import Foundation
import PlumeModels

// MARK: - Continuation Goal

/// Writing intent goal guiding how the Bilingual Co-Writer continues the active compose draft.
public enum CowriterContinuationGoal: String, Codable, Sendable, CaseIterable, Identifiable {
    case continueThought = "continue_thought"
    case nextStepBridge = "next_step_bridge"
    case answerOpenQuestion = "answer_open_question"
    case culturalClosing = "cultural_closing"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .continueThought: "text.append"
        case .nextStepBridge: "arrow.right.circle"
        case .answerOpenQuestion: "questionmark.bubble"
        case .culturalClosing: "hand.wave"
        }
    }

    public var promptDirective: String {
        switch self {
        case .continueThought:
            "Seamlessly continue the writer's current paragraph or unfinished thought with natural idiomatic transitions."
        case .nextStepBridge:
            "Bridge naturally into concrete next steps, owner responsibilities, and clear dates or timeline confirmations."
        case .answerOpenQuestion:
            "Directly address any unanswered question or pending point raised in the replied-to email thread."
        case .culturalClosing:
            "Provide an idiomatic, culturally calibrated closing transition before the signature block."
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeBilingualCowriterL10n.string("cowriter.goal.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeBilingualCowriterL10n.string("cowriter.goal.\(rawValue).subtitle", localeCode: localeCode)
    }
}

// MARK: - Continuation Card Style & Insertion Mode

/// Rhetorical angle for each of the 3 bilingual continuation cards.
public enum CowriterOptionStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case direct = "direct"
    case actionBridge = "action_bridge"
    case warmClosing = "warm_closing"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .direct: "sparkles"
        case .actionBridge: "calendar.badge.clock"
        case .warmClosing: "heart.text.square"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeBilingualCowriterL10n.string("cowriter.style.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String, fallbackIndex: Int) -> CowriterOptionStyle {
        let norm = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "direct", "smooth", "smooth_direct", "natural":
            return .direct
        case "action_bridge", "action", "next_step", "timeline":
            return .actionBridge
        case "warm_closing", "closing", "diplomatic_closing", "polite_closing":
            return .warmClosing
        default:
            switch fallbackIndex % 3 {
            case 0: return .direct
            case 1: return .actionBridge
            default: return .warmClosing
            }
        }
    }
}

/// How an accepted continuation paragraph is merged into the compose body.
public enum CowriterInsertMode: String, Codable, Sendable, CaseIterable {
    case appendParagraph = "append_paragraph"
    case replaceLastParagraph = "replace_last_paragraph"
}

// MARK: - Continuation Card & Stream Parse Models

/// Single idiomatic continuation card with native-language back-translation gloss and preservation badges.
public struct CowriterContinuationOption: Identifiable, Equatable, Codable, Sendable {
    public var id: String
    public var style: CowriterOptionStyle
    public var title: String
    public var targetText: String
    public var nativeBackGloss: String
    public var rationale: String
    public var preservedTerms: [String]
    public var preservedNumbers: [String]

    public init(
        id: String,
        style: CowriterOptionStyle,
        title: String,
        targetText: String,
        nativeBackGloss: String,
        rationale: String,
        preservedTerms: [String] = [],
        preservedNumbers: [String] = []
    ) {
        self.id = id
        self.style = style
        self.title = title
        self.targetText = targetText
        self.nativeBackGloss = nativeBackGloss
        self.rationale = rationale
        self.preservedTerms = preservedTerms
        self.preservedNumbers = preservedNumbers
    }
}

/// Parsed output produced progressively during SSE streaming and finalized on completion.
public struct CowriterStreamParseResult: Equatable, Sendable {
    public var options: [CowriterContinuationOption]
    public var detectedDraftLanguage: String
    public var contextNotes: [String]
    public var isPartial: Bool

    public init(
        options: [CowriterContinuationOption] = [],
        detectedDraftLanguage: String = "",
        contextNotes: [String] = [],
        isPartial: Bool = false
    ) {
        self.options = options
        self.detectedDraftLanguage = detectedDraftLanguage
        self.contextNotes = contextNotes
        self.isPartial = isPartial
    }
}

/// Snapshot enabling 1-click Undo immediately after inserting or replacing a paragraph in the draft.
public struct CowriterInsertSnapshot: Equatable, Sendable {
    public var beforeBody: String
    public var afterBody: String
    public var appliedOptionTitle: String
    public var appliedMode: CowriterInsertMode

    public init(
        beforeBody: String,
        afterBody: String,
        appliedOptionTitle: String,
        appliedMode: CowriterInsertMode
    ) {
        self.beforeBody = beforeBody
        self.afterBody = afterBody
        self.appliedOptionTitle = appliedOptionTitle
        self.appliedMode = appliedMode
    }
}

/// Lightweight Writing Voice DNA context bridged safely without cross-kit target coupling.
public struct CowriterVoiceContext: Equatable, Sendable {
    public var profileName: String
    public var summary: String
    public var preferredClosing: String?
    public var culturalRule: String?

    public init(
        profileName: String,
        summary: String,
        preferredClosing: String? = nil,
        culturalRule: String? = nil
    ) {
        self.profileName = profileName
        self.summary = summary
        self.preferredClosing = preferredClosing
        self.culturalRule = culturalRule
    }
}

// MARK: - Demo Fixtures

enum CowriterDemoFixtures {
    struct OptionSeed {
        let style: CowriterOptionStyle
        let target: String
        let glossZh: String
        let glossEn: String
        let noteZh: String
        let noteEn: String
        let terms: [String]
        let numbers: [String]
    }

    static func sampleDraft(
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> (subject: String, body: String, intentHint: String) {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        switch targetLanguage {
        case .ja:
            return (
                subject: "Re: Q2 エンタープライズライセンスお見積り（PO-2026-418）",
                body: "田中様\n\nいつも大変お世話になっております。先日は Q2 エンタープライズ更新プランのご提案をお送りいただき、誠にありがとうございました。\n\n水曜日の午後のお打ち合わせですが、社内稟議の最終確認と調整が重なっており、",
                intentHint: isZh
                    ? "婉拒周三下午，建议改约周五上午 10:00，并确认 $48,500 含税报价与 PO-2026-418"
                    : "Politely decline Wed afternoon, propose Fri 10:00 AM, confirm $48,500 tax-inclusive PO-2026-418"
            )
        case .de:
            return (
                subject: "Re: Q2 Enterprise-Lizenz & Angebot (PO-2026-418)",
                body: "Sehr geehrte Frau Weber,\n\nvielen Dank für die Zusendung des aktualisierten Angebots über €48,500 sowie die SLA-Unterlagen.\n\nDen vorgeschlagenen Termin am Mittwoch können wir intern leider nicht wahrnehmen, da unser Einkaufsteam noch die Freigabe prüft.",
                intentHint: isZh
                    ? "建议改约周五上午 10:00，确认 PO-2026-418 与 SLA 条款不变"
                    : "Propose Friday at 10:00 AM and confirm PO-2026-418 and SLA terms remain unchanged"
            )
        case .fr:
            return (
                subject: "Re: Renouvellement Q2 & Bon de commande (PO-2026-418)",
                body: "Bonjour Claire,\n\nMerci pour votre proposition tarifaire de 48 500 € concernant le renouvellement de notre licence Plume Mail.\n\nNous ne pourrons malheureusement pas tenir le point de mercredi après-midi en raison d'une revue budgétaire interne.",
                intentHint: isZh
                    ? "改约周五上午 10:00，请对方提前确认 PO-2026-418 含税明细"
                    : "Propose Friday 10:00 AM and ask to confirm tax-inclusive PO-2026-418 details beforehand"
            )
        default:
            return (
                subject: "Re: Q2 Enterprise Renewal & Revised Quote (PO-2026-418)",
                body: "Hi Jordan,\n\nThanks for sending over the updated Q2 enterprise proposal ($48,500) and the SLA addendum.\n\nWe need to pass on the Wednesday afternoon review slot while our finance team wraps up internal sign-off,",
                intentHint: isZh
                    ? "婉拒周三下午，建议周五上午 10:00，确认 PO-2026-418 含税报价及 SLA 99.9%"
                    : "Politely decline Wednesday, propose Friday 10:00 AM, and confirm PO-2026-418 with 99.9% SLA"
            )
        }
    }

    static func reasoningSteps(
        targetLanguage: TranslationTargetLanguage,
        goal: CowriterContinuationGoal,
        intentHint: String,
        localeCode: String
    ) -> [String] {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let cleanIntent = intentHint.trimmingCharacters(in: .whitespacesAndNewlines)
        if isZh {
            return [
                "1. 正在解析草稿尾部语境与来信上下文，识别目标输出语种：\(targetLanguage.nativeName)（\(goal.localizedTitle(localeCode: localeCode))）。",
                cleanIntent.isEmpty
                    ? "2. 未填写额外意图提示，已自动提取草稿中的待定排期、报价金额与 PO 编号作为锚点。"
                    : "2. 融合用户母语意图提示：「\(cleanIntent)」，并保持与草稿首段一致的礼貌商务敬语层级。",
                "3. 校验 SQLite 术语词库（Plume Mail / Responses API / SLA）与数值事实锁（PO-2026-418 / $48,500），避免续写漂移。",
                "4. 并行构建 3 组差异化续写方向：自然承接续写、下一步推进与确认、地道礼貌收尾，并附带中文反译核对。"
            ]
        }
        return [
            "1. Grounding on editable draft tail and replied-to thread for \(targetLanguage.nativeName) (\(goal.localizedTitle(localeCode: localeCode))).",
            cleanIntent.isEmpty
                ? "2. No custom intent nudge supplied; anchoring on open schedule, pricing, and PO references in draft."
                : "2. Blending native intent nudge: \"\(cleanIntent)\" while matching the draft's register.",
            "3. Enforcing SQLite glossary locks (Plume Mail, SLA) and exact numeric anchors (PO-2026-418, $48,500).",
            "4. Generating 3 distinct continuations (Direct, Action & Timeline, Warm Closing) with native back-translation glosses."
        ]
    }

    static func optionSeeds(
        targetLanguage: TranslationTargetLanguage,
        goal: CowriterContinuationGoal,
        hasIntent: Bool
    ) -> [OptionSeed] {
        switch targetLanguage {
        case .ja:
            return [
                OptionSeed(
                    style: .direct,
                    target: "誠に恐れ入りますが、今週金曜日の午前10:00にて改めてお時間を頂戴できますでしょうか。なお、PO-2026-418 のお見積金額 $48,500 が税込条件である点についても、当日の冒頭であわせて確認させていただけますと幸いです。",
                    glossZh: "非常抱歉给您添麻烦，不知可否改约本周五上午 10:00？另外关于 PO-2026-418 的 $48,500 报价是否含税，也希望能借当天开场一并确认。",
                    glossEn: "Apologies for the inconvenience—could we reschedule for Friday at 10:00 AM? We would also appreciate confirming at the start of the call that $48,500 under PO-2026-418 is tax-inclusive.",
                    noteZh: "使用「誠に恐れ入りますが」「頂戴できますでしょうか」标准商务缓冲敬语，礼貌转入周五 10:00 与含税确认。",
                    noteEn: "Uses authentic Japanese business cushioning before proposing Friday 10:00 AM.",
                    terms: ["Plume Mail", "SLA"],
                    numbers: ["PO-2026-418", "$48,500", "10:00"]
                ),
                OptionSeed(
                    style: .actionBridge,
                    target: "次のステップとして、金曜日の午前10:00（30分間）のオンライン会議にて、SLA 条項および PO-2026-418（税込 $48,500）の最終合意を進めたく存じます。木曜日の17:00までに改訂版の発注書ドラフトをお送りいただけますと、弊社法務の確認がスムーズに完了いたします。",
                    glossZh: "作为下一步安排，希望在周五上午 10:00（30 分钟）线上会议上完成 SLA 条款及含税 $48,500（PO-2026-418）的最终确认。若您能在周四 17:00 前发来修订版订单草稿，我方法务可顺利完成审阅。",
                    glossEn: "As next steps, let's finalize the SLA terms and tax-inclusive PO-2026-418 ($48,500) during a 30-min call Friday at 10:00 AM. Sending the revised PO draft by Thursday 17:00 will let our legal team clear it smoothly.",
                    noteZh: "明确会议时长、周四 17:00 前置交付物与法务审批节点，适合推进签约。",
                    noteEn: "Anchors call duration, Thursday 17:00 deliverable, and legal sign-off.",
                    terms: ["SLA"],
                    numbers: ["PO-2026-418", "$48,500", "10:00", "17:00"]
                ),
                OptionSeed(
                    style: .warmClosing,
                    target: "お忙しいところ日程変更をお願いし大変恐縮ではございますが、貴社との継続的なパートナーシップを大切にしております。金曜日に前向きなお話ができますことを楽しみにしております。",
                    glossZh: "在您百忙之中提出调整日程实在过意不去，我们十分珍视与贵司的长期合作关系，期待周五能够展开富有建设性的沟通。",
                    glossEn: "Thank you for your flexibility despite your busy schedule—we truly value our partnership and look forward to a productive conversation on Friday.",
                    noteZh: "以「貴社とのパートナーシップ」收束情绪价值，自然衔接日文商务签名。",
                    noteEn: "Reinforces long-term partnership warmth right before a Japanese sign-off.",
                    terms: [],
                    numbers: []
                )
            ]
        case .de:
            return [
                OptionSeed(
                    style: .direct,
                    target: "Gerne möchten wir stattdessen Freitag um 10:00 Uhr vorschlagen. Bis dahin klären wir intern die letzten Details zu PO-2026-418 und bitten Sie lediglich um eine kurze Bestätigung, dass der Betrag von €48,500 alle Steuern sowie das vereinbarte SLA abdeckt.",
                    glossZh: "我们希望改约本周五上午 10:00。在此之前我方会完成 PO-2026-418 的内部最终确认，也请您顺便简短确认 €48,500 报价已含税并涵盖既定 SLA。",
                    glossEn: "We would gladly propose Friday at 10:00 AM instead, while confirming PO-2026-418 internally and asking for quick confirmation that €48,500 includes taxes and the agreed SLA.",
                    noteZh: "德语正式 Sie 敬称，结构紧凑不拖沓。",
                    noteEn: "Formal German Sie phrasing with concise schedule and tax confirmation.",
                    terms: ["SLA"],
                    numbers: ["PO-2026-418", "€48,500", "10:00"]
                ),
                OptionSeed(
                    style: .actionBridge,
                    target: "Als nächsten Schritt schlage ich vor, dass Sie uns bis Donnerstag, 16:00 Uhr die überarbeitete Bestellübersicht (PO-2026-418) zusenden, damit wir am Freitag um 10:00 Uhr direkt zur finalen Freigabe übergehen können.",
                    glossZh: "下一步建议您在周四 16:00 前把修订后的订单明细（PO-2026-418）发给我们，以便周五 10:00 会上直接推进最终批准。",
                    glossEn: "As a next step, please share the revised PO-2026-418 summary by Thursday 16:00 so we can move straight to final sign-off on Friday at 10:00.",
                    noteZh: "明确周四截止时间与周五签批动作。",
                    noteEn: "Sets a concrete Thursday checkpoint leading into Friday's approval.",
                    terms: [],
                    numbers: ["PO-2026-418", "16:00", "10:00"]
                ),
                OptionSeed(
                    style: .warmClosing,
                    target: "Vielen Dank für Ihr Verständnis und Ihre Flexibilität bei der Terminfindung. Wir freuen uns auf den konstruktiven Austausch am Freitag.",
                    glossZh: "非常感谢您对调整会议时间的理解与灵活配合，期待周五与您进行富有成效的交流。",
                    glossEn: "Thank you for your understanding and flexibility with rescheduling; we look forward to a constructive discussion on Friday.",
                    noteZh: "标准得体的德语商务结尾衔接。",
                    noteEn: "Warm, professional German closing transition.",
                    terms: [],
                    numbers: []
                )
            ]
        case .fr:
            return [
                OptionSeed(
                    style: .direct,
                    target: "Nous vous proposons donc de reporter notre échange à vendredi à 10h00. D'ici là, pourriez-vous nous confirmer que le montant de 48 500 € pour le bon de commande PO-2026-418 s'entend bien toutes taxes comprises, avec le maintien de notre SLA Plume Mail ?",
                    glossZh: "因此我们提议将沟通改约至周五上午 10:00。在此之前，能否请您确认 PO-2026-418 对应的 48,500 € 为含税价格且维持现有 Plume Mail SLA？",
                    glossEn: "We therefore propose moving our call to Friday at 10:00 AM, and kindly ask you to confirm that €48,500 on PO-2026-418 is tax-inclusive with our Plume Mail SLA intact.",
                    noteZh: "地道法语 Vous 礼貌衔接，清晰核实含税与 SLA。",
                    noteEn: "Polite French Vous transition confirming tax-inclusive pricing and SLA.",
                    terms: ["Plume Mail", "SLA"],
                    numbers: ["PO-2026-418", "48 500 €", "10h00"]
                ),
                OptionSeed(
                    style: .actionBridge,
                    target: "Afin de préparer au mieux la réunion de vendredi à 10h00, notre équipe achats validera les annexes d'ici jeudi soir dès réception du récapitulatif PO-2026-418 mis à jour.",
                    glossZh: "为了充分准备周五 10:00 的会议，只要收到更新后的 PO-2026-418 摘要，我方采购团队将在周四晚间前完成附件审核。",
                    glossEn: "To prepare for Friday at 10:00 AM, our procurement team will validate the annexes by Thursday evening once we receive the updated PO-2026-418 summary.",
                    noteZh: "突出双方协同节点与周四前置准备。",
                    noteEn: "Establishes mutual pre-read milestones before Friday's call.",
                    terms: [],
                    numbers: ["PO-2026-418", "10h00"]
                ),
                OptionSeed(
                    style: .warmClosing,
                    target: "Je vous remercie par avance pour votre flexibilité et reste à votre disposition si un autre créneau vous convenait mieux vendredi matin.",
                    glossZh: "提前感谢您的灵活配合；若周五上午有其他更方便的时段，也请随时告知我。",
                    glossEn: "Thank you in advance for your flexibility—please let me know if another Friday morning slot works better.",
                    noteZh: "优雅得体的法语收尾缓冲句。",
                    noteEn: "Courteous French closing option leaving room for alternative morning slots.",
                    terms: [],
                    numbers: []
                )
            ]
        default:
            let opener = goal == .answerOpenQuestion && !hasIntent
                ? "Following up on your question around service credits,"
                : "Could we move our review to Friday at 10:00 AM instead?"
            return [
                OptionSeed(
                    style: .direct,
                    target: "\(opener) By then our finance team will finish reviewing PO-2026-418, and it would help to confirm upfront that the $48,500 quote is tax-inclusive alongside the 99.9% SLA for Plume Mail.",
                    glossZh: "我们能否改约周五上午 10:00？届时我方财务将完成 PO-2026-418 审核，也希望提前确认 $48,500 报价已含税并包含 Plume Mail 99.9% SLA。",
                    glossEn: "Proposes Friday 10:00 AM cleanly while asking to confirm tax-inclusive $48,500 pricing on PO-2026-418 and the 99.9% SLA.",
                    noteZh: "语气温和干练，直接把拒绝对话转向周五 10:00 确认点。",
                    noteEn: "Keeps momentum forward by pairing the reschedule with exact PO and tax verification.",
                    terms: ["Plume Mail", "SLA"],
                    numbers: ["PO-2026-418", "$48,500", "99.9%", "10:00 AM"]
                ),
                OptionSeed(
                    style: .actionBridge,
                    target: "Next steps: if you can share the revised tax-inclusive order form for PO-2026-418 ($48,500) by Thursday at 4:00 PM, I will circulate it to procurement ahead of Friday's 10:00 AM call so we can sign off live.",
                    glossZh: "下一步安排：若您能在周四下午 4:00 前发来 PO-2026-418（$48,500）含税修订版订单，我会在周五 10:00 会前同步给采购，争取会上直接拍板签署。",
                    glossEn: "Defines a clear Thursday 4:00 PM handoff so Friday's 10:00 AM call can close with live sign-off.",
                    noteZh: "用结构化 Next steps 明确双方交付物与截止时间。",
                    noteEn: "Action-oriented bridge with explicit owner, deliverable, and cutoff time.",
                    terms: [],
                    numbers: ["PO-2026-418", "$48,500", "4:00 PM", "10:00 AM"]
                ),
                OptionSeed(
                    style: .warmClosing,
                    target: "Thanks again for your flexibility while we finalize internal approvals—we truly appreciate your partnership on the Plume Mail rollout and look forward to connecting on Friday.",
                    glossZh: "再次感谢您在我们完成内部审批期间的灵活配合——非常感谢贵团队在 Plume Mail 落地上的支持，期待周五沟通。",
                    glossEn: "Warm closing reinforcing partnership appreciation right before the signature.",
                    noteZh: "高情商收尾段，完美衔接末尾自动签名档。",
                    noteEn: "Polished diplomatic closing that leads naturally into your email signature.",
                    terms: ["Plume Mail"],
                    numbers: []
                )
            ]
        }
    }
}
