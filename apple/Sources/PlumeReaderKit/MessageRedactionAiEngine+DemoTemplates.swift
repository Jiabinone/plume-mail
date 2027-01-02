import Foundation
import PlumeModels

/// Offline 7-language localized Safe Bilingual Forward demo templates
/// covering all `TranslationTargetLanguage` options and `SafeForwardAudience` variants.
extension MessageRedactionAiEngine {
    static func buildLocalizedDemoForward(
        targetLanguage: TranslationTargetLanguage,
        audience: SafeForwardAudience,
        cleanSubject: String,
        senderLabel: String,
        snippet: String,
        userInstruction: String
    ) -> (subject: String, body: String) {
        let trimmedNote = userInstruction.trimmingCharacters(in: .whitespacesAndNewlines)

        switch targetLanguage {
        case .zhHans:
            let roleLine: String = switch audience {
            case .externalClient:
                "您好，现将与外部客户同步所需的核心进展整理如下（所有内部报价、身份及敏感信息已自动剥离）："
            case .legalCompliance:
                "法务及合规团队您好，以下为剥离敏感商业数字与个人隐私后的客观摘要："
            case .executiveBrief:
                "各位领导好，以下为脱敏后的高管简报摘要，聚焦关键节点与决策项："
            case .partnerHandoff:
                "合作方团队您好，现同步执行范围与交付节点（客户身份及内部财务信息已隐藏）："
            }
            let note = trimmedNote.isEmpty ? "" : "\n\n补充说明：\(trimmedNote)"
            return (
                "转发（已脱敏）：\(cleanSubject)",
                "\(roleLine)\n\n• 原始来源：\(senderLabel)\n• 核心内容摘要：\n\(snippet)\(note)\n\n如需进一步确认具体排期或公开条款，请随时告知。"
            )

        case .ja:
            let roleLine: String = switch audience {
            case .externalClient:
                "お世話になっております。社外共有向けに最新の進捗を整理いたしました（社内の見積・認証情報・機密事項はすべてマスク済みです）："
            case .legalCompliance:
                "法務・コンプライアンスご担当者様\n本件の契約要件およびスケジュールについて、個人情報と機密数値を除外した客観的サマリーを共有いたします："
            case .executiveBrief:
                "エグゼクティブブリーフ — 機密情報を保護した上で、主要な決定事項と次のアクションをまとめました："
            case .partnerHandoff:
                "パートナーチームの皆様\n作業範囲とマイルストーンの要約を共有いたします（取引先識別子および社内財務情報は省略しています）："
            }
            let note = trimmedNote.isEmpty ? "" : "\n\n補足メモ：\(trimmedNote)"
            return (
                "転送（機密マスク済み）：\(cleanSubject)",
                "\(roleLine)\n\n・元の送信元：\(senderLabel)\n・マスク済み要約：\n\(snippet)\(note)\n\nスケジュールや公開条件についてご不明点があればお知らせください。"
            )

        case .ko:
            let roleLine: String = switch audience {
            case .externalClient:
                "안녕하세요. 외부 고객 공유용 핵심 진행 현황을 정리해 드립니다(내부 견적, 계정 정보 및 민감 식별자는 모두 비식별화되었습니다):"
            case .legalCompliance:
                "법무·컴플라이언스 팀 담당자님께,\n민감한 개인정보와 상업적 수치를 제외한 본 스레드의 핵심 의무 사항 및 일정 요약입니다:"
            case .executiveBrief:
                "경영진 브리핑 — 외부 및 타 부서 공유가 가능하도록 민감 정보를 마스킹한 핵심 사실과 후속 조치입니다:"
            case .partnerHandoff:
                "파트너 팀 여러분께,\n실행 범위와 주요 마일스톤 요약을 공유드립니다(고객사 식별자 및 내부 재무 정보는 제외되었습니다):"
            }
            let note = trimmedNote.isEmpty ? "" : "\n\n참고 사항: \(trimmedNote)"
            return (
                "전달(비식별화 완료): \(cleanSubject)",
                "\(roleLine)\n\n• 원본 출처: \(senderLabel)\n• 비식별화 요약:\n\(snippet)\(note)\n\n추가 확인이 필요한 일정이나 공개 조건이 있으면 언제든 알려주세요."
            )

        case .fr:
            let roleLine: String = switch audience {
            case .externalClient:
                "Bonjour,\n\nVoici une synthèse prête pour un partage externe des dernières avancées (tous les tarifs internes, identifiants et données confidentielles ont été masqués) :"
            case .legalCompliance:
                "Bonjour à l'équipe Juridique & Conformité,\n\nVeuillez trouver ci-dessous un résumé factuel des obligations et échéances de cet échange, expurgé de toute donnée personnelle ou commerciale sensible :"
            case .executiveBrief:
                "Note de direction — points clés et prochaines étapes ci-dessous (vérifié et assaini pour une diffusion externe ou inter-équipes) :"
            case .partnerHandoff:
                "Bonjour,\n\nVoici le périmètre opérationnel et les jalons clés à partager avec l'équipe partenaire ; les identifiants clients et données financières internes ont été omis :"
            }
            let note = trimmedNote.isEmpty ? "" : "\n\nPoint d'attention : \(trimmedNote)"
            return (
                "Tr (Assaini) : \(cleanSubject)",
                "\(roleLine)\n\n• Contexte d'origine : \(senderLabel)\n• Synthèse assainie :\n\(snippet)\(note)\n\nN'hésitez pas à nous indiquer si vous avez besoin de précisions sur les prochaines étapes."
            )

        case .de:
            let roleLine: String = switch audience {
            case .externalClient:
                "Hallo zusammen,\n\nhier ist eine bereinigte Zusammenfassung des aktuellen Stands für externe Empfänger (alle internen Preise, Zugangsdaten und vertraulichen Kennungen wurden entfernt):"
            case .legalCompliance:
                "Hallo Rechts- & Compliance-Team,\n\nanbei eine sachliche Zusammenfassung der Pflichten und Fristen aus diesem Verlauf, vollständig bereinigt um sensible personenbezogene und kommerzielle Angaben:"
            case .executiveBrief:
                "Management-Kurzbericht — zentrale Fakten und nächste Schritte im Überblick (geprüft und für die externe bzw. bereichsübergreifende Weitergabe bereinigt):"
            case .partnerHandoff:
                "Hallo Partner-Team,\n\nanbei der operative Umfang und die wichtigsten Meilensteine; Kundenkennungen und interne Finanzdaten wurden ausgeblendet:"
            }
            let note = trimmedNote.isEmpty ? "" : "\n\nHinweis: \(trimmedNote)"
            return (
                "WG (Bereinigt): \(cleanSubject)",
                "\(roleLine)\n\n• Ursprungskontext: \(senderLabel)\n• Bereinigte Zusammenfassung:\n\(snippet)\(note)\n\nBitte geben Sie uns Bescheid, falls zu den nächsten Schritten Rückfragen bestehen."
            )

        case .es:
            let roleLine: String = switch audience {
            case .externalClient:
                "Hola equipo,\n\nComparto un resumen depurado de la actualización más reciente listo para clientes externos (se han eliminado precios internos, credenciales e identificadores confidenciales):"
            case .legalCompliance:
                "Hola equipo de Legal y Cumplimiento,\n\nA continuación encontrarán un resumen objetivo de las obligaciones y plazos de este hilo, sin datos personales ni cifras comerciales sensibles:"
            case .executiveBrief:
                "Resumen ejecutivo — hechos clave y próximos pasos a continuación (verificado y anonimizado para distribución externa o entre equipos):"
            case .partnerHandoff:
                "Hola equipo socio,\n\nCompartimos el alcance operativo y el resumen de hitos; los identificadores de clientes y los datos financieros internos se han omitido:"
            }
            let note = trimmedNote.isEmpty ? "" : "\n\nNota clave: \(trimmedNote)"
            return (
                "RV (Anonimizado): \(cleanSubject)",
                "\(roleLine)\n\n• Contexto de origen: \(senderLabel)\n• Resumen anonimizado:\n\(snippet)\(note)\n\nAvísennos si necesitan alguna aclaración sobre los próximos pasos."
            )

        case .en:
            let roleLine: String = switch audience {
            case .externalClient:
                "Hi team,\n\nHere is a clean client-ready summary of the latest update (all internal pricing, credentials, and confidential identifiers have been removed):"
            case .legalCompliance:
                "Hello Legal & Compliance,\n\nPlease find below a sanitized summary of the obligations and timeline from this thread, with sensitive personal and commercial tokens redacted:"
            case .executiveBrief:
                "Executive Brief — key facts and next steps below (verified sanitized for external or cross-team distribution):"
            case .partnerHandoff:
                "Hi team,\n\nSharing the operational scope and milestone summary below; counterparty identifiers and internal financials have been omitted:"
            }
            let note = trimmedNote.isEmpty ? "" : "\n\nFocus Note: \(trimmedNote)"
            return (
                "Fwd (Sanitized): \(cleanSubject)",
                "\(roleLine)\n\n• Source Context: \(senderLabel)\n• Sanitized Summary:\n\(snippet)\(note)\n\nPlease let us know if you need any clarification on the next steps."
            )
        }
    }
}
