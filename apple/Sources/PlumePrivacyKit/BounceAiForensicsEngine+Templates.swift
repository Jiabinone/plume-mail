import Foundation
import PlumeModels

/// Native 7-language offline outreach templates (`en`, `zhHans`, `ja`, `ko`, `fr`, `de`, `es`)
/// across all 4 `BounceAiOutreachIntent` recovery scenarios, preserving SMTP/DSN codes,
/// failed recipient addresses, original subjects, and remote MTA hosts verbatim.
extension BounceAiForensicsEngine {
    internal static func composeLocalizedTemplate(
        intent: BounceAiOutreachIntent,
        language: TranslationTargetLanguage,
        recipient: String,
        origSubj: String,
        codeLabel: String,
        smtpCode: String,
        enhancedCode: String,
        mta: String,
        extraNote: String
    ) -> (subject: String, body: String) {
        let codeJoined = [smtpCode, enhancedCode].filter { !$0.isEmpty }.joined(separator: " / ")
        let code = codeJoined.isEmpty ? codeLabel : codeJoined

        switch language {
        case .zhHans:
            return zhHansTemplate(intent: intent, recipient: recipient, origSubj: origSubj, code: code, mta: mta, extraNote: extraNote)
        case .en:
            return enTemplate(intent: intent, recipient: recipient, origSubj: origSubj, code: code, mta: mta, extraNote: extraNote)
        case .ja:
            return jaTemplate(intent: intent, recipient: recipient, origSubj: origSubj, code: code, mta: mta, extraNote: extraNote)
        case .ko:
            return koTemplate(intent: intent, recipient: recipient, origSubj: origSubj, code: code, mta: mta, extraNote: extraNote)
        case .fr:
            return frTemplate(intent: intent, recipient: recipient, origSubj: origSubj, code: code, mta: mta, extraNote: extraNote)
        case .de:
            return deTemplate(intent: intent, recipient: recipient, origSubj: origSubj, code: code, mta: mta, extraNote: extraNote)
        case .es:
            return esTemplate(intent: intent, recipient: recipient, origSubj: origSubj, code: code, mta: mta, extraNote: extraNote)
        }
    }

    private static func zhHansTemplate(
        intent: BounceAiOutreachIntent, recipient: String, origSubj: String, code: String, mta: String, extraNote: String
    ) -> (String, String) {
        let note = extraNote.isEmpty ? "" : "\n补充说明：\(extraNote)\n"
        switch intent {
        case .recipientVerifyAlternate:
            return ("请协助核实收件人邮箱地址（原主题：\(origSubj)）",
                    "您好，\n\n我此前向 \(recipient) 发送题为「\(origSubj)」的邮件时收到退信（状态码：\(code)）。\n\n请问是否方便帮忙确认对方当前常用的有效邮箱或备用联系方式？\(note)\n感谢协助！")
        case .postmasterDnsEscalation:
            return ("【邮件投递排障升级】\(code) · \(mta) 拒收（\(recipient)）",
                    "IT / Postmaster 您好：\n\n外发邮件「\(origSubj)」在投递至 \(recipient) 时被远端服务器 \(mta) 拒收，退信诊断代码为：\(code)。\n\n请协助核查发件域名的 SPF、DKIM、DMARC 对齐及外发 IP 信誉状态。\(note)\n谢谢支持！")
        case .resendReducedSize:
            return ("精简重发：\(origSubj)",
                    "您好，\n\n此前发往 \(recipient) 的邮件「\(origSubj)」因对方邮箱容量或体积限制退回（\(code)）。现已精简附件体积，请查收本邮件或通过安全链接获取资料。\(note)\n如有任何问题请随时告知。")
        case .internalOpsIncidentSummary:
            return ("退信异常同步：\(recipient)（\(code)）",
                    "团队大家好，\n\n同步一例邮件投递退信记录：\n• 目标收件人：\(recipient)\n• 原邮件主题：\(origSubj)\n• 状态码：\(code)\n• 远端 MTA：\(mta)\n\(note)\n当前正在跟进排查，避免重复向无效地址重发。")
        }
    }

