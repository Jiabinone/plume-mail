import Foundation
import PlumeModels

/// Cultural communication register for AI-localized email signatures.
public enum SignatureAiRegister: String, CaseIterable, Codable, Sendable, Identifiable, Equatable, Hashable {
    case executiveFormal
    case modernTech
    case warmDiplomatic
    case compactReply

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executiveFormal: return "building.columns"
        case .modernTech: return "chevron.left.forwardslash.chevron.right"
        case .warmDiplomatic: return "hand.wave"
        case .compactReply: return "bolt"
        }
    }

    /// Whether signatures created with this register should default to compact mode.
    public var isCompactOutput: Bool {
        self == .compactReply
    }

    public func localizedTitle(localeCode: String) -> String {
        SignatureAiLocalizerL10n.string("sig_ai.register.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        SignatureAiLocalizerL10n.string("sig_ai.register.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptGuidance: String {
        switch self {
        case .executiveFormal:
            return "Executive Formal: polished C-suite/client register (e.g., respectful Japanese Keigo, formal German Sie, French Bien cordialement, authoritative Chinese title phrasing)."
        case .modernTech:
            return "Modern Tech: crisp, contemporary engineering/product studio phrasing without stiff archaic honorifics."
        case .warmDiplomatic:
            return "Warm Diplomatic: approachable cross-border partnership etiquette balancing warmth and business respect."
        case .compactReply:
            return "Ultra-Compact Reply: 2 lines maximum, lightweight sign-off suitable for fast reply/forward threads."
        }
    }
}

/// Output layout for localized email signatures.
public enum SignatureAiOutputFormat: String, CaseIterable, Codable, Sendable, Identifiable, Equatable, Hashable {
    case targetOnly
    case bilingualStack

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        SignatureAiLocalizerL10n.string("sig_ai.format.\(rawValue)", localeCode: localeCode)
    }
}

/// Deterministic integrity verification for dynamic tokens (`{{name}}`, `{{email}}`, `{{date}}`)
/// and contact identity facts (emails, URLs, phones, handles) across signature localization.
public struct SignatureAiFactGuardResult: Codable, Sendable, Equatable, Hashable {
    public var verifiedTokens: [String]
    public var missingTokens: [String]

    public var isAllVerified: Bool { missingTokens.isEmpty }
    public var totalCheckedCount: Int { verifiedTokens.count + missingTokens.count }

    public init(verifiedTokens: [String] = [], missingTokens: [String] = []) {
        self.verifiedTokens = verifiedTokens
        self.missingTokens = missingTokens
    }
}

/// Complete AI-localized signature proposal ready for preview, editing, verification, and store persistence.
public struct SignatureAiLocalizationResult: Codable, Sendable, Equatable {
    public var targetLanguage: TranslationTargetLanguage
    public var register: SignatureAiRegister
    public var outputFormat: SignatureAiOutputFormat
    public var localizedTitle: String
    public var localizedBody: String
    public var backTranslationBody: String
    public var culturalNotes: [String]
    public var glossaryTermsApplied: Int
    public var factGuard: SignatureAiFactGuardResult
    public var generatedAt: Date
    public var fromCache: Bool
    public var isDemo: Bool
    public var isHeuristicFallback: Bool

    public init(
        targetLanguage: TranslationTargetLanguage,
        register: SignatureAiRegister,
        outputFormat: SignatureAiOutputFormat,
        localizedTitle: String,
        localizedBody: String,
        backTranslationBody: String,
        culturalNotes: [String],
        glossaryTermsApplied: Int = 0,
        factGuard: SignatureAiFactGuardResult,
        generatedAt: Date = Date(),
        fromCache: Bool = false,
        isDemo: Bool = false,
        isHeuristicFallback: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.register = register
        self.outputFormat = outputFormat
        self.localizedTitle = localizedTitle
        self.localizedBody = localizedBody
        self.backTranslationBody = backTranslationBody
        self.culturalNotes = culturalNotes
        self.glossaryTermsApplied = glossaryTermsApplied
        self.factGuard = factGuard
        self.generatedAt = generatedAt
        self.fromCache = fromCache
        self.isDemo = isDemo
        self.isHeuristicFallback = isHeuristicFallback
    }
}

