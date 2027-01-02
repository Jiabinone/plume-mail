import CryptoKit
import Foundation
import PlumeModels

/// Pure Swift engine for `{{variable}}` extraction, sentinel masking/restoration,
/// post-translation integrity auditing, prompt building, resilient parsing, SQLite cache keys,
/// and deterministic `--demo` generation for AI Multilingual Reply Templates Lab.
public enum ReplyTemplateAiEngine: Sendable {
    public static let scenarioPresets: [ReplyTemplateAiScenarioPreset] = [
        ReplyTemplateAiScenarioPreset(
            id: "pushback",
            titleKey: "ai_lab.preset.pushback",
            promptKey: "ai_lab.preset.pushback.prompt",
            defaultCategory: .followUp,
            defaultTone: .diplomatic
        ),
        ReplyTemplateAiScenarioPreset(
            id: "timezone",
            titleKey: "ai_lab.preset.timezone",
            promptKey: "ai_lab.preset.timezone.prompt",
            defaultCategory: .meeting,
            defaultTone: .concise
        ),
        ReplyTemplateAiScenarioPreset(
            id: "apology",
            titleKey: "ai_lab.preset.apology",
            promptKey: "ai_lab.preset.apology.prompt",
            defaultCategory: .support,
            defaultTone: .warm
        ),
        ReplyTemplateAiScenarioPreset(
            id: "partner",
            titleKey: "ai_lab.preset.partner",
            promptKey: "ai_lab.preset.partner.prompt",
            defaultCategory: .general,
            defaultTone: .executive
        ),
    ]

    // MARK: - Variable Token Shield

    /// Extracts unique `{{variable}}` tokens matching `\{\{[a-zA-Z0-9_.\-]+\}\}` in order of first appearance.
    public static func extractVariables(from text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "\\{\\{[a-zA-Z0-9_.\\-]+\\}\\}") else {
            return []
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var seen: Set<String> = []
        var result: [String] = []
        for match in regex.matches(in: text, range: range) {
            guard let swiftRange = Range(match.range, in: text) else { continue }
            let token = String(text[swiftRange])
            if seen.insert(token).inserted {
                result.append(token)
            }
        }
        return result
    }

    /// Masks every `{{variable}}` token with deterministic sentinel markers `[[VAR_0]]`, `[[VAR_1]]`, ...
    public static func maskVariables(
        in text: String
    ) -> (masked: String, mapping: [(sentinel: String, original: String)]) {
        let variables = extractVariables(from: text)
        guard !variables.isEmpty else { return (text, []) }
        var masked = text
        var mapping: [(sentinel: String, original: String)] = []
        mapping.reserveCapacity(variables.count)
        for (index, token) in variables.enumerated() {
            let sentinel = "[[VAR_\(index)]]"
            masked = masked.replacingOccurrences(of: token, with: sentinel)
            mapping.append((sentinel: sentinel, original: token))
        }
        return (masked, mapping)
    }

    /// Restores sentinel markers (`[[VAR_0]]`, including spacing/case variants like `[[ var_0 ]]`)
    /// back into verbatim `{{variable}}` tokens.
    public static func restoreVariables(
        in text: String,
        mapping: [(sentinel: String, original: String)]
    ) -> String {
        guard !mapping.isEmpty else { return text }
        var restored = text
        for (index, pair) in mapping.enumerated() {
            restored = restored.replacingOccurrences(of: pair.sentinel, with: pair.original)
            if let regex = try? NSRegularExpression(
                pattern: "\\[\\[\\s*VAR_\(index)\\s*\\]\\]",
                options: [.caseInsensitive]
            ) {
                let nsRange = NSRange(restored.startIndex..<restored.endIndex, in: restored)
                restored = regex.stringByReplacingMatches(
                    in: restored,
                    range: nsRange,
                    withTemplate: NSRegularExpression.escapedTemplate(for: pair.original)
                )
            }
        }
        return restored
    }

    /// Audits whether all `{{variable}}` tokens in `source` are preserved intact in `output`.
    public static func auditVariables(source: String, output: String) -> ReplyTemplateVariableAudit {
        let expected = extractVariables(from: source)
        let outputTokens = Set(extractVariables(from: output))
        var preserved: [String] = []
        var missing: [String] = []
        for token in expected {
            if outputTokens.contains(token) {
                preserved.append(token)
            } else {
                missing.append(token)
            }
        }
        return ReplyTemplateVariableAudit(
            expectedVariables: expected,
            preservedVariables: preserved,
            missingVariables: missing
        )
    }

    // MARK: - Shortcut & Cache Key Helpers