    private static func enTemplate(
        intent: BounceAiOutreachIntent, recipient: String, origSubj: String, code: String, mta: String, extraNote: String
    ) -> (String, String) {
        let note = extraNote.isEmpty ? "" : "\nAdditional context: \(extraNote)\n"
        switch intent {
        case .recipientVerifyAlternate:
            return ("Quick check on email address for \(recipient) (\(origSubj))",
                    "Hi,\n\nMy recent email to \(recipient) regarding \"\(origSubj)\" bounced with diagnostic code \(code).\n\nCould you help confirm an updated email address or alternate channel to reach them?\(note)\nThanks in advance!")
        case .postmasterDnsEscalation:
            return ("[Deliverability Escalation] \(code) on \(mta) for \(recipient)",
                    "Hello IT / Postmaster Team,\n\nAn outbound message with subject \"\(origSubj)\" to \(recipient) was rejected by \(mta) with status \(code).\n\nPlease help inspect SPF, DKIM, DMARC alignment, and sender IP/domain reputation for our outbound mail stream.\(note)\nThank you!")
        case .resendReducedSize:
            return ("Resending lighter version: \(origSubj)",
                    "Hi,\n\nMy earlier email \"\(origSubj)\" to \(recipient) bounced due to mailbox quota or attachment size limits (\(code)). I have trimmed the payload here so it delivers cleanly.\(note)\nPlease let me know if you need anything else.")
        case .internalOpsIncidentSummary:
            return ("Delivery Incident Summary: \(recipient) (\(code))",
                    "Hi Team,\n\nSharing a bounce/NDR incident summary for visibility:\n• Failed Recipient: \(recipient)\n• Original Subject: \(origSubj)\n• SMTP / DSN Status: \(code)\n• Remote MTA: \(mta)\n\(note)\nFollowing up on remediation before any retry.")
        }
    }

    private static func jaTemplate(
        intent: BounceAiOutreachIntent, recipient: String, origSubj: String, code: String, mta: String, extraNote: String
    ) -> (String, String) {
        let note = extraNote.isEmpty ? "" : "\n補足：\(extraNote)\n"
        switch intent {
        case .recipientVerifyAlternate:
            return ("メールアドレスのご確認依頼（件名：\(origSubj)）",
                    "お世話になっております。\n\n先ほど \(recipient) 宛に件名「\(origSubj)」のメールをお送りしたところ、配信エラー（診断コード：\(code)）で返送されました。\n\nお手数ですが、現在ご利用中のメールアドレスまたは代替のご連絡先をご確認いただけますでしょうか。\(note)\nよろしくお願いいたします。")
        case .postmasterDnsEscalation:
            return ("【メール配信障害調査依頼】\(code) / \(mta) 拒否（\(recipient)）",
                    "IT・メール管理者様\n\nお世話になっております。\(recipient) 宛の送信メール「\(origSubj)」が、相手先サーバー \(mta) によりステータス \(code) で拒否されました。\n\n送信ドメインの SPF・DKIM・DMARC の整合性、および送信元 IP・ドメインの評価状況をご確認いただけますでしょうか。\(note)\nご確認のほどよろしくお願いいたします。")
        case .resendReducedSize:
            return ("【軽量版再送】\(origSubj)",
                    "お世話になっております。\n\n先ほど \(recipient) 宛にお送りしたメール「\(origSubj)」が、メールボックス容量または添付サイズ上限により配信エラー（\(code)）となりました。\n\n添付容量を削減した軽量版を再送いたしますので、ご確認のほどよろしくお願いいたします。\(note)\nご不明点がございましたらお知らせください。")
        case .internalOpsIncidentSummary:
            return ("メール配信エラー共有：\(recipient)（\(code)）",
                    "チーム各位\n\n下記の通りメール配信エラー（NDR）が発生したため共有いたします。\n• 宛先アドレス：\(recipient)\n• 元の件名：\(origSubj)\n• SMTP / DSN コード：\(code)\n• 相手先 MTA：\(mta)\n\(note)\n無効アドレスへの再送を控えつつ、原因の確認を進めております。")
        }
    }

