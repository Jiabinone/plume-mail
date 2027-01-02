import Foundation

extension OutOfOfficeAiEngine {
    // MARK: - Language Templates

    static func composeSection(
        language: OutOfOfficeAiLanguage,
        request: OutOfOfficeAiRequest
    ) -> (subjectPrefix: String, body: String) {
        let sender = request.senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let signOffName = sender.isEmpty ? defaultSenderName(for: language) : sender
        let returnDateStr = request.endDate.map { formattedDate($0, for: language) }
        let startDateStr = request.startDate.map { formattedDate($0, for: language) }
        let delegateName = request.delegateName.trimmingCharacters(in: .whitespacesAndNewlines)
        let delegateEmail = request.delegateEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let emergency = request.emergencyContact.trimmingCharacters(in: .whitespacesAndNewlines)
        let extra = request.extraNote.trimmingCharacters(in: .whitespacesAndNewlines)

        let subjectPrefix = defaultSubjectPrefix(for: language)
        var lines: [String] = []

        lines.append(greeting(for: language, tone: request.tone))
        lines.append(openingLine(for: language, scenario: request.scenario, tone: request.tone, start: startDateStr, end: returnDateStr))

        if !delegateName.isEmpty || !delegateEmail.isEmpty {
            lines.append(delegateLine(for: language, name: delegateName, email: delegateEmail))
        }
        if !emergency.isEmpty {
            lines.append(emergencyLine(for: language, contact: emergency))
        }
        if !extra.isEmpty {
            lines.append(extraLine(for: language, note: extra))
        }
        lines.append(closing(for: language, tone: request.tone, sender: signOffName))

        return (subjectPrefix, lines.joined(separator: "\n\n"))
    }

    private static let subjectPrefixes: [OutOfOfficeAiLanguage: String] = [
        .zhCN: "自动回复：", .en: "Out of Office:", .ja: "不在自動応答:",
        .ko: "부재중 자동 응답:", .de: "Abwesenheitsnotiz:", .fr: "Absence du bureau :", .es: "Fuera de la oficina:"
    ]

    private static let defaultSenders: [OutOfOfficeAiLanguage: String] = [
        .zhCN: "团队成员", .en: "Best regards", .ja: "担当者",
        .ko: "담당자 드림", .de: "Ihr Team", .fr: "L'équipe", .es: "Saludos"
    ]

    private static let scenarioPhrases: [OutOfOfficeAiLanguage: [OutOfOfficeAiScenario: String]] = [
        .zhCN: [.vacation: "休假", .businessTravel: "商务出差", .conference: "参加外部会议", .leave: "休假（个人/医疗）", .holiday: "节假日休息", .custom: "暂时离开办公室"],
        .en: [.vacation: "on vacation", .businessTravel: "traveling on business", .conference: "attending a conference", .leave: "on leave", .holiday: "away for the holiday", .custom: "out of the office"],
        .ja: [.vacation: "休暇", .businessTravel: "出張", .conference: "カンファレンス参加", .leave: "休業", .holiday: "祝日休業", .custom: "不在"],
        .ko: [.vacation: "휴가", .businessTravel: "해외 출장", .conference: "컨퍼런스 참석", .leave: "휴직", .holiday: "공휴일 휴무", .custom: "부재"],
        .de: [.vacation: "im Urlaub", .businessTravel: "auf Geschäftsreise", .conference: "auf einer Konferenz", .leave: "abwesend", .holiday: "feiertagsbedingt abwesend", .custom: "nicht im Büro"],
        .fr: [.vacation: "en congés", .businessTravel: "en déplacement professionnel", .conference: "en conférence", .leave: "en congé", .holiday: "absent pour jour férié", .custom: "absent du bureau"],
        .es: [.vacation: "de vacaciones", .businessTravel: "en viaje de negocios", .conference: "en una conferencia", .leave: "de permiso", .holiday: "fuera por festivo", .custom: "fuera de la oficina"],
    ]

    static func defaultSubjectPrefix(for lang: OutOfOfficeAiLanguage) -> String {
        subjectPrefixes[lang] ?? "Out of Office:"
    }

    private static func defaultSenderName(for lang: OutOfOfficeAiLanguage) -> String {
        defaultSenders[lang] ?? "Sender"
    }

    private static func scenarioPhrase(for lang: OutOfOfficeAiLanguage, scenario: OutOfOfficeAiScenario) -> String {
        scenarioPhrases[lang]?[scenario] ?? ""
    }

