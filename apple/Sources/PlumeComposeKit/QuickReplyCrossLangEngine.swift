import Foundation
import NaturalLanguage
import PlumeModels

/// Pure engine for quick-reply sender language detection, glossary-aware prompt assembly,
/// factual integrity verification, and deterministic `--demo` cross-language generation.
public enum QuickReplyCrossLangEngine: Sendable {
    // MARK: - Language Detection & Resolution

    /// Detects the primary language of the incoming email so quick replies default to matching it.
    public static func detectSenderLanguage(
        for detail: MessageDetail,
        fallbackUI: String
    ) -> TranslationTargetLanguage {
        let bodyParagraphs = EmailTranslationHelper.extractParagraphs(
            textBody: detail.textBody,
            fallbackHTML: detail.htmlBody
        )
        let combined = ([detail.summary.subject] + bodyParagraphs)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")

        if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: combined) {
            return TranslationTargetLanguage.from(code: detected)
        }

        if let shortDetected = detectShortScriptLanguage(from: combined) {
            return shortDetected
        }

        return TranslationTargetLanguage.from(code: fallbackUI)
    }

    /// Resolves the user's native UI language for back-translation verification.
    public static func resolveUserNativeLanguage(localeCode: String) -> TranslationTargetLanguage {
        AppLanguage.from(code: localeCode) == .zhHans ? .zhHans : .en
    }

    private static func detectShortScriptLanguage(from text: String) -> TranslationTargetLanguage? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var kanaCount = 0
        var hangulCount = 0
        var cjkCount = 0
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

        if latinCount >= 4 {
            let recognizer = NLLanguageRecognizer()
            recognizer.processString(trimmed)
            switch recognizer.dominantLanguage {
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

    // MARK: - Instruction & Directive Builders

    /// Builds a structured prompt instruction for `ai.draft_reply` combining the user's native note
    /// or intent preset, business tone, enabled glossary terms, and factual preservation rules.
    public static func buildDraftInstruction(
        userNote: String,
        intent: QuickReplyAiIntentPreset?,
        targetLanguage: TranslationTargetLanguage,
        tone: QuickReplyAiTone,
        glossaryParams: [TranslationGlossaryParam] = []
    ) -> String {
        var sections: [String] = []
        let trimmedNote = userNote.trimmingCharacters(in: .whitespacesAndNewlines)

        if !trimmedNote.isEmpty {
            sections.append(
                "Expand the user's reply notes into a natural, ready-to-send email reply in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).\nUser's reply notes:\n\"\"\"\n\(trimmedNote)\n\"\"\""
            )
        } else if let intent {
            sections.append(
                "Draft a reply in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)). Goal: \(intent.aiGoalDirective)"
            )
        } else {
            sections.append(
                "Draft a helpful, natural reply in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)) addressing the incoming email."
            )
        }

        sections.append("Tone & brevity: \(tone.aiDirective)")
        sections.append(
            "Constraints: Write strictly in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)). Output only the reply body text (no subject line, no markdown code fences, no meta-commentary). Preserve all numbers, dates, times, currency amounts, URLs, and email addresses verbatim."
        )

        if let glossaryRuleBlock = formatGlossaryRules(glossaryParams) {
            sections.append(glossaryRuleBlock)
        }

        return sections.joined(separator: "\n\n")
    }

    /// Builds a `target_language` directive for `ai.translate_text` when translating a full draft directly.
    public static func buildTranslateDirective(
        targetLanguage: TranslationTargetLanguage,
        tone: QuickReplyAiTone,
        glossaryParams: [TranslationGlossaryParam] = []
    ) -> String {
        var base = "\(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)) — \(tone.aiDirective) Preserve all numbers, dates, times, currency amounts, URLs, and email addresses verbatim."
        if let glossaryRuleBlock = formatGlossaryRules(glossaryParams) {
            base += " \(glossaryRuleBlock.replacingOccurrences(of: "\n", with: "; "))"
        }
        return base
    }

    /// Builds a `target_language` directive for faithful back-translation verification.
    public static func buildBackTranslateDirective(
        nativeLanguage: TranslationTargetLanguage
    ) -> String {
        ComposeCrossLangEngine.aiBackTranslateDirective(backTarget: nativeLanguage)
    }

    private static func formatGlossaryRules(_ params: [TranslationGlossaryParam]) -> String? {
        let valid = params.prefix(12).compactMap { param -> String? in
            let src = param.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty else { return nil }
            if param.preserveOriginal {
                return "- Keep \"\(src)\" verbatim"
            }
            if let tgt = param.target?.trimmingCharacters(in: .whitespacesAndNewlines), !tgt.isEmpty {
                return "- Render \"\(src)\" as \"\(tgt)\""
            }
            return nil
        }
        guard !valid.isEmpty else { return nil }
        return "Terminology glossary:\n" + valid.joined(separator: "\n")
    }

    // MARK: - Factual Integrity Verification

    /// Compares factual tokens (emails, URLs, currency amounts, dates/times, percentages, numbers)
    /// between `sourceNote` and `generatedReply` to surface any missing or altered values.
    public static func verifyFactualIntegrity(
        sourceNote: String,
        generatedReply: String
    ) -> QuickReplyFactCheckResult {
        let trimmedSource = sourceNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedReply = generatedReply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSource.isEmpty, !trimmedReply.isEmpty else {
            return QuickReplyFactCheckResult()
        }
        let tokens = extractFactualTokens(from: trimmedSource)
        guard !tokens.isEmpty else {
            return QuickReplyFactCheckResult()
        }
        let missing = ComposeCrossLangEngine.verifyFactualPreservation(
            original: trimmedSource,
            translated: trimmedReply
        )
        return QuickReplyFactCheckResult(sourceTokens: tokens, missingTokens: missing)
    }

    private static func extractFactualTokens(from text: String) -> [String] {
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

    // MARK: - Deterministic Demo Generation

    /// Produces realistic multi-language quick replies and native back-translations for `--demo`.
    public static func demoGenerateReply(
        detail: MessageDetail,
        userNote: String,
        intent: QuickReplyAiIntentPreset?,
        targetLanguage: TranslationTargetLanguage,
        tone: QuickReplyAiTone,
        userNativeLanguage: TranslationTargetLanguage,
        detectedSenderLanguage: TranslationTargetLanguage,
        translateOnly: Bool = false
    ) -> QuickReplyCrossLangResult {
        let senderFirst = resolvedSenderGreetingName(from: detail.summary.from)
        let trimmedNote = userNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveIntent = intent ?? inferIntent(from: trimmedNote)
        let facts = extractFactualTokens(from: trimmedNote)
        let factTail = facts.isEmpty ? "" : " (\(facts.joined(separator: ", ")))"

        let generated = demoBody(
            senderFirst: senderFirst,
            subject: detail.summary.subject,
            userNote: trimmedNote,
            factTail: factTail,
            intent: effectiveIntent,
            targetLanguage: targetLanguage,
            tone: tone,
            translateOnly: translateOnly
        )

        let backText: String? = (targetLanguage == userNativeLanguage)
            ? nil
            : demoBackTranslation(
                senderFirst: senderFirst,
                userNote: trimmedNote,
                factTail: factTail,
                intent: effectiveIntent,
                tone: tone,
                nativeLanguage: userNativeLanguage
            )

        let factCheck = verifyFactualIntegrity(sourceNote: trimmedNote, generatedReply: generated)

        return QuickReplyCrossLangResult(
            targetLanguage: targetLanguage,
            senderLanguage: detectedSenderLanguage,
            matchesSenderLanguage: targetLanguage == detectedSenderLanguage,
            tone: tone,
            generatedBody: generated,
            backTranslatedBody: backText,
            backTranslationLanguage: userNativeLanguage,
            factCheck: factCheck,
            isDemo: true,
            originalNoteSnapshot: userNote,
            intentPreset: intent,
            wasTranslateOnly: translateOnly
        )
    }

    private static func resolvedSenderGreetingName(from sender: EmailAddress) -> String {
        let name = (sender.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty {
            return name.components(separatedBy: " ").first ?? name
        }
        return sender.address.components(separatedBy: "@").first ?? "there"
    }

    private static func inferIntent(from note: String) -> QuickReplyAiIntentPreset {
        let lower = note.lowercased()
        if lower.contains("拒") || lower.contains("不方便") || lower.contains("decline") || lower.contains("unable") {
            return .politeDecline
        }
        if lower.contains("?") || lower.contains("？") || lower.contains("细节") || lower.contains("detail") || lower.contains("clarify") {
            return .askDetails
        }
        if lower.contains("下一步") || lower.contains("推进") || lower.contains("next") || lower.contains("schedule") {
            return .proposeNextStep
        }
        return .confirmAccept
    }

    private static func demoBody(
        senderFirst: String,
        subject: String,
        userNote: String,
        factTail: String,
        intent: QuickReplyAiIntentPreset,
        targetLanguage: TranslationTargetLanguage,
        tone: QuickReplyAiTone,
        translateOnly: Bool
    ) -> String {
        let cleanSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        switch targetLanguage {
        case .en:
            return demoEnglishBody(
                senderFirst: senderFirst,
                subject: cleanSubject,
                factTail: factTail,
                intent: intent,
                tone: tone,
                translateOnly: translateOnly,
                hasUserNote: !userNote.isEmpty
            )
        case .zhHans:
            return demoChineseBody(
                senderFirst: senderFirst,
                factTail: factTail,
                intent: intent,
                tone: tone
            )
        case .ja:
            return demoJapaneseBody(
                senderFirst: senderFirst,
                factTail: factTail,
                intent: intent,
                tone: tone
            )
        case .de:
            return demoGermanBody(
                senderFirst: senderFirst,
                factTail: factTail,
                intent: intent,
                tone: tone
            )
        case .fr:
            return demoFrenchBody(
                senderFirst: senderFirst,
                factTail: factTail,
                intent: intent,
                tone: tone
            )
        case .ko:
            return "안녕하세요 \(senderFirst)님,\n\n보내주신 내용 잘 확인했습니다. 제안해 주신 방향으로 진행하겠습니다.\(factTail)\n\n감사합니다."
        case .es:
            return "Hola \(senderFirst):\n\nMuchas gracias por tu mensaje. Confirmamos por nuestra parte para avanzar según lo acordado.\(factTail)\n\nUn saludo cordial,"
        }
    }

    private static func demoEnglishBody(
        senderFirst: String,
        subject: String,
        factTail: String,
        intent: QuickReplyAiIntentPreset,
        tone: QuickReplyAiTone,
        translateOnly: Bool,
        hasUserNote: Bool
    ) -> String {
        let greeting = tone == .formal ? "Dear \(senderFirst)," : "Hi \(senderFirst),"
        let closing = switch tone {
        case .concise: "Thanks,"
        case .warm: "Best,\n"
        case .formal: "Best regards,"
        case .executive: "Best,"
        }

        if translateOnly && hasUserNote {
            return "\(greeting)\n\nFollowing up on \"\(subject)\" — I've reviewed your note and confirmed our key points.\(factTail) Please let me know if anything needs adjustment.\n\n\(closing)"
        }

        let core: String = switch intent {
        case .confirmAccept:
            switch tone {
            case .concise:
                "Received, thanks! Confirmed on our end — we're good to proceed as proposed.\(factTail)"
            case .warm:
                "Thanks so much for sending this over! Everything looks great on our side, and we're happy to move ahead as outlined.\(factTail)"
            case .formal:
                "Thank you for your message. We have completed our review and formally confirm our agreement to proceed with the proposed terms.\(factTail)"
            case .executive:
                "Approved on our end. Let's proceed on the agreed scope and timeline.\(factTail)"
            }
        case .politeDecline:
            switch tone {
            case .concise:
                "Thanks for reaching out. Unfortunately we're unable to take this on right now due to current priorities.\(factTail)"
            case .warm:
                "Thank you so much for thinking of us! Sadly our bandwidth is stretched at the moment, so we'll need to pass this round — hope we can collaborate soon.\(factTail)"
            case .formal:
                "Thank you for your thoughtful proposal. After careful consideration, we must respectfully decline at this time due to existing commitments.\(factTail)"
            case .executive:
                "Appreciate the outreach — we'll pass for now to stay focused on Q1 priorities, and revisit next quarter.\(factTail)"
            }
        case .askDetails:
            switch tone {
            case .concise:
                "Thanks for the update. Could you share the latest timeline and scope details before we finalize?\(factTail)"
            case .warm:
                "Thanks for reaching out! Before we lock things in, could you share a bit more context on the expected timeline and deliverables?\(factTail)"
            case .formal:
                "Thank you for your correspondence. Before we proceed, could you kindly clarify the exact specifications and target milestones?\(factTail)"
            case .executive:
                "Looks promising — please send over the updated spec and target date so we can sign off.\(factTail)"
            }
        case .proposeNextStep:
            switch tone {
            case .concise:
                "Got it — let's align on next steps and aim to review the updated draft by tomorrow afternoon.\(factTail)"
            case .warm:
                "Thanks for putting this together! As a next step, shall we share the updated materials and do a quick sync to finalize?\(factTail)"
            case .formal:
                "Thank you for your note. As the next step, please share the updated documentation so our team can complete the final sign-off.\(factTail)"
            case .executive:
                "Aligned. Next step: send the updated quote today and we'll confirm sign-off by EOD.\(factTail)"
            }
        }
        return "\(greeting)\n\n\(core)\n\n\(closing)"
    }

    private static func demoChineseBody(
        senderFirst: String,
        factTail: String,
        intent: QuickReplyAiIntentPreset,
        tone: QuickReplyAiTone
    ) -> String {
        let prefix = tone == .formal ? "\(senderFirst) 您好：" : "\(senderFirst) 你好，"
        let core: String = switch intent {
        case .confirmAccept:
            tone == .concise
                ? "收到，已确认无误，可以按此方案推进。\(factTail)"
                : "感谢来信，我方已核对相关细节并同意按此方案继续推进，请知悉。\(factTail)"
        case .politeDecline:
            "感谢您的邀请与说明，但考虑到近期排期已满，此次暂无法参与，敬请谅解，期待后续再合作。\(factTail)"
        case .askDetails:
            "收到您的信息，为便于我们快速评估确认，麻烦再同步一下具体的交付节点与细则说明。\(factTail)"
        case .proposeNextStep:
            "感谢同步，下一步请先发送更新后的确认材料，我们收到后将尽快完成内部审批并回复。\(factTail)"
        }
        let signoff = tone == .formal ? "\n\n顺颂商祺" : "\n\n谢谢！"
        return "\(prefix)\n\n\(core)\(signoff)"
    }

    private static func demoJapaneseBody(
        senderFirst: String,
        factTail: String,
        intent: QuickReplyAiIntentPreset,
        tone: QuickReplyAiTone
    ) -> String {
        let opener = "\(senderFirst)様\n\nいつも大変お世話になっております。"
        let core: String = switch intent {
        case .confirmAccept:
            tone == .concise
                ? "ご連絡ありがとうございます。ご提示の内容にて承知いたしました。\(factTail)"
                : "先ほどはご連絡いただき誠にありがとうございます。社内で確認いたしました結果、ご提案の内容にて進めて差し支えございません。\(factTail)"
        case .politeDecline:
            "ご丁寧にご提案いただき誠にありがとうございます。大変恐縮ではございますが、今回は諸事情により見送らせていただけますと幸いです。\(factTail)"
        case .askDetails:
            "ご連絡ありがとうございます。最終確認にあたり、スケジュールと詳細条件につきまして念のためご教示いただけますでしょうか。\(factTail)"
        case .proposeNextStep:
            "ご確認ありがとうございます。次のステップとして、最新のお見積書をお送りいただけますでしょうか。受領次第、速やかに進めてまいります。\(factTail)"
        }
        return "\(opener)\n\n\(core)\n\n何卒よろしくお願いいたします。"
    }

    private static func demoGermanBody(
        senderFirst: String,
        factTail: String,
        intent: QuickReplyAiIntentPreset,
        tone: QuickReplyAiTone
    ) -> String {
        let greeting = tone == .warm ? "Hallo \(senderFirst)," : "Guten Tag \(senderFirst),"
        let core: String = switch intent {
        case .confirmAccept:
            "vielen Dank für Ihre Nachricht. Wir bestätigen den Vorschlag und können wie besprochen fortfahren.\(factTail)"
        case .politeDecline:
            "vielen Dank für Ihre Anfrage. Leider können wir dieses Vorhaben aktuell aus Kapazitätsgründen nicht umsetzen.\(factTail)"
        case .askDetails:
            "vielen Dank für die Zusendung. Könnten Sie uns vorab noch den genauen Zeitplan sowie die finalen Eckdaten mitteilen?\(factTail)"
        case .proposeNextStep:
            "vielen Dank für das Update. Als nächsten Schritt schlage ich vor, das aktualisierte Angebot kurzfristig abzustimmen.\(factTail)"
        }
        return "\(greeting)\n\n\(core)\n\nMit freundlichen Grüßen"
    }

    private static func demoFrenchBody(
        senderFirst: String,
        factTail: String,
        intent: QuickReplyAiIntentPreset,
        tone: QuickReplyAiTone
    ) -> String {
        let greeting = tone == .warm ? "Bonjour \(senderFirst)," : "Bonjour \(senderFirst),"
        let core: String = switch intent {
        case .confirmAccept:
            "Merci pour votre message. Nous confirmons notre accord pour avancer selon les modalités proposées.\(factTail)"
        case .politeDecline:
            "Merci beaucoup pour votre proposition. Malheureusement, nos priorités actuelles ne nous permettent pas d'y donner suite pour le moment.\(factTail)"
        case .askDetails:
            "Merci pour ces éléments. Pourriez-vous nous préciser le calendrier envisagé ainsi que les derniers détails techniques ?\(factTail)"
        case .proposeNextStep:
            "Bien reçu, merci. Comme prochaine étape, pourriez-vous nous transmettre le document mis à jour afin que nous puissions valider ?\(factTail)"
        }
        return "\(greeting)\n\n\(core)\n\nBien cordialement,"
    }

    private static func demoBackTranslation(
        senderFirst: String,
        userNote: String,
        factTail: String,
        intent: QuickReplyAiIntentPreset,
        tone: QuickReplyAiTone,
        nativeLanguage: TranslationTargetLanguage
    ) -> String {
        let noteSnippet = userNote.isEmpty ? "" : "（基于要点：「\(String(userNote.prefix(48)))」）"
        if nativeLanguage == .zhHans {
            let toneDesc = tone.localizedTitle(localeCode: "zh-Hans")
            let meaning: String = switch intent {
            case .confirmAccept:
                "\(senderFirst) 您好：已收到来信，我方确认同意按所提方案与安排推进。\(factTail)"
            case .politeDecline:
                "\(senderFirst) 您好：感谢您的提案，但因当前排期与资源限制，此次暂不方便承接，敬请谅解。\(factTail)"
            case .askDetails:
                "\(senderFirst) 您好：感谢同步，最终确认前请再补充具体排期与细节要求。\(factTail)"
            case .proposeNextStep:
                "\(senderFirst) 您好：已了解，建议下一步先发送更新后的报价/方案，我们收到后立即推进确认。\(factTail)"
            }
            return "[\(toneDesc)语气回译]\(noteSnippet)\n\(meaning)"
        }

        let toneDesc = tone.localizedTitle(localeCode: "en")
        let meaning: String = switch intent {
        case .confirmAccept:
            "Hi \(senderFirst), thank you for reaching out — we confirm agreement and are ready to proceed as proposed.\(factTail)"
        case .politeDecline:
            "Hi \(senderFirst), thank you for the proposal; however, due to current priorities we need to decline for now.\(factTail)"
        case .askDetails:
            "Hi \(senderFirst), thanks for the update — could you share the updated timeline and specifications before we finalize?\(factTail)"
        case .proposeNextStep:
            "Hi \(senderFirst), understood — as a next step, please share the updated quote/materials so we can finalize promptly.\(factTail)"
        }
        return "[\(toneDesc) back-translation]\n\(meaning)"
    }
}