/// Preset compliance & confidentiality disclaimer templates for email signature footers.
public enum SignatureAiDisclaimerKind: String, CaseIterable, Codable, Sendable, Identifiable, Equatable, Hashable {
    case standardCorporate
    case strictNda
    case gdprPrivacy
    case financialAdvisory
    case conciseEcoSecurity

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .standardCorporate: return "building.2"
        case .strictNda: return "lock.shield"
        case .gdprPrivacy: return "hand.raised.square"
        case .financialAdvisory: return "chart.line.uptrend.xyaxis"
        case .conciseEcoSecurity: return "leaf"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SignatureAiLocalizerL10n.string("sig_ai.disclaimer.kind.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        SignatureAiLocalizerL10n.string("sig_ai.disclaimer.kind.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptGuidance: String {
        switch self {
        case .standardCorporate:
            return "Standard Corporate Confidentiality: intended recipient notice, unauthorized forwarding/disclosure prohibition, and misdirected email deletion request."
        case .strictNda:
            return "Strict NDA / Privileged Communication: strictly confidential & legally privileged materials governed by applicable non-disclosure obligations."
        case .gdprPrivacy:
            return "GDPR / Data Protection Notice: personal data processing notice under GDPR/applicable privacy laws with data-subject rights reference."
        case .financialAdvisory:
            return "Financial / Investment Regulatory Disclaimer: informational purposes only, not investment/tax/legal advice or an offer to buy/sell securities."
        case .conciseEcoSecurity:
            return "Minimalist Eco & Security Footer: compact 1–2 sentence security notice encouraging recipient verification and mindful printing."
        }
    }
}

/// Generated legal/confidentiality disclaimer with back-translation and entity verification.
public struct SignatureAiDisclaimerResult: Codable, Sendable, Equatable {
    public var kind: SignatureAiDisclaimerKind
    public var targetLanguage: TranslationTargetLanguage
    public var isBilingual: Bool
    public var disclaimerText: String
    public var backTranslationText: String
    public var entityPreserved: Bool
    public var generatedAt: Date
    public var fromCache: Bool
    public var isDemo: Bool
    public var isHeuristicFallback: Bool

    public init(
        kind: SignatureAiDisclaimerKind,
        targetLanguage: TranslationTargetLanguage,
        isBilingual: Bool,
        disclaimerText: String,
        backTranslationText: String,
        entityPreserved: Bool,
        generatedAt: Date = Date(),
        fromCache: Bool = false,
        isDemo: Bool = false,
        isHeuristicFallback: Bool = false
    ) {
        self.kind = kind
        self.targetLanguage = targetLanguage
        self.isBilingual = isBilingual
        self.disclaimerText = disclaimerText
        self.backTranslationText = backTranslationText
        self.entityPreserved = entityPreserved
        self.generatedAt = generatedAt
        self.fromCache = fromCache
        self.isDemo = isDemo
        self.isHeuristicFallback = isHeuristicFallback
    }
}

/// Versioned SQLite cache wrapper enforcing a deterministic TTL (24h default).
public struct SignatureAiCacheEnvelope<Payload: Codable & Sendable & Equatable>: Codable, Sendable, Equatable {
    public var version: Int
    public var savedAtTs: Int64
    public var ttlSeconds: Int64
    public var payload: Payload

    public init(
        version: Int = 1,
        savedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        ttlSeconds: Int64 = 86_400,
        payload: Payload
    ) {
        self.version = version
        self.savedAtTs = savedAtTs
        self.ttlSeconds = ttlSeconds
        self.payload = payload
    }