    private static func greeting(for lang: OutOfOfficeAiLanguage, tone: OutOfOfficeAiTone) -> String {
        switch lang {
        case .zhCN:
            if tone == .executiveConcise { return "您好：" }
            return tone == .warmFriendly ? "您好！很高兴收到您的邮件。" : "您好，感谢您的来信。"
        case .en:
            switch tone {
            case .clientProfessional: return "Thank you for your email."
            case .executiveConcise: return "Hello,"
            case .warmFriendly: return "Hi there — thanks for reaching out!"
            case .formalCompliance: return "Dear Sender, thank you for your correspondence."
            }
        case .ja: return tone == .warmFriendly ? "ご連絡ありがとうございます。" : "いつも大変お世話になっております。"
        case .ko: return tone == .warmFriendly ? "안녕하세요, 메일 보내주셔서 감사합니다." : "안녕하십니까. 귀하의 메일에 감사드립니다."
        case .de: return tone == .warmFriendly ? "Hallo und vielen Dank für Ihre Nachricht!" : "Vielen Dank für Ihre Nachricht."
        case .fr: return tone == .warmFriendly ? "Bonjour, merci pour votre message !" : "Bonjour, merci pour votre message."
        case .es: return tone == .warmFriendly ? "¡Hola! Gracias por tu mensaje." : "Gracias por su correo electrónico."
        }
    }

    private static func openingLine(
        for lang: OutOfOfficeAiLanguage,
        scenario: OutOfOfficeAiScenario,
        tone: OutOfOfficeAiTone,
        start: String?,
        end: String?
    ) -> String {
        let phrase = scenarioPhrase(for: lang, scenario: scenario)
        switch lang {
        case .zhCN:
            let windowText: String = switch (start, end) {
            case let (s?, e?): "我将于 \(s) 至 \(e) 期间\(phrase)，预计 \(e) 返岗后第一时间处理您的邮件。"
            case let (nil, e?): "我目前正在\(phrase)，预计于 \(e) 返岗并尽快回复您。"
            case let (s?, nil): "我自 \(s) 起处于\(phrase)状态，期间邮件回复可能延迟。"
            case (nil, nil): "我目前处于\(phrase)状态，期间邮件访问受限，返岗后将尽快回复。"
            }
            return tone == .formalCompliance ? "\(windowText) 在此期间本人暂不具备审批或签署权限。" : windowText
        case .en:
            let windowText: String = switch (start, end) {
            case let (s?, e?): "I am currently \(phrase) from \(s) through \(e) with limited access to email, and will respond upon my return on \(e)."
            case let (nil, e?): "I am currently \(phrase) with limited email access and will reply promptly upon my return on \(e)."
            case let (s?, nil): "I have been \(phrase) since \(s) with intermittent email access and appreciate your patience."
            case (nil, nil): "I am currently \(phrase) with limited access to email and will follow up as soon as I return."
            }
            return tone == .formalCompliance
                ? "\(windowText) Please note that no binding approvals can be issued during this absence."
                : windowText
        case .ja:
            return end.map { "現在\(phrase)のため席を外しており、\($0) に復帰次第順次ご返信いたします。" }
                ?? "現在\(phrase)のためメールへの対応が遅れる場合がございます。復帰次第ご返信いたします。"
        case .ko:
            return end.map { "현재 \(phrase) 중으로 이메일 확인이 제한되며, \($0) 복귀 후 순차적으로 답변드리겠습니다." }
                ?? "현재 \(phrase) 중으로 답변이 다소 지연될 수 있습니다. 복귀 후 신속히 회신드리겠습니다."
        case .de:
            return end.map { "Ich bin derzeit \(phrase) nur eingeschränkt erreichbar und beantworte Ihre Anfrage nach meiner Rückkehr am \($0)." }
                ?? "Ich bin derzeit \(phrase) nicht im Büro und melde mich nach meiner Rückkehr umgehend zurück."
        case .fr:
            return end.map { "Je suis actuellement \(phrase) avec un accès limité à ma messagerie et je vous répondrai dès mon retour le \($0)." }
                ?? "Je suis actuellement \(phrase) avec un accès limité aux e-mails et je vous répondrai dès mon retour."
        case .es:
            return end.map { "Actualmente me encuentro \(phrase) con acceso limitado al correo y responderé a mi regreso el \($0)." }
                ?? "Actualmente me encuentro \(phrase) con acceso limitado al correo y responderé en cuanto regrese."
        }
    }