    private static func koTemplate(
        intent: BounceAiOutreachIntent, recipient: String, origSubj: String, code: String, mta: String, extraNote: String
    ) -> (String, String) {
        let note = extraNote.isEmpty ? "" : "\n추가 안내: \(extraNote)\n"
        switch intent {
        case .recipientVerifyAlternate:
            return ("수신자 이메일 주소 확인 요청 (\(origSubj))",
                    "안녕하세요,\n\n최근 \(recipient) 주소로 제목 \"\(origSubj)\" 메일을 발송했으나 반송 오류(진단 코드: \(code))가 발생했습니다.\n\n현재 사용 중인 정확한 이메일 주소나 대체 연락처를 확인해 주실 수 있을까요?\(note)\n도움에 감사드립니다.")
        case .postmasterDnsEscalation:
            return ("[메일 발송 장애 점검 요청] \(code) · \(mta) 거부 (\(recipient))",
                    "IT / 메일 관리자님께,\n\n\(recipient) 수신자로 발송한 메일 \"\(origSubj)\"이(가) 원격 서버 \(mta)에서 상태 코드 \(code)(으)로 거부되었습니다.\n\n발신 도메인의 SPF, DKIM, DMARC 정렬 상태 및 발신 IP/도메인 평판을 점검해 주시기 바랍니다.\(note)\n확인 부탁드립니다. 감사합니다.")
        case .resendReducedSize:
            return ("용량 축소 재발송: \(origSubj)",
                    "안녕하세요,\n\n앞서 \(recipient) 주소로 보낸 \"\(origSubj)\" 메일이 메일함 용량 또는 첨부파일 크기 제한으로 반송되었습니다(\(code)).\n\n첨부 용량을 줄여 다시 보내드리오니 확인 부탁드립니다.\(note)\n추가로 필요하신 자료가 있으면 말씀해 주세요.")
        case .internalOpsIncidentSummary:
            return ("메일 반송(NDR) 현황 공유: \(recipient) (\(code))",
                    "팀 여러분께,\n\n메일 발송 반송(NDR) 건을 공유드립니다:\n• 실패 수신자: \(recipient)\n• 원래 제목: \(origSubj)\n• SMTP / DSN 상태: \(code)\n• 원격 MTA: \(mta)\n\(note)\n재발송 전 원인 조치를 우선 진행하고 있습니다.")
        }
    }

    private static func frTemplate(
        intent: BounceAiOutreachIntent, recipient: String, origSubj: String, code: String, mta: String, extraNote: String
    ) -> (String, String) {
        let note = extraNote.isEmpty ? "" : "\nPrécision complémentaire : \(extraNote)\n"
        switch intent {
        case .recipientVerifyAlternate:
            return ("Vérification d'adresse e-mail pour \(recipient) (\(origSubj))",
                    "Bonjour,\n\nMon récent message envoyé à \(recipient) ayant pour objet « \(origSubj) » a été rejeté avec le code de diagnostic \(code).\n\nPourriez-vous me confirmer une adresse e-mail à jour ou un autre moyen de contact ?\(note)\nMerci par avance pour votre aide.")
        case .postmasterDnsEscalation:
            return ("[Escalade délivrabilité] \(code) sur \(mta) pour \(recipient)",
                    "Bonjour l'équipe IT / Postmaster,\n\nUn e-mail sortant intitulé « \(origSubj) » à destination de \(recipient) a été rejeté par le serveur \(mta) avec le statut \(code).\n\nMerci de bien vouloir vérifier l'alignement SPF, DKIM et DMARC ainsi que la réputation de notre domaine et de nos adresses IP d'envoi.\(note)\nCordialement,")
        case .resendReducedSize:
            return ("Nouvel envoi allégé : \(origSubj)",
                    "Bonjour,\n\nMon précédent message « \(origSubj) » adressé à \(recipient) n'a pas pu être remis en raison d'une limite de quota ou de taille de pièce jointe (\(code)).\n\nVoici une version allégée afin d'assurer une réception sans encombre.\(note)\nN'hésitez pas à me signaler si vous avez besoin d'autres éléments.")
        case .internalOpsIncidentSummary:
            return ("Synthèse d'incident de remise : \(recipient) (\(code))",
                    "Bonjour à l'équipe,\n\nPour visibilité, voici le récapitulatif d'un rejet de remise (NDR) :\n• Destinataire en échec : \(recipient)\n• Objet d'origine : \(origSubj)\n• Code SMTP / DSN : \(code)\n• Serveur MTA distant : \(mta)\n\(note)\nAnalyse en cours avant toute nouvelle tentative d'envoi.")
        }
    }