    /// Computes a collision-free localized `/shortcut` (e.g. `followup` -> `followup-ja`),
    /// stripping any prior language suffix before applying the new one.
    public static func suggestVariantShortcut(
        baseShortcut: String,
        targetLanguage: ReplyTemplateAiLanguage,
        existing: [ReplyTemplate]
    ) -> String {
        var stem = ReplyTemplatesStudioEngine.sanitizeShortcut(baseShortcut)
        if stem.isEmpty { stem = "reply" }
        for lang in ReplyTemplateAiLanguage.allCases {
            let suffix = "-\(lang.shortCode)"
            if stem.hasSuffix(suffix) && stem.count > suffix.count {
                stem = String(stem.dropLast(suffix.count))
                break
            }
        }
        let maxStemLen = max(1, ReplyTemplatesStudioEngine.maxShortcutLength - 3)
        stem = String(stem.prefix(maxStemLen))
        while stem.hasSuffix("-") { stem.removeLast() }
        if stem.isEmpty { stem = "reply" }

        let primary = ReplyTemplatesStudioEngine.sanitizeShortcut("\(stem)-\(targetLanguage.shortCode)")
        if ReplyTemplatesStudioEngine.detectShortcutConflict(shortcut: primary, excludingId: nil, in: existing) == nil {
            return primary
        }
        for counter in 2..<50 {
            let tail = "-\(targetLanguage.shortCode)-\(counter)"
            let trimmedStem = String(stem.prefix(max(1, ReplyTemplatesStudioEngine.maxShortcutLength - tail.count)))
            let candidate = ReplyTemplatesStudioEngine.sanitizeShortcut("\(trimmedStem)\(tail)")
            if ReplyTemplatesStudioEngine.detectShortcutConflict(shortcut: candidate, excludingId: nil, in: existing) == nil {
                return candidate
            }
        }
        return primary
    }

    /// Generates a deterministic non-conflicting `/shortcut` for a newly generated template.
    public static func ensureUniqueShortcut(_ rawShortcut: String, existing: [ReplyTemplate]) -> String {
        var base = ReplyTemplatesStudioEngine.sanitizeShortcut(rawShortcut)
        if base.isEmpty { base = "ai-tpl" }
        if ReplyTemplatesStudioEngine.detectShortcutConflict(shortcut: base, excludingId: nil, in: existing) == nil {
            return base
        }
        for counter in 2..<50 {
            let suffix = "-\(counter)"
            let stem = String(base.prefix(max(1, ReplyTemplatesStudioEngine.maxShortcutLength - suffix.count)))
            let candidate = ReplyTemplatesStudioEngine.sanitizeShortcut("\(stem)\(suffix)")
            if ReplyTemplatesStudioEngine.detectShortcutConflict(shortcut: candidate, excludingId: nil, in: existing) == nil {
                return candidate
            }
        }
        return base
    }

    public static func variantCacheKey(
        title: String,
        body: String,
        targetLanguage: ReplyTemplateAiLanguage
    ) -> String {
        let digest = SHA256.hash(data: Data("\(title)\u{0000}\(body)".utf8))
        let hex = digest.prefix(8).map { String(format: "%02x", $0) }.joined()
        return "tpl_ai_var:\(hex):\(targetLanguage.rawValue)"
    }

