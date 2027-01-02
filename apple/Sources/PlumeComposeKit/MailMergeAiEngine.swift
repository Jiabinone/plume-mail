import CryptoKit
import Foundation
import PlumeModels

/// Pure Swift engine for recipient language detection, deterministic `{{placeholder}}` auditing,
/// Responses API prompt/parse helpers, SQLite cache keying, localized batch rendering,
/// and deterministic `--demo` multilingual datasets & variants.
public enum MailMergeAiEngine: Sendable {
    private static let languageColumnHeaders: Set<String> = [
        "language", "lang", "locale", "preferred_language", "语言",
    ]

    // MARK: - Language Detection Cascade

    public static func detectSourceLanguage(
        subject: String,
        body: String,
        uiLocaleCode: String
    ) -> MailMergeAiLanguage {
        let sample = "\(subject)\n\(body)".trimmingCharacters(in: .whitespacesAndNewlines)
        if !sample.isEmpty,
           let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: sample) {
            return MailMergeAiLanguage.fromDetectedIdentifier(detected)
        }
        return MailMergeAiLanguage.uiTargetLanguage(localeCode: uiLocaleCode)
    }

    public static func resolveRecipientLanguage(
        recipient: MailMergeRecipient,
        override: MailMergeAiLanguage?,
        fallbackLanguage: MailMergeAiLanguage
    ) -> MailMergeAiLanguage {
        if let override {
            return override
        }

        for (rawHeader, rawValue) in recipient.fields {
            let normHeader = rawHeader.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if languageColumnHeaders.contains(normHeader) {
                if let parsed = MailMergeAiLanguage.parse(rawValue) {
                    return parsed
                }
            }
        }

        let nameSample = [
            recipient.displayName ?? "",
            recipient.fields["name"] ?? "",
            recipient.fields["first_name"] ?? "",
        ].joined(separator: " ")

        if containsKana(in: nameSample) {
            return .ja
        }
        if containsHangul(in: nameSample) {
            return .ko
        }

        if let tldLang = languageFromEmailTLD(recipient.email) {
            return tldLang
        }

        if containsHanzi(in: nameSample) {
            return .zhHans
        }

        return fallbackLanguage
    }

    public static func buildBatchPlan(
        recipients: [MailMergeRecipient],
        overrides: [String: MailMergeAiLanguage],
        sourceLanguage: MailMergeAiLanguage
    ) -> MailMergeAiBatchPlan {
        var resolved: [String: MailMergeAiLanguage] = [:]
        var counts: [MailMergeAiLanguage: Int] = [:]

        for recipient in recipients {
            let lang = resolveRecipientLanguage(
                recipient: recipient,
                override: overrides[recipient.id],
                fallbackLanguage: sourceLanguage
            )
            resolved[recipient.id] = lang
            counts[lang, default: 0] += 1
        }

        let targets = MailMergeAiLanguage.allCases.filter { lang in
            lang != sourceLanguage && (counts[lang] ?? 0) > 0
        }

        return MailMergeAiBatchPlan(
            sourceLanguage: sourceLanguage,
            recipientLanguages: resolved,
            languageCounts: counts,
            targetLanguages: targets
        )
    }

    // MARK: - Placeholder Integrity Audit

    public static func auditPlaceholders(
        sourceSubject: String,
        sourceBody: String,
        localizedSubject: String,
        localizedBody: String
    ) -> MailMergePlaceholderAudit {
        let expected = MailMergeEngine.extractPlaceholders(from: "\(sourceSubject)\n\(sourceBody)")
        let localized = MailMergeEngine.extractPlaceholders(from: "\(localizedSubject)\n\(localizedBody)")

        let expectedLower = Set(expected.map { $0.lowercased() })
        let localizedLower = Set(localized.map { $0.lowercased() })

        let missing = expected.filter { !localizedLower.contains($0.lowercased()) }
        let unexpected = localized.filter { !expectedLower.contains($0.lowercased()) }

        return MailMergePlaceholderAudit(
            expectedKeys: expected,
            missingKeys: missing,
            unexpectedKeys: unexpected
        )
    }

    // MARK: - Cache Key & Persistence Encoding

    public static func cacheKey(
        subject: String,
        body: String,
        language: MailMergeAiLanguage,
        tone: MailMergeAiTone,
        glossaryFingerprint: String
    ) -> String {
        let digest = SHA256.hash(data: Data("\(subject)\u{0000}\(body)".utf8))
        let hex = digest.prefix(8).map { String(format: "%02x", $0) }.joined()
        return "mailmerge_ai:\(hex):\(language.rawValue):\(tone.rawValue):\(glossaryFingerprint)"
    }

    public static func encodeVariant(_ variant: MailMergeLocalizedVariant) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(variant) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeVariant(from json: String) -> MailMergeLocalizedVariant? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(MailMergeLocalizedVariant.self, from: data)
    }

    // MARK: - Prompt Building, Sentinel Masking & Resilient Parsing

    public static func buildLocalizationPrompt(
        subject: String,
        body: String,
        targetLanguage: MailMergeAiLanguage,
        tone: MailMergeAiTone,
        glossaryEntries: [TranslationGlossaryEntry],
        expectedPlaceholders: [String]
    ) -> String {
        let placeholderRule: String
        if expectedPlaceholders.isEmpty {
            placeholderRule = "No {{placeholder}} variables exist in this template."
        } else {
            let formatted = expectedPlaceholders.map { "{{\($0)}}" }.joined(separator: ", ")
            placeholderRule = "CRITICAL: Keep every placeholder verbatim, untranslated, and intact with double braces: \(formatted)"
        }

        let glossaryLines = glossaryEntries.prefix(12).compactMap { entry -> String? in
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty else { return nil }
            if entry.effectivePreserveOriginal {
                return "- Keep \"\(src)\" verbatim in original form"
            }
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            return "- Translate \"\(src)\" as \"\(tgt)\""
        }
        let glossarySection = glossaryLines.isEmpty
            ? ""
            : "\nTerminology Glossary:\n" + glossaryLines.joined(separator: "\n")

        return """
        Ignore the reference email thread above. Localize ONLY the mail merge template below into \(targetLanguage.nativeLabel) (\(targetLanguage.rpcLanguageCode)).
        Cultural Tone: \(tone.promptGuidance)
        \(placeholderRule)\(glossarySection)

        Return ONLY valid JSON (no markdown fences, no commentary):
        {"subject":"localized subject","body":"localized body"}

        Source Subject:
        \(subject)

        Source Body:
        \(body)
        """
    }

    public static func parseLocalizationResponse(
        _ raw: String,
        fallbackSubject: String,
        fallbackBody: String
    ) -> (subject: String, body: String) {
        struct Decoded: Decodable {
            let subject: String?
            let body: String?
        }

        let stripped = stripCodeFences(raw)
        let jsonSlice = extractJsonObject(from: stripped)
        if let data = jsonSlice.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(Decoded.self, from: data) {
            let subj = (decoded.subject ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let body = (decoded.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !subj.isEmpty || !body.isEmpty {
                return (
                    subject: subj.isEmpty ? fallbackSubject : subj,
                    body: body.isEmpty ? fallbackBody : body
                )
            }
        }

        let lines = stripped.components(separatedBy: "\n")
        if let first = lines.first?.trimmingCharacters(in: .whitespaces),
           let colonRange = first.range(of: ":") ?? first.range(of: "：") {
            let prefix = String(first[..<colonRange.lowerBound]).trimmingCharacters(in: .whitespaces).lowercased()
            if prefix == "subject" || prefix == "主题" || prefix == "件名" || prefix == "제목" || prefix == "betreff" || prefix == "objet" || prefix == "asunto" {
                let subj = String(first[colonRange.upperBound...]).trimmingCharacters(in: .whitespaces)
                let rest = lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                return (
                    subject: subj.isEmpty ? fallbackSubject : subj,
                    body: rest.isEmpty ? fallbackBody : rest
                )
            }
        }

        let plain = stripped.trimmingCharacters(in: .whitespacesAndNewlines)
        return (
            subject: fallbackSubject,
            body: plain.isEmpty ? fallbackBody : plain
        )
    }

    public static func buildMaskedTranslationInput(
        subject: String,
        body: String
    ) -> (maskedSubject: String, segmentedBody: String, mapping: [(sentinel: String, original: String)]) {
        let keys = MailMergeEngine.extractPlaceholders(from: "\(subject)\n\(body)")
        var mapping: [(sentinel: String, original: String)] = []
        var maskedSubject = subject
        var maskedBody = body

        for (idx, key) in keys.enumerated() {
            let sentinel = "[[PLUME_VAR_\(idx)]]"
            let pattern = "\\{\\{\\s*\(NSRegularExpression.escapedPattern(for: key))(?:\\s*\\|[^{}]*)?\\}\\}"
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let subjRange = NSRange(maskedSubject.startIndex..<maskedSubject.endIndex, in: maskedSubject)
                maskedSubject = regex.stringByReplacingMatches(in: maskedSubject, range: subjRange, withTemplate: sentinel)
                let bodyRange = NSRange(maskedBody.startIndex..<maskedBody.endIndex, in: maskedBody)
                maskedBody = regex.stringByReplacingMatches(in: maskedBody, range: bodyRange, withTemplate: sentinel)
            }
            mapping.append((sentinel: sentinel, original: "{{\(key)}}"))
        }

        return (maskedSubject, "[SEG 0]\n\(maskedSubject)\n\n[SEG 1]\n\(maskedBody)", mapping)
    }

    public static func restoreMaskedTranslationOutput(
        _ result: AiTranslateResult,
        mapping: [(sentinel: String, original: String)],
        fallbackSubject: String
    ) -> (subject: String, body: String) {
        let segments = parseSegments(from: result.translatedBody)
        let seg0 = segments[0]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let subjTrimmed = result.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawSubj = (seg0?.isEmpty == false) ? seg0! : (subjTrimmed.isEmpty ? fallbackSubject : subjTrimmed)
        let rawBody = segments[1] ?? stripAllSegMarkers(result.translatedBody)

        let restoredSubject = restoreSentinels(in: rawSubj, mapping: mapping)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let restoredBody = restoreSentinels(in: rawBody, mapping: mapping)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (restoredSubject, restoredBody)
    }

    // MARK: - Multilingual Batch Renderer

    public static func renderMultilingualBatch(
        batchId: String,
        sourceSubject: String,
        sourceBody: String,
        recipients: [MailMergeRecipient],
        recipientLanguages: [String: MailMergeAiLanguage],
        sourceLanguage: MailMergeAiLanguage,
        variants: [MailMergeAiLanguage: MailMergeLocalizedVariant],
        isMultilingualEnabled: Bool,
        pacing: MailMergePacing,
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [MailMergeRenderedMessage] {
        guard !recipients.isEmpty else { return [] }
        let cleanBatch = sanitizeBatchId(batchId)
        let interval = pacing.intervalSeconds

        return recipients.enumerated().map { idx, recipient in
            let lang = recipientLanguages[recipient.id] ?? sourceLanguage
            let useVariant = isMultilingualEnabled && lang != sourceLanguage
            let chosenVariant = useVariant ? variants[lang] : nil

            let subjTemplate = chosenVariant?.localizedSubject ?? sourceSubject
            let bodyTemplate = chosenVariant?.localizedBody ?? sourceBody

            var mergedFields = recipient.fields
            if mergedFields["email"] == nil {
                mergedFields["email"] = recipient.email
            }
            if mergedFields["name"] == nil, let name = recipient.displayName, !name.isEmpty {
                mergedFields["name"] = name
            }

            let subjResult = MailMergeEngine.renderTemplate(subjTemplate, fields: mergedFields)
            let bodyResult = MailMergeEngine.renderTemplate(bodyTemplate, fields: mergedFields)

            var missingSeen = Set<String>()
            var combinedMissing: [String] = []
            for key in subjResult.missingVariables + bodyResult.missingVariables {
                let norm = key.lowercased()
                if missingSeen.insert(norm).inserted {
                    combinedMissing.append(key)
                }
            }

            let key = "mm-\(cleanBatch)-\(recipient.rowIndex)-\(fnv1a64Hex(recipient.email))"
            let sendAt: Int64? = interval > 0 ? (now + Int64(idx + 1) * interval) : nil

            return MailMergeRenderedMessage(
                recipient: recipient,
                subject: subjResult.rendered,
                textBody: bodyResult.rendered,
                missingVariables: combinedMissing,
                idempotencyKey: key,
                scheduledSendAtTs: sendAt
            )
        }
    }

    // MARK: - Multilingual Demo Dataset & Deterministic --demo Localization

    public static func demoMultilingualCsv(localeCode: String) -> String {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return """
            email,name,company,plan,renewal_date,language
            lin.wei@xinghe-ai.cn,林维,星河智能,企业版,2027-02-15,zh-Hans
            alex.chen@acme-cloud.com,Alex Chen,Acme Cloud,Enterprise,2027-02-15,en
            kenji.sato@mirai-tech.jp,佐藤健二,未来テック,Enterprise,2027-02-15,ja
            lukas.weber@nordstern.de,Lukas Weber,Nordstern GmbH,Enterprise,2027-02-15,de
            """
        }
        return """
        email,name,company,plan,renewal_date,language
        alex.chen@acme-cloud.com,Alex Chen,Acme Cloud,Enterprise,2027-02-15,en
        lin.wei@xinghe-ai.cn,林维,星河智能,Enterprise,2027-02-15,zh-Hans
        kenji.sato@mirai-tech.jp,佐藤健二,未来テック,Enterprise,2027-02-15,ja
        lukas.weber@nordstern.de,Lukas Weber,Nordstern GmbH,Enterprise,2027-02-15,de
        """
    }

    public static func demoMultilingualTemplate(localeCode: String) -> (subject: String, body: String) {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return (
                subject: "{{company}} {{plan}} 年度续约与路线图同步 — {{name}}",
                body: """
                {{name}} 您好，

                感谢 {{company}} 长期选择 Plume Mail {{plan}}。贵司当前服务周期将于 {{renewal_date}} 到期，我们希望提前为您锁定专属续约方案与 Q1 新功能优先体验。

                如果方便，请回复您下周合适的时段，我们将安排 15 分钟一对一沟通。
                """
            )
        }
        return (
            subject: "{{company}} {{plan}} renewal & Q1 roadmap for {{name}}",
            body: """
            Hi {{name}},

            Thank you for partnering with us on Plume Mail {{plan}} at {{company}}. Ahead of your {{renewal_date}} renewal date, I would love to share your tailored renewal options and early access to our Q1 release.

            Please let me know a convenient 15-minute window next week so we can walk through the details together.
            """
        )
    }

    public static func demoLocalize(
        subject: String,
        body: String,
        sourceLanguage: MailMergeAiLanguage,
        targetLanguage: MailMergeAiLanguage,
        tone: MailMergeAiTone,
        uiLocaleCode: String,
        glossaryAppliedCount: Int
    ) -> MailMergeLocalizedVariant {
        let expected = MailMergeEngine.extractPlaceholders(from: "\(subject)\n\(body)")
        let base = demoCopy(for: targetLanguage, tone: tone)

        var localizedSubject = base.subject
        var localizedBody = base.body

        let subjectVars = MailMergeEngine.extractPlaceholders(from: subject)
        let bodyVars = MailMergeEngine.extractPlaceholders(from: body)

        // Ensure every placeholder in the user's current compose draft is preserved verbatim.
        localizedSubject = ensurePlaceholdersPreserved(
            in: localizedSubject,
            required: subjectVars
        )
        localizedBody = ensurePlaceholdersPreserved(
            in: localizedBody,
            required: bodyVars.isEmpty ? expected : bodyVars
        )

        let audit = auditPlaceholders(
            sourceSubject: subject,
            sourceBody: body,
            localizedSubject: localizedSubject,
            localizedBody: localizedBody
        )
        let back = demoBackTranslate(
            localizedSubject: localizedSubject,
            localizedBody: localizedBody,
            targetLanguage: targetLanguage,
            tone: tone,
            uiLocaleCode: uiLocaleCode
        )

        return MailMergeLocalizedVariant(
            language: targetLanguage,
            tone: tone,
            localizedSubject: localizedSubject,
            localizedBody: localizedBody,
            backTranslatedSubject: back.subject,
            backTranslatedBody: back.body,
            placeholderAudit: audit,
            glossaryAppliedCount: glossaryAppliedCount,
            fromCache: false,
            isDemo: true
        )
    }

    public static func demoBackTranslate(
        localizedSubject: String,
        localizedBody: String,
        targetLanguage: MailMergeAiLanguage,
        tone: MailMergeAiTone,
        uiLocaleCode: String
    ) -> (subject: String, body: String) {
        let uiLang = MailMergeAiLanguage.uiTargetLanguage(localeCode: uiLocaleCode)
        let expected = MailMergeEngine.extractPlaceholders(from: "\(localizedSubject)\n\(localizedBody)")
        let toneTag = tone.localizedTitle(localeCode: uiLocaleCode)

        if uiLang == .zhHans {
            let subj = "[\(targetLanguage.shortCode) 回译 · \(toneTag)] "
                + ensurePlaceholdersPreserved(
                    in: "{{company}} {{plan}} 续约沟通与 Q1 路线图同步 — {{name}}",
                    required: MailMergeEngine.extractPlaceholders(from: localizedSubject)
                )
            let bodyText = ensurePlaceholdersPreserved(
                in: """
                {{name}} 您好：

                （以下为 \(targetLanguage.nativeLabel) 文本的语义回译，语气：\(toneTag)）
                感谢 {{company}} 持续信赖 Plume Mail {{plan}}。贵司服务将于 {{renewal_date}} 迎来续约节点，希望为您提前同步专属续约条件与 Q1 新特性安排。

                如您下周有空，欢迎告知合适时间，我们可安排 15 分钟一对一交流。
                """,
                required: expected
            )
            return (subj, bodyText)
        }

        let subj = "[\(targetLanguage.shortCode) Back-Translation · \(toneTag)] "
            + ensurePlaceholdersPreserved(
                in: "{{company}} {{plan}} renewal & Q1 roadmap for {{name}}",
                required: MailMergeEngine.extractPlaceholders(from: localizedSubject)
            )
        let bodyText = ensurePlaceholdersPreserved(
            in: """
            Dear {{name}},

            (Verified meaning from \(targetLanguage.nativeLabel), tone: \(toneTag))
            Thank you for {{company}}'s continued partnership on Plume Mail {{plan}}. Ahead of your {{renewal_date}} renewal date, I would like to share tailored renewal terms and Q1 highlights.

            Please let me know a convenient 15-minute slot next week to review everything together.
            """,
            required: expected
        )
        return (subj, bodyText)
    }

    // MARK: - Private Helpers

    private static func demoCopy(
        for language: MailMergeAiLanguage,
        tone: MailMergeAiTone
    ) -> (subject: String, body: String) {
        switch language {
        case .en:
            switch tone {
            case .concise:
                return (
                    subject: "{{company}} {{plan}} renewal ({{renewal_date}}) — {{name}}",
                    body: "Hi {{name}},\n\nYour {{company}} {{plan}} term renews on {{renewal_date}}. Let's sync for 15 mins next week to confirm renewal terms and Q1 priorities.\n\nBest,"
                )
            case .executive:
                return (
                    subject: "Executive alignment: {{company}} {{plan}} renewal & Q1 roadmap",
                    body: "Hi {{name}},\n\nThank you for leading {{company}}'s rollout of Plume Mail {{plan}}. Ahead of {{renewal_date}}, I have prepared an executive renewal brief covering Q1 priorities.\n\nShall we schedule 15 minutes next week?"
                )
            case .formal:
                return (
                    subject: "Renewal Notice & Q1 Briefing for {{company}} ({{plan}})",
                    body: "Dear {{name}},\n\nWe appreciate {{company}}'s partnership with Plume Mail {{plan}}. Prior to your renewal date of {{renewal_date}}, we would be pleased to review your agreement and upcoming Q1 capabilities.\n\nKindly share your availability for a brief call next week."
                )
            case .warm:
                return (
                    subject: "{{company}} {{plan}} renewal & Q1 roadmap for {{name}}",
                    body: "Hi {{name}},\n\nHope your week is going well! Thank you for partnering with us on Plume Mail {{plan}} at {{company}}. Ahead of {{renewal_date}}, I'd love to share tailored renewal options and early Q1 previews.\n\nLet me know a good 15-minute window next week."
                )
            }
        case .zhHans:
            switch tone {
            case .concise:
                return (
                    subject: "{{company}} {{plan}} 续约同步（{{renewal_date}}）— {{name}}",
                    body: "{{name}} 您好，\n\n{{company}} 的 Plume Mail {{plan}} 将于 {{renewal_date}} 到期。下周方便安排 15 分钟快速确认续约细节与 Q1 计划吗？"
                )
            case .executive:
                return (
                    subject: "高层对齐：{{company}} {{plan}} 续约方案与 Q1 路线图 — {{name}}",
                    body: "{{name}} 您好，\n\n感谢 {{company}} 持续推进 Plume Mail {{plan}} 落地。临近 {{renewal_date}} 续约节点，我已为您整理 Q1 重点能力与商业续约方案，期待下周与您用 15 分钟对齐。"
                )
            case .formal:
                return (
                    subject: "关于 {{company}} Plume Mail {{plan}} 续约及 Q1 规划沟通函",
                    body: "尊敬的 {{name}}：\n\n衷心感谢 {{company}} 对 Plume Mail {{plan}} 的信赖与支持。贵司服务期将于 {{renewal_date}} 届满，特此致信沟通续约条款与第一季度路线图。如蒙方便，敬请告知下周合适时段以便安排 15 分钟会谈。"
                )
            case .warm:
                return (
                    subject: "{{company}} {{plan}} 年度续约与路线图同步 — {{name}}",
                    body: "{{name}} 您好，\n\n感谢 {{company}} 长期选择 Plume Mail {{plan}}。贵司服务周期将于 {{renewal_date}} 到期，希望提前为您同步专属续约方案与 Q1 新功能预览。下周若方便，欢迎约 15 分钟轻松沟通。"
                )
            }
        case .ja:
            let honorificClosing = tone == .concise
                ? "来週15分ほどお時間をいただけますでしょうか。"
                : "来週ご都合のよい15分ほどのお時間をお知らせいただけますと幸いです。"
            return (
                subject: "【{{company}}様】{{plan}} ご更新とQ1ロードマップのご案内（{{name}}様）",
                body: """
                {{name}} 様

                いつも Plume Mail {{plan}} をご利用いただき、誠にありがとうございます。
                {{company}} 様のご契約更新日（{{renewal_date}}）を控え、ご契約条件のご案内と Q1 新機能の先行紹介をお届けしたくご連絡いたしました。

                \(honorificClosing)
                """
            )
        case .ko:
            return (
                subject: "[{{company}}] {{plan}} 갱신 및 Q1 로드맵 안내 — {{name}} 님",
                body: """
                {{name}} 님, 안녕하세요.

                {{company}}에서 Plume Mail {{plan}}을(를) 이용해 주셔서 감사합니다. {{renewal_date}} 갱신 일정을 앞두고 맞춤 갱신 조건과 Q1 주요 기능을 공유드리고자 합니다.

                다음 주 15분 정도 편하신 시간을 알려주시면 자세히 안내드리겠습니다.
                """
            )
        case .de:
            return (
                subject: "{{company}} – {{plan}} Verlängerung & Q1-Roadmap ({{name}})",
                body: """
                Guten Tag {{name}},

                vielen Dank für die Zusammenarbeit mit {{company}} rund um Plume Mail {{plan}}. Mit Blick auf Ihr Verlängerungsdatum am {{renewal_date}} möchten wir Ihnen gerne individuelle Konditionen sowie einen Ausblick auf unser Q1-Release vorstellen.

                Passt Ihnen nächste Woche ein kurzes 15-minütiges Gespräch?
                """
            )
        case .fr:
            return (
                subject: "{{company}} — Renouvellement {{plan}} et feuille de route T1 ({{name}})",
                body: """
                Bonjour {{name}},

                Merci pour la confiance de {{company}} envers Plume Mail {{plan}}. À l'approche de votre date de renouvellement le {{renewal_date}}, je serais ravi de partager vos options de renouvellement ainsi qu'un aperçu de nos nouveautés du T1.

                Auriez-vous 15 minutes la semaine prochaine pour en échanger ?
                """
            )
        case .es:
            return (
                subject: "{{company}} — Renovación de {{plan}} y hoja de ruta T1 ({{name}})",
                body: """
                Hola {{name}},

                Muchas gracias por confiar en Plume Mail {{plan}} para {{company}}. De cara a su fecha de renovación el {{renewal_date}}, nos encantaría compartir opciones personalizadas y un adelanto de las novedades del T1.

                ¿Le vendría bien agendar una breve llamada de 15 minutos la próxima semana?
                """
            )
        }
    }

    private static func ensurePlaceholdersPreserved(in text: String, required: [String]) -> String {
        guard !required.isEmpty else { return text }
        let existingLower = Set(MailMergeEngine.extractPlaceholders(from: text).map { $0.lowercased() })
        let missing = required.filter { !existingLower.contains($0.lowercased()) }
        guard !missing.isEmpty else { return text }
        let suffix = missing.map { "{{\($0)}}" }.joined(separator: " · ")
        return text.trimmingCharacters(in: .whitespacesAndNewlines) + " " + suffix
    }

    private static func containsKana(in text: String) -> Bool {
        text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) }
    }

    private static func containsHangul(in text: String) -> Bool {
        text.unicodeScalars.contains { (0xAC00...0xD7AF).contains($0.value) || (0x1100...0x11FF).contains($0.value) }
    }

    private static func containsHanzi(in text: String) -> Bool {
        text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) }
    }

    private static func languageFromEmailTLD(_ email: String) -> MailMergeAiLanguage? {
        guard let atIdx = email.lastIndex(of: "@") else { return nil }
        let domain = String(email[email.index(after: atIdx)...]).lowercased()
        if domain.hasSuffix(".jp") { return .ja }
        if domain.hasSuffix(".kr") { return .ko }
        if domain.hasSuffix(".cn") || domain.hasSuffix(".tw") || domain.hasSuffix(".hk") { return .zhHans }
        if domain.hasSuffix(".de") || domain.hasSuffix(".at") || domain.hasSuffix(".ch") { return .de }
        if domain.hasSuffix(".fr") { return .fr }
        if domain.hasSuffix(".es") { return .es }
        return nil
    }

    private static func stripCodeFences(_ text: String) -> String {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            if let nl = trimmed.firstIndex(of: "\n") {
                trimmed = String(trimmed[trimmed.index(after: nl)...])
            } else {
                trimmed = ""
            }
        }
        if trimmed.hasSuffix("```") {
            trimmed = String(trimmed.dropLast(3))
        }
        return trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractJsonObject(from text: String) -> String {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start < end else {
            return text
        }
        return String(text[start...end])
    }

    private static func parseSegments(from text: String) -> [Int: String] {
        var segments: [Int: [String]] = [:]
        var activeIdx: Int? = nil
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.uppercased().hasPrefix("[SEG "),
               let closeIdx = trimmed.firstIndex(of: "]"),
               let idx = Int(trimmed[trimmed.index(trimmed.startIndex, offsetBy: 5)..<closeIdx].trimmingCharacters(in: .whitespaces)) {
                activeIdx = idx
                let rest = trimmed[trimmed.index(after: closeIdx)...].trimmingCharacters(in: .whitespaces)
                segments[idx] = rest.isEmpty ? [] : [rest]
                continue
            }
            if let idx = activeIdx {
                segments[idx, default: []].append(line)
            }
        }
        return segments.mapValues { $0.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    private static func stripAllSegMarkers(_ text: String) -> String {
        text.components(separatedBy: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).uppercased().hasPrefix("[SEG ") }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func restoreSentinels(
        in text: String,
        mapping: [(sentinel: String, original: String)]
    ) -> String {
        var output = text
        for (idx, pair) in mapping.enumerated() {
            output = output.replacingOccurrences(of: pair.sentinel, with: pair.original)
            if let regex = try? NSRegularExpression(
                pattern: "\\[\\[\\s*PLUME_VAR_\(idx)\\s*\\]\\]",
                options: [.caseInsensitive]
            ) {
                let nsRange = NSRange(output.startIndex..<output.endIndex, in: output)
                output = regex.stringByReplacingMatches(
                    in: output,
                    range: nsRange,
                    withTemplate: NSRegularExpression.escapedTemplate(for: pair.original)
                )
            }
        }
        return output
    }

    private static func sanitizeBatchId(_ raw: String) -> String {
        let allowed = raw.unicodeScalars.filter {
            CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_"
        }
        let cleaned = String(String.UnicodeScalarView(allowed))
        return cleaned.isEmpty ? "batch" : String(cleaned.prefix(40))
    }

    private static func fnv1a64Hex(_ input: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        let prime: UInt64 = 0x0100_0000_01b3
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash &*= prime
        }
        return String(format: "%016llx", hash)
    }
}