    private static let delegateFormats: [OutOfOfficeAiLanguage: String] = [
        .zhCN: "如有紧急业务需要协助，请联系工作交接人 {v}。",
        .en: "For time-sensitive matters, please contact {v} for immediate assistance.",
        .ja: "お急ぎのご用件につきましては、代理担当の {v} までご連絡ください。",
        .ko: "긴급한 업무는 대리 담당자 {v} 에게 연락해 주시기 바랍니다.",
        .de: "In dringenden Fällen wenden Sie sich bitte an meine Vertretung: {v}.",
        .fr: "Pour toute demande urgente, veuillez contacter {v}.",
        .es: "Para asuntos urgentes, por favor contacte a {v}.",
    ]
    private static let emergencyFormats: [OutOfOfficeAiLanguage: String] = [
        .zhCN: "如遇突发升级事项，可通过紧急渠道联络：{v}。",
        .en: "For urgent escalations, you may reach our on-call channel via {v}.",
        .ja: "緊急連絡が必要な場合は、{v} までご連絡ください。",
        .ko: "긴급 에스컬레이션이 필요한 경우 {v} 로 연락 부탁드립니다.",
        .de: "Bei kritischen Eskalationen erreichen Sie unseren Notfallkontakt unter {v}.",
        .fr: "En cas d'urgence critique, vous pouvez joindre {v}.",
        .es: "En caso de emergencia crítica, comuníquese mediante {v}.",
    ]
    private static let extraFormats: [OutOfOfficeAiLanguage: String] = [
        .zhCN: "补充说明：{v}", .en: "Additional note: {v}", .ja: "補足事項：{v}",
        .ko: "추가 안내: {v}", .de: "Hinweis: {v}", .fr: "Note complémentaire : {v}", .es: "Nota adicional: {v}",
    ]
    private static let closingPhrases: [OutOfOfficeAiLanguage: String] = [
        .zhCN: "顺颂商祺，", .en: "Best regards,", .ja: "何卒よろしくお願い申し上げます。",
        .ko: "감사합니다.", .de: "Mit freundlichen Grüßen", .fr: "Cordialement,", .es: "Atentamente,",
    ]

    private static func delegateLine(for lang: OutOfOfficeAiLanguage, name: String, email: String) -> String {
        let target = (!name.isEmpty && !email.isEmpty) ? "\(name) (\(email))" : (!name.isEmpty ? name : email)
        return (delegateFormats[lang] ?? "{v}").replacingOccurrences(of: "{v}", with: target)
    }

    private static func emergencyLine(for lang: OutOfOfficeAiLanguage, contact: String) -> String {
        (emergencyFormats[lang] ?? "{v}").replacingOccurrences(of: "{v}", with: contact)
    }

    private static func extraLine(for lang: OutOfOfficeAiLanguage, note: String) -> String {
        (extraFormats[lang] ?? "{v}").replacingOccurrences(of: "{v}", with: note)
    }

    private static func closing(for lang: OutOfOfficeAiLanguage, tone: OutOfOfficeAiTone, sender: String) -> String {
        if tone == .warmFriendly {
            if lang == .zhCN { return "感谢您的理解与支持！\n\(sender)" }
            if lang == .en { return "Warmly,\n\(sender)" }
        }
        return "\(closingPhrases[lang] ?? "Best regards,")\n\(sender)"
    }

    static func defaultEtiquetteNote(request: OutOfOfficeAiRequest, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let p = request.primaryLanguage
        let s = request.effectiveSecondaryLanguage
        let toneTitle = request.tone.title(localeCode: localeCode)
        if isZh {
            if let s {
                return "已按「\(toneTitle)」礼仪校准 \(p.nativeName) 与 \(s.nativeName) 称谓敬语，并保持日期与交接信息双语一致。"
            }
            return "已按「\(toneTitle)」标准优化 \(p.nativeName) 礼貌度与返岗预期表达。"
        }
        if let s {
            return "Aligned \(p.nativeName) and \(s.nativeName) politeness registers for \(toneTitle) recipients while preserving dates and contacts."
        }
        return "Calibrated \(p.nativeName) honorifics and response-window clarity for a \(toneTitle) audience."
    }
}
