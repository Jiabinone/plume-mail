import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for the
/// Trackers Hub AI Bilingual Concierge & Cross-Language Support Studio (`trackers_ai.*`).
public enum TrackersAiConciergeL10n: Sendable {
    public static let enTable: [String: String] = [
        "trackers_ai.toggle.concierge": "AI Concierge",
        "trackers_ai.toggle.concierge_help": "Toggle AI Bilingual Logistics, Travel & Billing Concierge",

        "trackers_ai.card.ai_support": "AI Support",
        "trackers_ai.card.ai_support_help": "Draft cross-language support, reschedule, or dispute email",
        "trackers_ai.card.bilingual_badge": "AI Brief",

        "trackers_ai.drawer.title": "AI Bilingual Concierge",
        "trackers_ai.drawer.subtitle": "Bilingual status digest, urgent queue & multi-currency risks",
        "trackers_ai.drawer.badge.live": "Live AI",
        "trackers_ai.drawer.badge.demo": "Demo",
        "trackers_ai.drawer.badge.cached": "Cached",
        "trackers_ai.drawer.badge.heuristic": "Local Summary",
        "trackers_ai.drawer.analyze": "Analyze Trackers",
        "trackers_ai.drawer.refresh": "Refresh Concierge Brief",
        "trackers_ai.drawer.copy_brief": "Copy Brief",
        "trackers_ai.drawer.copied_brief": "Copied",
        "trackers_ai.drawer.collapse": "Collapse AI Concierge",
        "trackers_ai.drawer.brief_title": "Executive Status Brief",
        "trackers_ai.drawer.queue_title": "Priority Action Queue",
        "trackers_ai.drawer.risks_title": "Multi-Currency Bills & Delay Risks",
        "trackers_ai.drawer.draft_btn": "Draft",
        "trackers_ai.drawer.loading": "Synthesizing bilingual logistics, travel & billing brief…",
        "trackers_ai.drawer.empty": "Click Analyze Trackers to generate a bilingual status brief and priority actions.",
        "trackers_ai.drawer.no_items": "No active packages, trips, or bills to analyze.",
        "trackers_ai.drawer.disabled_title": "AI Concierge is turned off",
        "trackers_ai.drawer.disabled_body": "Enable AI in Settings to synthesize multilingual tracking briefings and draft carrier support emails.",
        "trackers_ai.drawer.open_settings": "Open AI Settings",
        "trackers_ai.drawer.error_prefix": "AI Concierge error: %@",
        "trackers_ai.drawer.toast_copied": "Copied AI Concierge brief",

        "trackers_ai.intent.track_or_expedite": "Track / Expedite",
        "trackers_ai.intent.track_or_expedite.desc": "Check transit, customs hold, or request priority delivery",
        "trackers_ai.intent.reschedule_or_modify": "Reschedule / Modify",
        "trackers_ai.intent.reschedule_or_modify.desc": "Change flight/train booking, seat, or delivery address",
        "trackers_ai.intent.dispute_or_refund": "Dispute / Refund",
        "trackers_ai.intent.dispute_or_refund.desc": "Challenge charge, claim damage, or request refund",
        "trackers_ai.intent.request_invoice_or_confirm": "Invoice / Confirm",
        "trackers_ai.intent.request_invoice_or_confirm.desc": "Request official tax invoice, itinerary, or delivery proof",

        "trackers_ai.tone.polite": "Polite",
        "trackers_ai.tone.firm": "Firm",
        "trackers_ai.tone.concise": "Concise",
        "trackers_ai.tone.formal": "Formal",

        "trackers_ai.severity.urgent": "Urgent",
        "trackers_ai.severity.attention": "Attention",
        "trackers_ai.severity.ok": "On Track",

        "trackers_ai.studio.title": "AI Cross-Language Support Studio",
        "trackers_ai.studio.subtitle": "Compose carrier, airline, or billing emails in the merchant's language",
        "trackers_ai.studio.close": "Close",
        "trackers_ai.studio.detected_lang": "Detected: %@",
        "trackers_ai.studio.target_lang": "Merchant Language",
        "trackers_ai.studio.intent_label": "Support Intent",
        "trackers_ai.studio.tone_label": "Tone",
        "trackers_ai.studio.note_label": "Your Request Details",
        "trackers_ai.studio.note_placeholder": "Optional note in your own language (e.g., stuck in customs for 3 days, please confirm if invoice needed)…",
        "trackers_ai.studio.generate": "Generate Draft",
        "trackers_ai.studio.regenerate": "Regenerate",
        "trackers_ai.studio.generating": "Drafting in merchant language…",
        "trackers_ai.studio.draft_pane_title": "Target Email (Editable)",
        "trackers_ai.studio.subject_label": "Subject",
        "trackers_ai.studio.body_label": "Message Body",
        "trackers_ai.studio.back_pane_title": "Back-Translation Verification",
        "trackers_ai.studio.back_translating": "Back-translating for verification…",
        "trackers_ai.studio.back_same_lang": "Draft matches your UI language — no back-translation needed.",
        "trackers_ai.studio.back_empty": "Back-translation will appear after the draft is generated.",
        "trackers_ai.studio.id_check_ok": "All %lld key IDs preserved verbatim",
        "trackers_ai.studio.id_check_missing": "Missing ID: %@",
        "trackers_ai.studio.glossary_badge": "%lld glossary terms",
        "trackers_ai.studio.copy_all": "Copy Subject & Body",
        "trackers_ai.studio.copied_all": "Copied",
        "trackers_ai.studio.toast_copied": "Copied subject & body",
        "trackers_ai.studio.open_compose": "Open in Compose",
        "trackers_ai.studio.toast_compose_ready": "Draft loaded into Compose",
        "trackers_ai.studio.ai_off_title": "Turn on AI to draft cross-language support emails",
        "trackers_ai.studio.ai_off_body": "Configure your AI provider in Settings to draft carrier, airline, and billing disputes with automatic identifier verification.",
        "trackers_ai.studio.error_retry": "Retry",
        "trackers_ai.studio.no_draft_hint": "Select an intent, tone, and target language, then click Generate Draft.",
    ]

