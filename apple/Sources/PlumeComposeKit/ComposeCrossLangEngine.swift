import Foundation
import NaturalLanguage
import PlumeModels

/// Pure engine for cultural register directives, reply language mismatch detection,
/// factual token preservation checks, and deterministic `--demo` cross-language previews.
public enum ComposeCrossLangEngine: Sendable {
    // MARK: - AI Target Directives

    /// Builds a `target_language` directive compatible with `ai.translate_text` that calibrates
    /// cultural business tone while enforcing verbatim factual preservation.
    public static func aiTargetDirective(
        target: TranslationTargetLanguage,
        register: ComposeCulturalRegister
    ) -> String {
        let base = "\(target.nativeName) (\(target.aiLanguageCode))"
        let registerInstruction: String = switch register {
        case .formal:
            "Formal Executive business email tone: restrained, polished, courteous, and executive-ready"
        case .warm:
            "Warm & Natural business email tone: friendly, approachable, polite, and collaborative"
        case .diplomatic:
            "Diplomatic & Soft business email tone: tactful, empathetic, and cushioning any refusal, urgency, or schedule change"
        case .concise:
            "Crisp & Direct business email tone: high information density, clear action items, zero fluff"
        case .localEtiquette:
            localEtiquetteInstruction(for: target)
        }
        return "\(base) — \(registerInstruction). Preserve all numbers, dates, times, currency amounts, URLs, and email addresses verbatim."
    }

    /// Builds a `target_language` directive for faithful back-translation meaning verification.
    public static func aiBackTranslateDirective(backTarget: TranslationTargetLanguage) -> String {
        "\(backTarget.nativeName) (\(backTarget.aiLanguageCode)) — Faithful literal back-translation for meaning verification: translate every nuance, commitment, deadline, tone, and caveat back accurately without smoothing or embellishing, so the author can verify intent."
    }

    private static func localEtiquetteInstruction(for target: TranslationTargetLanguage) -> String {
        switch target {
        case .ja:
            return "Local Business Etiquette (Japanese Keigo / 敬語): use natural Japanese business keigo (尊敬語・謙譲語・丁寧語), appropriate opening/closing business salutations, and indirect phrasing where customary"
        case .de:
            return "Local Business Etiquette (Formal German Sie): use formal German business register with polite 'Sie' address and standard German business greetings and sign-offs"
        case .fr:
            return "Local Business Etiquette (Formal French Vous): use refined French business register with 'Vous' address and courteous French business closing formulas"
        case .ko:
            return "Local Business Etiquette (Korean Business Honorifics): use respectful Korean business honorifics (합쇼체/해요체) and courteous framing"
        case .es:
            return "Local Business Etiquette (Formal Spanish Usted): use polite Spanish business register with 'Usted' address and warm formal salutations"
        case .zhHans:
            return "Local Business Etiquette (Chinese Business Honorifics / 商务敬辞): use respectful Chinese business honorifics (如「您好」「敬请」「顺颂商祺」) and well-structured paragraphing"
        case .en:
            return "Local Business Etiquette (Executive International English): use courteous formal English business salutations, clear hedging where polite, and polished closing etiquette"
        }
    }

    // MARK: - Reply Language Detection & Back-Translation Target Resolution

    /// Detects when the user is drafting a reply in a different language than the incoming thread's
    /// suggested target language (ignoring quoted reply blocks and trailing signatures).
    public static func detectReplyLanguageMismatch(
        body: String,
        subject: String,
        suggestedTarget: TranslationTargetLanguage?
    ) -> ComposeReplyLanguageMismatch? {
        guard let recipientLang = suggestedTarget else { return nil }
        let editableDraft = stripQuotedReplyAndSignature(from: body)
        let cleanedSubject = stripReplySubjectPrefixes(subject)

        let draftSample: String
        if !editableDraft.isEmpty {
            draftSample = editableDraft
        } else if !cleanedSubject.isEmpty {
            draftSample = cleanedSubject
        } else {
            return nil
        }

        guard let draftLang = detectComposeDraftLanguage(from: draftSample),
              draftLang != recipientLang else {
            return nil
        }

        return ComposeReplyLanguageMismatch(
            recipientLanguage: recipientLang,
            draftLanguage: draftLang
        )
    }