    private static func deTemplate(
        intent: BounceAiOutreachIntent, recipient: String, origSubj: String, code: String, mta: String, extraNote: String
    ) -> (String, String) {
        let note = extraNote.isEmpty ? "" : "\nZusätzlicher Hinweis: \(extraNote)\n"
        switch intent {
        case .recipientVerifyAlternate:
            return ("Kurze Rückfrage zur E-Mail-Adresse \(recipient) (\(origSubj))",
                    "Guten Tag,\n\nmeine kürzliche E-Mail an \(recipient) mit dem Betreff „\(origSubj)“ wurde mit dem Diagnosecode \(code) als unzustellbar zurückgewiesen.\n\nKönnten Sie mir bitte eine aktuelle E-Mail-Adresse oder einen alternativen Kontaktweg bestätigen?\(note)\nVielen Dank im Voraus!")
        case .postmasterDnsEscalation:
            return ("[Zustellbarkeits-Eskalation] \(code) auf \(mta) für \(recipient)",
                    "Sehr geehrtes IT- / Postmaster-Team,\n\neine ausgehende Nachricht mit dem Betreff „\(origSubj)“ an \(recipient) wurde vom Zielserver \(mta) mit dem Status \(code) abgelehnt.\n\nBitte prüfen Sie die SPF-, DKIM- und DMARC-Ausrichtung sowie die Reputation unserer Versanddomain und IP-Adressen.\(note)\nVielen Dank für Ihre Unterstützung!")
        case .resendReducedSize:
            return ("Erneuter Versand (kompakt): \(origSubj)",
                    "Guten Tag,\n\nmeine vorherige E-Mail „\(origSubj)“ an \(recipient) konnte aufgrund eines Postfach-Kontingents oder Größenlimits nicht zugestellt werden (\(code)).\n\nAnbei sende ich eine deutlich schlankere Fassung für eine reibungslose Zustellung.\(note)\nMelden Sie sich gerne, falls Sie weitere Unterlagen benötigen.")
        case .internalOpsIncidentSummary:
            return ("Zustellungsfehler-Kurzbericht: \(recipient) (\(code))",
                    "Hallo zusammen,\n\nhier eine kurze Zusammenfassung eines aufgetretenen Zustellungsfehlers (NDR):\n• Betroffener Empfänger: \(recipient)\n• Ursprünglicher Betreff: \(origSubj)\n• SMTP- / DSN-Status: \(code)\n• Ziel-MTA: \(mta)\n\(note)\nWir prüfen die Ursache, bevor ein erneuter Versand erfolgt.")
        }
    }

    private static func esTemplate(
        intent: BounceAiOutreachIntent, recipient: String, origSubj: String, code: String, mta: String, extraNote: String
    ) -> (String, String) {
        let note = extraNote.isEmpty ? "" : "\nNota adicional: \(extraNote)\n"
        switch intent {
        case .recipientVerifyAlternate:
            return ("Verificación de correo electrónico para \(recipient) (\(origSubj))",
                    "Hola,\n\nMi correo reciente enviado a \(recipient) con el asunto «\(origSubj)» fue devuelto con el código de diagnóstico \(code).\n\n¿Podría ayudarme a confirmar una dirección de correo actualizada o un canal alternativo de contacto?\(note)\nMuchas gracias de antemano.")
        case .postmasterDnsEscalation:
            return ("[Escalación de entregabilidad] \(code) en \(mta) para \(recipient)",
                    "Estimado equipo de TI / Postmaster:\n\nUn correo saliente con el asunto «\(origSubj)» dirigido a \(recipient) fue rechazado por el servidor remoto \(mta) con el estado \(code).\n\nLes agradecemos revisar la alineación de SPF, DKIM y DMARC, así como la reputación de nuestra IP y dominio de envío.\(note)\nMuchas gracias por su apoyo.")
        case .resendReducedSize:
            return ("Reenvío en versión ligera: \(origSubj)",
                    "Hola,\n\nMi correo anterior «\(origSubj)» dirigido a \(recipient) rebotó debido al límite de cuota del buzón o al tamaño de los archivos adjuntos (\(code)).\n\nAdjunto una versión más ligera para que se entregue correctamente.\(note)\nQuedo atento por si necesita algún detalle adicional.")
        case .internalOpsIncidentSummary:
            return ("Resumen de incidente de entrega: \(recipient) (\(code))",
                    "Hola equipo,\n\nComparto el resumen de un rebote de entrega (NDR) para visibilidad:\n• Destinatario afectado: \(recipient)\n• Asunto original: \(origSubj)\n• Estado SMTP / DSN: \(code)\n• Servidor MTA remoto: \(mta)\n\(note)\nEstamos dando seguimiento a la corrección antes de reintentar el envío.")
        }
    }
}