    public static let zhHansTable: [String: String] = [
        "trackers_ai.toggle.concierge": "AI 管家",
        "trackers_ai.toggle.concierge_help": "展开或收起包裹行程账单 AI 双语管家",

        "trackers_ai.card.ai_support": "AI 沟通",
        "trackers_ai.card.ai_support_help": "用对方语言起草催件、改签或账单争议邮件",
        "trackers_ai.card.bilingual_badge": "AI 双语",

        "trackers_ai.drawer.title": "AI 双语管家",
        "trackers_ai.drawer.subtitle": "双语状态摘要、优先处理队列与多币种/延误风险提示",
        "trackers_ai.drawer.badge.live": "实时 AI",
        "trackers_ai.drawer.badge.demo": "演示模式",
        "trackers_ai.drawer.badge.cached": "已缓存",
        "trackers_ai.drawer.badge.heuristic": "本地摘要",
        "trackers_ai.drawer.analyze": "分析追踪项",
        "trackers_ai.drawer.refresh": "刷新管家简报",
        "trackers_ai.drawer.copy_brief": "复制简报",
        "trackers_ai.drawer.copied_brief": "已复制",
        "trackers_ai.drawer.collapse": "收起 AI 管家",
        "trackers_ai.drawer.brief_title": "执行摘要",
        "trackers_ai.drawer.queue_title": "优先处理队列",
        "trackers_ai.drawer.risks_title": "多币种账单与延误风险",
        "trackers_ai.drawer.draft_btn": "起草邮件",
        "trackers_ai.drawer.loading": "正在生成双语物流、行程与账单简报…",
        "trackers_ai.drawer.empty": "点击「分析追踪项」生成双语状态简报与优先处理建议。",
        "trackers_ai.drawer.no_items": "当前没有可分析的活跃包裹、行程或账单。",
        "trackers_ai.drawer.disabled_title": "AI 双语管家未开启",
        "trackers_ai.drawer.disabled_body": "前往「设置 → AI」启用后，即可自动生成多语种物流行程简报并起草跨语言客服邮件。",
        "trackers_ai.drawer.open_settings": "打开 AI 设置",
        "trackers_ai.drawer.error_prefix": "AI 管家请求失败：%@",
        "trackers_ai.drawer.toast_copied": "已复制 AI 管家简报",

        "trackers_ai.intent.track_or_expedite": "催件 / 查清关",
        "trackers_ai.intent.track_or_expedite.desc": "查询包裹在途状态、清关滞留或催促优先派送",
        "trackers_ai.intent.reschedule_or_modify": "改签 / 改地址",
        "trackers_ai.intent.reschedule_or_modify.desc": "申请航班/车次改签、调整行程或修改收货地址",
        "trackers_ai.intent.dispute_or_refund": "争议 / 索赔退款",
        "trackers_ai.intent.dispute_or_refund.desc": "对账单扣款提出异议、申请破损理赔或退款",
        "trackers_ai.intent.request_invoice_or_confirm": "索要发票 / 确认函",
        "trackers_ai.intent.request_invoice_or_confirm.desc": "索取正式税务发票、行程确认单或签收凭证",

        "trackers_ai.tone.polite": "礼貌委婉",
        "trackers_ai.tone.firm": "坚定有理",
        "trackers_ai.tone.concise": "简明直达",
        "trackers_ai.tone.formal": "正式商务",

        "trackers_ai.severity.urgent": "紧急",
        "trackers_ai.severity.attention": "需关注",
        "trackers_ai.severity.ok": "正常",

        "trackers_ai.studio.title": "AI 跨语言客服沟通工作室",
        "trackers_ai.studio.subtitle": "以物流/航司/商户母语起草专业沟通邮件，并自动核验关键单号",
        "trackers_ai.studio.close": "关闭",
        "trackers_ai.studio.detected_lang": "识别语种：%@",
        "trackers_ai.studio.target_lang": "对方语言",
        "trackers_ai.studio.intent_label": "沟通意图",
        "trackers_ai.studio.tone_label": "语气",
        "trackers_ai.studio.note_label": "补充诉求（母语输入）",
        "trackers_ai.studio.note_placeholder": "可选：用中文填写具体诉求（例如：包裹在法兰克福清关停留 3 天，请确认是否需补充发票）…",
        "trackers_ai.studio.generate": "生成邮件",
        "trackers_ai.studio.regenerate": "重新生成",
        "trackers_ai.studio.generating": "正在用目标语言撰写专业邮件…",
        "trackers_ai.studio.draft_pane_title": "目标语言邮件（可编辑）",
        "trackers_ai.studio.subject_label": "主题",
        "trackers_ai.studio.body_label": "正文",
        "trackers_ai.studio.back_pane_title": "回译核对（确保语义无误）",
        "trackers_ai.studio.back_translating": "正在回译核对…",
        "trackers_ai.studio.back_same_lang": "目标语言与当前界面语言一致，无需额外回译。",
        "trackers_ai.studio.back_empty": "生成邮件后将在此显示母语回译核对。",
        "trackers_ai.studio.id_check_ok": "已精确保留全部 %lld 项关键单号/金额",
        "trackers_ai.studio.id_check_missing": "缺失单号：%@",
        "trackers_ai.studio.glossary_badge": "已应用 %lld 条术语",
        "trackers_ai.studio.copy_all": "复制主题与正文",
        "trackers_ai.studio.copied_all": "已复制",
        "trackers_ai.studio.toast_copied": "已复制主题与正文",
        "trackers_ai.studio.open_compose": "在写信窗口打开",
        "trackers_ai.studio.toast_compose_ready": "跨语言客服邮件已填入写信窗口",
        "trackers_ai.studio.ai_off_title": "开启 AI 后即可使用跨语言客服沟通工作室",
        "trackers_ai.studio.ai_off_body": "前往「设置 → AI」配置模型后，即可按商户母语起草物流催件、改签与账单争议邮件并自动校验单号。",
        "trackers_ai.studio.error_retry": "重试",
        "trackers_ai.studio.no_draft_hint": "选择沟通意图、语气与对方语言后，点击「生成邮件」。",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    // MARK: - Multilingual Demo Templates

    package struct OutreachTemplateBundle: Sendable {
        package let subjectPrefix: String
        package let greeting: String
        package let intro: String
        package let primaryLabel: String
        package let secondaryLabel: String
        package let actionLine: String
        package let notePrefix: String
        package let closing: String
    }

    package static func demoExecutiveBrief(
        targetLanguage: TrackersAiLanguage,
        parcelCount: Int,
        tripCount: Int,
        dueBillCount: Int
    ) -> String {
        switch targetLanguage {
        case .zhHans:
            return "今日共有 \(parcelCount) 件在途包裹、\(tripCount) 项待出行行程与 \(dueBillCount) 笔待付账单。建议优先核对即将到期的账单与外语航司/快递状态通知，如需改签、催件或争议处理，可直接点击右侧「起草邮件」一键生成对应语种沟通函。"
        case .ja:
            return "現在、配送中の荷物 \(parcelCount) 件、予定されている旅程 \(tripCount) 件、未払い請求書 \(dueBillCount) 件があります。期限の近い請求書と輸送状況を優先的に確認し、必要に応じて相手言語でのサポートメールを作成してください。"
        case .ko:
            return "현재 배송 중인 소포 \(parcelCount)건, 예정된 여행 \(tripCount)건, 결제 예정 청구서 \(dueBillCount)건이 있습니다. 마감일이 임박한 청구서와 배송 일정을 먼저 확인하고, 필요 시 해당 언어로 고객지원 메일을 바로 작성해 보세요."
        case .de:
            return "Heute stehen \(parcelCount) aktive Sendungen, \(tripCount) bevorstehende Reisen und \(dueBillCount) fällige Rechnungen an. Prüfen Sie zuerst fällige Rechnungen sowie Liefer- und Reisehinweise und erstellen Sie bei Bedarf direkt eine Nachricht in der Sprache des Anbieters."
        case .fr:
            return "Vous avez aujourd'hui \(parcelCount) colis actifs, \(tripCount) trajets à venir et \(dueBillCount) factures à régler. Priorisez la vérification des factures dues et des livraisons en cours, puis générez si besoin un e-mail dans la langue du prestataire."
        case .es:
            return "Hoy tiene \(parcelCount) envíos activos, \(tripCount) viajes próximos y \(dueBillCount) facturas pendientes. Priorice la revisión de facturas por vencer y entregas en curso, y redacte correos de soporte en el idioma del proveedor con un clic."
        case .en:
            return "You have \(parcelCount) active shipments, \(tripCount) upcoming trips, and \(dueBillCount) due bills to review today. Prioritize unpaid invoices and time-sensitive deliveries or departures, and use Draft to compose carrier or billing outreach in the provider's language."
        }
    }

    package static func demoOutreachBundle(
        item: TrackerHubItem,
        intent: TrackersAiSupportIntent,
        tone: TrackersAiTone,
        language: TrackersAiLanguage,
        primary: String,
        secToken: String
    ) -> OutreachTemplateBundle {
        let secRef = secToken.isEmpty ? "" : " (\(secToken))"
        switch language {
        case .zhHans:
            let action = switch intent {
            case .trackOrExpedite: "烦请协助核查单号 \(primary) 的最新物流及清关状态，并优先安排后续派送。"
            case .rescheduleOrModify: "因行程安排调整，申请协助变更单号 \(primary)\(secRef) 的时间或相关预约信息。"
            case .disputeOrRefund: "我对 \(primary)\(secRef) 对应的账单或理赔事宜存在疑问，请协助复核明细并说明退款或调整方案。"
            case .requestInvoiceOrConfirm: "烦请为 \(primary)\(secRef) 提供正式电子发票或确认凭证，谢谢。"
            }
            return OutreachTemplateBundle(
                subjectPrefix: "【\(intent.localizedTitle(localeCode: "zh-Hans"))】",
                greeting: tone == .concise ? "您好：" : "尊敬的 \(item.senderName) 客服团队：",
                intro: "关于贵方此前通知（\(item.subject)）：",
                primaryLabel: "关键凭证/单号",
                secondaryLabel: item.secondaryCopyField.map { StructuredEntityL10n.string($0.labelKey, localeCode: "zh-Hans") } ?? "关联编号",
                actionLine: action,
                notePrefix: "补充说明：",
                closing: tone == .firm ? "请于 24 小时内邮件回复处理进展，感谢配合！" : "期待您的回复，感谢协助！\n此致\n敬礼"
            )
        case .ja:
            let action = switch intent {
            case .trackOrExpedite: "\(primary) の最新の配送・通関状況をご確認の上、優先配送をご手配ください。"
            case .rescheduleOrModify: "\(primary)\(secRef) の予約日時または配送先の変更について手続きをご案内ください。"
            case .disputeOrRefund: "\(primary)\(secRef) の請求内容・補償または返金可否について再確認をお願いいたします。"
            case .requestInvoiceOrConfirm: "\(primary)\(secRef) の正式な領収書・インボイスまたは確認書の発行をお願いいたします。"
            }
            return OutreachTemplateBundle(
                subjectPrefix: "[\(intent.localizedTitle(localeCode: "en"))]",
                greeting: "\(item.senderName) カスタマーサポートご担当者様",
                intro: "下記の件につきまして確認・対応をお願い申し上げます（\(item.subject)）。",
                primaryLabel: "参照番号",
                secondaryLabel: "予約・請求番号",
                actionLine: action,
                notePrefix: "補足事項：",
                closing: "何卒よろしくお願い申し上げます。"
            )
        case .ko:
            let action = switch intent {
            case .trackOrExpedite: "\(primary) 건의 최신 배송 및 통관 상태를 확인해 주시고 빠른 처리를 부탁드립니다."
            case .rescheduleOrModify: "\(primary)\(secRef) 일정 또는 배송지 변경 가능 여부를 안내해 주시기 바랍니다."
            case .disputeOrRefund: "\(primary)\(secRef) 청구 내역 검토 및 환불/보상 절차를 확인해 주시기 바랍니다."
            case .requestInvoiceOrConfirm: "\(primary)\(secRef)에 대한 공식 세금계산서 또는 확인서를 발급해 주시기 바랍니다."
            }
            return OutreachTemplateBundle(
                subjectPrefix: "[\(intent.localizedTitle(localeCode: "en"))]",
                greeting: "안녕하세요, \(item.senderName) 고객지원팀 담당자님.",
                intro: "아래 안내 메일(\(item.subject))과 관련하여 지원을 요청드립니다.",
                primaryLabel: "참조 번호",
                secondaryLabel: "예약/청구 번호",
                actionLine: action,
                notePrefix: "추가 요청사항: ",
                closing: "확인 후 회신 부탁드립니다. 감사합니다."
            )
        case .de:
            let action = switch intent {
            case .trackOrExpedite: "Bitte prüfen Sie den aktuellen Versand- bzw. Zollstatus für \(primary) und veranlassen Sie eine priorisierte Zustellung."
            case .rescheduleOrModify: "Ich möchte eine Umbuchung bzw. Änderung für \(primary)\(secRef) anfragen. Bitte teilen Sie mir die Optionen mit."
            case .disputeOrRefund: "Ich bitte um Prüfung der Abrechnung bzw. Erstattung für \(primary)\(secRef)."
            case .requestInvoiceOrConfirm: "Bitte senden Sie mir eine offizielle Rechnung oder Bestätigung für \(primary)\(secRef) zu."
            }
            return OutreachTemplateBundle(
                subjectPrefix: intent.localizedTitle(localeCode: "en"),
                greeting: "Sehr geehrtes Support-Team von \(item.senderName),",
                intro: "bezüglich Ihrer Mitteilung („\(item.subject)“) wende ich mich an Sie:",
                primaryLabel: "Referenznummer",
                secondaryLabel: "Buchungs-/Rechnungsnummer",
                actionLine: action,
                notePrefix: "Zusätzlicher Hinweis: ",
                closing: "Vielen Dank im Voraus.\n\nMit freundlichen Grüßen"
            )
        case .fr:
            let action = switch intent {
            case .trackOrExpedite: "Merci de vérifier le statut d'acheminement ou de dédouanement pour \(primary) et d'accélérer la livraison."
            case .rescheduleOrModify: "Je souhaite modifier la réservation ou l'adresse liée à \(primary)\(secRef). Merci de m'indiquer les modalités."
            case .disputeOrRefund: "Je vous prie de bien vouloir réexaminer la facturation ou le remboursement concernant \(primary)\(secRef)."
            case .requestInvoiceOrConfirm: "Pourriez-vous me transmettre la facture officielle ou une confirmation pour \(primary)\(secRef) ?"
            }
            return OutreachTemplateBundle(
                subjectPrefix: intent.localizedTitle(localeCode: "en"),
                greeting: "Bonjour l'équipe \(item.senderName),",
                intro: "Je vous contacte au sujet de votre message (« \(item.subject) ») :",
                primaryLabel: "Référence principale",
                secondaryLabel: "Numéro de dossier / facture",
                actionLine: action,
                notePrefix: "Précision complémentaire : ",
                closing: "Cordialement,"
            )
        case .es:
            let action = switch intent {
            case .trackOrExpedite: "Por favor, verifiquen el estado actual de envío o aduanas para \(primary) y agilicen la entrega."
            case .rescheduleOrModify: "Quisiera solicitar un cambio de horario, reserva o dirección para \(primary)\(secRef)."
            case .disputeOrRefund: "Solicito una revisión del cargo o reembolso correspondiente a \(primary)\(secRef)."
            case .requestInvoiceOrConfirm: "¿Podrían emitir la factura oficial o confirmación escrita para \(primary)\(secRef)?"
            }
            return OutreachTemplateBundle(
                subjectPrefix: intent.localizedTitle(localeCode: "en"),
                greeting: "Estimado equipo de soporte de \(item.senderName):",
                intro: "Les escribo en relación con su notificación («\(item.subject)»):",
                primaryLabel: "Referencia principal",
                secondaryLabel: "Número de reserva / factura",
                actionLine: action,
                notePrefix: "Detalle adicional: ",
                closing: "Muchas gracias por su atención.\nAtentamente,"
            )
        case .en:
            let action = switch intent {
            case .trackOrExpedite: "Could you please check the latest transit or customs clearance status for \(primary) and help prioritize delivery?"
            case .rescheduleOrModify: "I would like to request a schedule or booking modification for \(primary)\(secRef). Please share the available options."
            case .disputeOrRefund: "I am writing to request a billing review, claim assessment, or refund regarding \(primary)\(secRef)."
            case .requestInvoiceOrConfirm: "Could you please issue an official itemized invoice or written confirmation for \(primary)\(secRef)?"
            }
            return OutreachTemplateBundle(
                subjectPrefix: intent.localizedTitle(localeCode: "en"),
                greeting: tone == .concise ? "Hello \(item.senderName) Support," : "Dear \(item.senderName) Customer Support,",
                intro: "Regarding your recent notice (\"\(item.subject)\"):",
                primaryLabel: "Primary Reference",
                secondaryLabel: "Secondary Reference",
                actionLine: action,
                notePrefix: "Additional details: ",
                closing: tone == .firm
                    ? "Please provide an update within 24 hours so we can resolve this promptly.\n\nThank you,"
                    : "Thank you for your assistance. I look forward to your reply.\n\nBest regards,"
            )
        }
    }
}