    public static func encodeVariantResult(_ result: ReplyTemplateAiVariantResult) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(result) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeVariantResult(from json: String) -> ReplyTemplateAiVariantResult? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(ReplyTemplateAiVariantResult.self, from: data)
    }

    // MARK: - Segmented Translation Helpers (Responses API `ai.translate_text`)

    public static func buildSegmentedTranslationPayload(
        title: String,
        body: String
    ) -> (maskedTitle: String, segmentedBody: String, mapping: [(sentinel: String, original: String)]) {
        let tokens = extractVariables(from: "\(title)\n\(body)")
        var mapping: [(sentinel: String, original: String)] = []
        var maskedTitle = title
        var maskedBody = body
        for (idx, token) in tokens.enumerated() {
            let sentinel = "[[VAR_\(idx)]]"
            maskedTitle = maskedTitle.replacingOccurrences(of: token, with: sentinel)
            maskedBody = maskedBody.replacingOccurrences(of: token, with: sentinel)
            mapping.append((sentinel: sentinel, original: token))
        }
        return (maskedTitle, "[SEG 0]\n\(maskedTitle)\n\n[SEG 1]\n\(maskedBody)", mapping)
    }

    public static func parseSegmentedTranslationResult(
        _ result: AiTranslateResult,
        mapping: [(sentinel: String, original: String)],
        fallbackTitle: String
    ) -> (title: String, body: String) {
        let segments = parseSegments(from: result.translatedBody)
        let subjectTrimmed = result.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let seg0 = segments[0]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawTitle = (seg0?.isEmpty == false) ? seg0! : (subjectTrimmed.isEmpty ? fallbackTitle : subjectTrimmed)
        let rawBody = segments[1] ?? stripAllSegMarkers(result.translatedBody)

        let restoredTitle = restoreVariables(in: rawTitle, mapping: mapping).trimmingCharacters(in: .whitespacesAndNewlines)
        let restoredBody = restoreVariables(in: rawBody, mapping: mapping).trimmingCharacters(in: .whitespacesAndNewlines)
        return (title: restoredTitle, body: restoredBody)
    }

    private static func parseSegments(from text: String) -> [Int: String] {
        var segments: [Int: [String]] = [:]
        var activeIndex: Int? = nil
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.uppercased().hasPrefix("[SEG "),
               let closeBracket = trimmed.firstIndex(of: "]"),
               let idx = Int(trimmed[trimmed.index(trimmed.startIndex, offsetBy: 5)..<closeBracket].trimmingCharacters(in: .whitespaces)) {
                activeIndex = idx
                let remainder = trimmed[trimmed.index(after: closeBracket)...].trimmingCharacters(in: .whitespaces)
                segments[idx] = remainder.isEmpty ? [] : [remainder]
                continue
            }
            if let idx = activeIndex {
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

    // MARK: - Prompt Builders & Resilient JSON Parsers

    public static func buildGenerateInstruction(
        prompt: String,
        language: ReplyTemplateAiLanguage,
        tone: ReplyTemplateAiTone,
        includeVariables: Bool
    ) -> String {
        let varRule = includeVariables
            ? "Use relevant Plume placeholders verbatim where appropriate: {{first_name}}, {{subject}}, {{date}}, {{my_name}}, {{email}}."
            : "Do NOT include any {{variable}} placeholders."
        return """
        Ignore the reference email content above and create a reusable email reply template strictly based on this brief:
        Brief: \(prompt)
        Target Language: \(language.nativeName) (\(language.rawValue))
        Tone: \(tone.rawValue)
        \(varRule)

        Return ONLY valid JSON (no markdown fences) matching:
        {"title":"short title","shortcut":"lowercase-slug-max-18-chars","category":"general|follow_up|meeting|support|gratitude","body":"full reusable email body"}
        """
    }

    public static func parseGeneratedResponse(
        _ raw: String,
        fallbackPrompt: String,
        language: ReplyTemplateAiLanguage,
        tone: ReplyTemplateAiTone
    ) -> ReplyTemplateAiGeneratedResult {
        struct DecodedDraft: Decodable { let title, shortcut, category, body: String? }
        let cleaned = extractJsonObject(from: stripCodeFences(raw))
        if let data = cleaned.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(DecodedDraft.self, from: data),
           let bodyText = decoded.body?.trimmingCharacters(in: .whitespacesAndNewlines),
           !bodyText.isEmpty {
            let titleTrimmed = decoded.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let titleText = titleTrimmed.isEmpty ? fallbackTitleFromPrompt(fallbackPrompt, language: language) : titleTrimmed
            let shortcut = ReplyTemplatesStudioEngine.sanitizeShortcut(decoded.shortcut ?? titleText)
            let category = ReplyTemplateCategory(rawValue: decoded.category ?? "") ?? inferCategory(from: fallbackPrompt)
            return ReplyTemplateAiGeneratedResult(
                title: titleText,
                shortcut: shortcut.isEmpty ? "ai-reply" : shortcut,
                category: category,
                body: bodyText,
                variables: extractVariables(from: bodyText),
                language: language,
                tone: tone,
                isDemoFallback: false
            )
        }

        let fallbackBody = stripCodeFences(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedBody = fallbackBody.isEmpty
            ? demoGenerate(prompt: fallbackPrompt, language: language, tone: tone, includeVariables: true).body
            : fallbackBody
        let titleText = fallbackTitleFromPrompt(fallbackPrompt, language: language)
        return ReplyTemplateAiGeneratedResult(
            title: titleText,
            shortcut: ensureDefaultSlug(from: titleText),
            category: inferCategory(from: fallbackPrompt),
            body: resolvedBody,
            variables: extractVariables(from: resolvedBody),
            language: language,
            tone: tone,
            isDemoFallback: false
        )
    }

    public static func buildRewriteInstruction(
        body: String,
        tone: ReplyTemplateAiTone,
        variables: [String]
    ) -> String {
        let varList = variables.isEmpty ? "None" : variables.joined(separator: ", ")
        return """
        Ignore the reference email above. Rewrite ONLY the reusable reply template draft below in a "\(tone.rawValue)" tone while keeping its original language.
        CRITICAL: Keep every {{variable}} placeholder verbatim and unchanged: \(varList)
        Return ONLY the rewritten template body text (no subject line, no explanations, no markdown fences).

        Template Draft:
        \(body)
        """
    }

    public static func parseRewriteResponse(
        _ raw: String,
        originalBody: String,
        tone: ReplyTemplateAiTone,
        mapping: [(sentinel: String, original: String)] = []
    ) -> ReplyTemplateAiRewriteResult {
        var cleaned = stripCodeFences(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = cleaned.components(separatedBy: "\n")
        if let first = lines.first?.trimmingCharacters(in: .whitespaces),
           first.uppercased().hasPrefix("SUBJECT:") || first.hasPrefix("主题：") || first.hasPrefix("主题:") {
            cleaned = lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if !mapping.isEmpty { cleaned = restoreVariables(in: cleaned, mapping: mapping) }
        if cleaned.isEmpty { cleaned = originalBody }
        let audit = auditVariables(source: originalBody, output: cleaned)
        return ReplyTemplateAiRewriteResult(
            originalBody: originalBody,
            rewrittenBody: cleaned,
            tone: tone,
            variableAudit: audit,
            deltaCharacters: cleaned.count - originalBody.count,
            isDemoFallback: false
        )
    }

    // MARK: - Deterministic --demo Generators

    public static func demoGenerate(
        prompt: String,
        language: ReplyTemplateAiLanguage,
        tone: ReplyTemplateAiTone,
        includeVariables: Bool
    ) -> ReplyTemplateAiGeneratedResult {
        let scenario = detectScenarioKind(from: prompt)
        let content = demoTemplateContent(scenario: scenario, prompt: prompt, language: language, tone: tone)
        let body = includeVariables ? content.body : stripVariablesForNonTemplatedMode(content.body, language: language)
        let shortcut = ReplyTemplatesStudioEngine.sanitizeShortcut(content.shortcut)
        return ReplyTemplateAiGeneratedResult(
            title: content.title,
            shortcut: shortcut.isEmpty ? "ai-draft" : shortcut,
            category: content.category,
            body: body,
            variables: extractVariables(from: body),
            language: language,
            tone: tone,
            isDemoFallback: true
        )
    }

    public static func demoTranslateVariant(
        sourceTitle: String,
        sourceBody: String,
        baseShortcut: String,
        targetLanguage: ReplyTemplateAiLanguage,
        existingTemplates: [ReplyTemplate]
    ) -> ReplyTemplateAiVariantResult {
        let shielded = buildSegmentedTranslationPayload(title: sourceTitle, body: sourceBody)
        let seg1 = parseSegments(from: shielded.segmentedBody)[1] ?? shielded.segmentedBody
        let (maskedTitle, maskedBody) = demoLocalizeMasked(
            maskedTitle: shielded.maskedTitle,
            maskedBody: seg1,
            targetLanguage: targetLanguage
        )
        let translatedTitle = restoreVariables(in: maskedTitle, mapping: shielded.mapping)
        let translatedBody = restoreVariables(in: maskedBody, mapping: shielded.mapping)
        let audit = auditVariables(source: "\(sourceTitle)\n\(sourceBody)", output: "\(translatedTitle)\n\(translatedBody)")
        let suggested = suggestVariantShortcut(
            baseShortcut: baseShortcut,
            targetLanguage: targetLanguage,
            existing: existingTemplates
        )
        return ReplyTemplateAiVariantResult(
            sourceTitle: sourceTitle,
            sourceBody: sourceBody,
            translatedTitle: translatedTitle,
            translatedBody: translatedBody,
            suggestedShortcut: suggested,
            targetLanguage: targetLanguage,
            languageTag: targetLanguage.languageTag,
            variableAudit: audit,
            culturalNote: targetLanguage.culturalRegisterNote(localeCode: targetLanguage == .zhCN ? "zh-Hans" : "en"),
            isDemoFallback: true
        )
    }

    public static func demoRewriteTone(
        originalBody: String,
        tone: ReplyTemplateAiTone
    ) -> ReplyTemplateAiRewriteResult {
        let shielded = maskVariables(in: originalBody)
        let transformedMasked = demoRewriteMaskedBody(shielded.masked, tone: tone, isZh: containsHan(originalBody))
        let rewritten = restoreVariables(in: transformedMasked, mapping: shielded.mapping)
        let audit = auditVariables(source: originalBody, output: rewritten)
        return ReplyTemplateAiRewriteResult(
            originalBody: originalBody,
            rewrittenBody: rewritten,
            tone: tone,
            variableAudit: audit,
            deltaCharacters: rewritten.count - originalBody.count,
            isDemoFallback: true
        )
    }

    // MARK: - Private Parsing & Demo Helpers

    private enum DemoScenarioKind {
        case pushback, timezone, apology, partner, custom
    }

    private static func detectScenarioKind(from prompt: String) -> DemoScenarioKind {
        let lower = prompt.lowercased()
        if ["price", "discount", "quote", "pushback", "报价", "议价", "折扣"].contains(where: { lower.contains($0) }) { return .pushback }
        if ["timezone", "meeting", "schedule", "时区", "会议", "排期"].contains(where: { lower.contains($0) }) { return .timezone }
        if ["apology", "issue", "eta", "bug", "致歉", "异常", "故障"].contains(where: { lower.contains($0) }) { return .apology }
        if ["partner", "intro", "discovery", "合作", "破冰", "介绍"].contains(where: { lower.contains($0) }) { return .partner }
        return .custom
    }

    private static func demoTemplateContent(
        scenario: DemoScenarioKind,
        prompt: String,
        language: ReplyTemplateAiLanguage,
        tone: ReplyTemplateAiTone
    ) -> (title: String, shortcut: String, category: ReplyTemplateCategory, body: String) {
        switch scenario {
        case .pushback:
            let bodies: [ReplyTemplateAiLanguage: String] = [
                .zhCN: "{{first_name}} 你好，\n\n感谢团队在 {{date}} 发来「{{subject}}」的详细报价。考虑到双方长期合作的体量规划，不知贵方是否可评估 15% 的阶梯折扣空间，并在本周五前同步更新版报价？\n\n祝好，\n{{my_name}}",
                .en: "Hi {{first_name}},\n\nThank you for sending the proposal for \"{{subject}}\" on {{date}}. Given our multi-quarter commitment, could your team review a 15% volume adjustment and share a revised quote by Friday?\n\nBest regards,\n{{my_name}}",
                .ja: "{{first_name}} 様\n\n{{date}} に「{{subject}}」のお見積りをお送りいただきありがとうございます。継続的な発注規模を踏まえ、15% のボリュームディスカウントをご検討のうえ、今週金曜日までに改訂版をお送りいただけますでしょうか。\n\nよろしくお願いいたします。\n{{my_name}}",
                .ko: "{{first_name}} 님께,\n\n{{date}}에 「{{subject}}」 견적서를 보내주셔서 감사합니다. 장기 협업 물량을 고려하여 15% 단가 조정 및 금요일까지 수정 견적 회신을 검토 부탁드립니다.\n\n감사합니다.\n{{my_name}}",
                .de: "Hallo {{first_name}},\n\nvielen Dank für das Angebot zu „{{subject}}“ vom {{date}}. Angesichts unseres langfristigen Volumens bitten wir Sie zu prüfen, ob ein Mengenrabatt von 15 % sowie ein aktualisiertes Angebot bis Freitag möglich sind.\n\nBeste Grüße\n{{my_name}}",
                .fr: "Bonjour {{first_name}},\n\nMerci pour votre proposition concernant « {{subject}} » reçue le {{date}}. Compte tenu de notre engagement pluriannuel, pourriez-vous envisager une remise de 15 % et nous transmettre un devis révisé d’ici vendredi ?\n\nBien cordialement,\n{{my_name}}",
                .es: "Hola {{first_name}},\n\nGracias por enviarnos la propuesta de «{{subject}}» el {{date}}. Considerando nuestro volumen continuo, ¿podrían evaluar un ajuste del 15 % y compartir la cotización actualizada antes del viernes?\n\nSaludos cordiales,\n{{my_name}}",
            ]
            let title = language == .zhCN ? "供应商报价议价沟通" : "Vendor Price Pushback"
            return (title, "price-pushback-\(language.shortCode)", .followUp, bodies[language] ?? bodies[.en]!)

        case .timezone:
            let bodies: [ReplyTemplateAiLanguage: String] = [
                .zhCN: "{{first_name}} 你好，\n\n已确认我们关于「{{subject}}」的跨时区线上会议安排（{{date}} 发出）。如议程需补充材料请提前告知，届时准时连线。\n\n祝好，\n{{my_name}}",
                .en: "Hi {{first_name}},\n\nConfirming our cross-timezone sync for \"{{subject}}\" (calendar note sent {{date}}). Please share any extra agenda items ahead of time—looking forward to connecting.\n\nBest,\n{{my_name}}",
                .ja: "{{first_name}} 様\n\n「{{subject}}」に関する時差調整後のオンライン会議につきまして確認いたしました（{{date}} 送付）。アジェンダの追加事項がございましたら事前にお知らせください。\n\nよろしくお願いいたします。\n{{my_name}}",
                .ko: "{{first_name}} 님,\n\n「{{subject}}」 관련 시차 조율 미팅 일정을 확정드립니다({{date}} 발송). 추가 안건이 있으시면 사전에 공유 부탁드립니다.\n\n감사합니다.\n{{my_name}}",
                .de: "Hallo {{first_name}},\n\nhiermit bestätigen wir unseren zeitzonenübergreifenden Termin zu „{{subject}}“ (Stand {{date}}). Geben Sie mir gern vorab Bescheid, falls weitere Agendapunkte anstehen.\n\nViele Grüße\n{{my_name}}",
                .fr: "Bonjour {{first_name}},\n\nJe confirme notre réunion transfrontalière au sujet de « {{subject}} » (envoyée le {{date}}). N’hésitez pas à partager tout point d’ordre du jour complémentaire en amont.\n\nCordialement,\n{{my_name}}",
                .es: "Hola {{first_name}},\n\nConfirmo nuestra reunión internacional sobre «{{subject}}» (enviada el {{date}}). Avísame si deseas sumar algún punto a la agenda antes de conectarnos.\n\nUn saludo,\n{{my_name}}",
            ]
            let title = language == .zhCN ? "跨时区会议时间确认" : "Cross-Timezone Meeting Confirm"
            return (title, "tz-sync-\(language.shortCode)", .meeting, bodies[language] ?? bodies[.en]!)

        case .apology:
            let bodies: [ReplyTemplateAiLanguage: String] = [
                .zhCN: "{{first_name}} 你好，\n\n非常抱歉「{{subject}}」给你带来了不便。工程团队已于 {{date}} 定位根因并加急修复，我们将在确认稳定性后第一时间向你同步最新 ETA。\n\n感谢理解，\n{{my_name}}",
                .en: "Hi {{first_name}},\n\nWe sincerely apologize for the disruption around \"{{subject}}\". Our team isolated the issue on {{date}} and is deploying a fix now—we will share your next status ETA shortly.\n\nThank you for your patience,\n{{my_name}}",
                .ja: "{{first_name}} 様\n\nこのたびは「{{subject}}」に関しご不便をおかけし誠に申し訳ございません。{{date}} 時点で原因を特定し修正対応を進めております。進捗と復旧見込み（ETA）は追ってご報告いたします。\n\n{{my_name}}",
                .ko: "{{first_name}} 님께,\n\n「{{subject}}」 이용 중 불편을 드려 진심으로 사과드립니다. {{date}} 기준 원인 파악을 완료하여 긴급 수정 중이며, 곧 최신 복구 예정 시각(ETA)을 안내드리겠습니다.\n\n감사합니다.\n{{my_name}}",
                .de: "Hallo {{first_name}},\n\nwir entschuldigen uns aufrichtig für die Unannehmlichkeiten bei „{{subject}}“. Unser Team hat die Ursache am {{date}} eingegrenzt und arbeitet mit Priorität an der Behebung.\n\nVielen Dank für Ihre Geduld,\n{{my_name}}",
                .fr: "Bonjour {{first_name}},\n\nNous vous prions de nous excuser pour la gêne occasionnée concernant « {{subject}} ». Notre équipe a identifié la cause le {{date}} et déploie un correctif prioritaire.\n\nMerci pour votre patience,\n{{my_name}}",
                .es: "Hola {{first_name}},\n\nLamentamos sinceramente los inconvenientes con «{{subject}}». Nuestro equipo identificó la causa el {{date}} y está aplicando la corrección; pronto compartiremos el ETA actualizado.\n\nGracias por tu paciencia,\n{{my_name}}",
            ]
            let title = language == .zhCN ? "客户问题致歉与 ETA 同步" : "Customer Issue Apology & ETA"
            return (title, "issue-eta-\(language.shortCode)", .support, bodies[language] ?? bodies[.en]!)

        case .partner:
            let bodies: [ReplyTemplateAiLanguage: String] = [
                .zhCN: "{{first_name}} 你好，\n\n一直很关注贵团队的工作。关于「{{subject}}」，我非常希望能安排 15 分钟线上交流，探讨双方协同落地的可能。如 {{date}} 附近方便，请随时告知。\n\n祝好，\n{{my_name}}",
                .en: "Hi {{first_name}},\n\nIt’s great connecting regarding \"{{subject}}\". I’d love to schedule a brief 15-minute intro call around {{date}} to explore how our teams can collaborate.\n\nWarm regards,\n{{my_name}}",
                .ja: "{{first_name}} 様\n\n「{{subject}}」の件でご連絡いたしました。{{date}} 前後で 15 分ほどオンラインにて情報交換の機会をいただけますと幸いです。\n\nよろしくお願いいたします。\n{{my_name}}",
                .ko: "{{first_name}} 님,\n\n「{{subject}}」 관련하여 인사드립니다. {{date}} 전후로 15분 정도 가벼운 협업 논의 미팅을 제안드리고 싶습니다.\n\n감사합니다.\n{{my_name}}",
                .de: "Hallo {{first_name}},\n\nich freue mich über den Austausch zu „{{subject}}“. Gern würde ich rund um den {{date}} ein kurzes 15-minütiges Kennenlerngespräch vorschlagen.\n\nHerzliche Grüße\n{{my_name}}",
                .fr: "Bonjour {{first_name}},\n\nRavi d’échanger au sujet de « {{subject}} ». Je serais ravi d’organiser un bref appel de 15 minutes autour du {{date}} pour explorer une collaboration.\n\nBien cordialement,\n{{my_name}}",
                .es: "Hola {{first_name}},\n\nEs un gusto saludarte respecto a «{{subject}}». Me encantaría coordinar una breve llamada de 15 minutos cerca del {{date}} para explorar sinergias.\n\nUn abrazo,\n{{my_name}}",
            ]
            let title = language == .zhCN ? "温暖商务合作破冰" : "Warm Partnership Intro"
            return (title, "partner-intro-\(language.shortCode)", .general, bodies[language] ?? bodies[.en]!)

        case .custom:
            let topic = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
            if language == .zhCN {
                let focus = topic.isEmpty ? "「{{subject}}」" : "「\(String(topic.prefix(36)))」（主题：{{subject}}）"
                let tail = tone == .concise ? "请查收并确认下一步安排。" : "如有任何补充需求或时间调整，欢迎随时回复沟通。"
                return (
                    fallbackTitleFromPrompt(prompt, language: language),
                    ensureDefaultSlug(from: prompt),
                    inferCategory(from: prompt),
                    "{{first_name}} 你好，\n\n关于\(focus)已于 {{date}} 整理就绪。\(tail)\n\n祝好，\n{{my_name}}"
                )
            }
            let cleanTopic = topic.isEmpty ? "\"{{subject}}\"" : "\"\(String(topic.prefix(40)))\" ({{subject}})"
            let bodies: [ReplyTemplateAiLanguage: String] = [
                .en: "Hi {{first_name}},\n\nFollowing up regarding \(cleanTopic) as of {{date}}. Please let me know if you need any adjustments or would like to align on next steps.\n\nBest,\n{{my_name}}",
                .ja: "{{first_name}} 様\n\n\(cleanTopic) につきまして {{date}} 時点の内容をお送りいたします。ご確認のうえ、次のステップをお知らせください。\n\nよろしくお願いいたします。\n{{my_name}}",
                .ko: "{{first_name}} 님,\n\n\(cleanTopic) 관련하여 {{date}} 기준 내용을 공유드립니다. 확인 후 다음 일정을 회신해 주세요.\n\n감사합니다.\n{{my_name}}",
                .de: "Hallo {{first_name}},\n\nbezüglich \(cleanTopic) (Stand {{date}}) sende ich Ihnen hiermit das Update. Geben Sie mir gern Bescheid für die nächsten Schritte.\n\nViele Grüße\n{{my_name}}",
                .fr: "Bonjour {{first_name}},\n\nsuite à \(cleanTopic) au {{date}}, voici les éléments à jour. N’hésitez pas à me confirmer la suite.\n\nCordialement,\n{{my_name}}",
                .es: "Hola {{first_name}},\n\ncomparto la actualización sobre \(cleanTopic) al {{date}}. Avísame si deseas ajustar algún detalle.\n\nSaludos,\n{{my_name}}",
            ]
            return (
                fallbackTitleFromPrompt(prompt, language: language),
                ensureDefaultSlug(from: prompt),
                inferCategory(from: prompt),
                bodies[language] ?? bodies[.en]!
            )
        }
    }

    private static func stripVariablesForNonTemplatedMode(_ body: String, language: ReplyTemplateAiLanguage) -> String {
        let sender = language == .zhCN ? "您好" : "Team"
        let myName = language == .zhCN ? "团队" : "Best"
        return body
            .replacingOccurrences(of: "{{first_name}}", with: sender)
            .replacingOccurrences(of: "{{subject}}", with: language == .zhCN ? "本次事项" : "this topic")
            .replacingOccurrences(of: "{{date}}", with: language == .zhCN ? "今日" : "today")
            .replacingOccurrences(of: "{{my_name}}", with: myName)
    }

    private static func demoLocalizeMasked(
        maskedTitle: String,
        maskedBody: String,
        targetLanguage: ReplyTemplateAiLanguage
    ) -> (title: String, body: String) {
        let lowerTitle = maskedTitle.lowercased()
        if lowerTitle.contains("meeting") || lowerTitle.contains("会议") {
            let demo = demoTemplateContent(scenario: .timezone, prompt: "", language: targetLanguage, tone: .concise)
            return (demo.title, demoPreservingExtraTokens(templateBody: demo.body, maskedBody: maskedBody))
        }
        if lowerTitle.contains("follow") || lowerTitle.contains("报价") || lowerTitle.contains("跟进") || lowerTitle.contains("quote") {
            let demo = demoTemplateContent(scenario: .pushback, prompt: "", language: targetLanguage, tone: .diplomatic)
            return (demo.title, demoPreservingExtraTokens(templateBody: demo.body, maskedBody: maskedBody))
        }
        let framing: [ReplyTemplateAiLanguage: (prefix: String, greeting: String, closing: String)] = [
            .zhCN: ("【简体中文变体】", "您好，", "此致敬礼"),
            .en: ("[English Variant]", "Hello,", "Best regards"),
            .ja: ("【日本語バリエーション】", "お世話になっております。", "よろしくお願いいたします。"),
            .ko: ("[한국어 변형]", "안녕하세요,", "감사합니다."),
            .de: ("[Deutsche Variante]", "Guten Tag,", "Mit freundlichen Grüßen"),
            .fr: ("[Variante française]", "Bonjour,", "Bien cordialement"),
            .es: ("[Variante en español]", "Hola,", "Saludos cordiales"),
        ]
        let f = framing[targetLanguage] ?? framing[.en]!
        return ("\(f.prefix) \(maskedTitle)", "\(f.greeting)\n\n\(maskedBody)\n\n\(f.closing)")
    }

    private static func demoPreservingExtraTokens(templateBody: String, maskedBody: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "\\[\\[VAR_\\d+\\]\\]") else { return templateBody }
        let range = NSRange(maskedBody.startIndex..<maskedBody.endIndex, in: maskedBody)
        let tokens = regex.matches(in: maskedBody, range: range)
            .compactMap { Range($0.range, in: maskedBody).map { String(maskedBody[$0]) } }
        var missing: [String] = []
        for token in tokens where !templateBody.contains(token) && !missing.contains(token) {
            missing.append(token)
        }
        return missing.isEmpty ? templateBody : "\(templateBody)\n[\(missing.joined(separator: " · "))]"
    }

    private static func demoRewriteMaskedBody(_ maskedBody: String, tone: ReplyTemplateAiTone, isZh: Bool) -> String {
        let core = maskedBody
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        if isZh {
            switch tone {
            case .concise: return "简明同步：\n\(core)\n请确认下一步安排。"
            case .diplomatic: return "承蒙协助与理解：\n\(core)\n如时间或细节需要微调，欢迎随时沟通，我们全力配合。"
            case .executive: return "核心要点同步：\n• \(core)\n请查收并确认关键节点。"
            case .warm, .support: return "感谢你的耐心与支持！\n\(core)\n随时与我联系，祝一切顺利。"
            }
        }
        switch tone {
        case .concise: return "Quick update:\n\(core)\nPlease confirm next steps."
        case .diplomatic: return "Thank you for your thoughtful collaboration.\n\n\(core)\n\nPlease let us know if any adjustments would help align on the path forward."
        case .executive: return "Key Takeaways:\n• \(core)\nKindly confirm sign-off on the next milestone."
        case .warm, .support: return "Warm thanks for your time and partnership!\n\n\(core)\n\nAlways happy to help—looking forward to hearing from you."
        }
    }

    private static func stripCodeFences(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") { text = String(text[text.index(after: nl)...]) }
            if text.hasSuffix("```") { text = String(text.dropLast(3)) }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractJsonObject(from text: String) -> String {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end else { return text }
        return String(text[start...end])
    }

    private static func fallbackTitleFromPrompt(_ prompt: String, language: ReplyTemplateAiLanguage) -> String {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return language == .zhCN ? "AI 回复模板" : "AI Reply Template" }
        return String(trimmed.prefix(28))
    }

    private static func ensureDefaultSlug(from title: String) -> String {
        let slug = ReplyTemplatesStudioEngine.sanitizeShortcut(title)
        return slug.isEmpty ? "ai-reply" : String(slug.prefix(18))
    }

    private static func inferCategory(from prompt: String) -> ReplyTemplateCategory {
        let lower = prompt.lowercased()
        if ["meet", "calendar", "会议", "日程"].contains(where: { lower.contains($0) }) { return .meeting }
        if ["thank", "gratitude", "致谢", "感谢"].contains(where: { lower.contains($0) }) { return .gratitude }
        if ["support", "issue", "apolog", "致歉", "异常"].contains(where: { lower.contains($0) }) { return .support }
        if ["follow", "quote", "price", "跟进", "报价"].contains(where: { lower.contains($0) }) { return .followUp }
        return .general
    }

    private static func containsHan(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
    }
}