    /// Resolves the author's native language for back-translation verification, avoiding `translatedTarget`.
    public static func resolveBackTranslationTarget(
        from originalBody: String,
        originalSubject: String,
        excluding translatedTarget: TranslationTargetLanguage,
        fallbackLocale: String
    ) -> TranslationTargetLanguage {
        let editable = stripQuotedReplyAndSignature(from: originalBody)
        let sample = editable.isEmpty ? stripReplySubjectPrefixes(originalSubject) : editable
        if let detected = detectComposeDraftLanguage(from: sample), detected != translatedTarget {
            return detected
        }
        let localeDefault: TranslationTargetLanguage = AppLanguage.from(code: fallbackLocale) == .zhHans ? .zhHans : .en
        if localeDefault != translatedTarget {
            return localeDefault
        }
        return translatedTarget == .zhHans ? .en : .zhHans
    }

    private static func detectComposeDraftLanguage(from text: String) -> TranslationTargetLanguage? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: trimmed) {
            return TranslationTargetLanguage.from(code: detected)
        }

        // Fallback for very short CJK / Latin snippets (< 4 CJK scalars or brief 2-word phrases)
        var cjkCount = 0
        var kanaCount = 0
        var hangulCount = 0
        var latinCount = 0
        for scalar in trimmed.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x30FF).contains(v) {
                kanaCount += 1
            } else if (0xAC00...0xD7AF).contains(v) {
                hangulCount += 1
            } else if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
                cjkCount += 1
            } else if (0x0041...0x005A).contains(v) || (0x0061...0x007A).contains(v) {
                latinCount += 1
            }
        }
        if kanaCount >= 2 { return .ja }
        if hangulCount >= 2 { return .ko }
        if cjkCount >= 2 { return .zhHans }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        if let dominant = recognizer.dominantLanguage, latinCount >= 4 {
            switch dominant {
            case .english: return .en
            case .french: return .fr
            case .german: return .de
            case .spanish: return .es
            case .simplifiedChinese, .traditionalChinese: return .zhHans
            case .japanese: return .ja
            case .korean: return .ko
            default: break
            }
        }
        return nil
    }

    private static func stripQuotedReplyAndSignature(from body: String) -> String {
        let normalized = body
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        var keptLines: [String] = []
        for line in normalized.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "--" || trimmed == "---" || trimmed == "-----Original Message-----" {
                break
            }
            if trimmed.hasPrefix(">") {
                continue
            }
            if trimmed.hasPrefix("On ") && trimmed.hasSuffix("wrote:") {
                break
            }
            if trimmed.hasPrefix("在 ") && trimmed.contains("写道：") {
                break
            }
            keptLines.append(line)
        }
        return keptLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripReplySubjectPrefixes(_ subject: String) -> String {
        var result = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = ["Re:", "RE:", "Fwd:", "FWD:", "回复：", "回复:", "转发：", "转发:"]
        var changed = true
        while changed {
            changed = false
            for prefix in prefixes where result.hasPrefix(prefix) {
                result = String(result.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                changed = true
            }
        }
        return result
    }

    // MARK: - Factual Preservation Check

    /// Verifies that critical factual tokens (emails, URLs, currency amounts, dates/times, numbers)
    /// present in `original` still appear in `translated`. Returns missing tokens (max 6).
    public static func verifyFactualPreservation(
        original: String,
        translated: String
    ) -> [String] {
        let trimmedOriginal = original.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTranslated = translated.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedOriginal.isEmpty, !trimmedTranslated.isEmpty else { return [] }

        let tokens = extractFactualTokens(from: trimmedOriginal)
        guard !tokens.isEmpty else { return [] }

        let normalizedTranslated = normalizeForFactMatch(trimmedTranslated)
        let compactTranslated = normalizedTranslated.replacingOccurrences(of: ",", with: "")

        var missing: [String] = []
        var seenMissing = Set<String>()

        for token in tokens {
            let normToken = normalizeForFactMatch(token)
            let compactToken = normToken.replacingOccurrences(of: ",", with: "")
            let found = normalizedTranslated.contains(normToken)
                || compactTranslated.contains(compactToken)
                || matchesSpelledNumber(token: compactToken, in: normalizedTranslated)
            if !found, !seenMissing.contains(token) {
                seenMissing.insert(token)
                missing.append(token)
                if missing.count >= 6 { break }
            }
        }
        return missing
    }

    /// Assembles a `ComposeCrossLangPreviewData` payload and automatically evaluates factual preservation.
    public static func buildPreview(
        engine: TranslationEngine,
        isLocalAI: Bool,
        endpointHost: String,
        targetLanguage: TranslationTargetLanguage,
        culturalRegister: ComposeCulturalRegister,
        originalSubject: String,
        originalBody: String,
        translatedSubject: String?,
        translatedBody: String,
        isDemoTranslation: Bool = false
    ) -> ComposeCrossLangPreviewData {
        let origCombined = [originalSubject, originalBody]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        let transCombined = [translatedSubject ?? "", translatedBody]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        let warnings = verifyFactualPreservation(
            original: origCombined,
            translated: transCombined
        )
        return ComposeCrossLangPreviewData(
            engine: engine,
            isLocalAI: isLocalAI,
            endpointHost: endpointHost,
            targetLanguage: targetLanguage,
            culturalRegister: culturalRegister,
            originalSubject: originalSubject,
            originalBody: originalBody,
            translatedSubject: translatedSubject,
            translatedBody: translatedBody,
            factCheckWarnings: warnings,
            isDemoTranslation: isDemoTranslation
        )
    }

    private static func extractFactualTokens(from text: String) -> [String] {
        // Order matters: broader composite tokens first so sub-digits are not duplicated.
        let patterns = [
            #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#,
            #"https?://[^\s<>"'()\]\[,，。；;]+"#,
            #"(?:[$€£¥₩]|USD|EUR|GBP|CNY|RMB|JPY)\s*\d[\d,.]*(?:\s?[kKmMbB])?"#,
            #"\d[\d,.]*\s*(?:USD|EUR|GBP|CNY|RMB|JPY|美元|欧元|日元|人民币|元)"#,
            #"\d{1,4}[:/\-.]\d{1,4}(?:[:/\-.]\d{1,4})?"#,
            #"\d+(?:\.\d+)?%"#,
            #"\b\d{1,3}(?:,\d{3})+(?:\.\d+)?\b"#,
            #"\b\d+(?:\.\d+)?\b"#,
        ]

        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        var occupiedRanges: [NSRange] = []
        var tokens: [String] = []
        var seen = Set<String>()

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                continue
            }
            for match in regex.matches(in: text, range: fullRange) {
                let range = match.range
                let overlaps = occupiedRanges.contains { NSIntersectionRange($0, range).length > 0 }
                if overlaps { continue }
                occupiedRanges.append(range)
                let token = nsText.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !token.isEmpty, !seen.contains(token) else { continue }
                seen.insert(token)
                tokens.append(token)
            }
        }
        return tokens
    }

    private static func normalizeForFactMatch(_ input: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in input.lowercased().unicodeScalars {
            // Convert full-width ASCII digits/punctuation (０-９, ．, ：, ％) to half-width
            if (0xFF10...0xFF19).contains(scalar.value),
               let half = UnicodeScalar(scalar.value - 0xFEE0) {
                scalars.append(half)
            } else if scalar.value == 0xFF0E {
                scalars.append(".")
            } else if scalar.value == 0xFF1A {
                scalars.append(":")
            } else if scalar.value == 0xFF05 {
                scalars.append("%")
            } else {
                scalars.append(scalar)
            }
        }
        return String(scalars)
    }

    // MARK: - Demo Simulation (When Real AI Is Disabled)

    /// High-fidelity deterministic demo translation across all 5 cultural registers when `--demo`
    /// is active without a configured AI backend.
    public static func demoTranslate(
        subject: String,
        body: String,
        target: TranslationTargetLanguage,
        register: ComposeCulturalRegister
    ) -> (subject: String?, body: String) {
        let trimmedSubj = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let preserved = extractFactualTokens(from: "\(trimmedSubj)\n\(trimmedBody)")
        let factClause = preserved.isEmpty ? "" : " (\(preserved.joined(separator: ", ")))"

        let demoSubject: String? = trimmedSubj.isEmpty ? nil : demoSubjectLine(
            original: trimmedSubj,
            target: target,
            register: register
        )
        let demoBody = demoBodyText(
            original: trimmedBody,
            factClause: factClause,
            target: target,
            register: register
        )
        return (demoSubject, demoBody)
    }

    /// Deterministic demo back-translation showing the nuance of the chosen cultural register.
    public static func demoBackTranslate(
        translatedSubject: String?,
        translatedBody: String,
        originalSubject: String,
        originalBody: String,
        backTarget: TranslationTargetLanguage,
        register: ComposeCulturalRegister
    ) -> (subject: String?, body: String) {
        let preserved = extractFactualTokens(from: "\(originalSubject)\n\(originalBody)")
        let factSuffix = preserved.isEmpty ? "" : "\n\n[\(preserved.joined(separator: " · "))]"
        let hasSubj = !(translatedSubject?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

        if backTarget == .zhHans {
            let subj: String? = hasSubj ? "关于项目排期与交付节点的确认" : nil
            let body: String = switch register {
            case .formal:
                "尊敬的合作伙伴，您好：\n\n感谢您近期的跟进。关于本次合作的交付时间表与预算安排，我方已完成内部复核，现将最新确认事项同步如下，敬请审阅并确认。\(factSuffix)\n\n顺颂商祺"
            case .warm:
                "您好！\n\n非常感谢您的消息。这边已经核对完排期和相关细节，整理好后发您参考——如有任何需要微调的地方，随时和我说。\(factSuffix)\n\n祝一切顺利！"
            case .diplomatic:
                "您好，感谢您一直以来的支持与耐心。\n\n考虑到双方当前的资源与测试安排，如果我们能将相关节点略作微调，将更有助于保障最终交付质量。不知您这边是否方便？\(factSuffix)\n\n感谢理解，期待您的想法。"
            case .concise:
                "您好：\n\n已确认排期与交付要点：请按既定时间节点推进，如有变更请提前告知。\(factSuffix)\n\n谢谢。"
            case .localEtiquette:
                "承蒙关照，谨致诚挚问候。\n\n关于贵方垂询之事项，经敝司审慎确认，现谨将具体方案及日程奉上，恳请拨冗惠予指正。\(factSuffix)\n\n谨上"
            }
            return (subj, body)
        }

        let subj: String? = hasSubj ? "Confirmation on Delivery Timeline & Next Steps" : nil
        let body: String = switch register {
        case .formal:
            "Dear Partner,\n\nThank you for your follow-up. We have completed our internal review regarding the delivery schedule and terms, and would like to share our formal confirmation below.\(factSuffix)\n\nBest regards,"
        case .warm:
            "Hi there,\n\nThanks so much for reaching out! I've reviewed the timeline and details on our end—everything looks good to move forward, and let me know if you'd like to adjust anything.\(factSuffix)\n\nWarmly,"
        case .diplomatic:
            "Hello,\n\nThank you for your patience and collaboration. To ensure we deliver at the highest quality, would it be workable on your side to give the schedule a bit more breathing room?\(factSuffix)\n\nAppreciate your understanding,"
        case .concise:
            "Hi,\n\nConfirmed on our end: let's proceed with the agreed timeline and key milestones below. Flag any blockers early.\(factSuffix)\n\nThanks,"
        case .localEtiquette:
            "Dear Esteemed Colleague,\n\nWith respectful greetings, thank you kindly for your correspondence. Following careful review, we respectfully submit the confirmed details for your consideration.\(factSuffix)\n\nRespectfully yours,"
        }
        return (subj, body)
    }

    private static func demoSubjectLine(
        original: String,
        target: TranslationTargetLanguage,
        register: ComposeCulturalRegister
    ) -> String {
        switch target {
        case .en:
            return switch register {
            case .formal: "Formal Confirmation: Project Schedule & Next Steps"
            case .warm: "Quick Follow-up: Schedule & Next Steps"
            case .diplomatic: "Checking In on Our Timeline & Alignment"
            case .concise: "Action Needed: Confirmed Timeline"
            case .localEtiquette: "With Compliments: Confirmed Delivery Schedule"
            }
        case .ja:
            return switch register {
            case .formal: "【ご確認】プロジェクト日程および今後の進め方について"
            case .warm: "スケジュールのご確認とご相談"
            case .diplomatic: "今後のスケジュール調整に関するご相談"
            case .concise: "日程確定のご連絡"
            case .localEtiquette: "貴社プロジェクト日程のご確認のお願い"
            }
        case .de:
            return switch register {
            case .formal: "Verbindliche Bestätigung: Projektzeitplan & nächste Schritte"
            case .warm: "Kurzes Update zum Zeitplan & weiteren Vorgehen"
            case .diplomatic: "Abstimmung zur Terminplanung"
            case .concise: "Bestätigung: Projektmeilensteine"
            case .localEtiquette: "Sehr geehrte Damen und Herren – Abstimmung zum Zeitplan"
            }
        case .fr:
            return switch register {
            case .formal: "Confirmation officielle : Calendrier et prochaines étapes"
            case .warm: "Point rapide sur le calendrier et la suite"
            case .diplomatic: "Échange concernant l'ajustement du calendrier"
            case .concise: "Validation du calendrier"
            case .localEtiquette: "Suite à notre échange : Confirmation du calendrier"
            }
        case .ko:
            return "프로젝트 일정 및 진행 사항 확인 요청"
        case .es:
            return "Confirmación sobre el calendario y próximos pasos"
        case .zhHans:
            return switch register {
            case .formal: "关于项目排期与后续安排的正式确认"
            case .warm: "同步一下最新排期与进度"
            case .diplomatic: "关于微调部分节点时间的沟通"
            case .concise: "项目节点确认"
            case .localEtiquette: "敬呈：关于贵司项目日程之确认"
            }
        }
    }

    private static func demoBodyText(
        original: String,
        factClause: String,
        target: TranslationTargetLanguage,
        register: ComposeCulturalRegister
    ) -> String {
        switch target {
        case .en:
            return switch register {
            case .formal:
                "Dear Colleague,\n\nThank you for your recent correspondence. Following our internal review, we are pleased to confirm the proposed schedule and deliverables.\(factClause)\n\nPlease let us know if you require any additional documentation.\n\nBest regards,"
            case .warm:
                "Hi,\n\nThanks so much for following up! Everything looks great on our end, and we're ready to move ahead on the timeline.\(factClause)\n\nFeel free to ping me if anything needs tweaking!\n\nWarm regards,"
            case .diplomatic:
                "Hello,\n\nThank you for your continued partnership and patience. To ensure thorough quality assurance across teams, we wanted to gently check whether a slight buffer on the upcoming milestone would work on your side.\(factClause)\n\nWe truly appreciate your flexibility.\n\nKind regards,"
            case .concise:
                "Hi,\n\nConfirmed on our end — proceeding with the agreed milestones.\(factClause)\n\nLet me know if there are any blockers.\n\nThanks,"
            case .localEtiquette:
                "Dear Esteemed Partner,\n\nI trust this message finds you well. With appreciation for your guidance, we kindly confirm the finalized schedule and key details.\(factClause)\n\nYours sincerely,"
            }
        case .ja:
            return switch register {
            case .formal, .localEtiquette:
                "いつも大変お世話になっております。\n\n先ほどご連絡いただきました件につきまして、社内で確認いたしました結果、ご提示のスケジュールにて進行させていただきたく存じます。\(factClause)\n\n何卒よろしくお願い申し上げます。"
            case .warm:
                "ご連絡ありがとうございます。\n\nこちらでも日程を確認いたしました。ご提案いただいた内容で進められそうです。\(factClause)\n\n引き続きよろしくお願いいたします。"
            case .diplomatic:
                "お忙しいところ恐れ入ります。\n\n品質確保のため、一部日程につきまして少し余裕を持たせる調整をご検討いただけますと幸いでございます。\(factClause)\n\nご多忙の折恐縮ですが、何卒ご検討のほどお願い申し上げます。"
            case .concise:
                "お世話になっております。\n\nご提案の日程にて確定いたします。\(factClause)\n\n変更がございましたらお知らせください。よろしくお願いいたします。"
            }
        case .de:
            return "Sehr geehrte Damen und Herren,\n\nvielen Dank für Ihre Nachricht. Gerne bestätigen wir Ihnen den abgestimmten Zeitplan sowie die nächsten Schritte.\(factClause)\n\nMit freundlichen Grüßen"
        case .fr:
            return "Madame, Monsieur,\n\nJe vous remercie pour votre message. Nous avons le plaisir de vous confirmer le calendrier convenu ainsi que les prochaines étapes.\(factClause)\n\nBien cordialement,"
        case .ko:
            return "안녕하세요.\n\n전달해 주신 일정 및 세부 사항을 내부적으로 확인 완료하였습니다.\(factClause)\n\n추가 문의 사항이 있으시면 언제든 말씀해 주세요. 감사합니다."
        case .es:
            return "Estimado/a colega:\n\nMuchas gracias por su mensaje. Confirmamos por nuestra parte el calendario propuesto y los próximos pasos.\(factClause)\n\nAtentamente,"
        case .zhHans:
            return switch register {
            case .formal:
                "您好：\n\n感谢您的跟进。经内部确认，我们认可并按既定时间表推进后续交付事项。\(factClause)\n\n如有其他需要补充的资料，请随时告知。\n\n顺颂商祺"
            case .warm:
                "您好！\n\n非常感谢您的消息，这边已经核对完排期细节，可以按计划顺利推进。\(factClause)\n\n有任何需要调整的地方随时联系我！"
            case .diplomatic:
                "您好，感谢您的耐心与支持。\n\n为了确保最终交付质量，不知是否方便将部分节点适当微调？\(factClause)\n\n非常感谢您的理解与配合。"
            case .concise:
                "您好：\n\n排期与关键事项已确认，按计划推进。\(factClause)\n\n有变动请随时同步。"
            case .localEtiquette:
                "敬启者：\n\n承蒙关照，谨此奉复。关于贵方所提排期与细节，经审慎核对，敬请按如下节点推进。\(factClause)\n\n专此奉复，顺颂台绥。"
            }
        }
    }
}