    public func isExpired(now: Date = Date()) -> Bool {
        (Int64(now.timeIntervalSince1970) - savedAtTs) > ttlSeconds
    }
}

public extension TranslationTargetLanguage {
    /// Two-letter badge code used in AI Signature Localizer & Disclaimer Studio controls.
    var sigAiShortCode: String {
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

// MARK: - Cultural Sign-Off, Role & Legal Disclaimer Tables (Internal to PlumeComposeKit)

extension TranslationTargetLanguage {
    func sigAiSignOff(register: SignatureAiRegister) -> String {
        switch (self, register) {
        case (.en, .executiveFormal): return "Sincerely,"
        case (.en, .modernTech): return "Cheers,"
        case (.en, .warmDiplomatic): return "Warm regards,"
        case (.en, .compactReply): return "Best,"
        case (.zhHans, .executiveFormal): return "顺颂商祺，"
        case (.zhHans, .modernTech): return "祝好，"
        case (.zhHans, .warmDiplomatic): return "谨致问候，"
        case (.zhHans, .compactReply): return "祝好，"
        case (.ja, .executiveFormal): return "今後ともよろしくお願い申し上げます。"
        case (.ja, .modernTech): return "よろしくお願いいたします。"
        case (.ja, .warmDiplomatic): return "引き続きどうぞよろしくお願いいたします。"
        case (.ja, .compactReply): return "よろしくお願いいたします。"
        case (.ko, .executiveFormal): return "감사합니다. 평안한 하루 보내시기 바랍니다."
        case (.ko, .modernTech): return "감사합니다."
        case (.ko, .warmDiplomatic): return "늘 감사드리며, 좋은 하루 보내세요."
        case (.ko, .compactReply): return "감사합니다."
        case (.fr, .executiveFormal): return "Je vous prie d’agréer mes salutations distinguées,"
        case (.fr, .modernTech): return "Cordialement,"
        case (.fr, .warmDiplomatic): return "Bien cordialement,"
        case (.fr, .compactReply): return "Bien à vous,"
        case (.de, .executiveFormal): return "Mit freundlichen Grüßen"
        case (.de, .modernTech): return "Viele Grüße"
        case (.de, .warmDiplomatic): return "Herzliche Grüße"
        case (.de, .compactReply): return "Beste Grüße"
        case (.es, .executiveFormal): return "Atentamente,"
        case (.es, .modernTech): return "Un saludo,"
        case (.es, .warmDiplomatic): return "Saludos cordiales,"
        case (.es, .compactReply): return "Saludos,"
        }
    }

    func sigAiRoleTitle(isEngineering: Bool) -> String {
        switch self {
        case .en: return isEngineering ? "Principal Product Engineer" : "Product & Strategy Lead"
        case .zhHans: return isEngineering ? "首席产品与系统架构师" : "产品战略与商务负责人"
        case .ja: return isEngineering ? "プリンシパル・プロダクトアーキテクト" : "プロダクト戦略・事業開発リード"
        case .ko: return isEngineering ? "수석 프로덕트 아키텍트" : "프로덕트 전략 및 파트너십 리드"
        case .fr: return isEngineering ? "Architecte Produit Principal" : "Directeur Stratégie & Partenariats"
        case .de: return isEngineering ? "Principal Product Architect" : "Leitung Produktstrategie & Partnerschaften"
        case .es: return isEngineering ? "Arquitecto Principal de Producto" : "Dirección de Estrategia y Alianzas"
        }
    }

    func sigAiPrimaryCulturalNote(isZh: Bool) -> String {
        switch self {
        case .ja:
            return isZh
                ? "日语商务邮件落款采用「よろしくお願い申し上げます / よろしくお願いいたします」敬语体系，避免生硬直译“Best regards”。"
                : "Uses authentic Japanese keigo sign-off rather than literal 'Best regards', matching corporate expectations."
        case .de:
            return isZh
                ? "德语正式落款「Mit freundlichen Grüßen」末尾依 DIN 5008 规范不加逗号，保持专业严谨。"
                : "Follows DIN 5008 German correspondence style (no trailing comma after 'Mit freundlichen Grüßen')."
        case .fr:
            return isZh
                ? "法语根据语域在「Bien cordialement」与完整正式致意句间切换，兼顾礼貌与商务分寸。"
                : "Balances French business etiquette between 'Bien cordialement' and formal diplomatic closings."
        case .ko:
            return isZh
                ? "韩语商务落款采用礼貌敬体（합니다体），在正式客户往来中保持稳重亲和。"
                : "Uses polite formal Korean speech level (-합니다) suited for external client & partner threads."
        case .es:
            return isZh
                ? "西语区分「Atentamente」正式公函与「Saludos cordiales」友好商务场景，兼顾拉美与欧洲习惯。"
                : "Calibrates between formal 'Atentamente' and warm international 'Saludos cordiales'."
        case .zhHans:
            return isZh
                ? "中文商务落款依据语域区分「顺颂商祺」「谨致问候」与「祝好」，职衔表述贴合国内行业习惯。"
                : "Adapts Chinese business closings ('顺颂商祺' vs '祝好') and idiomatic executive/engineering titles."
        case .en:
            return isZh
                ? "英文落款按场景区分「Sincerely」「Warm regards」与「Cheers」，匹配欧美职场沟通尺度。"
                : "Calibrates English closings ('Sincerely', 'Warm regards', 'Cheers') to your chosen register."
        }
    }

    func sigAiLocalizedProfileTitle(
        sourceTitle: String,
        register: SignatureAiRegister,
        outputFormat: SignatureAiOutputFormat
    ) -> String {
        let cleaned = sourceTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty ? "Signature" : cleaned
        let regTag: String = switch register {
        case .executiveFormal: "Executive"
        case .modernTech: "Tech"
        case .warmDiplomatic: "Diplomatic"
        case .compactReply: "Compact"
        }
        let suffix = outputFormat == .bilingualStack
            ? "\(sigAiShortCode) Bilingual"
            : "\(sigAiShortCode) · \(regTag)"
        return "\(base) (\(suffix))"
    }

    func sigAiBackTranslation(
        register: SignatureAiRegister,
        outputFormat: SignatureAiOutputFormat,
        nameLine: String,
        contactParts: [String],
        uiLocaleCode: String
    ) -> String {
        let isZh = uiLocaleCode.lowercased().hasPrefix("zh")
        let closingGloss: String = if isZh {
            switch register {
            case .executiveFormal: "（高管正式敬语落款，如「顺颂商祺 / 敬请惠鉴」）"
            case .modernTech: "（简洁现代科技团队问候，如「祝好 / Cheers」）"
            case .warmDiplomatic: "（温暖得体的跨国合作致意，如「谨致诚挚问候」）"
            case .compactReply: "（轻量 2 行快速回复落款，如「祝好」）"
            }
        } else {
            switch register {
            case .executiveFormal: "(Formal executive sign-off matching target business etiquette)"
            case .modernTech: "(Crisp modern tech/studio sign-off without stiff honorifics)"
            case .warmDiplomatic: "(Warm diplomatic closing suited for cross-border partners)"
            case .compactReply: "(Ultra-compact 2-line sign-off for fast reply threads)"
            }
        }
        let contactSummary = contactParts.isEmpty ? "" : "\n\(contactParts.joined(separator: " · "))"
        let stackNote = outputFormat == .bilingualStack
            ? (isZh ? "\n— 底部附带原版双语对照签名" : "\n— Paired below a divider with your original signature")
            : ""
        return isZh
            ? "【\(nativeName) 回译】\n\(closingGloss)\n\(nameLine)\(contactSummary)\(stackNote)"
            : "[\(nativeName) Back-Translation]\n\(closingGloss)\n\(nameLine)\(contactSummary)\(stackNote)"
    }

    func sigAiCulturalNotes(
        register: SignatureAiRegister,
        outputFormat: SignatureAiOutputFormat,
        uiLocaleCode: String
    ) -> [String] {
        let isZh = uiLocaleCode.lowercased().hasPrefix("zh")
        var notes = [sigAiPrimaryCulturalNote(isZh: isZh)]
        if outputFormat == .bilingualStack {
            notes.append(isZh
                ? "双语堆叠版式将目标语言置顶并用 `---` 分隔，方便跨国收件人一眼识别，同时保留原文全部变量。"
                : "Dual-stack format leads with the recipient's language above a clean `---` divider while preserving all dynamic tokens.")
        } else if register == .compactReply {
            notes.append(isZh
                ? "极简语域压缩了多余头衔，减少长邮件串中的视觉噪音。"
                : "Ultra-compact register trims title clutter for cleaner multi-turn reply threads.")
        }
        return notes
    }

    func sigAiDisclaimerCopy(kind: SignatureAiDisclaimerKind, entityName: String) -> String {
        let org: String = {
            if !entityName.isEmpty { return entityName }
            switch self {
            case .en: return "our organization"
            case .zhHans: return "本公司"
            case .ja: return "当社"
            case .ko: return "당사"
            case .fr: return "notre organisation"
            case .de: return "unserem Unternehmen"
            case .es: return "nuestra organización"
            }
        }()

        switch (kind, self) {
        case (.standardCorporate, .en):
            return "CONFIDENTIALITY NOTICE: This email and any attachments from \(org) are intended solely for the named recipient(s) and may contain confidential information. If you received this message in error, please notify the sender immediately and delete it permanently."
        case (.standardCorporate, .zhHans):
            return "保密声明：本邮件及附件由\(org)发出，仅限指定收件人阅读并可能包含保密信息。如您误收本邮件，请立即通知发件人并永久删除，切勿复制或转发。"
        case (.standardCorporate, .ja):
            return "機密保持に関するご注意：本メールおよび添付ファイルは\(org)より指定された受取人様宛に送信された機密情報を含みます。誤って受信された場合は、直ちに送信者へご連絡のうえ速やかに削除してください。"
        case (.standardCorporate, .ko):
            return "기밀 유지 안내: 본 이메일 및 첨부파일은 \(org)에서 지정된 수신인만을 위해 발송되었으며 기밀 정보를 포함할 수 있습니다. 오수신하신 경우 즉시 발신인에게 알리고 영구 삭제해 주시기 바랍니다."
        case (.standardCorporate, .fr):
            return "AVIS DE CONFIDENTIALITÉ : Ce courriel et ses pièces jointes émis par \(org) sont destinés exclusivement à leur(s) destinataire(s) et peuvent contenir des informations confidentielles. En cas d’erreur, veuillez en informer l’expéditeur et supprimer ce message."
        case (.standardCorporate, .de):
            return "VERTRAULICHKEITSHINWEIS: Diese E-Mail einschließlich etwaiger Anhänge von \(org) ist ausschließlich für den bezeichneten Empfänger bestimmt und kann vertrauliche Informationen enthalten. Sollten Sie diese Nachricht irrtümlich erhalten haben, informieren Sie bitte umgehend den Absender und löschen Sie sie."
        case (.standardCorporate, .es):
            return "AVISO DE CONFIDENCIALIDAD: Este correo electrónico y sus archivos adjuntos enviados por \(org) están dirigidos únicamente a su destinatario previsto y pueden contener información confidencial. Si lo recibió por error, notifique al remitente y elimínelo de inmediato."

        case (.strictNda, .en):
            return "STRICTLY CONFIDENTIAL & PRIVILEGED: The contents of this communication from \(org) are legally privileged and governed by applicable non-disclosure obligations. Unauthorized review, copying, disclosure, or distribution is strictly prohibited."
        case (.strictNda, .zhHans):
            return "严格保密与特权声明：本邮件由\(org)发送，内容受相关保密协议（NDA）及法律特权保护。未经书面授权，严禁查阅、复制、披露或向第三方传播。"
        case (.strictNda, .ja):
            return "厳重機密・守秘義務対象：本通信および添付資料は\(org)との秘密保持契約（NDA）および法的特権の対象です。無断での閲覧、複製、第三者への開示・配布は固く禁じられています。"
        case (.strictNda, .ko):
            return "엄격 기밀 및 법적 특권 고지: \(org)의 본 통신 내용은 비밀유지계약(NDA) 및 법적 보호 대상입니다. 사전 서면 승인 없는 열람, 복제, 공개 및 제3자 배포를 엄격히 금지합니다."
        case (.strictNda, .fr):
            return "STRICTEMENT CONFIDENTIEL ET PROTÉGÉ : Le contenu de cette communication de \(org) est couvert par un accord de confidentialité (NDA) et le secret professionnel. Toute reproduction ou divulgation non autorisée est strictement interdite."
        case (.strictNda, .de):
            return "STRENG VERTRAULICH & RECHTLICH GESCHÜTZT: Der Inhalt dieser Mitteilung von \(org) unterliegt einer Vertraulichkeitsvereinbarung (NDA). Jede unbefugte Einsichtnahme, Vervielfältigung oder Weitergabe ist strengstens untersagt."
        case (.strictNda, .es):
            return "ESTRICTAMENTE CONFIDENCIAL Y PRIVILEGIADO: El contenido de esta comunicación de \(org) está protegido por obligaciones de confidencialidad (NDA) y privilegio legal. Se prohíbe estrictamente su copia o divulgación no autorizada."

        case (.gdprPrivacy, .en):
            return "DATA PROTECTION NOTICE: \(org) processes personal data contained in this correspondence in accordance with GDPR and applicable data protection regulations. You may exercise your access, rectification, or erasure rights by contacting the sender."
        case (.gdprPrivacy, .zhHans):
            return "数据隐私合规提示：\(org)依据 GDPR 及适用数据保护法规处理本通信中涉及的个人数据。您可随时联系发件人行使查阅、更正或删除个人数据的权利。"
        case (.gdprPrivacy, .ja):
            return "個人情報保護に関するお知らせ：\(org)は、本連絡に含まれる個人データを GDPR および適用されるデータ保護法令に従い適切に処理します。開示・訂正・削除のご請求は送信者までご連絡ください。"
        case (.gdprPrivacy, .ko):
            return "개인정보 보호 안내: \(org)는 GDPR 및 관련 데이터 보호 법령에 따라 본 이메일의 개인정보를 처리합니다. 열람·정정·삭제 권리 행사는 발신인에게 문의해 주시기 바랍니다."
        case (.gdprPrivacy, .fr):
            return "PROTECTION DES DONNÉES : \(org) traite les données personnelles contenues dans cet échange conformément au RGPD et aux lois applicables. Vous pouvez exercer vos droits d’accès, de rectification ou d’effacement auprès de l’expéditeur."
        case (.gdprPrivacy, .de):
            return "DATENSCHUTZHINWEIS: \(org) verarbeitet personenbezogene Daten aus dieser Korrespondenz gemäß DSGVO (GDPR) und geltendem Datenschutzrecht. Auskunfts-, Berichtigungs- oder Löschungsanfragen richten Sie bitte an den Absender."
        case (.gdprPrivacy, .es):
            return "AVISO DE PROTECCIÓN DE DATOS: \(org) trata los datos personales incluidos en esta correspondencia conforme al RGPD (GDPR) y la normativa vigente. Puede ejercer sus derechos de acceso, rectificación o supresión contactando al remitente."

        case (.financialAdvisory, .en):
            return "REGULATORY DISCLAIMER: Information provided by \(org) in this message is for informational purposes only and does not constitute investment, tax, accounting, or legal advice, nor an offer or solicitation to buy or sell any financial instrument."
        case (.financialAdvisory, .zhHans):
            return "金融合规免责声明：\(org)在本邮件中提供的所有信息仅供参考，不构成任何投资、税务、会计或法律建议，亦不构成买卖任何金融工具的要约或邀约。"
        case (.financialAdvisory, .ja):
            return "金融・規制に関する免責事項：本メールで\(org)が提供する情報は参考目的のみであり、投資・税務・会計・法務上の助言、または金融商品の売買勧誘を構成するものではありません。"
        case (.financialAdvisory, .ko):
            return "금융 및 규제 면책 고지: 본 이메일을 통해 \(org)가 제공하는 정보는 단순 참고용이며 투자·세무·회계·법률 자문이나 금융상품 매매 권유를 구성하지 않습니다."
        case (.financialAdvisory, .fr):
            return "AVERTISSEMENT FINANCIER : Les informations transmises par \(org) sont fournies à titre purement indicatif et ne constituent ni un conseil financier, fiscal ou juridique, ni une offre d’achat ou de vente d’instruments financiers."
        case (.financialAdvisory, .de):
            return "FINANZRECHTLICHER HINWEIS: Die von \(org) übermittelten Informationen dienen ausschließlich Informationszwecken und stellen weder eine Anlage-, Steuer- oder Rechtsberatung noch ein Angebot zum Kauf oder Verkauf von Finanzinstrumenten dar."
        case (.financialAdvisory, .es):
            return "AVISO REGULATORIO: La información proporcionada por \(org) tiene fines exclusivamente informativos y no constituye asesoramiento financiero, fiscal ni legal, ni una oferta para comprar o vender instrumentos financieros."

        case (.conciseEcoSecurity, .en):
            return "Please verify sender authenticity before sharing sensitive credentials with \(org). Consider the environment before printing this email."
        case (.conciseEcoSecurity, .zhHans):
            return "安全与环保提示：向\(org)发送敏感凭据前请核验发件人身份；倡导无纸化办公，非必要请勿打印本邮件。"
        case (.conciseEcoSecurity, .ja):
            return "セキュリティと環境への配慮：\(org)へ機密情報を送信する前に送信元をご確認ください。環境保護のため、不要な印刷はお控えください。"
        case (.conciseEcoSecurity, .ko):
            return "보안 및 친환경 안내: \(org)와 민감한 정보를 공유하기 전에 발신인을 확인해 주세요. 환경 보호를 위해 꼭 필요한 경우에만 인쇄해 주시기 바랍니다."
        case (.conciseEcoSecurity, .fr):
            return "Merci de vérifier l’identité de l’expéditeur avant tout partage sensible avec \(org). Pensez à l’environnement avant d’imprimer ce message."
        case (.conciseEcoSecurity, .de):
            return "Bitte prüfen Sie vor dem Austausch sensibler Daten mit \(org) die Absenderidentität. Bitte denken Sie vor dem Ausdrucken an die Umwelt."
        case (.conciseEcoSecurity, .es):
            return "Verifique la autenticidad del remitente antes de compartir información sensible con \(org). Cuide el medio ambiente antes de imprimir este correo."
        }
    }
}
