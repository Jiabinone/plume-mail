import Foundation
import PlumeModels

/// Deterministic paragraph splitter, dirty-hash engine, segmented Responses API prompt builder & parser,
/// local numeric/date/glossary fidelity auditor, voice-DNA loader, and `--demo` mirror translator.
public enum ComposeLiveMirrorEngine: Sendable {
    // MARK: - Paragraph Splitting & Dirty Hashing

    /// Splits a draft body into non-empty aligned paragraphs while preserving single internal line breaks.
    public static func splitIntoParagraphs(_ text: String) -> [String] {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        var paragraphs: [String] = []
        var buffer: [String] = []

        func flushBuffer() {
            let joined = buffer.joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                paragraphs.append(joined)
            }
            buffer.removeAll(keepingCapacity: true)
        }

        for line in lines {
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                flushBuffer()
            } else {
                buffer.append(line)
            }
        }
        flushBuffer()
        return paragraphs
    }

    /// Computes a stable FNV-1a 64-bit hash of whitespace-normalized text for incremental dirty detection.
    public static func contentHash(_ text: String) -> String {
        let normalized = text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard !normalized.isEmpty else { return "" }
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in normalized.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }

    // MARK: - Session Seeding & Demo Fixtures

    @MainActor
    public static func seedSession(
        sessionId: UUID,
        subject: String,
        body: String,
        signature: String? = nil,
        suggestedTarget: TranslationTargetLanguage? = nil,
        localeCode: String,
        isDemo: Bool,
        forceReseed: Bool = false
    ) -> ComposeMirrorSessionSnapshot {
        if !forceReseed, let cached = ComposeLiveMirrorSessionCache.shared.snapshot(for: sessionId) {
            return cached
        }

        let isZhUi = AppLanguage.from(code: localeCode) == .zhHans
        let resolvedTarget = suggestedTarget ?? (isZhUi ? .en : .ja)
        let split = ComposeSignatureHelper.splitBodyAndSignature(body, signature: signature)
        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawParagraphs = splitIntoParagraphs(split.editableBody)

        if rawParagraphs.isEmpty && trimmedSubject.isEmpty && isDemo {
            let demoSnapshot = buildInitialDemoSnapshot(
                sessionId: sessionId,
                targetLanguage: resolvedTarget,
                localeCode: localeCode
            )
            ComposeLiveMirrorSessionCache.shared.save(demoSnapshot)
            return demoSnapshot
        }

        let paragraphs: [ComposeMirrorParagraph]
        if rawParagraphs.isEmpty {
            paragraphs = [ComposeMirrorParagraph(index: 1, sourceText: "", targetText: "")]
        } else {
            paragraphs = rawParagraphs.enumerated().map { idx, text in
                ComposeMirrorParagraph(
                    index: idx + 1,
                    sourceText: text,
                    targetText: "",
                    lastSyncedSourceHash: nil
                )
            }
        }

        let snapshot = ComposeMirrorSessionSnapshot(
            sessionId: sessionId,
            targetLanguage: resolvedTarget,
            register: .businessNeutral,
            syncSubject: true,
            autoSyncEnabled: false,
            sourceSubject: trimmedSubject,
            targetSubject: "",
            lastSyncedSubjectHash: nil,
            paragraphs: paragraphs,
            lastSyncedAt: nil
        )
        ComposeLiveMirrorSessionCache.shared.save(snapshot)
        return snapshot
    }

    @MainActor
    private static func buildInitialDemoSnapshot(
        sessionId: UUID,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> ComposeMirrorSessionSnapshot {
        let isZhUi = AppLanguage.from(code: localeCode) == .zhHans
        let demoSubject = isZhUi
            ? "关于 Plume Mail 企业版 Q2 SLA 续约与 ¥48,500 年度报价确认"
            : "Q2 Plume Mail Enterprise SLA Renewal & $48,500 Annual Quote"

        let demoSources: [String] = isZhUi
            ? [
                "田中先生您好，感谢贵团队本周三对 Plume Mail 与 Responses API 集成方案的详细评审。",
                "结合东京节点 99.95% SLA 可用性保障与 120 席位部署需求，本次年度订阅报价为 $48,500（ARR 锁定期 2 年），支持在 2027-04-15 前完成生产切换。",
                "如条款无误，请于 2027-04-10 前回复确认；我将同步安排技术团队发起测试环境联调。"
            ]
            : [
                "Hi Kenji, thank you and the Tokyo engineering team for reviewing the Plume Mail and Responses API rollout plan on Wednesday.",
                "For 120 enterprise seats with our 99.95% SLA uptime guarantee, the annual subscription remains $48,500 (2-year ARR lock) with production cutover targeted for 2027-04-15.",
                "Please confirm by 2027-04-10 if these terms look good, and I will schedule the staging handoff with our solutions lead."
            ]

        let glossary = TranslationGlossaryStore.shared.enabledEntries
        let register: ComposeMirrorRegister = .businessNeutral
        let segments = demoSources.enumerated().map { ($0.offset + 1, $0.element) }
        let translated = demoTranslate(
            subject: demoSubject,
            segments: segments,
            target: targetLanguage,
            register: register,
            glossary: glossary,
            localeCode: localeCode
        )

        let paragraphs = demoSources.enumerated().map { idx, source in
            let segIndex = idx + 1
            let target = translated.segments[segIndex] ?? ""
            let audit = auditParagraphFidelity(
                source: source,
                target: target,
                glossary: glossary,
                localeCode: localeCode
            )
            return ComposeMirrorParagraph(
                index: segIndex,
                sourceText: source,
                targetText: target,
                lastSyncedSourceHash: contentHash(source),
                isLocked: segIndex == 1,
                isManuallyEdited: false,
                factWarnings: audit.factWarnings,
                matchedGlossaryTerms: audit.matchedTerms,
                missingGlossaryTerms: audit.missingTerms
            )
        }

        return ComposeMirrorSessionSnapshot(
            sessionId: sessionId,
            targetLanguage: targetLanguage,
            register: register,
            syncSubject: true,
            autoSyncEnabled: false,
            sourceSubject: demoSubject,
            targetSubject: translated.subject ?? "",
            lastSyncedSubjectHash: contentHash(demoSubject),
            paragraphs: paragraphs,
            lastSyncedAt: Date()
        )
    }

    // MARK: - Optional Writing Voice DNA Loader

    private struct DiskVoicePersona: Decodable {
        let id: String
        let language_code: String?
        let register_label: String
        let preferred_greeting: String
        let preferred_closing: String
        let cultural_rule: String
    }

    private struct DiskVoiceTraits: Decodable {
        let directness: Int
        let warmth: Int
        let conciseness: Int
        let formality: Int
    }

    private struct DiskVoiceProfile: Decodable {
        let is_enabled: Bool
        let profile_name: String
        let summary: String
        let traits: DiskVoiceTraits
        let language_personas: [DiskVoicePersona]?
    }

    /// Reads the persisted Writing Voice DNA summary if enabled on disk (never touches disk in `--demo`).
    public static func loadActiveVoiceSummary(
        targetLanguage: TranslationTargetLanguage,
        isDemo: Bool,
        localeCode: String
    ) -> ComposeMirrorVoiceSummary? {
        if isDemo {
            let isZh = AppLanguage.from(code: localeCode) == .zhHans
            return ComposeMirrorVoiceSummary(
                profileName: isZh ? "精炼高管商务" : "Crisp Executive",
                summary: isZh
                    ? "结论先行、避免冗长寒暄，保留精确数字与日期。"
                    : "Lead with clear decisions, avoid filler clichés, keep numbers and dates exact.",
                directness: 82,
                warmth: 64,
                conciseness: 86,
                formality: 68
            )
        }

        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let url = base
            .appendingPathComponent("PlumeMail", isDirectory: true)
            .appendingPathComponent("writing-voice-dna.json", isDirectory: false)
        guard let data = try? Data(contentsOf: url),
              let profile = try? JSONDecoder().decode(DiskVoiceProfile.self, from: data),
              profile.is_enabled else {
            return nil
        }

        let persona = profile.language_personas?.first {
            TranslationTargetLanguage.from(code: $0.language_code ?? $0.id) == targetLanguage
        }
        return ComposeMirrorVoiceSummary(
            profileName: profile.profile_name,
            summary: profile.summary,
            directness: profile.traits.directness,
            warmth: profile.traits.warmth,
            conciseness: profile.traits.conciseness,
            formality: profile.traits.formality,
            preferredGreeting: persona?.preferred_greeting,
            preferredClosing: persona?.preferred_closing,
            culturalRule: persona?.cultural_rule
        )
    }

    // MARK: - Segmented Dirty Sync Prompt & Parser

    public static func buildDirtySyncPrompt(
        targetLanguage: TranslationTargetLanguage,
        register: ComposeMirrorRegister,
        subjectToSync: String?,
        dirtyParagraphs: [ComposeMirrorParagraph],
        contextParagraphs: [ComposeMirrorParagraph],
        glossary: [TranslationGlossaryEntry],
        voiceSummary: ComposeMirrorVoiceSummary?,
        uiLocaleCode: String
    ) -> (system: String, user: String) {
        let registerRule: String = switch register {
        case .businessNeutral:
            "Business Neutral: clear, natural, idiomatic international office phrasing."
        case .executiveConcise:
            "Executive Concise: crisp, direct, decision-oriented phrasing without unnecessary fluff."
        case .warmCollaborative:
            "Warm Collaborative: friendly, approachable, partnership-first tone for trusted colleagues or clients."
        case .formalDiplomatic:
            "Formal / Honorific: apply authentic cultural honorifics (Japanese Keigo/丁寧語 e.g. 様, German formal Sie, French formal Vous, Korean 합쇼체, Chinese 商务敬辞)."
        }

        let glossaryRules: String = glossary.isEmpty
            ? "None"
            : glossary.map { entry in
                if entry.effectivePreserveOriginal {
                    return "- Keep \"\(entry.source)\" verbatim"
                }
                return "- Translate \"\(entry.source)\" as \"\(entry.target)\""
            }.joined(separator: "\n")

        let voiceSection: String = if let voice = voiceSummary {
            """
            Active Writing Voice DNA (\(voice.profileName)):
            Summary: \(voice.summary)
            Traits: Directness \(voice.directness)/100, Warmth \(voice.warmth)/100, Conciseness \(voice.conciseness)/100, Formality \(voice.formality)/100
            \(voice.culturalRule.map { "Language Persona Rule: \($0)" } ?? "")
            """
        } else {
            "None"
        }

        let contextSection: String = if contextParagraphs.isEmpty {
            "None"
        } else {
            contextParagraphs.prefix(4).map { para in
                let tgt = para.targetText.trimmingCharacters(in: .whitespacesAndNewlines)
                return "[CONTEXT P\(para.index)] Source: \(para.sourceText)\nCurrent Target: \(tgt.isEmpty ? "(untranslated)" : tgt)"
            }.joined(separator: "\n\n")
        }

        var blocksToTranslate: [String] = []
        if let subj = subjectToSync, !subj.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blocksToTranslate.append("[SUBJ]\n\(subj.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        for para in dirtyParagraphs {
            blocksToTranslate.append("[SEG \(para.index)]\n\(para.sourceText.trimmingCharacters(in: .whitespacesAndNewlines))")
        }

        let system = """
        You are Plume Mail's incremental bilingual mirror-drafting engine.
        Translate ONLY the requested [SUBJ] and [SEG N] blocks into \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        CRITICAL OUTPUT FORMAT:
        - Output ONLY the translated blocks using exact markers `[SUBJ]` (if present in input) and `[SEG N]` matching each input index N.
        - Do NOT include markdown code fences, explanations, notes, or untranslated context blocks.
        - Preserve ALL numbers, prices, currencies, percentages, dates, reference codes, and URLs verbatim.
        - Strictly honor every Glossary Lock rule.
        """

        let user = """
        Target Language: \(targetLanguage.nativeName) (\(targetLanguage.rawValue))
        UI Locale: \(uiLocaleCode)
        Cultural Register: \(registerRule)

        Glossary Locks:
        \(glossaryRules)

        Voice DNA:
        \(voiceSection)

        Read-Only Surrounding Context (for tone/pronoun continuity only — DO NOT output these):
        \(contextSection)

        Blocks to Translate (output exact matching markers):
        \(blocksToTranslate.joined(separator: "\n\n"))
        """
        return (system, user)
    }

    public static func parseSegmentedResponse(
        _ rawText: String,
        expectedIndices: [Int],
        expectSubject: Bool = false
    ) -> (subject: String?, segments: [Int: String]) {
        var cleaned = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            let lines = cleaned.components(separatedBy: "\n")
            if lines.count >= 3 {
                cleaned = lines.dropFirst().dropLast().joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        guard !cleaned.isEmpty else { return (nil, [:]) }

        let lines = cleaned.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        enum MarkerTarget {
            case subject
            case segment(Int)
        }

        var currentTarget: MarkerTarget? = nil
        var subjectLines: [String] = []
        var segmentLines: [Int: [String]] = [:]

        for line in lines {
            if let marker = parseMarkerLine(line) {
                switch marker {
                case .subject:
                    currentTarget = .subject
                case .segment(let idx):
                    currentTarget = .segment(idx)
                }
                continue
            }
            switch currentTarget {
            case .subject:
                subjectLines.append(line)
            case .segment(let idx):
                segmentLines[idx, default: []].append(line)
            case nil:
                break
            }
        }

        var parsedSubject = subjectLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        var parsedSegments: [Int: String] = [:]
        for (idx, segLines) in segmentLines {
            let value = segLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty {
                parsedSegments[idx] = value
            }
        }

        // Resilient fallback when a model omits markers for a single dirty segment.
        if parsedSegments.isEmpty && expectedIndices.count == 1 && !expectSubject {
            parsedSegments[expectedIndices[0]] = cleaned
        } else if parsedSegments.isEmpty && expectedIndices.count > 1 {
            let fallbackChunks = splitIntoParagraphs(cleaned)
            if fallbackChunks.count == expectedIndices.count {
                for (offset, idx) in expectedIndices.enumerated() {
                    parsedSegments[idx] = fallbackChunks[offset]
                }
            }
        }

        if parsedSubject.isEmpty {
            parsedSubject = ""
        }
        return (parsedSubject.isEmpty ? nil : parsedSubject, parsedSegments)
    }

    private enum ParsedMarker {
        case subject
        case segment(Int)
    }

    private static func parseMarkerLine(_ line: String) -> ParsedMarker? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let upper = trimmed.uppercased()
        if upper == "[SUBJ]" || upper == "[SUBJECT]" || upper == "SUBJ:" || upper == "SUBJECT:" {
            return .subject
        }
        guard let regex = try? NSRegularExpression(
            pattern: #"^\[?\s*(?:SEG|SEGMENT|P)\s*#?(\d+)\s*\]?\s*:?$"#,
            options: [.caseInsensitive]
        ) else {
            return nil
        }
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        if let match = regex.firstMatch(in: trimmed, options: [], range: range),
           match.numberOfRanges >= 2,
           let numRange = Range(match.range(at: 1), in: trimmed),
           let number = Int(trimmed[numRange]) {
            return .segment(number)
        }
        return nil
    }

    // MARK: - Numeric / Date / Glossary Fidelity Audit

    public static func auditParagraphFidelity(
        source: String,
        target: String,
        glossary: [TranslationGlossaryEntry],
        localeCode: String
    ) -> (factWarnings: [String], matchedTerms: [String], missingTerms: [String]) {
        let trimmedSource = source.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTarget = target.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSource.isEmpty, !trimmedTarget.isEmpty else {
            return ([], [], [])
        }

        var factWarnings: [String] = []
        var seenTokens = Set<String>()

        func checkFactTokens(pattern: String, normalize: (String) -> String) {
            for raw in extractMatches(in: trimmedSource, pattern: pattern) {
                let canonical = normalize(raw)
                guard !canonical.isEmpty, seenTokens.insert(canonical).inserted else { continue }
                if !targetContainsFactToken(trimmedTarget, raw: raw, canonical: canonical) {
                    factWarnings.append(
                        ComposeLiveMirrorL10n.format("mirror.row.fact_warn_missing_fmt", localeCode: localeCode, raw)
                    )
                }
            }
        }

        checkFactTokens(pattern: #"https?://[^\s\)\]>,"']+"#) {
            $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?")).lowercased()
        }
        checkFactTokens(
            pattern: #"(?:(?:USD|EUR|GBP|JPY|CNY|RMB|SGD|HKD)\s*)?[$€£¥₩]\s*\d+(?:[.,]\d+)*|\b\d+(?:[.,]\d+)*\s*(?:USD|EUR|GBP|JPY|CNY|RMB|SGD|HKD)\b"#
        ) { extractDigits(from: $0) }
        checkFactTokens(pattern: #"\b\d+(?:[.,]\d+)?%"#) {
            $0.replacingOccurrences(of: ",", with: "")
        }
        checkFactTokens(pattern: #"\b20\d{2}[-/]\d{1,2}[-/]\d{1,2}\b|20\d{2}年\d{1,2}月\d{1,2}日?"#) {
            normalizeDate(from: $0)
        }
        for raw in extractMatches(in: trimmedSource, pattern: #"\b\d{2,}(?:[.,]\d+)*\b"#) {
            let digits = extractDigits(from: raw)
            if !digits.isEmpty && !seenTokens.contains(digits) && !seenTokens.contains(where: { $0.contains(digits) }) {
                if seenTokens.insert(digits).inserted && !targetContainsFactToken(trimmedTarget, raw: raw, canonical: digits) {
                    factWarnings.append(
                        ComposeLiveMirrorL10n.format("mirror.row.fact_warn_missing_fmt", localeCode: localeCode, raw)
                    )
                }
            }
        }

        var matchedTerms: [String] = []
        var missingTerms: [String] = []
        for entry in glossary where entry.isEnabled {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty, containsTerm(src, in: trimmedSource) else { continue }
            let expected = entry.effectivePreserveOriginal
                ? src
                : entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !expected.isEmpty else { continue }

            let hit = containsTerm(expected, in: trimmedTarget)
                || (!entry.effectivePreserveOriginal && containsTerm(src, in: trimmedTarget))
            if hit {
                let label = entry.effectivePreserveOriginal ? src : "\(src) → \(expected)"
                if !matchedTerms.contains(label) { matchedTerms.append(label) }
            } else {
                let label = entry.effectivePreserveOriginal ? src : "\(src) → \(expected)"
                if !missingTerms.contains(label) { missingTerms.append(label) }
            }
        }

        return (factWarnings, matchedTerms, missingTerms)
    }

    private static func containsTerm(_ term: String, in haystack: String) -> Bool {
        haystack.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    private static func targetContainsFactToken(_ target: String, raw: String, canonical: String) -> Bool {
        if target.lowercased().contains(canonical.lowercased()) { return true }
        let strippedTarget = target.replacingOccurrences(of: ",", with: "")
        let strippedRaw = raw.replacingOccurrences(of: ",", with: "")
        if strippedTarget.localizedCaseInsensitiveContains(strippedRaw) { return true }
        if strippedTarget.contains(canonical) { return true }
        let targetDates = extractMatches(
            in: target,
            pattern: #"\b20\d{2}[-/]\d{1,2}[-/]\d{1,2}\b|20\d{2}年\d{1,2}月\d{1,2}日?"#
        )
        return targetDates.contains { normalizeDate(from: $0) == canonical }
    }

    private static func extractMatches(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).compactMap {
            Range($0.range, in: text).map { String(text[$0]) }
        }
    }

    private static func extractDigits(from raw: String) -> String {
        raw.filter { $0.isNumber || $0 == "." }.trimmingCharacters(in: CharacterSet(charactersIn: "."))
    }

    private static func normalizeDate(from raw: String) -> String {
        let parts = raw.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
        guard parts.count >= 3 else { return raw }
        return "\(parts[0])-\(Int(parts[1]) ?? 0)-\(Int(parts[2]) ?? 0)"
    }

    // MARK: - Final Draft Composition & Markdown Export

    public static func composeFinalBody(
        paragraphs: [ComposeMirrorParagraph],
        mode: ComposeMirrorApplyMode,
        localeCode: String
    ) -> String {
        let active = paragraphs.filter {
            !$0.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !$0.targetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard !active.isEmpty else { return "" }

        let targetBlocks = active.map { para -> String in
            let tgt = para.targetText.trimmingCharacters(in: .whitespacesAndNewlines)
            return tgt.isEmpty ? para.sourceText.trimmingCharacters(in: .whitespacesAndNewlines) : tgt
        }
        let sourceBlocks = active.map { $0.sourceText.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

        switch mode {
        case .targetOnly:
            return targetBlocks.joined(separator: "\n\n")
        case .bilingualStacked:
            let refTitle = AppLanguage.from(code: localeCode) == .zhHans ? "--- 原文对照 / Reference ---" : "--- Reference ---"
            let targetJoined = targetBlocks.joined(separator: "\n\n")
            let sourceJoined = sourceBlocks.joined(separator: "\n\n")
            if sourceJoined.isEmpty { return targetJoined }
            return "\(targetJoined)\n\n\(refTitle)\n\n\(sourceJoined)"
        case .bilingualInterleaved:
            return active.map { para in
                let src = para.sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
                let tgt = para.targetText.trimmingCharacters(in: .whitespacesAndNewlines)
                if tgt.isEmpty { return src }
                if src.isEmpty { return tgt }
                return "\(tgt)\n\(src)"
            }.joined(separator: "\n\n")
        }
    }

    public static func composeBilingualMarkdown(
        sourceSubject: String,
        targetSubject: String,
        paragraphs: [ComposeMirrorParagraph],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        var lines: [String] = []
        let trimmedSrcSubj = sourceSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTgtSubj = targetSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSrcSubj.isEmpty || !trimmedTgtSubj.isEmpty {
            let title = isZh ? "## 主题 (\(targetLanguage.nativeName))" : "## Subject (\(targetLanguage.nativeName))"
            lines.append(title)
            if !trimmedTgtSubj.isEmpty { lines.append("- **Target:** \(trimmedTgtSubj)") }
            if !trimmedSrcSubj.isEmpty { lines.append("- **Source:** \(trimmedSrcSubj)") }
            lines.append("")
        }
        lines.append("| # | \(isZh ? "母语原稿" : "Native") | \(targetLanguage.nativeName) |")
        lines.append("| --- | --- | --- |")
        for para in paragraphs {
            let src = para.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: "<br>")
            let tgt = para.targetText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: "<br>")
            let status = para.isLocked ? " 🔒" : ""
            lines.append("| P\(para.index)\(status) | \(src) | \(tgt) |")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Deterministic `--demo` Translator

    public static func demoTranslate(
        subject: String?,
        segments: [(Int, String)],
        target: TranslationTargetLanguage,
        register: ComposeMirrorRegister,
        glossary: [TranslationGlossaryEntry],
        localeCode: String
    ) -> (subject: String?, segments: [Int: String]) {
        let translatedSubject = subject.map { raw in
            demoTranslateSingleBlock(raw, isSubject: true, target: target, register: register, glossary: glossary)
        }
        var output: [Int: String] = [:]
        for (idx, text) in segments {
            output[idx] = demoTranslateSingleBlock(
                text,
                isSubject: false,
                target: target,
                register: register,
                glossary: glossary
            )
        }
        return (translatedSubject, output)
    }

    private static func demoTranslateSingleBlock(
        _ raw: String,
        isSubject: Bool,
        target: TranslationTargetLanguage,
        register: ComposeMirrorRegister,
        glossary: [TranslationGlossaryEntry]
    ) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        let facts = extractAllFactSummaryTokens(from: trimmed)
        let enforcedGlossary = applyGlossarySubstitutions(to: trimmed, glossary: glossary)

        if isSubject {
            let factTail = facts.isEmpty ? "" : " (\(facts.joined(separator: " · ")))"
            return switch target {
            case .en:
                register == .executiveConcise
                    ? "Plume Mail Enterprise Q2 SLA Renewal & Quote\(factTail)"
                    : "Confirmation: Plume Mail Enterprise Q2 SLA Renewal\(factTail)"
            case .ja:
                register == .formalDiplomatic
                    ? "【ご確認】Plume Mail エンタープライズ版 Q2 SLA更新・お見積り\(factTail)"
                    : "Plume Mail エンタープライズ版 Q2 SLA更新とお見積りの件\(factTail)"
            case .zhHans:
                "关于 Plume Mail 企业版 Q2 SLA 续约与报价确认\(factTail)"
            case .de:
                "Bestätigung: Plume Mail Enterprise Q2 SLA-Verlängerung\(factTail)"
            case .fr:
                "Confirmation : Renouvellement SLA Enterprise Q2 Plume Mail\(factTail)"
            case .ko:
                "Plume Mail 엔터프라이즈 Q2 SLA 갱신 및 견적 안내\(factTail)"
            case .es:
                "Confirmación: Renovación SLA Enterprise Q2 de Plume Mail\(factTail)"
            }
        }

        let lower = enforcedGlossary.lowercased()
        let isGreetingLike = lower.contains("您好") || lower.contains("hi ") || lower.contains("hello") || lower.contains("dear ") || lower.contains("感谢") || lower.contains("thank you")
        let isPricingLike = lower.contains("$") || lower.contains("¥") || lower.contains("sla") || lower.contains("arr") || lower.contains("%")
        let isClosingLike = lower.contains("回复确认") || lower.contains("confirm") || lower.contains("联调") || lower.contains("staging")

        let factSuffix = facts.isEmpty ? "" : " [\(facts.joined(separator: ", "))]"
        let translatedBody: String
        if isGreetingLike {
            translatedBody = switch (target, register) {
            case (.en, .executiveConcise): "Thank you for reviewing the Plume Mail and Responses API integration plan on Wednesday."
            case (.en, _): "Dear Kenji and team, thank you for your thorough review of the Plume Mail and Responses API integration plan on Wednesday."
            case (.ja, .formalDiplomatic): "田中様、平素より大変お世話になっております。今週水曜日は Plume Mail および Responses API の連携方針をご確認いただき、誠にありがとうございました。"
            case (.ja, _): "田中様、水曜日は Plume Mail と Responses API の連携レビューにお時間をいただきありがとうございました。"
            case (.de, .formalDiplomatic): "Sehr geehrter Herr Tanaka, vielen Dank für Ihre sorgfältige Prüfung des Integrationsplans für Plume Mail und die Responses API am Mittwoch."
            case (.de, _): "Hallo Kenji, vielen Dank an das Team für die Prüfung des Plume Mail- und Responses API-Plans am Mittwoch."
            case (.fr, _): "Bonjour Kenji, merci à toute l'équipe pour l'examen attentif du plan d'intégration Plume Mail et Responses API mercredi."
            case (.ko, _): "다나카 님, 수요일 Plume Mail 및 Responses API 연동 방안을 면밀히 검토해 주셔서 감사합니다."
            case (.es, _): "Hola Kenji, gracias a todo el equipo por revisar el plan de integración de Plume Mail y Responses API el miércoles."
            case (.zhHans, _): "您好，感谢团队本周三对 Plume Mail 与 Responses API 集成方案的详细评审。"
            }
        } else if isPricingLike {
            translatedBody = switch (target, register) {
            case (.en, .executiveConcise): "Enterprise pricing with our Service Level Agreement (SLA) and Annual Recurring Revenue (ARR) commitment covers production cutover with verified metrics:\(factSuffix)."
            case (.en, _): "Based on our Service Level Agreement (SLA) availability commitment and Annual Recurring Revenue (ARR) multi-year structure, the updated terms preserve every commercial milestone:\(factSuffix)."
            case (.ja, .formalDiplomatic): "東京リージョンにおける Service Level Agreement (SLA) の稼働保証および Annual Recurring Revenue (ARR) 契約条件に基づき、年間お見積りと本番移行日程を下記の通りご提示いたします：\(factSuffix)。"
            case (.ja, _): "Service Level Agreement (SLA) 保証および Annual Recurring Revenue (ARR) 条件を踏まえた年間プランと移行スケジュールは以下の通りです：\(factSuffix)。"
            case (.de, _): "Gemäß unserer Service Level Agreement (SLA)-Verfügbarkeitsgarantie und dem Annual Recurring Revenue (ARR)-Rahmen gelten folgende Eckdaten:\(factSuffix)."
            case (.fr, _): "Selon notre garantie Service Level Agreement (SLA) et le cadre Annual Recurring Revenue (ARR), voici les conditions commerciales confirmées :\(factSuffix)."
            case (.ko, _): "Service Level Agreement (SLA) 가용성 보장과 Annual Recurring Revenue (ARR) 약정을 반영한 연간 견적 및 전환 일정은 다음과 같습니다:\(factSuffix)."
            case (.es, _): "Con nuestra garantía Service Level Agreement (SLA) y el acuerdo Annual Recurring Revenue (ARR), confirmamos los términos comerciales y fechas clave:\(factSuffix)."
            case (.zhHans, _): "结合服务级别协议 (SLA) 可用性保障与年度经常性收入 (ARR) 锁定期方案，核心报价与上线节点如下：\(factSuffix)。"
            }
        } else if isClosingLike {
            translatedBody = switch (target, register) {
            case (.en, _): "Please confirm if these terms look good\(factSuffix); we will immediately schedule the staging handoff with our engineering lead."
            case (.ja, .formalDiplomatic): "上記条件にて問題ございませんでしたら、\(factSuffix)までにご返信賜れますと幸いです。確認次第、検証環境の接続テストを手配いたします。"
            case (.ja, _): "内容にご異存なければ\(factSuffix)までにご連絡ください。確認でき次第、検証環境の連携を進めます。"
            case (.de, _): "Bitte bestätigen Sie die Konditionen bis\(factSuffix), damit wir umgehend den Staging-Termin koordinieren können."
            case (.fr, _): "Merci de confirmer votre accord\(factSuffix) afin que nous puissions planifier immédiatement le basculement en préproduction."
            case (.ko, _): "조건에 이상이 없으시면\(factSuffix)까지 회신 부탁드리며, 확인 즉시 스테이징 연동을 진행하겠습니다."
            case (.es, _): "Por favor confirme su aprobación\(factSuffix) para coordinar de inmediato las pruebas en entorno staging."
            case (.zhHans, _): "如上述条款无误，请于\(factSuffix)前回复确认，我将同步安排技术团队开展联调。"
            }
        } else {
            let prefix = switch (target, register) {
            case (.en, .executiveConcise): "[Concise EN] "
            case (.ja, .formalDiplomatic): "【敬語】"
            case (.de, _): "[DE] "
            case (.fr, _): "[FR] "
            case (.ko, _): "[KO] "
            case (.es, _): "[ES] "
            default: ""
            }
            return "\(prefix)\(enforcedGlossary)\(factSuffix.isEmpty ? "" : " · \(facts.joined(separator: ", "))")"
        }

        return applyGlossarySubstitutions(to: translatedBody, glossary: glossary)
    }

    private static func extractAllFactSummaryTokens(from text: String) -> [String] {
        var result: [String] = []
        var seen = Set<String>()
        let patterns = [
            #"https?://[^\s\)\]>,"']+"#,
            #"(?:(?:USD|EUR|GBP|JPY|CNY|RMB|SGD|HKD)\s*)?[$€£¥₩]\s*\d+(?:[.,]\d+)*|\b\d+(?:[.,]\d+)*\s*(?:USD|EUR|GBP|JPY|CNY|RMB|SGD|HKD)\b"#,
            #"\b\d+(?:[.,]\d+)?%"#,
            #"\b20\d{2}[-/]\d{1,2}[-/]\d{1,2}\b|20\d{2}年\d{1,2}月\d{1,2}日?"#,
            #"\b\d{2,}(?:[.,]\d+)*\b"#
        ]
        for pattern in patterns {
            for token in extractMatches(in: text, pattern: pattern) {
                let digits = extractDigits(from: token)
                let key = digits.isEmpty ? token.lowercased() : digits
                if seen.insert(key).inserted {
                    result.append(token)
                }
            }
        }
        return result
    }

    private static func applyGlossarySubstitutions(to text: String, glossary: [TranslationGlossaryEntry]) -> String {
        var current = text
        for entry in glossary where entry.isEnabled && !entry.effectivePreserveOriginal {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty, !tgt.isEmpty else { continue }
            if current.range(of: tgt, options: [.caseInsensitive]) == nil,
               let range = current.range(of: src, options: [.caseInsensitive]) {
                current.replaceSubrange(range, with: tgt)
            }
        }
        return current
    }
}
