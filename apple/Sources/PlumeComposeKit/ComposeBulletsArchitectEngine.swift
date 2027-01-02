import Foundation
import NaturalLanguage
import PlumeModels

/// Pure engine for parsing rough native bullet notes, building structured cultural-etiquette prompts,
/// parsing resilient JSON outputs, auditing bidirectional numeric/date facts & bullet coverage,
/// detecting glossary term matches, and generating rich offline/`--demo` bilingual drafts.
public enum ComposeBulletsArchitectEngine: Sendable {
    // MARK: - Bullet Parsing & Draft Detection

    /// Splits raw native notes into clean individual bullet points, stripping numbering and markers.
    public static func parseUserBullets(from rawNotes: String) -> [String] {
        let normalized = rawNotes
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return [] }

        var bullets: [String] = []
        for rawLine in normalized.components(separatedBy: "\n") {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            if trimmed == "--" || trimmed == "---" || trimmed.hasPrefix("-----Original Message") { break }
            if trimmed.hasPrefix(">") { continue }
            let cleaned = stripBulletPrefix(trimmed)
            if !cleaned.isEmpty { bullets.append(cleaned) }
        }

        if bullets.count == 1, let only = bullets.first,
           !only.contains("http://"), !only.contains("https://") {
            let semicolonParts = only
                .components(separatedBy: CharacterSet(charactersIn: "；;"))
                .map { stripBulletPrefix($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
                .filter { !$0.isEmpty }
            if semicolonParts.count >= 2 { return semicolonParts }
        }
        return bullets
    }

    /// Detects whether an existing draft body looks like rough bullet notes suitable for import.
    public static func looksLikeBulletDraft(_ editableBody: String) -> Bool {
        let trimmed = editableBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 900 else { return false }
        let bullets = parseUserBullets(from: trimmed)
        guard bullets.count >= 2 else { return false }
        let hasExplicitMarker = trimmed.components(separatedBy: "\n").contains { line in
            let t = line.trimmingCharacters(in: .whitespaces)
            return t.hasPrefix("- ") || t.hasPrefix("* ") || t.hasPrefix("• ")
                || t.range(of: #"^(?:\(?\d{1,2}[.)、\]]|[①②③④⑤⑥⑦⑧⑨⑩])\s*"#, options: .regularExpression) != nil
        }
        let avgLength = bullets.map(\.count).reduce(0, +) / max(1, bullets.count)
        return hasExplicitMarker || (bullets.count >= 2 && avgLength <= 72)
    }

    private static func stripBulletPrefix(_ line: String) -> String {
        var current = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let patterns = [
            #"^(?:[-*•·–—]\s+)"#, #"^(?:\[\s*[xX ]?\s*\]\s*)"#,
            #"^(?:\(\d{1,2}\)\s*|\[\d{1,2}\]\s*)"#, #"^(?:\d{1,2}[.)、:：]\s*)"#,
            #"^(?:[①②③④⑤⑥⑦⑧⑨⑩]\s*)"#,
        ]
        var changed = true
        while changed {
            changed = false
            for pattern in patterns {
                if let range = current.range(of: pattern, options: .regularExpression),
                   range.lowerBound == current.startIndex {
                    current = String(current[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                    changed = true
                    break
                }
            }
        }
        return current
    }

    // MARK: - Demo & Quick Scenario Presets

    /// Three bilingual quick-start presets covering negotiation, Japanese keigo apology, and executive update.
    public static func demoPresets(localeCode: String) -> [ComposeBulletPreset] {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh {
            return [
                ComposeBulletPreset(
                    id: "saas_budget_negotiation", title: "跨国 SaaS 预算谈判", subtitle: "英文 · 供应商 · 坚定底线",
                    systemImage: "dollarsign.circle", targetLanguage: .en, relationship: .vendor,
                    culturalStyle: .usDirect, brevity: .firmBoundary, recipientContextHint: "enterprise-sales@cloudvendor.io",
                    bulletsText: "1. 感谢上周的 SaaS 方案演示\n2. Q3 年度预算硬顶为 $45,000，无法超过该上限\n3. 询问下周三 14:00 JST 能否确认最终报价并推进签约\n4. 语气礼貌但坚定，若无法匹配则暂缓至 Q4 再评估"
                ),
                ComposeBulletPreset(
                    id: "jp_reschedule_apology", title: "日企客户改期致歉", subtitle: "日语 · 敬语 · 温和协商",
                    systemImage: "calendar.badge.exclamationmark", targetLanguage: .ja, relationship: .client,
                    culturalStyle: .japaneseKeigo, brevity: .warmConsultative, recipientContextHint: "tanaka@sakura-systems.jp",
                    bulletsText: "1. 为原定 1/12 的阶段评审临时改期诚挚致歉\n2. 说明因核心压测需补充 20% 冗余验证以确保交付质量\n3. 提议改期至下周四 15:30 JST 或周五上午由贵司选择\n4. 承诺本次不产生任何额外费用，感谢理解与支持"
                ),
                ComposeBulletPreset(
                    id: "exec_milestone_brief", title: "高管里程碑汇报", subtitle: "英文 · 高管 · 极简 BLUF",
                    systemImage: "chart.line.uptrend.xyaxis", targetLanguage: .en, relationship: .executive,
                    culturalStyle: .ukDiplomatic, brevity: .crispExecutive, recipientContextHint: "vp-product@global-acme.com",
                    bulletsText: "1. Q1 亚太网关迁移已按期完成，可用性达 99.95%\n2. 实际云成本控制在 $120,000，较原预算节省 12%\n3. 需您在 2027-01-15 前审批 Phase 2 灰度放量计划"
                ),
            ]
        }
        return [
            ComposeBulletPreset(
                id: "saas_budget_negotiation", title: "SaaS Budget Negotiation", subtitle: "English · Vendor · Firm",
                systemImage: "dollarsign.circle", targetLanguage: .en, relationship: .vendor,
                culturalStyle: .usDirect, brevity: .firmBoundary, recipientContextHint: "enterprise-sales@cloudvendor.io",
                bulletsText: "1. Thank them for last week's enterprise SaaS walkthrough\n2. Q3 annual budget cap is strictly $45,000 with zero flexibility above that line\n3. Ask if next Wednesday 14:00 JST works to lock pricing and move to signature\n4. Keep tone courteous yet firm, leaving room to revisit in Q4 if gap remains"
            ),
            ComposeBulletPreset(
                id: "jp_reschedule_apology", title: "Japanese Client Reschedule", subtitle: "Japanese · Keigo · Warm",
                systemImage: "calendar.badge.exclamationmark", targetLanguage: .ja, relationship: .client,
                culturalStyle: .japaneseKeigo, brevity: .warmConsultative, recipientContextHint: "tanaka@sakura-systems.jp",
                bulletsText: "1. Sincerely apologize for rescheduling the milestone review originally set for 1/12\n2. Explain we are adding 20% extra load-testing coverage to guarantee release quality\n3. Propose moving the session to next Thursday 15:30 JST or Friday morning at their convenience\n4. Confirm zero additional cost and express gratitude for their partnership"
            ),
            ComposeBulletPreset(
                id: "exec_milestone_brief", title: "Executive Milestone Brief", subtitle: "English · Exec · Crisp",
                systemImage: "chart.line.uptrend.xyaxis", targetLanguage: .en, relationship: .executive,
                culturalStyle: .ukDiplomatic, brevity: .crispExecutive, recipientContextHint: "vp-product@global-acme.com",
                bulletsText: "1. Q1 APAC gateway migration shipped on schedule with 99.95% uptime\n2. Actual cloud spend landed at $120,000, saving 12% vs baseline budget\n3. Requesting executive sign-off on Phase 2 rollout before 2027-01-15"
            ),
        ]
    }

    // MARK: - Prompt Builder

    public static func buildSystemPrompt() -> String {
        """
        You are Plume Mail's Cross-Cultural Email Architect.
        Convert rough native-language bullet notes into a complete, idiomatic business email in the requested target language, accompanied by faithful paragraph-by-paragraph back-translations into the user's native language, bullet coverage verification, and cultural etiquette commentary.
        Output ONLY a single valid JSON object. Never fabricate numbers, prices, dates, or commitments not present in the user's notes. Never append an email signature block (Plume attaches the sender's signature separately).
        """.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func resolveBackTranslationLanguage(
        bullets: [String], uiLocale: String, targetLanguage: TranslationTargetLanguage
    ) -> TranslationTargetLanguage {
        let joined = bullets.joined(separator: "\n")
        if !joined.isEmpty, let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: joined) {
            let lang = TranslationTargetLanguage.from(code: detected)
            if lang != targetLanguage { return lang }
        }
        let uiLang: TranslationTargetLanguage = AppLanguage.from(code: uiLocale) == .zhHans ? .zhHans : .en
        return uiLang != targetLanguage ? uiLang : (targetLanguage == .zhHans ? .en : .zhHans)
    }

    public static func buildPrompt(
        bullets: [String], targetLanguage: TranslationTargetLanguage, relationship: ComposeAudienceRelationship,
        culturalStyle: ComposeCulturalStyle, brevity: ComposeDraftBrevity, recipientTo: String,
        existingSubject: String, uiLocale: String, glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> String {
        let backLang = resolveBackTranslationLanguage(bullets: bullets, uiLocale: uiLocale, targetLanguage: targetLanguage)
        let numberedBullets = bullets.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        let sourceTokens = extractNumericFactTokens(from: numberedBullets)
        let tokensList = sourceTokens.isEmpty ? "None" : sourceTokens.joined(separator: ", ")

        let activeGlossary = glossaryEntries.filter {
            $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let glossaryBlock = activeGlossary.isEmpty ? "None" : activeGlossary.prefix(20).map { entry in
            entry.effectivePreserveOriginal
                ? "- Preserve \"\(entry.source)\" verbatim"
                : "- \"\(entry.source)\" -> \"\(entry.target)\""
        }.joined(separator: "\n")

        let toHint = recipientTo.trimmingCharacters(in: .whitespacesAndNewlines)
        let subjHint = existingSubject.trimmingCharacters(in: .whitespacesAndNewlines)

        return """
        Architect a polished, culturally idiomatic email from the user's rough bullet notes.

        Target Output Language: \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode))
        Back-Translation Verification Language: \(backLang.nativeName) (\(backLang.aiLanguageCode))
        Audience Relationship: \(relationship.promptDirective)
        Cultural Etiquette Style: \(culturalStyle.promptDirective)
        Draft Brevity & Boundary: \(brevity.promptDirective)
        Recipient Context (To): \(toHint.isEmpty ? "(unspecified)" : toHint)
        Existing Subject Context: \(subjHint.isEmpty ? "(none)" : subjHint)

        Mandatory Rules:
        1. Cover EVERY user bullet accurately; do not drop nuances, caveats, or exit options.
        2. Preserve ALL factual numbers, currency amounts, dates, times, and percentages verbatim (do NOT invent extra figures or deadlines): \(tokensList)
        3. Respect active glossary locks:\n\(glossaryBlock)
        4. Structure paragraphs cleanly (salutation/opening, body paragraphs, clear CTA/closing) without adding a signature block ("-- " or name sign-off is handled by Plume).
        5. For each paragraph in `paragraphs`, provide a faithful, literal `back_translation_text` in \(backLang.nativeName) so the author can verify exact meaning and commitment strength.

        User Bullets:
        \(numberedBullets)

        Return ONLY valid JSON matching this schema:
        {
          "generated_subject": "string",
          "subject_back_translation": "string",
          "paragraphs": [{"index": 1, "target_language_text": "string", "back_translation_text": "string"}],
          "bullet_coverage": [{"bullet_index": 1, "covered": true, "mapped_paragraph_index": 2, "note_en": "concise check", "note_zh": "简短核验说明"}],
          "etiquette_note_en": "1-2 sentence English cultural rationale",
          "etiquette_note_zh": "1-2 句中文文化礼仪说明"
        }
        """
    }

    // MARK: - Resilient Response Parser

    public static func parseResponse(
        rawText: String, bullets: [String], targetLanguage: TranslationTargetLanguage,
        relationship: ComposeAudienceRelationship, culturalStyle: ComposeCulturalStyle,
        brevity: ComposeDraftBrevity, glossaryEntries: [TranslationGlossaryEntry] = [],
        source: ComposeBulletsArchitectSource = .liveAi, latencyMs: Int = 0
    ) -> ComposeBulletsArchitectResult {
        struct RawParagraph: Decodable { let index: Int?; let target_language_text: String?; let back_translation_text: String? }
        struct RawCoverage: Decodable { let bullet_index: Int?; let covered: Bool?; let mapped_paragraph_index: Int?; let note_en: String?; let note_zh: String? }
        struct RawPayload: Decodable {
            let generated_subject: String?; let subject: String?; let subject_back_translation: String?
            let paragraphs: [RawParagraph]?; let bullet_coverage: [RawCoverage]?
            let etiquette_note_en: String?; let etiquette_note_zh: String?
        }

        if let jsonStr = unwrapNestedJson(from: rawText),
           let data = jsonStr.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RawPayload.self, from: data) {
            var pairs: [ComposeBilingualParagraphPair] = []
            for (idx, item) in (decoded.paragraphs ?? []).enumerated() {
                let targetText = (item.target_language_text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !targetText.isEmpty else { continue }
                let paraIndex = item.index ?? (pairs.count + 1)
                let backText = (item.back_translation_text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                pairs.append(ComposeBilingualParagraphPair(
                    index: paraIndex > 0 ? paraIndex : (idx + 1),
                    targetLanguageText: targetText,
                    backTranslationText: backText.isEmpty ? targetText : backText
                ))
            }
            if !pairs.isEmpty {
                let subj = firstNonEmpty(decoded.generated_subject, decoded.subject)
                let resolvedSubject = subj.isEmpty ? defaultSubject(for: bullets, targetLanguage: targetLanguage) : subj
                let mappedCov = (decoded.bullet_coverage ?? []).map {
                    ($0.bullet_index, $0.covered, $0.mapped_paragraph_index, $0.note_en, $0.note_zh)
                }
                let combined = ([resolvedSubject] + pairs.map(\.targetLanguageText)).joined(separator: "\n")
                return ComposeBulletsArchitectResult(
                    targetLanguage: targetLanguage, relationship: relationship, culturalStyle: culturalStyle, brevity: brevity,
                    generatedSubject: resolvedSubject,
                    subjectBackTranslation: firstNonEmpty(decoded.subject_back_translation, resolvedSubject),
                    paragraphs: pairs,
                    bulletCoverage: reconcileBulletCoverage(bullets: bullets, rawCoverage: mappedCov, paragraphs: pairs),
                    factChecks: auditNumericFacts(bullets: bullets, generatedText: combined),
                    appliedGlossaryTerms: detectAppliedGlossaryTerms(bullets: bullets, generatedText: combined, entries: glossaryEntries),
                    etiquetteNoteEn: nonEmptyOrNil(decoded.etiquette_note_en) ?? defaultEtiquetteNoteEn(targetLanguage: targetLanguage, culturalStyle: culturalStyle, brevity: brevity),
                    etiquetteNoteZh: nonEmptyOrNil(decoded.etiquette_note_zh) ?? defaultEtiquetteNoteZh(targetLanguage: targetLanguage, culturalStyle: culturalStyle, brevity: brevity),
                    source: source, latencyMs: latencyMs
                )
            }
        }

        let plain = stripCodeFences(rawText).trimmingCharacters(in: .whitespacesAndNewlines)
        if !plain.isEmpty && !plain.hasPrefix("{") {
            let pairs = plain.components(separatedBy: "\n\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .enumerated()
                .map { ComposeBilingualParagraphPair(index: $0.offset + 1, targetLanguageText: $0.element, backTranslationText: $0.element) }
            let subj = defaultSubject(for: bullets, targetLanguage: targetLanguage)
            let combined = ([subj] + pairs.map(\.targetLanguageText)).joined(separator: "\n")
            return ComposeBulletsArchitectResult(
                targetLanguage: targetLanguage, relationship: relationship, culturalStyle: culturalStyle, brevity: brevity,
                generatedSubject: subj, subjectBackTranslation: subj, paragraphs: pairs,
                bulletCoverage: reconcileBulletCoverage(bullets: bullets, rawCoverage: [], paragraphs: pairs),
                factChecks: auditNumericFacts(bullets: bullets, generatedText: combined),
                appliedGlossaryTerms: detectAppliedGlossaryTerms(bullets: bullets, generatedText: combined, entries: glossaryEntries),
                etiquetteNoteEn: defaultEtiquetteNoteEn(targetLanguage: targetLanguage, culturalStyle: culturalStyle, brevity: brevity),
                etiquetteNoteZh: defaultEtiquetteNoteZh(targetLanguage: targetLanguage, culturalStyle: culturalStyle, brevity: brevity),
                source: source, latencyMs: latencyMs
            )
        }

        return fallbackResult(
            bullets: bullets, targetLanguage: targetLanguage, relationship: relationship,
            culturalStyle: culturalStyle, brevity: brevity, recipientTo: "", existingSubject: "",
            glossaryEntries: glossaryEntries, source: .localFallback, uiLocale: "en", latencyMs: latencyMs
        )
    }

    private static func reconcileBulletCoverage(
        bullets: [String],
        rawCoverage: [(bulletIndex: Int?, covered: Bool?, mappedPara: Int?, noteEn: String?, noteZh: String?)],
        paragraphs: [ComposeBilingualParagraphPair]
    ) -> [ComposeBulletCoverageItem] {
        let allParas = paragraphs.map(\.targetLanguageText).joined(separator: "\n")
        return bullets.enumerated().map { idx, bullet in
            let oneBased = idx + 1
            let matched = rawCoverage.first(where: { $0.bulletIndex == oneBased })
            let tokens = extractNumericFactTokens(from: bullet)
            let numericIntact = tokens.allSatisfy { isFactTokenPresent($0, in: allParas) }
            let covered = (matched?.covered ?? true) && numericIntact
            let mappedIdx = matched?.mappedPara ?? (paragraphs.isEmpty ? nil : min(paragraphs.count, oneBased))
            let fallbackEn = covered
                ? (mappedIdx.map { "Mapped to paragraph \($0)" } ?? "Covered in generated email")
                : "Verify point or numeric detail in generated draft"
            let fallbackZh = covered
                ? (mappedIdx.map { "已覆盖于第 \($0) 段" } ?? "已在正文中体现")
                : "请核对本要点或其中的关键数字是否完整体现"
            return ComposeBulletCoverageItem(
                bulletIndex: oneBased, originalBullet: bullet, covered: covered, mappedParagraphIndex: mappedIdx,
                noteEn: nonEmptyOrNil(matched?.noteEn) ?? fallbackEn,
                noteZh: nonEmptyOrNil(matched?.noteZh) ?? fallbackZh
            )
        }
    }

    // MARK: - Bidirectional Numeric / Date / Currency Fact Guard

    /// Extracts numeric, currency, percentage, date, and time tokens from both `bullets` and `generatedText`
    /// and verifies bidirectional integrity (missing tokens vs hallucinated new tokens).
    public static func auditNumericFacts(bullets: [String], generatedText: String) -> [ComposeNumericFactCheckItem] {
        let sourceText = bullets.joined(separator: "\n")
        let sourceTokens = extractNumericFactTokens(from: sourceText)
        let generatedTokens = extractNumericFactTokens(from: generatedText)

        var items: [ComposeNumericFactCheckItem] = []
        var seenIds = Set<String>()

        for token in sourceTokens {
            let item = ComposeNumericFactCheckItem(
                token: token, presentInGenerated: isFactTokenPresent(token, in: generatedText), isHallucinatedInGenerated: false
            )
            if seenIds.insert(item.id).inserted { items.append(item) }
        }
        for genToken in generatedTokens where !isFactTokenPresent(genToken, in: sourceText) {
            let item = ComposeNumericFactCheckItem(token: genToken, presentInGenerated: true, isHallucinatedInGenerated: true)
            if seenIds.insert(item.id).inserted { items.append(item) }
        }
        return items
    }

    public static func extractNumericFactTokens(from text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        let patterns = [
            #"(?:[$€£¥₩￥]|USD|EUR|GBP|JPY|CNY|RMB)\s*\d[\d,]*(?:\.\d+)?(?:\s?[万亿kKmMbB])?"#,
            #"\d[\d,]*(?:\.\d+)?\s*(?:万美元|万元|亿美元|美元|欧元|日元|人民币|USD|EUR|GBP|JPY|CNY|RMB)"#,
            #"\d{1,2}:\d{2}(?:\s?(?:JST|UTC|GMT|PST|PDT|EST|EDT|CST|CET|AM|PM))?"#,
            #"\b20\d{2}[-/]\d{1,2}[-/]\d{1,2}\b"#,
            #"\b\d{1,2}/\d{1,2}(?:/\d{2,4})?\b"#,
            #"\d{1,2}月\d{1,2}[日号]"#,
            #"\d+(?:\.\d+)?%"#,
            #"\bQ[1-4]\b"#,
            #"\b\d{1,3}(?:,\d{3})+(?:\.\d+)?\b"#,
            #"(?<![A-Za-z0-9.])\d+(?:\.\d+)?(?![A-Za-z0-9.])"#,
        ]
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        var occupiedRanges: [NSRange] = []
        var tokens: [String] = []
        var seen = Set<String>()

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            for match in regex.matches(in: text, range: fullRange) {
                let range = match.range
                if occupiedRanges.contains(where: { NSIntersectionRange($0, range).length > 0 }) { continue }
                let raw = nsText.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !raw.isEmpty else { continue }
                occupiedRanges.append(range)
                if seen.insert(raw.lowercased()).inserted { tokens.append(raw) }
            }
        }
        return tokens
    }

    private static func isFactTokenPresent(_ token: String, in targetText: String) -> Bool {
        let normToken = normalizeDigitsAndPunctuation(token)
        let normTarget = normalizeDigitsAndPunctuation(targetText)
        if normTarget.contains(normToken) { return true }
        let compactToken = normToken.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
        let compactTarget = normTarget.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
        if !compactToken.isEmpty && compactTarget.contains(compactToken) { return true }

        let tokenNumbers = extractNormalizedNumericValues(from: normToken)
        if !tokenNumbers.isEmpty {
            let targetNumbers = extractNormalizedNumericValues(from: normTarget)
            if tokenNumbers.allSatisfy({ v in targetNumbers.contains(where: { abs($0 - v) < 0.0001 }) }) { return true }
        }
        if normToken.hasPrefix("q"), normToken.count == 2, let digit = normToken.last {
            if normTarget.contains("第\(digit)季度") || normTarget.contains("第\(digit)四半期") { return true }
        }
        return false
    }

    private static func extractNormalizedNumericValues(from text: String) -> [Double] {
        let pattern = #"(\d[\d,]*(?:\.\d+)?)\s*(万|亿|k|m)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let nsText = text as NSString
        var values: [Double] = []
        for match in regex.matches(in: text, range: NSRange(location: 0, length: nsText.length)) {
            guard match.numberOfRanges >= 2 else { continue }
            let numStr = nsText.substring(with: match.range(at: 1)).replacingOccurrences(of: ",", with: "")
            guard let base = Double(numStr) else { continue }
            var mult = 1.0
            if match.numberOfRanges >= 3, match.range(at: 2).location != NSNotFound {
                switch nsText.substring(with: match.range(at: 2)).lowercased() {
                case "万": mult = 10_000
                case "亿": mult = 100_000_000
                case "k": mult = 1_000
                case "m": mult = 1_000_000
                default: break
                }
            }
            values.append(base * mult)
        }
        return values
    }

    private static func normalizeDigitsAndPunctuation(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.lowercased().unicodeScalars {
            if (0xFF10...0xFF19).contains(scalar.value), let half = UnicodeScalar(scalar.value - 0xFEE0) {
                scalars.append(half)
            } else if scalar.value == 0xFF0E { scalars.append(".") }
            else if scalar.value == 0xFF1A { scalars.append(":") }
            else if scalar.value == 0xFF05 { scalars.append("%") }
            else { scalars.append(scalar) }
        }
        return String(scalars)
    }

    // MARK: - Glossary Term Detection & Assembly

    /// Identifies which enabled glossary terms appear in the notes or generated output.
    public static func detectAppliedGlossaryTerms(
        bullets: [String], generatedText: String, entries: [TranslationGlossaryEntry]
    ) -> [String] {
        let sourceLower = bullets.joined(separator: "\n").lowercased()
        let genLower = generatedText.lowercased()
        var hits: [String] = []
        var seen = Set<String>()

        for entry in entries where entry.isEnabled {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty else { continue }
            let effectiveTarget = entry.effectivePreserveOriginal ? src : entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            if sourceLower.contains(src.lowercased()) || genLower.contains(effectiveTarget.lowercased()) || genLower.contains(src.lowercased()) {
                let label = entry.effectivePreserveOriginal ? src : "\(src) → \(effectiveTarget)"
                if seen.insert(label.lowercased()).inserted { hits.append(label) }
            }
        }
        return hits
    }

    /// Joins generated paragraphs cleanly into a ready-to-insert email body.
    public static func assembleTargetBody(from result: ComposeBulletsArchitectResult) -> String {
        result.paragraphs
            .map { $0.targetLanguageText.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    // MARK: - Deterministic Fallback & Demo Output

    public static func fallbackResult(
        bullets: [String], targetLanguage: TranslationTargetLanguage, relationship: ComposeAudienceRelationship,
        culturalStyle: ComposeCulturalStyle, brevity: ComposeDraftBrevity, recipientTo: String,
        existingSubject: String, glossaryEntries: [TranslationGlossaryEntry] = [],
        source: ComposeBulletsArchitectSource = .demo, uiLocale: String = "en", latencyMs: Int = 180
    ) -> ComposeBulletsArchitectResult {
        let cleanBullets = bullets.isEmpty ? parseUserBullets(from: demoPresets(localeCode: uiLocale).first?.bulletsText ?? "") : bullets
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans
        let recipientName = inferRecipientName(from: recipientTo)
        let subjectPair = buildFallbackSubject(bullets: cleanBullets, existingSubject: existingSubject, targetLanguage: targetLanguage, culturalStyle: culturalStyle, isZhUi: isZhUi)

        var pairs: [ComposeBilingualParagraphPair] = []
        var coverage: [ComposeBulletCoverageItem] = []

        let salutation = buildSalutationPair(recipientName: recipientName, targetLanguage: targetLanguage, relationship: relationship, isZhUi: isZhUi)
        pairs.append(ComposeBilingualParagraphPair(index: 1, targetLanguageText: salutation.target, backTranslationText: salutation.back))

        for (idx, bullet) in cleanBullets.enumerated() {
            let paraIndex = pairs.count + 1
            let rendered = renderFallbackBulletParagraph(
                bullet: bullet, index: idx, total: cleanBullets.count, targetLanguage: targetLanguage,
                culturalStyle: culturalStyle, brevity: brevity, glossaryEntries: glossaryEntries, isZhUi: isZhUi
            )
            pairs.append(ComposeBilingualParagraphPair(index: paraIndex, targetLanguageText: rendered.target, backTranslationText: rendered.back))
            coverage.append(ComposeBulletCoverageItem(
                bulletIndex: idx + 1, originalBullet: bullet, covered: true, mappedParagraphIndex: paraIndex,
                noteEn: "Structured in paragraph \(paraIndex)", noteZh: "已完整架构于第 \(paraIndex) 段"
            ))
        }

        let closing = buildClosingPair(targetLanguage: targetLanguage, culturalStyle: culturalStyle, brevity: brevity, isZhUi: isZhUi)
        pairs.append(ComposeBilingualParagraphPair(index: pairs.count + 1, targetLanguageText: closing.target, backTranslationText: closing.back))

        let combined = ([subjectPair.target] + pairs.map(\.targetLanguageText)).joined(separator: "\n")
        return ComposeBulletsArchitectResult(
            targetLanguage: targetLanguage, relationship: relationship, culturalStyle: culturalStyle, brevity: brevity,
            generatedSubject: subjectPair.target, subjectBackTranslation: subjectPair.back,
            paragraphs: pairs, bulletCoverage: coverage,
            factChecks: auditNumericFacts(bullets: cleanBullets, generatedText: combined),
            appliedGlossaryTerms: detectAppliedGlossaryTerms(bullets: cleanBullets, generatedText: combined, entries: glossaryEntries),
            etiquetteNoteEn: defaultEtiquetteNoteEn(targetLanguage: targetLanguage, culturalStyle: culturalStyle, brevity: brevity),
            etiquetteNoteZh: defaultEtiquetteNoteZh(targetLanguage: targetLanguage, culturalStyle: culturalStyle, brevity: brevity),
            source: source, latencyMs: latencyMs
        )
    }

    // MARK: - Private Fallback Helpers

    private static func inferRecipientName(from recipientTo: String) -> String {
        let trimmed = recipientTo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if let lt = trimmed.firstIndex(of: "<") {
            let namePart = String(trimmed[..<lt]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !namePart.isEmpty { return namePart }
        }
        if let at = trimmed.firstIndex(of: "@") {
            let local = String(trimmed[..<at]).replacingOccurrences(of: ".", with: " ").replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            if !local.isEmpty { return local.capitalized }
        }
        return ""
    }

    private static func buildFallbackSubject(
        bullets: [String], existingSubject: String, targetLanguage: TranslationTargetLanguage,
        culturalStyle: ComposeCulturalStyle, isZhUi: Bool
    ) -> (target: String, back: String) {
        let trimmedSubj = existingSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSubj.isEmpty { return (trimmedSubj, trimmedSubj) }
        let tokens = extractNumericFactTokens(from: bullets.joined(separator: " "))
        let hint = tokens.prefix(2).joined(separator: " · ")
        let suffix = hint.isEmpty ? "" : " (\(hint))"
        let templates: [TranslationTargetLanguage: (target: String, zhBack: String, enBack: String)] = [
            .en: (culturalStyle == .ukDiplomatic ? "Follow-up & Next Steps" : "Alignment & Next Steps", "后续对齐与下一步安排", "Alignment & Next Steps"),
            .ja: ("今後の進行および日程のご相談", "关于后续推进及日程确认的沟通", "Follow-up & Schedule Alignment"),
            .de: ("Abstimmung zum weiteren Vorgehen", "关于后续推进安排的沟通确认", "Alignment on Next Steps"),
            .fr: ("Suivi et prochaines étapes", "后续跟进与下一步安排", "Follow-up and Next Steps"),
            .ko: ("후속 진행 및 일정 확인 요청", "关于后续推进及日程确认的请求", "Follow-up & Schedule Confirmation"),
            .es: ("Seguimiento y próximos pasos", "跟进与下一步安排", "Follow-up and Next Steps"),
            .zhHans: ("关于后续合作及关键节点确认", "关于后续合作及关键节点确认", "Alignment on Key Milestones"),
        ]
        let row = templates[targetLanguage] ?? ("Alignment & Next Steps", "后续对齐与下一步安排", "Alignment & Next Steps")
        return ("\(row.target)\(suffix)", "\(isZhUi ? row.zhBack : row.enBack)\(suffix)")
    }

    private static func buildSalutationPair(
        recipientName: String, targetLanguage: TranslationTargetLanguage,
        relationship: ComposeAudienceRelationship, isZhUi: Bool
    ) -> (target: String, back: String) {
        let name = recipientName.isEmpty ? nil : recipientName
        switch targetLanguage {
        case .en:
            let greet = name.map { "Hi \($0)," } ?? "Hello Team,"
            let lead = relationship == .executive
                ? "Sharing a concise update and the key decision items below."
                : "Thank you for your time and continued collaboration. I wanted to follow up briefly on the points below:"
            return ("\(greet)\n\(lead)", isZhUi ? "\(name ?? "团队")您好，现就以下核心事项向您同步与确认：" : "\(greet) \(lead)")
        case .ja:
            let addr = name.map { "\($0)様" } ?? "ご担当者様"
            let open = relationship == .coldOutreach ? "初めてご連絡いたします。" : "いつも大変お世話になっております。"
            return ("\(addr)\n\(open)下記の件につきましてご連絡いたします。", isZhUi ? "\(addr)：\n承蒙关照，谨就以下事项向您说明与确认：" : "\(addr), thank you for your support. Writing regarding:")
        case .de:
            let addr = name.map { "Sehr geehrte(r) \($0)," } ?? "Sehr geehrte Damen und Herren,"
            return ("\(addr)\nvielen Dank für den Austausch. Gerne möchte ich die folgenden Punkte abstimmen:", isZhUi ? "\(name ?? "尊敬的阁下")您好，现就以下关键事项向您简要同步：" : "\(addr) Aligning on the points below:")
        case .fr:
            let addr = name.map { "Bonjour \($0)," } ?? "Bonjour,"
            return ("\(addr)\nMerci pour nos récents échanges. Voici les éléments à confirmer ensemble :", isZhUi ? "\(name ?? "您好")，感谢协作，现就以下要点向您确认：" : "\(addr) Thank you for your time. Points to align:")
        case .ko:
            let addr = name.map { "\($0) 님께," } ?? "담당자님께,"
            return ("\(addr)\n안녕하세요. 항상 협조해 주셔서 감사합니다. 아래 사항 확인 부탁드립니다.", isZhUi ? "\(name ?? "负责人")您好，感谢一直以来的支持，现沟通以下要点：" : "\(addr) Thank you for your partnership:")
        case .es:
            let addr = name.map { "Estimado/a \($0)," } ?? "Estimado equipo,"
            return ("\(addr)\nGracias por su colaboración. Le comparto los siguientes puntos clave:", isZhUi ? "\(name ?? "团队")您好，感谢配合，现沟通以下要点：" : "\(addr) Sharing the key points below:")
        case .zhHans:
            let addr = name.map { "\($0) 您好，" } ?? "您好，"
            return ("\(addr)\n感谢近期的支持与配合，现将核心沟通要点同步如下：", isZhUi ? "\(addr)感谢近期的支持与配合，现将核心沟通要点同步如下：" : "Hello \(name ?? "Team"), key points below:")
        }
    }

    private static func renderFallbackBulletParagraph(
        bullet: String, index: Int, total: Int, targetLanguage: TranslationTargetLanguage,
        culturalStyle: ComposeCulturalStyle, brevity: ComposeDraftBrevity,
        glossaryEntries: [TranslationGlossaryEntry], isZhUi: Bool
    ) -> (target: String, back: String) {
        let tokens = extractNumericFactTokens(from: bullet)
        var rewritten = bullet
        for entry in glossaryEntries where entry.isEnabled && !entry.effectivePreserveOriginal {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            if !src.isEmpty, !tgt.isEmpty {
                rewritten = rewritten.replacingOccurrences(of: src, with: tgt, options: .caseInsensitive)
            }
        }
        let factNote = tokens.isEmpty ? "" : " [\(tokens.joined(separator: ", "))]"
        let targetText: String
        switch targetLanguage {
        case .en:
            let prefix = (brevity == .firmBoundary && index == total - 1) ? "To be transparent on our boundary: "
                : ((brevity == .warmConsultative || culturalStyle == .ukDiplomatic) ? (index == 0 ? "First, " : "Additionally, ") : "• ")
            targetText = "\(prefix)\(rewritten)\(tokens.isEmpty ? "" : " (Key details: \(tokens.joined(separator: ", ")))")"
        case .ja: targetText = "\(index == 0 ? "まず、" : "また、")\(rewritten)につきまして、ご確認いただけますと幸いです。\(factNote)"
        case .de: targetText = "Punkt \(index + 1): \(rewritten).\(factNote)"
        case .fr: targetText = "Concernant le point \(index + 1) : \(rewritten).\(factNote)"
        case .ko: targetText = "\(index + 1). \(rewritten) 건에 대해 확인 부탁드립니다.\(factNote)"
        case .es: targetText = "En relación con el punto \(index + 1): \(rewritten).\(factNote)"
        case .zhHans: targetText = "\(index + 1). \(rewritten)"
        }
        let backText = isZhUi ? "【要点 \(index + 1) 回译】\(bullet)\(factNote)" : "[Point \(index + 1) back-translation] \(bullet)\(factNote)"
        return (targetText, backText)
    }

    private static func buildClosingPair(
        targetLanguage: TranslationTargetLanguage, culturalStyle: ComposeCulturalStyle,
        brevity: ComposeDraftBrevity, isZhUi: Bool
    ) -> (target: String, back: String) {
        if targetLanguage == .en {
            let text = brevity == .firmBoundary
                ? "Please let us know if these terms align on your side; if not, we completely understand and can revisit next quarter."
                : (culturalStyle == .ukDiplomatic
                    ? "I would be grateful if you could let me know your thoughts when convenient so we may coordinate next steps."
                    : "Please let me know your thoughts and confirm if the proposed schedule works on your side.")
            let zh = brevity == .firmBoundary
                ? "请确认上述条件是否符合贵方预期；如有困难我们也完全理解，可留待下季度再评估。"
                : "请告知您的想法并确认上述时间安排是否方便，以便我们推进下一步。"
            return (text, isZhUi ? zh : text)
        }
        let map: [TranslationTargetLanguage: (t: String, zh: String, en: String)] = [
            .ja: ("お忙しいところ恐れ入りますが、ご確認のほどよろしくお願い申し上げます。", "百忙之中打扰敬请谅解，恳请您拨冗确认，谢谢。", "Thank you kindly for confirming when convenient."),
            .de: ("Für eine kurze Rückmeldung danke ich Ihnen vorab herzlich.\n\nMit freundlichen Grüßen", "提前感谢您的简短回复。此致敬礼。", "Thank you in advance for a brief reply. Kind regards."),
            .fr: ("Je vous remercie par avance pour votre retour et reste à votre disposition.", "提前感谢您的回复，如有需要随时沟通。", "Thank you in advance for your reply."),
            .ko: ("바쁘시겠지만 확인 후 회신 부탁드리며, 항상 감사드립니다.", "百忙之中请您确认后回复，非常感谢。", "Thank you for reviewing when convenient."),
            .es: ("Agradezco de antemano su confirmación para coordinar los siguientes pasos.", "提前感谢您的确认，以便我们协调下一步安排。", "Thank you in advance for confirming next steps."),
            .zhHans: ("烦请抽空确认上述事项并回复，如有任何调整需求请随时告知。顺颂商祺。", "烦请抽空确认上述事项并回复，如有任何调整需求请随时告知。顺颂商祺。", "Please review and confirm at your convenience."),
        ]
        let row = map[targetLanguage] ?? ("Thank you.", "感谢您的回复。", "Thank you.")
        return (row.t, isZhUi ? row.zh : row.en)
    }

    private static func defaultSubject(for bullets: [String], targetLanguage: TranslationTargetLanguage) -> String {
        let first = bullets.first?.prefix(42) ?? ""
        return first.isEmpty ? (targetLanguage == .zhHans ? "沟通与下一步确认" : "Follow-up & Next Steps") : String(first)
    }

    private static func defaultEtiquetteNoteEn(
        targetLanguage: TranslationTargetLanguage, culturalStyle: ComposeCulturalStyle, brevity: ComposeDraftBrevity
    ) -> String {
        "\(culturalStyle.localizedTitle(localeCode: "en")) in \(targetLanguage.nativeName) with \(brevity.localizedTitle(localeCode: "en")) pacing — preserves all factual tokens while leaving a courteous exit."
    }

    private static func defaultEtiquetteNoteZh(
        targetLanguage: TranslationTargetLanguage, culturalStyle: ComposeCulturalStyle, brevity: ComposeDraftBrevity
    ) -> String {
        "已采用\(culturalStyle.localizedTitle(localeCode: "zh-Hans"))（\(targetLanguage.nativeName)）与「\(brevity.localizedTitle(localeCode: "zh-Hans"))」节奏，完整保留关键数字并兼顾礼貌退路。"
    }

    // MARK: - JSON Utilities

    private static func unwrapNestedJson(from rawText: String) -> String? {
        guard let outer = extractJsonObjectString(from: rawText) else { return nil }
        struct Envelope: Decodable { let translated_body: String?; let generated_subject: String? }
        if let data = outer.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(Envelope.self, from: data),
           decoded.generated_subject == nil,
           let nested = decoded.translated_body,
           let inner = extractJsonObjectString(from: nested) {
            return inner
        }
        return outer
    }

    private static func extractJsonObjectString(from rawText: String) -> String? {
        let stripped = stripCodeFences(rawText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let start = stripped.firstIndex(of: "{"), let end = stripped.lastIndex(of: "}"), start < end else { return nil }
        return String(stripped[start...end])
    }

    private static func stripCodeFences(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            text = text.firstIndex(of: "\n").map { String(text[text.index(after: $0)...]) } ?? String(text.dropFirst(3))
        }
        if text.hasSuffix("```") { text = String(text.dropLast(3)) }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func firstNonEmpty(_ values: String?...) -> String {
        for v in values {
            if let t = v?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return t }
        }
        return ""
    }

    private static func nonEmptyOrNil(_ value: String?) -> String? {
        guard let t = value?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }
}
