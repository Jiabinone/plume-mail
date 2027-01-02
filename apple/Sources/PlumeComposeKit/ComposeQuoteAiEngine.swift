import Foundation
import PlumeModels

/// Pure-Swift engine for boundary-safe multilingual quote profiling, structured prompt construction,
/// resilient JSON parsing, deterministic Fact Guard verification, FNV-1a 6h cache serialization,
/// boundary-preserving tail replacement, and high-fidelity `--demo` multilingual condensation.
public enum ComposeQuoteAiEngine: Sendable {
    private enum FactKind {
        case url, email, date, currency, ticketId, number
    }

    private struct ExtractedFact {
        let kind: FactKind
        let token: String
        let range: Range<String.Index>
    }

    // MARK: - Boundary & Multilingual Chain Profiling

    /// Splits `text` cleanly at the quote boundary so `0..<boundary` is strictly preserved.
    public static func extractQuotedTail(
        from text: String
    ) -> (freshPrefix: String, quotedTail: String, boundaryLineIndex: Int)? {
        let lines = text.components(separatedBy: "\n")
        guard let boundary = ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: lines),
              boundary < lines.count else {
            return nil
        }
        return (
            lines[0..<boundary].joined(separator: "\n"),
            lines[boundary..<lines.count].joined(separator: "\n"),
            boundary
        )
    }

    /// Profiles language mix, quote depth, disclaimer presence, and critical facts in the quoted tail.
    public static func analyzeProfile(in text: String) -> ComposeQuoteChainProfile {
        let lines = text.components(separatedBy: "\n")
        guard let boundary = ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: lines),
              boundary < lines.count else {
            return ComposeQuoteChainProfile(
                hasQuoteBoundary: false,
                boundaryLineIndex: nil,
                freshReplyLineCount: lines.count
            )
        }

        let tailLines = Array(lines[boundary..<lines.count])
        let quotedTail = tailLines.joined(separator: "\n")
        let maxDepth = tailLines.reduce(0) { max($0, ComposeQuoteCleanerEngine.quoteDepth(of: $1)) }

        return ComposeQuoteChainProfile(
            hasQuoteBoundary: true,
            boundaryLineIndex: boundary,
            freshReplyLineCount: boundary,
            quotedLineCount: tailLines.count,
            quotedCharCount: quotedTail.count,
            maxQuoteDepth: maxDepth,
            detectedLanguages: detectLanguages(in: tailLines),
            hasLegalDisclaimer: containsLegalDisclaimer(in: tailLines),
            extractedFacts: extractFactTokens(from: quotedTail).map(\.token)
        )
    }

    /// Replaces only `boundary..<lines.count` with `condensedBlock`, guaranteeing `0..<boundary` is 100% untouched.
    public static func applyingCondensedTail(
        to originalBody: String,
        condensedBlock: String
    ) -> String? {
        let lines = originalBody.components(separatedBy: "\n")
        guard let boundary = ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: lines) else {
            return nil
        }
        let trimmedBlock = condensedBlock.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBlock.isEmpty else { return nil }

        var prefixText = lines[0..<boundary].joined(separator: "\n")
        while prefixText.hasSuffix("\n\n\n") {
            prefixText.removeLast()
        }

        if prefixText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return trimmedBlock
        }
        let separator = prefixText.hasSuffix("\n\n") ? "" : (prefixText.hasSuffix("\n") ? "\n" : "\n\n")
        return prefixText + separator + trimmedBlock
    }

    /// Formats a condensed result into a clean replacement block for the quoted tail.
    public static func buildReplacementTailBlock(
        summaryHeadline: String,
        condensedBlock: String,
        parallelBilingualBlock: String?,
        bilingualLegalNote: String?,
        includeParallel: Bool,
        includeLegalNote: Bool,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        var sections: [String] = [
            ComposeQuoteAiL10n.format("quote_ai.tail.header_fmt", localeCode: localeCode, targetLanguage.nativeName),
        ]

        let cleanHeadline = summaryHeadline.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCondensed = condensedBlock.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanHeadline.isEmpty && !cleanCondensed.contains(cleanHeadline) {
            sections.append(cleanHeadline)
        }
        if !cleanCondensed.isEmpty {
            sections.append(cleanCondensed)
        }

        if includeParallel,
           let parallel = parallelBilingualBlock?.trimmingCharacters(in: .whitespacesAndNewlines),
           !parallel.isEmpty {
            let parallelHeader = ComposeQuoteAiL10n.string("quote_ai.tail.parallel_header", localeCode: localeCode)
            sections.append("\(parallelHeader)\n\(parallel)")
        }

        if includeLegalNote,
           let legal = bilingualLegalNote?.trimmingCharacters(in: .whitespacesAndNewlines),
           !legal.isEmpty {
            sections.append(legal)
        }

        return sections.joined(separator: "\n\n")
    }

    // MARK: - FNV-1a 64-bit Cache Keys & 6h TTL Envelope

    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }

    public static func cacheKey(
        quotedTail: String,
        mode: ComposeQuoteAiMode,
        targetLanguage: TranslationTargetLanguage,
        glossaryFingerprint: String,
        uiLocale: String
    ) -> String {
        let normUi = AppLanguage.from(code: uiLocale) == .zhHans ? "zh-Hans" : "en"
        let material = [normUi, mode.rawValue, targetLanguage.rawValue, glossaryFingerprint, quotedTail]
            .joined(separator: "\u{0000}")
        return "quote_ai_condense_v1:\(fnv1a64Hex(material))"
    }

    public static func encodeCacheEnvelope(_ result: ComposeQuoteAiResult) -> String? {
        guard result.usedLiveAi else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(ComposeQuoteAiCacheEnvelope(result: result)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCacheEnvelope(from json: String, now: Date = Date()) -> ComposeQuoteAiResult? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(ComposeQuoteAiCacheEnvelope.self, from: data),
              !envelope.isExpired(now: now) else {
            return nil
        }
        var res = envelope.result
        res.cached = true
        return res
    }

    // MARK: - Structured Prompt Construction

    public static func buildCondensePrompt(
        profile: ComposeQuoteChainProfile,
        quotedTail: String,
        mode: ComposeQuoteAiMode,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> String {
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans
        let factsSummary = profile.extractedFacts.isEmpty ? "None" : profile.extractedFacts.joined(separator: ", ")

        let activeGlossary = glossaryEntries
            .filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let glossarySummary: String = activeGlossary.isEmpty ? "None" : activeGlossary.prefix(20).map { entry in
            entry.effectivePreserveOriginal ? "- Keep \"\(entry.source)\" verbatim" : "- \"\(entry.source)\" -> \"\(entry.target)\""
        }.joined(separator: "\n")

        let mirrorLanguage: String = {
            if targetLanguage == .zhHans { return "English (en)" }
            if profile.detectedLanguages.contains("ZH") || isZhUi { return "Simplified Chinese (zh-Hans)" }
            return "English (en)"
        }()

        let parallelRule = mode == .bilingualHandoff
            ? "Set \"parallel_bilingual_block\" to a complete, crisp mirror of \"condensed_block\" in \(mirrorLanguage) so both teams can read side-by-side."
            : "Set \"parallel_bilingual_block\" to a brief \(mirrorLanguage) executive mirror when the source thread spans multiple languages, or null if unnecessary."

        let legalRule = (mode == .cleanWithBilingualNotice || profile.hasLegalDisclaimer)
            ? "Because the source thread contains a legal/confidentiality notice, distill it into 1 short bilingual confidentiality footnote in \"bilingual_legal_note\" (e.g. \"[Confidentiality / 保密提示] ...\")."
            : "Set \"bilingual_legal_note\" to null."

        return """
        You are condensing ONLY the quoted email history tail below into a clean, boundary-safe context summary.
        Output ONLY one valid JSON object inside translated_body (no extra prose or markdown fences).

        Mode: \(mode.rawValue) — \(mode.promptInstruction)
        Target output language for summary_headline, condensed_block, preserved_decisions, open_questions: \(targetLanguage.nativeName) (\(targetLanguage.rawValue))
        Detected source languages in quoted thread: \(profile.detectedLanguages.joined(separator: ", "))
        \(parallelRule)
        \(legalRule)

        Strict Integrity Rules:
        1. Preserve EVERY factual token verbatim (numbers, currency amounts, dates, emails, URLs, ticket/PO IDs): \(factsSummary)
        2. Enforce active terminology glossary:\n\(glossarySummary)
        3. Strip redundant reply headers, mobile signatures ("Sent from my iPhone"), and repetitive greetings.
        4. Never invent commitments, dates, or prices not present in the quoted tail.

        Required JSON schema:
        {
          "summary_headline": "1 crisp headline summarizing the prior thread",
          "condensed_block": "clean bulleted prior-context summary in \(targetLanguage.nativeName)",
          "parallel_bilingual_block": "parallel mirror string or null",
          "preserved_decisions": ["up to 4 confirmed decisions"],
          "open_questions": ["up to 3 open asks/questions or empty array"],
          "bilingual_legal_note": "1 concise bilingual confidentiality footnote or null"
        }

        Quoted Thread Tail:
        \(quotedTail)
        """
    }

    // MARK: - Resilient Response Parser

    public static func parseCondenseResponse(
        rawText: String,
        quotedTail: String,
        profile: ComposeQuoteChainProfile,
        mode: ComposeQuoteAiMode,
        targetLanguage: TranslationTargetLanguage,
        glossaryCount: Int,
        usedLiveAi: Bool
    ) -> ComposeQuoteAiResult {
        struct RawOutput: Decodable {
            let summary_headline: String?
            let condensed_block: String?
            let parallel_bilingual_block: String?
            let preserved_decisions: [String]?
            let open_questions: [String]?
            let bilingual_legal_note: String?
            let translated_body: String?
        }

        if let jsonString = unwrapNestedPayloadJson(from: rawText),
           let data = jsonString.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RawOutput.self, from: data) {
            let headline = firstNonEmpty(decoded.summary_headline, "")
            let condensed = firstNonEmpty(decoded.condensed_block, decoded.translated_body, stripCodeFences(rawText))
            let parallel = nonEmptyOrNil(decoded.parallel_bilingual_block)
            let decisions = cleanBulletArray(decoded.preserved_decisions)
            let questions = cleanBulletArray(decoded.open_questions)
            let legalNote = nonEmptyOrNil(decoded.bilingual_legal_note)
            let corpus = [headline, condensed, parallel ?? "", decisions.joined(separator: "\n"), questions.joined(separator: "\n")]
                .joined(separator: "\n")

            return ComposeQuoteAiResult(
                mode: mode, targetLanguage: targetLanguage,
                summaryHeadline: headline, condensedBlock: condensed,
                parallelBilingualBlock: parallel, backTranslation: nil,
                preservedDecisions: decisions, openQuestions: questions, bilingualLegalNote: legalNote,
                originalQuotedChars: quotedTail.count, condensedChars: condensed.count,
                factGuard: verifyFactGuard(expectedFacts: profile.extractedFacts, condensedText: corpus),
                glossaryTermCount: glossaryCount, usedLiveAi: usedLiveAi, cached: false
            )
        }

        let plain = stripCodeFences(rawText).trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = plain.isEmpty ? quotedTail : plain
        return ComposeQuoteAiResult(
            mode: mode, targetLanguage: targetLanguage,
            summaryHeadline: "", condensedBlock: resolved,
            originalQuotedChars: quotedTail.count, condensedChars: resolved.count,
            factGuard: verifyFactGuard(expectedFacts: profile.extractedFacts, condensedText: resolved),
            glossaryTermCount: glossaryCount, usedLiveAi: usedLiveAi, cached: false
        )
    }

    // MARK: - Deterministic Fact Guard

    public static func verifyFactGuard(
        expectedFacts: [String],
        condensedText: String
    ) -> ComposeQuoteAiFactGuard {
        guard !expectedFacts.isEmpty else {
            return ComposeQuoteAiFactGuard(totalFacts: 0, preservedFacts: 0, missingFacts: [], passed: true)
        }
        let lower = condensedText.lowercased()
        let compact = lower.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
        var preserved = 0
        var missing: [String] = []
        for token in expectedFacts {
            if isFactPreserved(token: token, in: condensedText, lower: lower, compact: compact) {
                preserved += 1
            } else {
                missing.append(token)
            }
        }
        return ComposeQuoteAiFactGuard(
            totalFacts: expectedFacts.count,
            preservedFacts: preserved,
            missingFacts: missing,
            passed: missing.isEmpty
        )
    }

    private static func isFactPreserved(token: String, in raw: String, lower: String, compact: String) -> Bool {
        let tokenLower = token.lowercased()
        if lower.contains(tokenLower) { return true }
        let tokenNoComma = tokenLower.replacingOccurrences(of: ",", with: "")
        let tokenCompact = tokenNoComma.replacingOccurrences(of: " ", with: "")
        if !tokenCompact.isEmpty && compact.contains(tokenCompact) { return true }
        let altSlash = tokenLower.replacingOccurrences(of: "-", with: "/")
        let altDash = tokenLower.replacingOccurrences(of: "/", with: "-")
        if lower.contains(altSlash) || lower.contains(altDash) { return true }
        let digits = tokenNoComma.filter { $0.isNumber || $0 == "." }
        if digits.count >= 2 && compact.contains(digits) { return true }
        if ComposeCrossLangEngine.matchesSpelledNumber(token: tokenNoComma, in: lower) { return true }
        return raw.localizedCaseInsensitiveContains(token)
    }

    // MARK: - Demo Multilingual Thread & Local / Offline Condenser

    /// Provides a rich EN + JA + ZH 3-layer quoted reply chain for `--demo` showcasing.
    public static func demoMultilingualQuoteThread(localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let topLines = isZh
            ? [
                "Hi Kenji & Alex，", "",
                "已收到东京与北美两边的最终报价对齐。请按 2027-01-15 节点推进 PO-2027-019 的生产环境切换，我这边今天会同步发起预算会签。",
                "", "祝好，", "嘉彬", "",
            ]
            : [
                "Hi Kenji & Alex,", "",
                "Aligned on both Tokyo and North America numbers. Let's target 2027-01-15 for the PO-2027-019 production cutover; I'll route the final sign-off today.",
                "", "Best,", "Jiabin", "",
            ]
        let sharedTail = [
            "On Thu, Jan 1, 2027 at 10:15 AM Kenji Sato <kenji@tokyo-partner.example> wrote:",
            "> 佐藤です。JP側の上限見積りは JPY 1,280,000（税別）で合意しました。PO-2027-019 の納品検証は 2027-01-15 までに完了予定です。",
            "> 詳細はポータルをご確認ください：https://portal.northstar.example/quotes/PO-2027-019",
            "> > On Wed, Dec 31, 2026 at 4:40 PM Alex Rivera <alex@northstar.example> wrote:",
            "> > North America capacity expansion is locked at $48,500 USD with 99.95% SLA. Please CC legal@northstar.example before signing.",
            "> > > On Tue, Dec 30, 2026 at 11:20 AM 林浩 <haolin@northstar.example> wrote:",
            "> > > 亚太区网关压测已通过，若能在 2027-01-15 前完成双区切换，可节省 18% 跨区带宽费用。",
            ">", "", "",
            "> CONFIDENTIALITY NOTICE: This email and any attachments are privileged and confidential and intended solely for the addressee. Unauthorized review, use, disclosure, or distribution is strictly prohibited. If you received this in error, please notify legal@northstar.example immediately and delete all copies.",
            "> --",
            "> Sent from my iPhone",
        ]
        return (topLines + sharedTail).joined(separator: "\n")
    }

    public static func demoOrLocalCondense(
        quotedTail: String,
        profile: ComposeQuoteChainProfile,
        mode: ComposeQuoteAiMode,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        glossaryCount: Int = 0,
        isDemo: Bool
    ) -> ComposeQuoteAiResult {
        let isBuiltinDemo = quotedTail.contains("PO-2027-019")
            || quotedTail.contains("tokyo-partner.example")
            || quotedTail.contains("northstar.example")

        if isBuiltinDemo {
            return buildBuiltinDemoResult(
                quotedTail: quotedTail, profile: profile, mode: mode,
                targetLanguage: targetLanguage, uiLocale: uiLocale, glossaryCount: glossaryCount
            )
        }
        return buildLocalExtractiveResult(
            quotedTail: quotedTail, profile: profile, mode: mode,
            targetLanguage: targetLanguage, uiLocale: uiLocale, glossaryCount: glossaryCount
        )
    }

    // MARK: - Private Demo & Extractive Builders

    private static func buildBuiltinDemoResult(
        quotedTail: String,
        profile: ComposeQuoteChainProfile,
        mode: ComposeQuoteAiMode,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        glossaryCount: Int
    ) -> ComposeQuoteAiResult {
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans
        let content = demoPayload(mode: mode, targetLanguage: targetLanguage)
        let mirrorLang: TranslationTargetLanguage = (targetLanguage == .zhHans) ? .en : .zhHans
        let mirrorContent = demoPayload(mode: mode, targetLanguage: mirrorLang)

        let parallel: String? = (mode == .bilingualHandoff || profile.isMultilingual)
            ? "\(mirrorContent.headline)\n\(mirrorContent.body)" : nil

        let legalNote: String? = (mode == .cleanWithBilingualNotice || profile.hasLegalDisclaimer)
            ? "Confidentiality / 保密提示: Privileged business correspondence; if received in error, notify legal@northstar.example and delete. / 本邮件含机密信息，误收请联系 legal@northstar.example 并删除。"
            : nil

        let backTranslation: String? = {
            let uiLang = TranslationTargetLanguage.from(code: uiLocale)
            guard targetLanguage != uiLang || mode == .bilingualHandoff else { return nil }
            let native = demoPayload(mode: mode, targetLanguage: uiLang)
            return isZhUi
                ? "【回译核验 · \(targetLanguage.nativeName)】\(native.headline)\n\(native.body)"
                : "[Back-Translation · \(targetLanguage.nativeName)] \(native.headline)\n\(native.body)"
        }()

        let verificationCorpus = [content.headline, content.body, parallel ?? "", legalNote ?? ""].joined(separator: "\n")
        return ComposeQuoteAiResult(
            mode: mode, targetLanguage: targetLanguage,
            summaryHeadline: content.headline, condensedBlock: content.body,
            parallelBilingualBlock: parallel, backTranslation: backTranslation,
            preservedDecisions: content.decisions, openQuestions: content.questions, bilingualLegalNote: legalNote,
            originalQuotedChars: quotedTail.count, condensedChars: content.body.count,
            factGuard: verifyFactGuard(expectedFacts: profile.extractedFacts, condensedText: verificationCorpus),
            glossaryTermCount: glossaryCount, usedLiveAi: false, cached: false
        )
    }

    private static func demoPayload(
        mode: ComposeQuoteAiMode,
        targetLanguage: TranslationTargetLanguage
    ) -> (headline: String, body: String, decisions: [String], questions: [String]) {
        switch targetLanguage {
        case .zhHans:
            switch mode {
            case .executiveRecap, .cleanWithBilingualNotice:
                return (
                    "PO-2027-019 跨区切换前情提要（2027-01-15 节点）",
                    "• [12/30 亚太·林浩 haolin@northstar.example] 压测通过；若于 2027-01-15 前完成双区切换，可节省 18% 跨区带宽成本。\n• [12/31 北美·Alex alex@northstar.example] 北美扩容报价锁定 $48,500 USD（99.95% SLA），签署前需抄送 legal@northstar.example。\n• [01/01 东京·Kenji kenji@tokyo-partner.example] 日本侧上限报价确认为 JPY 1,280,000（不含税），PO-2027-019 交付验收将于 2027-01-15 前完成（门户：https://portal.northstar.example/quotes/PO-2027-019）。",
                    ["北美扩容锁定 $48,500 USD（99.95% SLA）", "日本上限报价确认 JPY 1,280,000", "双区切换可降 18% 带宽成本"],
                    ["签署前需抄送 legal@northstar.example 完成法务归档", "2027-01-15 前完成 PO-2027-019 验收"]
                )
            case .bilingualHandoff:
                return (
                    "跨语种交接摘要：PO-2027-019 报价与 2027-01-15 上线对齐",
                    "• 交付与预算：日本侧 JPY 1,280,000（Kenji <kenji@tokyo-partner.example>）+ 北美侧 $48,500 USD / 99.95% SLA（Alex <alex@northstar.example>）。\n• 架构收益：亚太网关压测已通过（林浩 <haolin@northstar.example>），2027-01-15 前切换可节省 18% 跨区带宽费用。\n• 报价单与法务：PO-2027-019 详情见 https://portal.northstar.example/quotes/PO-2027-019 ，签署前抄送 legal@northstar.example。",
                    ["日方 JPY 1,280,000 与美方 $48,500 USD 报价已对齐", "2027-01-15 切换预计节省 18% 带宽"],
                    ["抄送 legal@northstar.example 走最终用印"]
                )
            case .commitmentsLedger:
                return (
                    "承诺与数字台账 · PO-2027-019",
                    "• 单号与链接：PO-2027-019 · https://portal.northstar.example/quotes/PO-2027-019\n• 预算锁定：北美 $48,500 USD（99.95% SLA）| 日本 JPY 1,280,000（税別）| 带宽降本 18%\n• 关键日期：2027-01-15（交付验收与双区切换截止）\n• 责任联系人：kenji@tokyo-partner.example · alex@northstar.example · haolin@northstar.example · legal@northstar.example",
                    ["$48,500 USD (99.95% SLA)", "JPY 1,280,000", "18% 降本 · 2027-01-15 截止"],
                    ["法务抄送：legal@northstar.example"]
                )
            }
        case .ja:
            return (
                "事前経緯サマリー：PO-2027-019（2027-01-15 切替予定）",
                "• [12/30 林浩 haolin@northstar.example] APAC負荷検証完了。2027-01-15 までの切替で帯域コスト 18% 削減見込。\n• [12/31 Alex alex@northstar.example] 北米拡張費用 $48,500 USD（SLA 99.95%）確定。署名前に legal@northstar.example をCC要。\n• [01/01 佐藤 kenji@tokyo-partner.example] 日本側上限見積 JPY 1,280,000（税別）合意。PO-2027-019 検証は 2027-01-15 完了予定（https://portal.northstar.example/quotes/PO-2027-019）。",
                ["北米 $48,500 USD / SLA 99.95%", "日本側 JPY 1,280,000", "18% コスト削減"],
                ["署名前に legal@northstar.example へCC送付"]
            )
        case .ko:
            return (
                "이전 맥락 요약: PO-2027-019 (2027-01-15 전환 목표)",
                "• [haolin@northstar.example] APAC 부하 테스트 완료 — 2027-01-15 이전 전환 시 대역폭 비용 18% 절감.\n• [alex@northstar.example] 북미 증설 $48,500 USD (99.95% SLA) 확정, 서명 전 legal@northstar.example 참조 필요.\n• [kenji@tokyo-partner.example] 일본 견적 상한 JPY 1,280,000 합의, PO-2027-019 검증 2027-01-15 완료 예정 (https://portal.northstar.example/quotes/PO-2027-019).",
                ["북미 $48,500 USD · 일본 JPY 1,280,000 확정", "99.95% SLA · 18% 절감"],
                ["legal@northstar.example 참조 후 최종 서명"]
            )
        case .fr:
            return (
                "Résumé du contexte : PO-2027-019 (échéance 2027-01-15)",
                "• [haolin@northstar.example] Tests APAC validés : -18% de bande passante si bascule avant le 2027-01-15.\n• [alex@northstar.example] Extension Amérique du Nord fixée à $48,500 USD (SLA 99.95%), mettre legal@northstar.example en copie.\n• [kenji@tokyo-partner.example] Plafond Japon validé à JPY 1,280,000 pour PO-2027-019 (https://portal.northstar.example/quotes/PO-2027-019).",
                ["$48,500 USD & JPY 1,280,000 validés", "SLA 99.95% · -18% coûts"],
                ["Copier legal@northstar.example avant signature"]
            )
        case .de:
            return (
                "Vorgeschichte: PO-2027-019 (Cutover bis 2027-01-15)",
                "• [haolin@northstar.example] APAC-Lasttest bestanden; 18% Bandbreitenersparnis bei Umstellung bis 2027-01-15.\n• [alex@northstar.example] Nordamerika-Ausbau fixiert bei $48,500 USD (99.95% SLA); vor Signatur legal@northstar.example in CC setzen.\n• [kenji@tokyo-partner.example] Japan-Obergrenze JPY 1,280,000 bestätigt (https://portal.northstar.example/quotes/PO-2027-019).",
                ["$48,500 USD & JPY 1,280,000 bestätigt", "99.95% SLA · 18% Ersparnis"],
                ["legal@northstar.example vor Unterzeichnung einbinden"]
            )
        case .es:
            return (
                "Resumen previo: PO-2027-019 (corte 2027-01-15)",
                "• [haolin@northstar.example] Pruebas APAC aprobadas; 18% de ahorro si se migra antes del 2027-01-15.\n• [alex@northstar.example] Expansión Norteamérica cerrada en $48,500 USD (99.95% SLA); copiar a legal@northstar.example.\n• [kenji@tokyo-partner.example] Tope Japón acordado en JPY 1,280,000 para PO-2027-019 (https://portal.northstar.example/quotes/PO-2027-019).",
                ["$48,500 USD y JPY 1,280,000 confirmados", "SLA 99.95% · 18% ahorro"],
                ["Copiar a legal@northstar.example antes de firmar"]
            )
        case .en:
            switch mode {
            case .executiveRecap, .cleanWithBilingualNotice:
                return (
                    "Prior Context: PO-2027-019 Cutover & Pricing Alignment (2027-01-15)",
                    "• [Dec 30 · Lin Hao <haolin@northstar.example>] APAC gateway load test passed; cutting over before 2027-01-15 saves 18% cross-region bandwidth.\n• [Dec 31 · Alex <alex@northstar.example>] North America capacity locked at $48,500 USD (99.95% SLA); CC legal@northstar.example prior to signing.\n• [Jan 1 · Kenji <kenji@tokyo-partner.example>] Japan cap agreed at JPY 1,280,000 (excl. tax), with PO-2027-019 verification due 2027-01-15 (https://portal.northstar.example/quotes/PO-2027-019).",
                    ["NA expansion locked at $48,500 USD (99.95% SLA)", "JP cap agreed at JPY 1,280,000", "18% bandwidth savings by 2027-01-15"],
                    ["CC legal@northstar.example before signature", "Verify PO-2027-019 delivery by 2027-01-15"]
                )
            case .bilingualHandoff:
                return (
                    "Bilingual Handoff: PO-2027-019 & 2027-01-15 Cutover",
                    "• Commercials: JP cap JPY 1,280,000 (kenji@tokyo-partner.example) + NA expansion $48,500 USD at 99.95% SLA (alex@northstar.example).\n• Architecture: APAC tests passed (haolin@northstar.example); 2027-01-15 cutover reduces cross-region bandwidth by 18%.\n• Portal & Legal: Quote PO-2027-019 at https://portal.northstar.example/quotes/PO-2027-019 ; CC legal@northstar.example before signing.",
                    ["JP JPY 1,280,000 & NA $48,500 USD aligned", "18% bandwidth savings targeted for 2027-01-15"],
                    ["Route final sign-off via legal@northstar.example"]
                )
            case .commitmentsLedger:
                return (
                    "Commitments & Numbers Ledger · PO-2027-019",
                    "• Reference: PO-2027-019 · https://portal.northstar.example/quotes/PO-2027-019\n• Financials & SLA: $48,500 USD (99.95% SLA) | JPY 1,280,000 | 18% bandwidth reduction\n• Target Date: 2027-01-15 (delivery verification & dual-region cutover)\n• Owners: kenji@tokyo-partner.example · alex@northstar.example · haolin@northstar.example · legal@northstar.example",
                    ["$48,500 USD (99.95% SLA)", "JPY 1,280,000", "18% savings · 2027-01-15"],
                    ["Legal CC required: legal@northstar.example"]
                )
            }
        }
    }

    private static func buildLocalExtractiveResult(
        quotedTail: String,
        profile: ComposeQuoteChainProfile,
        mode: ComposeQuoteAiMode,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        glossaryCount: Int
    ) -> ComposeQuoteAiResult {
        let cleaned = ComposeQuoteCleanerEngine.analyze(
            text: quotedTail,
            options: QuoteCleanupOptions(
                trimDeepQuotes: false, maxQuoteDepth: 3, stripLegalDisclaimers: true,
                stripMobileFooters: true, collapseExcessBlankLines: true, insertOmissionMarker: false
            ),
            localeCode: uiLocale
        )
        let lines = cleaned.cleanedText
            .components(separatedBy: "\n")
            .map { ComposeQuoteCleanerEngine.strippingQuotePrefix(from: $0) }
            .filter { !$0.isEmpty && !$0.allSatisfy({ $0 == "-" || $0 == "_" }) }

        let body = lines.isEmpty ? quotedTail : lines.prefix(6).map { "• \($0)" }.joined(separator: "\n")
        let headline = targetLanguage == .zhHans
            ? "前情提要（本地提取 · \(profile.detectedLanguages.joined(separator: "/"))）"
            : "Prior Context (Local Extractive · \(profile.detectedLanguages.joined(separator: "/")))"

        let legalNote: String? = (mode == .cleanWithBilingualNotice || profile.hasLegalDisclaimer)
            ? (targetLanguage == .zhHans
                ? "Confidentiality / 保密提示：本邮件含保密信息，仅供指定收件人查阅；误收请立即删除并通知发件人。"
                : "Confidentiality / 保密提示: Privileged communication intended solely for the addressee; please notify sender and delete if received in error.")
            : nil

        return ComposeQuoteAiResult(
            mode: mode, targetLanguage: targetLanguage,
            summaryHeadline: headline, condensedBlock: body,
            parallelBilingualBlock: nil, backTranslation: nil,
            preservedDecisions: Array(lines.prefix(3)), openQuestions: [], bilingualLegalNote: legalNote,
            originalQuotedChars: quotedTail.count, condensedChars: body.count,
            factGuard: verifyFactGuard(expectedFacts: profile.extractedFacts, condensedText: "\(headline)\n\(body)\n\(legalNote ?? "")"),
            glossaryTermCount: glossaryCount, usedLiveAi: false, cached: false
        )
    }

    // MARK: - Language, Disclaimer & Fact Extraction Helpers

    private static func detectLanguages(in tailLines: [String]) -> [String] {
        var found: [String] = []
        func appendUnique(_ code: String) {
            if !found.contains(code) { found.append(code) }
        }

        for rawLine in tailLines {
            let line = ComposeQuoteCleanerEngine.strippingQuotePrefix(from: rawLine)
            guard !line.isEmpty else { continue }
            let hasKana = line.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x31F0...0x31FF).contains($0.value) }
            let hasHangul = line.unicodeScalars.contains { (0xAC00...0xD7AF).contains($0.value) || (0x1100...0x11FF).contains($0.value) }
            let hasCjk = line.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }

            if hasKana { appendUnique("JA") }
            else if hasHangul { appendUnique("KO") }
            else if hasCjk { appendUnique("ZH") }

            let asciiLetters = line.unicodeScalars.filter { (65...90).contains($0.value) || (97...122).contains($0.value) }.count
            let isHeader = line.lowercased().hasPrefix("sent from my")
                || (line.lowercased().hasPrefix("on ") && line.lowercased().hasSuffix("wrote:"))

            if asciiLetters >= 12 && !isHeader {
                if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: line) {
                    switch TranslationTargetLanguage.from(code: detected) {
                    case .en: appendUnique("EN")
                    case .fr: appendUnique("FR")
                    case .de: appendUnique("DE")
                    case .es: appendUnique("ES")
                    case .ja: appendUnique("JA")
                    case .ko: appendUnique("KO")
                    case .zhHans: if !hasCjk { appendUnique("EN") }
                    }
                } else {
                    appendUnique("EN")
                }
            }
        }
        return found.isEmpty ? ["EN"] : found
    }

    private static func containsLegalDisclaimer(in tailLines: [String]) -> Bool {
        let joined = tailLines
            .map { ComposeQuoteCleanerEngine.strippingQuotePrefix(from: $0) }
            .joined(separator: " ")
            .lowercased()
        let signals = [
            "confidentiality notice", "legal disclaimer", "privileged and confidential",
            "if you are not the intended recipient", "unauthorized review, use, disclosure",
            "保密声明", "免责声明", "机密声明", "仅供指定收件人", "如您误收本邮件",
        ]
        return signals.contains { joined.contains($0) }
    }

    private static func extractFactTokens(from text: String) -> [ExtractedFact] {
        guard !text.isEmpty else { return [] }
        let patterns: [(FactKind, String)] = [
            (.url, #"https?://[^\s<>()\[\]\"']+"#),
            (.email, #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#),
            (.date, #"\b(?:\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[-/]\d{1,2}[-/]\d{2,4})\b"#),
            (.currency, #"(?:[$€£¥₩]\s?\d[\d,]*(?:\.\d+)?|\b(?:USD|EUR|GBP|JPY|CNY|RMB|HKD|SGD)\s?\d[\d,]*(?:\.\d+)?\b)"#),
            (.ticketId, #"\b(?:PO|INV|PR|CASE|TICKET|REQ)-[A-Z0-9]{2,}(?:-[A-Z0-9]+)*\b"#),
            (.number, #"(?<![A-Za-z0-9])\d{1,3}(?:,\d{3})+(?:\.\d+)?%?(?![A-Za-z0-9])|(?<![A-Za-z0-9])\d{2,}(?:\.\d+)?%(?![A-Za-z0-9])"#),
        ]

        var takenRanges: [Range<String.Index>] = []
        var collected: [ExtractedFact] = []
        var seenCanonical: Set<String> = []

        for (kind, pattern) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { continue }
            let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
            for match in regex.matches(in: text, options: [], range: fullRange) {
                guard let swiftRange = Range(match.range, in: text),
                      !takenRanges.contains(where: { $0.overlaps(swiftRange) }) else { continue }
                var token = String(text[swiftRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                if kind == .url { token = trimTrailingUrlPunctuation(token) }
                guard !token.isEmpty else { continue }
                guard seenCanonical.insert(token.lowercased()).inserted else { continue }
                takenRanges.append(swiftRange)
                collected.append(ExtractedFact(kind: kind, token: token, range: swiftRange))
            }
        }
        return collected.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    // MARK: - JSON & String Utilities

    private static func unwrapNestedPayloadJson(from rawText: String) -> String? {
        guard let outer = extractJsonObjectString(from: rawText) else { return nil }
        struct OuterEnvelope: Decodable { let translated_body: String?; let condensed_block: String? }
        if let data = outer.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(OuterEnvelope.self, from: data),
           decoded.condensed_block == nil,
           let nestedBody = decoded.translated_body,
           let inner = extractJsonObjectString(from: nestedBody) {
            return inner
        }
        return outer
    }

    private static func extractJsonObjectString(from rawText: String) -> String? {
        let stripped = stripCodeFences(rawText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let start = stripped.firstIndex(of: "{"),
              let end = stripped.lastIndex(of: "}"),
              start < end else { return nil }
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

    private static func trimTrailingUrlPunctuation(_ raw: String) -> String {
        var value = raw
        let trailing: Set<Character> = [".", ",", ";", ":", "!", "?", ")", "]", "\"", "'", "。"]
        while let last = value.last, trailing.contains(last) { value.removeLast() }
        return value
    }

    private static func cleanBulletArray(_ values: [String]?) -> [String] {
        (values ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private static func firstNonEmpty(_ values: String?...) -> String {
        values.compactMap { nonEmptyOrNil($0) }.first ?? ""
    }

    private static func nonEmptyOrNil(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
