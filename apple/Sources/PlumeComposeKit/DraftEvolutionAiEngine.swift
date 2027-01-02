import Foundation
import PlumeModels

/// Pure Swift engine for deterministic draft fact-drift detection, FNV-1a SQLite cache keys,
/// Responses API prompt construction, resilient JSON parsing, heuristic local audit,
/// and rich `--demo` fixtures for Compose Draft Evolution AI Studio.
public enum DraftEvolutionAiEngine: Sendable {
    private struct ExtractedFactCandidate {
        let kind: DraftFactDriftKind
        let token: String
        let range: Range<String.Index>
    }

    // MARK: - FNV-1a Cache Keys & Envelope Serialization

    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }

    public static func auditCacheKey(
        snapshotSubject: String,
        snapshotBody: String,
        currentSubject: String,
        currentBody: String,
        uiLocaleCode: String
    ) -> String {
        let normLocale = AppLanguage.from(code: uiLocaleCode) == .zhHans ? "zh-Hans" : "en"
        let material = [snapshotSubject, snapshotBody, currentSubject, currentBody].joined(separator: "\u{0000}")
        return "draft_evo_ai:\(fnv1a64Hex(material)):\(normLocale)"
    }

    public static func synthesisCacheKey(
        snapshotSubject: String,
        snapshotBody: String,
        currentSubject: String,
        currentBody: String,
        goal: DraftSynthesisGoal,
        targetLanguage: TranslationTargetLanguage,
        pinnedFactTokens: [String],
        customInstruction: String,
        glossaryFingerprint: String
    ) -> String {
        let pinned = pinnedFactTokens.map { $0.lowercased() }.sorted().joined(separator: "|")
        let material = [
            snapshotSubject, snapshotBody, currentSubject, currentBody,
            pinned, customInstruction.trimmingCharacters(in: .whitespacesAndNewlines), glossaryFingerprint,
        ].joined(separator: "\u{0000}")
        return "draft_evo_syn:\(fnv1a64Hex(material)):\(goal.rawValue):\(targetLanguage.rawValue)"
    }

    public static func encodeEnvelope<T: Codable & Sendable>(_ payload: T) -> String? {
        let envelope = DraftEvolutionCacheEnvelope(payload: payload)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(envelope) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeEnvelope<T: Codable & Sendable>(
        _ type: T.Type,
        from json: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> T? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(DraftEvolutionCacheEnvelope<T>.self, from: data),
              !envelope.isExpired(nowTs: nowTs) else { return nil }
        return envelope.payload
    }

    // MARK: - Deterministic Dropped-Fact & Commitment Guard

    public static func auditFactDrift(
        oldSubject: String,
        oldBody: String,
        newSubject: String,
        newBody: String
    ) -> (items: [DraftFactDriftItem], preservedCount: Int) {
        let oldText = combinedText(subject: oldSubject, body: oldBody)
        let newText = combinedText(subject: newSubject, body: newBody)
        guard !oldText.isEmpty else { return ([], 0) }

        let oldFacts = extractFactCandidates(from: oldText)
        let newFacts = extractFactCandidates(from: newText)
        let newLower = newText.lowercased()
        let newCompactDigits = compactDigitTokens(in: newText)

        var seenKeys = Set<String>()
        var driftItems: [DraftFactDriftItem] = []
        var preservedCount = 0

        for candidate in oldFacts {
            let dedupKey = "\(candidate.kind.rawValue):\(candidate.token.lowercased())"
            guard seenKeys.insert(dedupKey).inserted else { continue }
            if isTokenPreserved(candidate.token, kind: candidate.kind, newLower: newLower, newCompactDigits: newCompactDigits) {
                preservedCount += 1
                continue
            }
            let status: DraftFactDriftStatus = detectAlteration(for: candidate, against: newFacts) ? .altered : .dropped
            driftItems.append(DraftFactDriftItem(
                id: dedupKey,
                kind: candidate.kind,
                token: candidate.token,
                contextSnippet: extractContextSnippet(around: candidate.range, in: oldText),
                status: status
            ))
        }
        return (driftItems, preservedCount)
    }

    public static func verifyFactPreservation(
        expectedTokens: [String],
        synthesizedSubject: String,
        synthesizedBody: String
    ) -> (preserved: [String], missing: [String]) {
        let combined = combinedText(subject: synthesizedSubject, body: synthesizedBody)
        let lower = combined.lowercased()
        let compactDigits = compactDigitTokens(in: combined)

        var preserved: [String] = []
        var missing: [String] = []
        for raw in expectedTokens {
            let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty else { continue }
            if isTokenPreserved(token, kind: inferKind(for: token), newLower: lower, newCompactDigits: compactDigits) {
                preserved.append(token)
            } else {
                missing.append(token)
            }
        }
        return (preserved, missing)
    }

    // MARK: - Prompt Builders (Responses API JSON)

    public static func buildSemanticAuditPrompt(
        snapshot: DraftSnapshot,
        currentSubject: String,
        currentBody: String,
        factDriftItems: [DraftFactDriftItem],
        uiLocaleCode: String
    ) -> String {
        let responseLang = AppLanguage.from(code: uiLocaleCode) == .zhHans ? "Simplified Chinese (简体中文)" : "English"
        let driftSummary = factDriftItems.isEmpty
            ? "None"
            : factDriftItems.prefix(12).map { "[\($0.kind.rawValue)/\($0.status.rawValue)] \($0.token)" }.joined(separator: "; ")

        return """
        You are Plume Mail's Senior Cross-Border Email Communication & Risk Auditor.
        Compare the EARLIER DRAFT SNAPSHOT against the CURRENT LIVE DRAFT.
        Respond in \(responseLang) for all prose fields. Output ONLY a single valid JSON object (no markdown fences).
        Schema:
        {
          "semantic_summary": "2-3 sentences summarizing how intent, clarity, stakes, and tone evolved.",
          "improvements": ["concise bullet 1", "concise bullet 2"],
          "risks": ["concise risk or accidental omission bullet"],
          "cultural_coaching": "1-2 sentences of actionable cross-border business etiquette guidance.",
          "tone_shifts": [
            {"axis": "directness", "direction": "higher|steady|lower", "before_level": 1..5, "after_level": 1..5, "note": "short reason"},
            {"axis": "warmth", "direction": "higher|steady|lower", "before_level": 1..5, "after_level": 1..5, "note": "short reason"},
            {"axis": "formality", "direction": "higher|steady|lower", "before_level": 1..5, "after_level": 1..5, "note": "short reason"},
            {"axis": "clarity", "direction": "higher|steady|lower", "before_level": 1..5, "after_level": 1..5, "note": "short reason"}
          ]
        }
        [EARLIER SNAPSHOT — \(snapshot.source.rawValue)]
        Subject: \(snapshot.subject)
        Body:
        \(snapshot.body)
        [CURRENT LIVE DRAFT]
        Subject: \(currentSubject)
        Body:
        \(currentBody)
        [DETERMINISTIC FACT DRIFT]
        \(driftSummary)
        """
    }

    public static func buildSynthesisPrompt(
        snapshot: DraftSnapshot,
        currentSubject: String,
        currentBody: String,
        goal: DraftSynthesisGoal,
        targetLanguage: TranslationTargetLanguage,
        pinnedFacts: [DraftFactDriftItem],
        customInstruction: String,
        glossaryEntries: [TranslationGlossaryEntry],
        uiLocaleCode: String
    ) -> String {
        let rationaleLang = AppLanguage.from(code: uiLocaleCode) == .zhHans ? "Simplified Chinese (简体中文)" : "English"
        let goalDirective: String = switch goal {
        case .restoreDroppedFacts:
            "Keep the current draft's improved structure while accurately restoring all pinned facts and commitments from the snapshot."
        case .executiveConcise:
            "Synthesize an executive-ready, crisp, scannable draft preserving every verified fact and decision."
        case .diplomaticSoften:
            "Preserve clarity and commitments while softening blunt edges into polite, collaborative cross-border business language."
        case .mergeBestAndLocalize:
            "Merge the strongest clarity from the current draft with essential details from the snapshot and localize naturally."
        }
        let pinnedText = pinnedFacts.isEmpty
            ? "Preserve all numbers, dates, amounts, URLs, emails, and commitments accurately."
            : pinnedFacts.map { "- [\($0.kind.rawValue)] \($0.token) (context: \($0.contextSnippet))" }.joined(separator: "\n")
        let glossarySection = glossaryEntries.isEmpty
            ? "No custom glossary overrides."
            : glossaryEntries.prefix(20).map { entry in
                entry.effectivePreserveOriginal
                    ? "- Keep verbatim: \"\(entry.source)\""
                    : "- Translate \"\(entry.source)\" strictly as \"\(entry.target)\""
            }.joined(separator: "\n")
        let trimmedExtra = customInstruction.trimmingCharacters(in: .whitespacesAndNewlines)

        return """
        You are Plume Mail's Bilingual Executive Draft Synthesizer.
        Goal: \(goalDirective)
        Target output language for subject & body: \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        Write "rationale" in \(rationaleLang). Output ONLY a single valid JSON object (no markdown fences).
        Schema:
        {
          "synthesized_subject": "Final subject in \(targetLanguage.nativeName)",
          "synthesized_body": "Final body in \(targetLanguage.nativeName) with greeting and sign-off",
          "rationale": "1-2 sentences explaining how snapshot details, live draft updates, and pinned facts were combined"
        }
        [PINNED FACTS TO PRESERVE]
        \(pinnedText)
        [GLOSSARY RULES]
        \(glossarySection)
        [EXTRA GUIDANCE]
        \(trimmedExtra.isEmpty ? "None" : trimmedExtra)
        [EARLIER SNAPSHOT]
        Subject: \(snapshot.subject)
        Body:
        \(snapshot.body)
        [CURRENT LIVE DRAFT]
        Subject: \(currentSubject)
        Body:
        \(currentBody)
        """
    }

    // MARK: - Resilient Parsers

    public static func extractJsonObjectString(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") { text = String(text[text.index(after: nl)...]) }
            if let closing = text.range(of: "```", options: .backwards) { text = String(text[..<closing.lowerBound]) }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = text.firstIndex(of: "{") else { return nil }
        var depth = 0, inString = false, escaped = false, idx = start
        while idx < text.endIndex {
            let ch = text[idx]
            if escaped { escaped = false }
            else if ch == "\\" && inString { escaped = true }
            else if ch == "\"" { inString.toggle() }
            else if !inString {
                if ch == "{" { depth += 1 }
                else if ch == "}" {
                    depth -= 1
                    if depth == 0 { return String(text[start...idx]) }
                }
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    public static func parseSemanticAuditResponse(
        rawText: String,
        snapshot: DraftSnapshot,
        currentSubject: String,
        currentBody: String,
        uiLocaleCode: String
    ) -> DraftEvolutionAuditReport {
        let fallback = heuristicAudit(
            snapshot: snapshot, currentSubject: currentSubject,
            currentBody: currentBody, uiLocaleCode: uiLocaleCode
        )
        struct RawTone: Decodable { let axis: String?; let direction: String?; let before_level: Int?; let after_level: Int?; let note: String? }
        struct RawAudit: Decodable { let semantic_summary: String?; let improvements: [String]?; let risks: [String]?; let cultural_coaching: String?; let tone_shifts: [RawTone]? }

        guard let jsonStr = extractJsonObjectString(from: rawText),
              let data = jsonStr.data(using: .utf8),
              let parsed = try? JSONDecoder().decode(RawAudit.self, from: data) else {
            let trimmedRaw = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
            return DraftEvolutionAuditReport(
                semanticSummary: trimmedRaw.isEmpty ? fallback.semanticSummary : String(trimmedRaw.prefix(500)),
                improvements: fallback.improvements, risks: fallback.risks,
                culturalCoaching: fallback.culturalCoaching, toneShifts: fallback.toneShifts,
                factDriftItems: fallback.factDriftItems, preservedFactCount: fallback.preservedFactCount,
                detectedSnapshotLanguageCode: fallback.detectedSnapshotLanguageCode,
                detectedCurrentLanguageCode: fallback.detectedCurrentLanguageCode,
                isHeuristicOnly: false, isDemo: false
            )
        }

        var metricsByAxis: [DraftToneAxis: DraftToneShiftMetric] = [:]
        for item in parsed.tone_shifts ?? [] {
            guard let axisRaw = item.axis?.lowercased(), let axis = DraftToneAxis(rawValue: axisRaw) else { continue }
            let dir = DraftToneShiftDirection(rawValue: item.direction?.lowercased() ?? "") ?? .steady
            let note = (item.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            metricsByAxis[axis] = DraftToneShiftMetric(
                axis: axis, direction: dir,
                beforeLevel: item.before_level ?? 3, afterLevel: item.after_level ?? 3,
                note: note.isEmpty ? axis.localizedTitle(localeCode: uiLocaleCode) : note
            )
        }
        let orderedTones = DraftToneAxis.allCases.map { axis in
            metricsByAxis[axis] ?? fallback.toneShifts.first(where: { $0.axis == axis })!
        }
        let summary = (parsed.semantic_summary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let coaching = (parsed.cultural_coaching ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let improvements = (parsed.improvements ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let risks = (parsed.risks ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

        return DraftEvolutionAuditReport(
            semanticSummary: summary.isEmpty ? fallback.semanticSummary : summary,
            improvements: improvements.isEmpty ? fallback.improvements : improvements,
            risks: risks.isEmpty ? fallback.risks : risks,
            culturalCoaching: coaching.isEmpty ? fallback.culturalCoaching : coaching,
            toneShifts: orderedTones, factDriftItems: fallback.factDriftItems,
            preservedFactCount: fallback.preservedFactCount,
            detectedSnapshotLanguageCode: fallback.detectedSnapshotLanguageCode,
            detectedCurrentLanguageCode: fallback.detectedCurrentLanguageCode,
            isHeuristicOnly: false, isDemo: false
        )
    }

    public static func parseSynthesisResponse(
        rawText: String,
        fallbackSubject: String,
        fallbackBody: String,
        uiLocaleCode: String
    ) -> (subject: String, body: String, rationale: String) {
        struct RawSynthesis: Decodable { let synthesized_subject: String?; let synthesized_body: String?; let rationale: String? }
        let isZh = AppLanguage.from(code: uiLocaleCode) == .zhHans
        let defaultRationale = isZh
            ? "已融合历史快照关键事实与当前草稿表述，并完成目标语言润色。"
            : "Combined key facts from the snapshot with current draft refinements in the target language."

        if let jsonStr = extractJsonObjectString(from: rawText),
           let data = jsonStr.data(using: .utf8),
           let parsed = try? JSONDecoder().decode(RawSynthesis.self, from: data) {
            let subj = (parsed.synthesized_subject ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let body = (parsed.synthesized_body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rat = (parsed.rationale ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return (subj.isEmpty ? fallbackSubject : subj, body.isEmpty ? fallbackBody : body, rat.isEmpty ? defaultRationale : rat)
        }
        let streamParsed = ComposePolishStreamParser.parse(rawText, includeSubject: true)
        let cleanedBody = streamParsed.body.trimmingCharacters(in: .whitespacesAndNewlines)
        return (streamParsed.subject ?? fallbackSubject, cleanedBody.isEmpty ? fallbackBody : cleanedBody, defaultRationale)
    }

    // MARK: - Deterministic Heuristic Local Audit (AI-Disabled Fallback)

    public static func heuristicAudit(
        snapshot: DraftSnapshot,
        currentSubject: String,
        currentBody: String,
        uiLocaleCode: String
    ) -> DraftEvolutionAuditReport {
        let isZh = AppLanguage.from(code: uiLocaleCode) == .zhHans
        let drift = auditFactDrift(oldSubject: snapshot.subject, oldBody: snapshot.body, newSubject: currentSubject, newBody: currentBody)
        let diffStats = DraftDiffEngine.diff(old: snapshot.body, new: currentBody).stats
        let oldWords = max(1, DraftVersionHistoryHelpers.wordCount(for: snapshot.body))
        let newWords = DraftVersionHistoryHelpers.wordCount(for: currentBody)
        let snapLang = detectLanguageCode(for: "\(snapshot.subject)\n\(snapshot.body)", fallback: uiLocaleCode)
        let currLang = detectLanguageCode(for: "\(currentSubject)\n\(currentBody)", fallback: uiLocaleCode)

        let summary: String
        if !diffStats.hasChanges && snapshot.subject == currentSubject {
            summary = isZh
                ? "当前草稿与所选历史快照内容一致，未检测到新增语义变更或事实遗漏。"
                : "The live draft matches the selected snapshot verbatim with no semantic or factual drift."
        } else if isZh {
            summary = "相对历史快照（\(oldWords) 词），当前草稿（\(newWords) 词）新增 \(diffStats.addedWords) 词、删减 \(diffStats.removedWords) 词，共检出 \(drift.items.count) 项遗漏或变更事实、\(drift.preservedCount) 项已保留事实。"
        } else {
            summary = "Compared to the snapshot (\(oldWords) words), the current draft (\(newWords) words) adds \(diffStats.addedWords) and removes \(diffStats.removedWords) words, with \(drift.items.count) drifted/dropped fact(s) and \(drift.preservedCount) preserved fact(s)."
        }

        var improvements: [String] = []
        if newWords < oldWords && diffStats.hasChanges {
            improvements.append(isZh ? "整体篇幅更精炼，减少了冗余铺垫。" : "Tightened overall length for faster executive scanning.")
        } else if diffStats.addedWords > diffStats.removedWords {
            improvements.append(isZh ? "补充了更多上下文与可执行细节。" : "Expanded context and actionable details relative to the earlier draft.")
        }
        if currentSubject != snapshot.subject && !currentSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            improvements.append(isZh ? "主题行已更新，信息指向更明确。" : "Subject line refined to clarify the core ask.")
        }
        if improvements.isEmpty {
            improvements.append(isZh ? "保持了原有的核心结构与段落节奏。" : "Preserved the core structure and greeting/sign-off flow.")
        }

        var risks: [String] = []
        if !drift.items.isEmpty {
            let preview = drift.items.prefix(3).map(\.token).joined(separator: ", ")
            risks.append(isZh ? "有 \(drift.items.count) 项快照中的关键事实被删改：\(preview)。" : "\(drift.items.count) factual item(s) from the snapshot were dropped or altered: \(preview).")
        }
        if snapLang != currLang {
            risks.append(isZh ? "草稿语言发生跨语种切换（\(snapLang) → \(currLang)），建议核对数字与专有名词。" : "Language shifted across drafts (\(snapLang) → \(currLang)); verify numbers and proper nouns.")
        }
        if risks.isEmpty {
            risks.append(isZh ? "未发现明显高风险删改，建议发出前再确认收件人称谓。" : "No high-risk factual omissions detected by local guard.")
        }

        let coaching = isZh
            ? "跨国邮件在精简篇幅时，建议将明确日期、金额与回滚承诺保留在首段或项目符号中，避免收件人理解偏差。"
            : "When tightening cross-border drafts, keep concrete dates, currency figures, and SLA commitments explicit so expectations stay unambiguous."

        return DraftEvolutionAuditReport(
            semanticSummary: summary, improvements: improvements, risks: risks,
            culturalCoaching: coaching,
            toneShifts: heuristicToneMetrics(oldBody: snapshot.body, newBody: currentBody, isZh: isZh),
            factDriftItems: drift.items, preservedFactCount: drift.preservedCount,
            detectedSnapshotLanguageCode: snapLang, detectedCurrentLanguageCode: currLang,
            isHeuristicOnly: true, isDemo: false
        )
    }

    // MARK: - Rich Offline --demo Fixtures

    public static func demoAuditReport(
        snapshot: DraftSnapshot,
        currentSubject: String,
        currentBody: String,
        uiLocaleCode: String
    ) -> DraftEvolutionAuditReport {
        let isZh = AppLanguage.from(code: uiLocaleCode) == .zhHans
        let drift = auditFactDrift(oldSubject: snapshot.subject, oldBody: snapshot.body, newSubject: currentSubject, newBody: currentBody)
        let snapLang = detectLanguageCode(for: "\(snapshot.subject)\n\(snapshot.body)", fallback: uiLocaleCode)
        let currLang = detectLanguageCode(for: "\(currentSubject)\n\(currentBody)", fallback: uiLocaleCode)

        let summary = isZh
            ? "从「\(snapshot.label ?? "早期草稿")」演进到当前草稿，结构从口语化确认升级为条理清晰的可执行议程，行动指向更果断；但需留意历史快照中部分时间节点或承诺细节是否在删改中丢失。"
            : "From '\(snapshot.label ?? "earlier checkpoint")' to the current draft, the message evolved from an informal check-in into an actionable agenda with sharper executive focus—while potentially trimming specific timing or deliverable commitments."

        let improvements = isZh
            ? ["主题行与首段直接明确会议/交付核心诉求，降低收件人阅读成本。", "结构由散文改为编号清单，关键验收项一目了然。"]
            : ["Sharper subject line and opening paragraph front-load the core decision.", "Numbered checklist structure makes deliverables easy to sign off on."]

        var risks = isZh
            ? ["语气更偏直接高效，面对高语境外部客户时可能略显紧凑。"]
            : ["Increased directness may feel brisk for external or high-context stakeholders."]
        if !drift.items.isEmpty {
            let tokens = drift.items.prefix(3).map(\.token).joined(separator: ", ")
            risks.insert(isZh ? "事实守卫检出遗漏/变更项：\(tokens)。" : "Fact Guard flagged dropped/altered details: \(tokens).", at: 0)
        }

        let coaching = isZh
            ? "跨文化商务沟通中，建议在直接抛出议程前增加半句合作致谢，并确保每个时间点附带时区或明确 SLA 承诺。"
            : "For cross-border recipients, pair direct bullet points with a brief collaborative opening and explicit timezone/commitment anchors."

        let toneShifts = [
            DraftToneShiftMetric(axis: .directness, direction: .higher, beforeLevel: 3, afterLevel: 4, note: isZh ? "核心诉求与时间节点更前置" : "Core ask and schedule moved up front"),
            DraftToneShiftMetric(axis: .warmth, direction: .steady, beforeLevel: 3, afterLevel: 3, note: isZh ? "保留了礼貌寒暄与得体收尾" : "Polite greeting and sign-off preserved"),
            DraftToneShiftMetric(axis: .formality, direction: .higher, beforeLevel: 3, afterLevel: 4, note: isZh ? "从口头同步升级为正式评审格式" : "Elevated from casual check-in to formal review"),
            DraftToneShiftMetric(axis: .clarity, direction: .higher, beforeLevel: 3, afterLevel: 5, note: isZh ? "结构化条款显著提升了可读性" : "Structured points substantially boost clarity"),
        ]

        return DraftEvolutionAuditReport(
            semanticSummary: summary, improvements: improvements, risks: risks,
            culturalCoaching: coaching, toneShifts: toneShifts,
            factDriftItems: drift.items, preservedFactCount: drift.preservedCount,
            detectedSnapshotLanguageCode: snapLang, detectedCurrentLanguageCode: currLang,
            isHeuristicOnly: false, isDemo: true
        )
    }

    public static func demoSynthesize(
        snapshot: DraftSnapshot,
        currentSubject: String,
        currentBody: String,
        goal: DraftSynthesisGoal,
        targetLanguage: TranslationTargetLanguage,
        pinnedFacts: [DraftFactDriftItem],
        glossaryEntries: [TranslationGlossaryEntry],
        uiLocaleCode: String
    ) -> DraftEvolutionSynthesisResult {
        let baseSubject = currentSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? snapshot.subject : currentSubject
        let baseBody = currentBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? snapshot.body : currentBody
        let pinnedTokens = pinnedFacts.map(\.token)
        let summaryLine = firstMeaningfulLine(from: baseBody)

        let synthesized = demoDraftPair(
            baseSubject: baseSubject, baseBody: baseBody, summaryLine: summaryLine,
            pinnedTokens: pinnedTokens, goal: goal, targetLanguage: targetLanguage
        )
        let back = demoBackTranslate(
            synthesizedSubject: synthesized.subject, synthesizedBody: synthesized.body,
            targetLanguage: targetLanguage, uiLocaleCode: uiLocaleCode
        )
        let guardResult = verifyFactPreservation(
            expectedTokens: pinnedTokens, synthesizedSubject: synthesized.subject, synthesizedBody: synthesized.body
        )

        let isZh = AppLanguage.from(code: uiLocaleCode) == .zhHans
        let rationale = isZh
            ? "已按「\(goal.localizedTitle(localeCode: uiLocaleCode))」策略融合两版精华，输出\(targetLanguage.nativeName)，并自动保留 \(guardResult.preserved.count) 项已固定事实。"
            : "Synthesized in \(targetLanguage.nativeName) using '\(goal.localizedTitle(localeCode: uiLocaleCode))' while preserving \(guardResult.preserved.count) pinned fact(s)."

        return DraftEvolutionSynthesisResult(
            goal: goal, targetLanguage: targetLanguage,
            synthesizedSubject: synthesized.subject, synthesizedBody: synthesized.body,
            backTranslatedSubject: back.subject, backTranslatedBody: back.body,
            rationale: rationale, preservedFacts: guardResult.preserved, missingFacts: guardResult.missing,
            glossaryAppliedCount: glossaryEntries.count, isDemo: true
        )
    }

    public static func demoBackTranslate(
        synthesizedSubject: String,
        synthesizedBody: String,
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String
    ) -> (subject: String, body: String) {
        if AppLanguage.from(code: uiLocaleCode) == .zhHans {
            return (
                subject: "【回译核验 · \(targetLanguage.nativeName)】\(synthesizedSubject)",
                body: "（回译为简体中文以供核对语义与礼貌度）\n\n\(synthesizedBody)"
            )
        }
        return (
            subject: "[Back-Translation · \(targetLanguage.nativeName)] \(synthesizedSubject)",
            body: "(Back-translated to English for tone & accuracy verification)\n\n\(synthesizedBody)"
        )
    }

    // MARK: - Private Helpers

    private static func demoDraftPair(
        baseSubject: String,
        baseBody: String,
        summaryLine: String,
        pinnedTokens: [String],
        goal: DraftSynthesisGoal,
        targetLanguage: TranslationTargetLanguage
    ) -> (subject: String, body: String) {
        let factEn = pinnedTokens.isEmpty ? "" : "\n\nKey Confirmed Details: \(pinnedTokens.joined(separator: " · "))"
        let factZh = pinnedTokens.isEmpty ? "" : "\n\n补充确认的关键条款：\(pinnedTokens.joined(separator: " · "))"

        switch targetLanguage {
        case .zhHans:
            let prefixes: [DraftSynthesisGoal: String] = [
                .restoreDroppedFacts: "确认更新：", .executiveConcise: "【精炼摘要】",
                .diplomaticSoften: "协同确认：", .mergeBestAndLocalize: "定稿同步：",
            ]
            let subj = baseSubject.isEmpty ? "Q4 产品发布评审时间与关键条款确认" : "\(prefixes[goal] ?? "")\(baseSubject)"
            let body: String = switch goal {
            case .restoreDroppedFacts: "您好，\n\n结合此前沟通要点与最新更新，现将最终确认内容同步如下：\n\n\(baseBody)\(factZh)\n\n如有任何细节需要对齐，欢迎随时回复。\n\n祝好"
            case .executiveConcise: "您好，\n\n以下为本次更新的核心结论与行动项：\n• 核心进展：\(summaryLine)\n• 下一步：请核对时间安排并回复确认。\(factZh)\n\n谢谢！"
            case .diplomaticSoften: "您好，\n\n非常感谢您的耐心与支持。为确保双方节奏顺畅对齐，想与您温和确认以下最新安排：\n\n\(baseBody)\(factZh)\n\n如需微调时间，请随时告知。\n\n顺颂商祺"
            case .mergeBestAndLocalize: "您好，\n\n已将前期关键前提与最新修订合并整理如下，供您查阅：\n\n\(baseBody)\(factZh)\n\n期待您的反馈，祝工作顺利！"
            }
            return (subj, body)
        case .en:
            let prefixes: [DraftSynthesisGoal: String] = [
                .restoreDroppedFacts: "Confirmed Update: ", .executiveConcise: "Executive Summary: ",
                .diplomaticSoften: "Follow-up & Alignment: ", .mergeBestAndLocalize: "Finalized Draft: ",
            ]
            let subj = baseSubject.isEmpty ? "Confirmed: Q4 Launch Review & Key Commitments" : "\(prefixes[goal] ?? "")\(baseSubject)"
            let body: String = switch goal {
            case .restoreDroppedFacts: "Hi there,\n\nCombining our earlier commitments with the latest updates:\n\n\(baseBody)\(factEn)\n\nPlease let me know if anything else needs adjustment.\n\nBest regards"
            case .executiveConcise: "Hi there,\n\nConcise summary for quick sign-off:\n• Key Update: \(summaryLine)\n• Action Requested: Please confirm timeline and deliverables.\(factEn)\n\nBest regards"
            case .diplomaticSoften: "Hi there,\n\nI really appreciate your partnership. To keep expectations smoothly aligned, here is our updated proposal:\n\n\(baseBody)\(factEn)\n\nHappy to adjust the timing if another window works better.\n\nWarm regards"
            case .mergeBestAndLocalize: "Hi there,\n\nSharing the consolidated version combining our earlier context with today's updates:\n\n\(baseBody)\(factEn)\n\nLooking forward to your thoughts!"
            }
            return (subj, body)
        case .ja:
            let suffix = pinnedTokens.isEmpty ? "" : "\n\n【確認事項】\(pinnedTokens.joined(separator: " / "))"
            return ("【ご確認】\(baseSubject.isEmpty ? "Q4リリースレビュー日程のご相談" : baseSubject)",
                    "お世話になっております。\n\n前回の内容と最新の調整事項を統合し、下記の通りご連絡いたします。\n\n\(summaryLine)\(suffix)\n\nご確認のほどよろしくお願いいたします。")
        case .ko:
            let suffix = pinnedTokens.isEmpty ? "" : "\n\n[핵심 확인 사항] \(pinnedTokens.joined(separator: " · "))"
            return ("[확인 요청] \(baseSubject.isEmpty ? "Q4 출시 리뷰 일정 및 주요 사항 안내" : baseSubject)",
                    "안녕하세요,\n\n이전 초안의 핵심 약속과 최신 수정 내용을 반영하여 최종안을 공유드립니다.\n\n\(summaryLine)\(suffix)\n\n검토 후 회신 부탁드립니다. 감사합니다.")
        case .fr:
            let suffix = pinnedTokens.isEmpty ? "" : "\n\nÉléments clés confirmés : \(pinnedTokens.joined(separator: " · "))"
            return ("Mise à jour confirmée : \(baseSubject.isEmpty ? "Revue de lancement Q4" : baseSubject)",
                    "Bonjour,\n\nVeuillez trouver la version consolidée intégrant nos engagements initiaux et les dernières mises à jour :\n\n\(summaryLine)\(suffix)\n\nCordialement")
        case .de:
            let suffix = pinnedTokens.isEmpty ? "" : "\n\nBestätigte Eckpunkte: \(pinnedTokens.joined(separator: " · "))"
            return ("Abgestimmtes Update: \(baseSubject.isEmpty ? "Q4 Launch-Review" : baseSubject)",
                    "Hallo,\n\nanbei die konsolidierte Fassung mit allen bisherigen Zusagen und aktuellen Anpassungen:\n\n\(summaryLine)\(suffix)\n\nViele Grüße")
        case .es:
            let suffix = pinnedTokens.isEmpty ? "" : "\n\nPuntos clave confirmados: \(pinnedTokens.joined(separator: " · "))"
            return ("Actualización confirmada: \(baseSubject.isEmpty ? "Revisión de lanzamiento Q4" : baseSubject)",
                    "Hola,\n\nComparto la versión consolidada que combina los compromisos previos con los ajustes recientes:\n\n\(summaryLine)\(suffix)\n\nSaludos cordiales")
        }
    }

    private static func combinedText(subject: String, body: String) -> String {
        [subject.trimmingCharacters(in: .whitespacesAndNewlines),
         body.trimmingCharacters(in: .whitespacesAndNewlines)]
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    private static func detectLanguageCode(for text: String, fallback: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: trimmed) {
            return detected
        }
        return AppLanguage.from(code: fallback) == .zhHans ? "zh-Hans" : "en"
    }

    private static func firstMeaningfulLine(from text: String) -> String {
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return lines.count >= 2 ? lines[1] : (lines.first ?? text)
    }

    private static func extractFactCandidates(from text: String) -> [ExtractedFactCandidate] {
        let patterns: [(DraftFactDriftKind, String)] = [
            (.email, #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#),
            (.url, #"https?://[^\s<>"'\)\]]+"#),
            (.amount, #"(?:[$€£¥₩]|USD|EUR|GBP|CNY|RMB|JPY)\s*\d[\d,]*(?:\.\d+)?(?:\s*[kKmMbB%])?|\d[\d,]*(?:\.\d+)?\s*(?:%|percent|万|亿|元|美元|欧元)"#),
            (.date, #"\d{4}[-/]\d{1,2}[-/]\d{1,2}|(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\.?\s+\d{1,2}(?:,\s*\d{4})?|\d{1,2}月\d{1,2}日?|\b\d{1,2}:\d{2}(?:\s*(?:AM|PM|am|pm))?\b|\bQ[1-4](?:\s*20\d{2})?\b|\b(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)\b|周[一二三四五六日天]|星期[一二三四五六日天]"#),
            (.commitment, #"\b(?:within\s+\d+\s+(?:hours?|days?|business\s+days?)|by\s+EOD|SLA|NDA|P[0-2]|rollback|refund|guarantee|deadline)\b|SKU-[A-Za-z0-9\-]+|#[0-9]{2,}|(?:承诺|保证|回滚|赔偿|截止|冒烟|全链路)"#),
            (.number, #"\b\d[\d,]*(?:\.\d+)?\b"#),
        ]

        var collected: [ExtractedFactCandidate] = []
        var occupiedRanges: [Range<String.Index>] = []

        for (kind, pattern) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
            for match in regex.matches(in: text, options: [], range: nsRange) {
                guard let range = Range(match.range, in: text), !occupiedRanges.contains(where: { $0.overlaps(range) }) else { continue }
                let token = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !token.isEmpty else { continue }
                occupiedRanges.append(range)
                collected.append(ExtractedFactCandidate(kind: kind, token: token, range: range))
            }
        }
        return collected.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private static func isTokenPreserved(_ token: String, kind: DraftFactDriftKind, newLower: String, newCompactDigits: Set<String>) -> Bool {
        let lowerToken = token.lowercased()
        if newLower.contains(lowerToken) { return true }
        if newLower.replacingOccurrences(of: ",", with: "").contains(lowerToken.replacingOccurrences(of: ",", with: "")) { return true }
        if kind == .amount || kind == .number {
            let digits = digitsOnly(from: token)
            if !digits.isEmpty && newCompactDigits.contains(digits) { return true }
            if !digits.isEmpty && ComposeCrossLangEngine.matchesSpelledNumber(token: digits, in: newLower) {
                return true
            }
        }
        if kind == .commitment, lowerToken.hasPrefix("within ") {
            let digits = digitsOnly(from: token)
            if !digits.isEmpty && (newCompactDigits.contains(digits) || ComposeCrossLangEngine.matchesSpelledNumber(token: digits, in: newLower)) {
                return true
            }
        }
        if let spelledValue = ComposeCrossLangEngine.parseSpelledNumber(token: lowerToken) {
            let arabic = String(spelledValue)
            if newCompactDigits.contains(arabic) { return true }
            if ComposeCrossLangEngine.matchesSpelledNumber(token: arabic, in: newLower) {
                return true
            }
        }
        return false
    }

    private static func detectAlteration(for candidate: ExtractedFactCandidate, against newFacts: [ExtractedFactCandidate]) -> Bool {
        let oldDigits = digitsOnly(from: candidate.token)
        for item in newFacts where item.kind == candidate.kind {
            if !oldDigits.isEmpty && digitsOnly(from: item.token) != oldDigits { return true }
            if candidate.kind == .commitment || candidate.kind == .date { return true }
        }
        return false
    }

    private static func compactDigitTokens(in text: String) -> Set<String> {
        let cleaned = text.replacingOccurrences(of: ",", with: "")
        guard let regex = try? NSRegularExpression(pattern: #"\d+(?:\.\d+)?"#) else { return [] }
        let nsRange = NSRange(cleaned.startIndex..<cleaned.endIndex, in: cleaned)
        var set = Set<String>()
        for match in regex.matches(in: cleaned, range: nsRange) {
            if let r = Range(match.range, in: cleaned) { set.insert(String(cleaned[r])) }
        }
        return set
    }

    private static func digitsOnly(from token: String) -> String {
        token.replacingOccurrences(of: ",", with: "").filter { $0.isNumber || $0 == "." }
    }

    private static func inferKind(for token: String) -> DraftFactDriftKind {
        if token.contains("@") { return .email }
        if token.lowercased().hasPrefix("http") { return .url }
        if token.contains("%") || token.contains("$") || token.contains("€") || token.contains("¥") || token.contains("£") { return .amount }
        if token.contains(":") || token.contains("-") || token.contains("/") || token.contains("月") { return .date }
        if token.allSatisfy({ $0.isNumber || $0 == "," || $0 == "." }) { return .number }
        if ComposeCrossLangEngine.parseSpelledNumber(token: token) != nil { return .number }
        return .commitment
    }

    private static func extractContextSnippet(around range: Range<String.Index>, in text: String) -> String {
        let start = text.index(range.lowerBound, offsetBy: -18, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(range.upperBound, offsetBy: 22, limitedBy: text.endIndex) ?? text.endIndex
        let raw = String(text[start..<end]).replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(start > text.startIndex ? "…" : "")\(raw)\(end < text.endIndex ? "…" : "")"
    }

    private static func heuristicToneMetrics(oldBody: String, newBody: String, isZh: Bool) -> [DraftToneShiftMetric] {
        let bulletPrefixes = ["-", "•", "1.", "2."]
        let bulletCount: (String) -> Int = { text in
            text.components(separatedBy: .newlines).filter { line in
                let t = line.trimmingCharacters(in: .whitespaces)
                return bulletPrefixes.contains(where: { t.hasPrefix($0) })
            }.count
        }
        let politeMarkers = ["please", "thank", "appreciate", "kindly", "warm", "请", "谢谢", "感谢", "麻烦", "祝好", "顺颂"]
        let oldPolite = politeMarkers.filter { oldBody.lowercased().contains($0) }.count
        let newPolite = politeMarkers.filter { newBody.lowercased().contains($0) }.count
        let oldLen = max(1, oldBody.count), newLen = max(1, newBody.count)

        let directDir: DraftToneShiftDirection = newLen < Int(Double(oldLen) * 0.85) ? .higher : (newLen > Int(Double(oldLen) * 1.25) ? .lower : .steady)
        let warmDir: DraftToneShiftDirection = newPolite > oldPolite ? .higher : (newPolite < oldPolite ? .lower : .steady)
        let clarityDir: DraftToneShiftDirection = bulletCount(newBody) > bulletCount(oldBody) ? .higher : (bulletCount(newBody) < bulletCount(oldBody) ? .lower : .steady)

        return [
            DraftToneShiftMetric(axis: .directness, direction: directDir, beforeLevel: 3, afterLevel: directDir == .higher ? 4 : (directDir == .lower ? 2 : 3),
                                 note: isZh ? "基于篇幅浓缩与句式紧凑度估算" : "Estimated from draft length and conciseness"),
            DraftToneShiftMetric(axis: .warmth, direction: warmDir, beforeLevel: 3, afterLevel: warmDir == .higher ? 4 : (warmDir == .lower ? 2 : 3),
                                 note: isZh ? "基于礼貌与致谢措辞密度估算" : "Estimated from courtesy and appreciation cues"),
            DraftToneShiftMetric(axis: .formality, direction: .steady, beforeLevel: 3, afterLevel: 3,
                                 note: isZh ? "整体商务正式度基本保持一致" : "Business register remains steady"),
            DraftToneShiftMetric(axis: .clarity, direction: clarityDir, beforeLevel: 3, afterLevel: clarityDir == .higher ? 4 : (clarityDir == .lower ? 2 : 3),
                                 note: isZh ? "基于结构化条目清晰度估算" : "Estimated from list & structural clarity"),
        ]
    }
}
