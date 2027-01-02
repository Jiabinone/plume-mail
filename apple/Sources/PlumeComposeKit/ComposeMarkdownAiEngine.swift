import Foundation
import PlumeModels

/// Pure-Swift structure-preserving Markdown AST segmentation, AI bilingual prompt/parser,
/// interleaved bilingual Markdown composer, deterministic fallback, and syntax/fact integrity guard.
public enum ComposeMarkdownAiEngine: Sendable {

    // MARK: - Block Segmentation

    /// Splits Markdown into logical blocks while keeping fenced code blocks (` ``` ` / `~~~`)
    /// and horizontal rules frozen verbatim so code is never translated or corrupted.
    public static func segmentMarkdownBlocks(
        _ markdown: String
    ) -> [(kind: ComposeMarkdownBlockKind, raw: String, isFrozen: Bool)] {
        let lines = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")

        var blocks: [(kind: ComposeMarkdownBlockKind, raw: String, isFrozen: Bool)] = []
        var i = 0

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { i += 1; continue }

            if let fencePrefix = matchingFencePrefix(for: trimmed) {
                var codeLines: [String] = [line]
                i += 1
                while i < lines.count {
                    codeLines.append(lines[i])
                    if lines[i].trimmingCharacters(in: .whitespaces).hasPrefix(fencePrefix) { i += 1; break }
                    i += 1
                }
                blocks.append((.codeBlock, codeLines.joined(separator: "\n"), true))
                continue
            }

            if isDivider(trimmed) { blocks.append((.divider, trimmed, true)); i += 1; continue }
            if isHeadingLine(trimmed) { blocks.append((.heading, trimmed, false)); i += 1; continue }

            if isTableStart(lines: lines, index: i) {
                var tableLines: [String] = [line]
                i += 1
                while i < lines.count {
                    let rowTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                    guard !rowTrimmed.isEmpty, rowTrimmed.contains("|") else { break }
                    tableLines.append(lines[i])
                    i += 1
                }
                blocks.append((.table, tableLines.joined(separator: "\n"), false))
                continue
            }

            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = [line]
                i += 1
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix(">") {
                    quoteLines.append(lines[i])
                    i += 1
                }
                blocks.append((.blockquote, quoteLines.joined(separator: "\n"), false))
                continue
            }

            if isListItemLine(trimmed) {
                var itemLines: [String] = [line]
                i += 1
                while i < lines.count {
                    let next = lines[i]
                    let nextTrimmed = next.trimmingCharacters(in: .whitespaces)
                    guard !nextTrimmed.isEmpty, !startsNewBlock(lines: lines, index: i),
                          next.hasPrefix("  ") || next.hasPrefix("\t") else { break }
                    itemLines.append(next)
                    i += 1
                }
                blocks.append((.listItem, itemLines.joined(separator: "\n"), false))
                continue
            }

            var paraLines: [String] = [line]
            i += 1
            while i < lines.count {
                let nextTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                if nextTrimmed.isEmpty || startsNewBlock(lines: lines, index: i) { break }
                paraLines.append(lines[i])
                i += 1
            }
            blocks.append((.paragraph, paraLines.joined(separator: "\n"), false))
        }

        return blocks
    }

    // MARK: - Prompt Builder

    public static func buildTranslationPrompt(
        markdown: String,
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeMarkdownAiTone,
        localeCode: String,
        glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> (system: String, user: String) {
        let feedbackLang = AppLanguage.from(code: localeCode) == .zhHans ? "Simplified Chinese (zh-Hans)" : "English (en)"
        let blocks = segmentMarkdownBlocks(markdown)

        let glossaryRules: String = glossaryEntries.isEmpty ? "None provided." : glossaryEntries.prefix(24).map {
            $0.preserveOriginal ? "- \"\($0.source)\" -> KEEP VERBATIM" : "- \"\($0.source)\" -> \"\($0.target)\""
        }.joined(separator: "\n")

        let system = """
        You are Plume Mail's Markdown Bilingual Email Architect.
        Translate the user's Markdown email blocks into \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        Register / tone: \(tone.rawValue) — \(tone.promptInstruction)
        Write `structure_suggestions` in \(feedbackLang).

        STRICT STRUCTURE & FACT PRESERVATION RULES:
        1. Return ONLY a valid JSON object matching the schema below.
        2. Translate every non-frozen block by its exact `index`. Never merge, split, or drop indices.
        3. Frozen blocks (code blocks, dividers) must NOT be translated or modified.
        4. Preserve exact Markdown markers (`# `, `## `, `- `, `1. `, `> `, `**bold**`, `*italic*`, `[label](url)`, inline `` `code` ``, and table pipes `| ... |` + separator `| --- |`).
        5. Preserve ALL URLs, emails, numbers, percentages (`99.9%`), currencies (`$12,500`), versions, dates (`2027-01-15`), and quarters (`Q3`) verbatim.
        6. Apply locked glossary terms consistently:
        \(glossaryRules)

        Schema:
        {"translated_blocks":[{"index":0,"markdown":"..."}],"tldr_callout":"1-2 sentence summary in \(targetLanguage.nativeName)","structure_suggestions":["up to 3 tips in \(feedbackLang)"]}
        """

        let serializedBlocks = blocks.enumerated().map { idx, block -> String in
            if block.isFrozen {
                return "  {\"index\": \(idx), \"kind\": \"\(block.kind.rawValue)\", \"frozen\": true}"
            }
            return "  {\"index\": \(idx), \"kind\": \"\(block.kind.rawValue)\", \"frozen\": false, \"markdown\": \"\(escapeJson(block.raw))\"}"
        }.joined(separator: ",\n")

        let user = """
        Translate the non-frozen blocks into \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)) using \(tone.rawValue) tone:
        {
          "blocks": [
        \(serializedBlocks)
          ]
        }
        """
        return (system, user)
    }

    // MARK: - Fence-Tolerant AI Response Parser

    public static func parseAiResponse(
        rawText: String,
        sourceMarkdown: String,
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeMarkdownAiTone,
        localeCode: String,
        glossaryAppliedCount: Int = 0
    ) -> ComposeMarkdownAiResult {
        let fallback = buildDeterministicFallback(
            sourceMarkdown: sourceMarkdown,
            targetLanguage: targetLanguage,
            tone: tone,
            localeCode: localeCode,
            glossaryAppliedCount: glossaryAppliedCount
        )
        guard let jsonString = extractJsonObjectString(from: rawText),
              let data = jsonString.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(AiMarkdownJsonPayload.self, from: data) else {
            return fallback
        }

        let segments = segmentMarkdownBlocks(sourceMarkdown)
        guard !segments.isEmpty else { return fallback }

        var aiByIndex: [Int: String] = [:]
        for item in decoded.translatedBlocks ?? [] {
            let cleaned = stripAccidentalCodeFence(item.markdown).trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty { aiByIndex[item.index] = cleaned }
        }
        if segments.contains(where: { !$0.isFrozen }) && aiByIndex.isEmpty {
            return fallback
        }

        let pairs: [ComposeMarkdownBlockPair] = segments.enumerated().map { idx, seg in
            if seg.isFrozen {
                return ComposeMarkdownBlockPair(
                    id: idx, kind: seg.kind, sourceMarkdown: seg.raw, translatedMarkdown: seg.raw, isFrozenLiteral: true
                )
            }
            let fallbackText = idx < fallback.blockPairs.count ? fallback.blockPairs[idx].translatedMarkdown : seg.raw
            return ComposeMarkdownBlockPair(
                id: idx, kind: seg.kind, sourceMarkdown: seg.raw, translatedMarkdown: aiByIndex[idx] ?? fallbackText, isFrozenLiteral: false
            )
        }

        let translatedMarkdown = reconstructMarkdown(from: pairs.map(\.translatedMarkdown), kinds: pairs.map(\.kind))
        let interleavedMarkdown = composeInterleavedMarkdown(from: pairs, targetLanguage: targetLanguage)
        let suggestions = (decoded.structureSuggestions ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let effectiveSuggestions = suggestions.isEmpty ? fallback.structureSuggestions : Array(suggestions.prefix(3))
        let rawTldr = decoded.tldrCallout?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveTldr = (rawTldr?.isEmpty == false) ? rawTldr : fallback.tldrCallout

        return ComposeMarkdownAiResult(
            targetLanguage: targetLanguage,
            tone: tone,
            translatedMarkdown: translatedMarkdown,
            interleavedMarkdown: interleavedMarkdown,
            blockPairs: pairs,
            structureSuggestions: effectiveSuggestions,
            tldrCallout: effectiveTldr,
            integrity: evaluateIntegrity(source: sourceMarkdown, translated: translatedMarkdown),
            source: .ai,
            isFromCache: false,
            glossaryAppliedCount: glossaryAppliedCount
        )
    }

    // MARK: - Interleaved Bilingual Composer & TL;DR Helper

    /// Pairs each translatable block with a clean blockquote translation while keeping frozen code blocks single-instance.
    public static func composeInterleavedMarkdown(
        from pairs: [ComposeMarkdownBlockPair],
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        guard !pairs.isEmpty else { return "" }
        var sections: [String] = []
        sections.reserveCapacity(pairs.count)

        for pair in pairs {
            if pair.isFrozenLiteral { sections.append(pair.sourceMarkdown); continue }
            let src = pair.sourceMarkdown.trimmingCharacters(in: .whitespacesAndNewlines)
            let dst = pair.translatedMarkdown.trimmingCharacters(in: .whitespacesAndNewlines)
            if dst.isEmpty || dst == src { sections.append(src); continue }

            switch pair.kind {
            case .heading:
                sections.append("\(src)\n\n> **\(targetLanguage.nativeName):** \(stripHeadingPrefix(dst))")
            case .listItem:
                sections.append("\(src)\n\n> *(\(targetLanguage.nativeName))* \(stripListMarker(dst))")
            case .blockquote:
                sections.append("\(src)\n\n> **\(targetLanguage.nativeName):** \(stripBlockquoteMarkers(dst))")
            case .table:
                sections.append("\(src)\n\n\(dst)")
            case .paragraph, .codeBlock, .divider:
                let quoted = dst.components(separatedBy: "\n").map { "> \($0)" }.joined(separator: "\n")
                sections.append("\(src)\n\n\(quoted)")
            }
        }
        return sections.joined(separator: "\n\n")
    }

    public static func prependTldrCallout(
        to markdown: String,
        tldr: String?,
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        let cleanTldr = tldr?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !cleanTldr.isEmpty else { return markdown }
        let label = targetLanguage == .zhHans ? "TL;DR 摘要" : "TL;DR"
        let callout = "> **\(label):** \(stripBlockquoteMarkers(cleanTldr))"
        let trimmedBody = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBody.isEmpty else { return callout }
        return trimmedBody.hasPrefix(callout) ? markdown : "\(callout)\n\n\(trimmedBody)"
    }

    // MARK: - Deterministic Fallback & Demo Synthesizer

    public static func buildDeterministicFallback(
        sourceMarkdown: String,
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeMarkdownAiTone,
        localeCode: String,
        glossaryEntries: [TranslationGlossaryEntry] = [],
        glossaryAppliedCount: Int = 0
    ) -> ComposeMarkdownAiResult {
        let segments = segmentMarkdownBlocks(sourceMarkdown)
        let pairs: [ComposeMarkdownBlockPair] = segments.enumerated().map { idx, seg in
            if seg.isFrozen {
                return ComposeMarkdownBlockPair(
                    id: idx, kind: seg.kind, sourceMarkdown: seg.raw, translatedMarkdown: seg.raw, isFrozenLiteral: true
                )
            }
            let localized = deterministicTranslateBlock(
                seg.raw, kind: seg.kind, targetLanguage: targetLanguage, tone: tone, glossaryEntries: glossaryEntries
            )
            return ComposeMarkdownBlockPair(
                id: idx, kind: seg.kind, sourceMarkdown: seg.raw, translatedMarkdown: localized, isFrozenLiteral: false
            )
        }

        let translatedMarkdown = reconstructMarkdown(from: pairs.map(\.translatedMarkdown), kinds: pairs.map(\.kind))
        let integrity = evaluateIntegrity(source: sourceMarkdown, translated: translatedMarkdown)

        return ComposeMarkdownAiResult(
            targetLanguage: targetLanguage,
            tone: tone,
            translatedMarkdown: translatedMarkdown,
            interleavedMarkdown: composeInterleavedMarkdown(from: pairs, targetLanguage: targetLanguage),
            blockPairs: pairs,
            structureSuggestions: buildStructuralSuggestions(segments: segments, integrity: integrity, localeCode: localeCode),
            tldrCallout: synthesizeDeterministicTldr(pairs: pairs),
            integrity: integrity,
            source: .localFallback,
            isFromCache: false,
            glossaryAppliedCount: glossaryAppliedCount
        )
    }

    /// Rich Markdown demo draft featuring headings, bold/italic, links, table, numbers, blockquote, and fenced code.
    public static func demoSampleMarkdown(localeCode: String) -> String {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return """
            ## Q4 国际客户上线与 SLA 对齐

            **Alex** 你好，以下是本季度 **Plume Mail** 企业版上线（目标可用率 `99.95%`，合同金额 `$12,500`）的关键检查项：

            - 完成 `Responses API` 流式输出压测（P95 延迟 < `420ms`）
            - 审阅 [Q4 发布说明与回滚预案](https://docs.acme-partner.com/releases/q4)
            - 确认 `2027-01-15` 前完成多语言客户通知

            | 检查项 | 负责人 | 截止日期 | 状态 |
            | --- | --- | --- | --- |
            | 双语邮件签名 | Jiabin | 2027-01-10 | 已就绪 |
            | 安全合规审计 | Alex | 2027-01-12 | 进行中 |

            > 提示：所有终端命令与链接参数请在发送前保持原样，切勿手动改写。

            ```bash
            cargo test --workspace --locked
            ```
            """
        }
        return """
        ## Q4 Enterprise Rollout & SLA Alignment

        Hi **Alex**, here are the key milestones for our **Plume Mail** rollout (target uptime `99.95%`, contract value `$12,500`):

        - Validate `Responses API` streaming throughput (P95 latency < `420ms`)
        - Review the [Q4 Release Notes & Rollback Plan](https://docs.acme-partner.com/releases/q4)
        - Confirm multilingual partner sign-off before `2027-01-15`

        | Workstream | Owner | Target Date | Status |
        | --- | --- | --- | --- |
        | Bilingual Templates | Jiabin | 2027-01-10 | Ready |
        | Security Compliance | Alex | 2027-01-12 | In Progress |

        > Note: Keep all shell commands, URLs, and SLA metrics verbatim across translations.

        ```bash
        cargo test --workspace --locked
        ```
        """
    }

    // MARK: - Syntax & Fact Integrity Guard

    public static func evaluateIntegrity(source: String, translated: String) -> ComposeMarkdownIntegrityReport {
        let sourceUrls = extractUrls(in: source)
        let missingUrls = sourceUrls.filter { !translated.contains($0) }
        let sourceNumbers = extractNumericTokens(in: stripFencedCodeBlocks(from: source))
        let translatedForNumbers = stripFencedCodeBlocks(from: translated)
        let missingNumbers = sourceNumbers.filter { !translatedForNumbers.contains($0) }

        return ComposeMarkdownIntegrityReport(
            sourceCodeFenceCount: countFencedCodeBlocks(in: source),
            translatedCodeFenceCount: countFencedCodeBlocks(in: translated),
            preservedUrlCount: sourceUrls.count - missingUrls.count,
            totalSourceUrlCount: sourceUrls.count,
            missingUrls: missingUrls,
            preservedNumberCount: sourceNumbers.count - missingNumbers.count,
            totalSourceNumberCount: sourceNumbers.count,
            missingNumbers: missingNumbers,
            sourceHeadingCount: countHeadings(in: source),
            translatedHeadingCount: countHeadings(in: translated)
        )
    }

    public static func cacheKey(
        markdown: String,
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeMarkdownAiTone,
        glossaryFingerprint: String,
        localeCode: String
    ) -> String {
        let payload = [markdown, targetLanguage.rawValue, tone.rawValue, glossaryFingerprint, localeCode].joined(separator: "|")
        return "compose_md_ai_v1_\(fnv1a64Hex(payload))"
    }

    // MARK: - Private Deterministic Localization Helpers

    private static func deterministicTranslateBlock(
        _ raw: String,
        kind: ComposeMarkdownBlockKind,
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeMarkdownAiTone,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> String {
        var text = raw
        for entry in glossaryEntries where entry.isEnabled && !entry.preserveOriginal {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let dst = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            if !src.isEmpty && !dst.isEmpty { text = text.replacingOccurrences(of: src, with: dst) }
        }
        for (src, dst) in phraseTable(for: targetLanguage) {
            text = text.replacingOccurrences(of: src, with: dst)
        }
        guard text == raw else { return text }

        let tag = localizedTagPrefix(for: targetLanguage, tone: tone)
        switch kind {
        case .heading:
            return "\(String(raw.prefix(while: { $0 == "#" }))) \(tag)\(stripHeadingPrefix(raw))"
        case .blockquote:
            return "> \(tag)\(stripBlockquoteMarkers(raw))"
        case .listItem:
            return "\(extractListMarker(raw))\(tag)\(stripListMarker(raw))"
        case .table:
            return raw
        case .paragraph, .codeBlock, .divider:
            return "\(tag)\(raw)"
        }
    }

    private static func localizedTagPrefix(for language: TranslationTargetLanguage, tone: ComposeMarkdownAiTone) -> String {
        switch language {
        case .zhHans: return tone == .concise ? "[简译] " : "[本地预译] "
        case .en: return "[Draft EN] "
        case .ja: return "[日本語下訳] "
        case .ko: return "[한국어 초안] "
        case .fr: return "[FR] "
        case .de: return "[DE] "
        case .es: return "[ES] "
        }
    }

    private static func phraseTable(for targetLanguage: TranslationTargetLanguage) -> [(String, String)] {
        switch targetLanguage {
        case .zhHans:
            return [
                ("Launch Review Agenda", "发布评审议程"),
                ("Q4 Enterprise Rollout & SLA Alignment", "Q4 企业版上线与 SLA 对齐"),
                ("Hi **Alex**, here are the key items for *Tuesday at 10:00 AM*:", "**Alex** 你好，已整理好 *周二 10:00* 的关键确认项："),
                ("Hi **Alex**, here are the key milestones for our **Plume Mail** rollout", "**Alex** 你好，以下是 **Plume Mail** 上线的关键里程碑"),
                ("target uptime", "目标可用率"), ("contract value", "合同金额"),
                ("Verify `send.enqueue` multipart delivery", "完成 `send.enqueue` 多格式邮件端到端验证"),
                ("Validate `Responses API` streaming throughput", "验证 `Responses API` 流式吞吐量"),
                ("Review the [Release Notes]", "审阅 [发布说明]"),
                ("Review the [Q4 Release Notes & Rollback Plan]", "审阅 [Q4 发布说明与回滚预案]"),
                ("and rollback plan", "与回滚预案"),
                ("Confirm Light & Dark mode email readability", "确认亮/暗色模式下的邮件可读性"),
                ("Confirm multilingual partner sign-off before", "确认在此日期前完成多语言伙伴签核："),
                ("Note: Please double-check recipients and attachments before final sign-off.", "提示：正式发出前请复核收件人与附件无误。"),
                ("Note: Keep all shell commands, URLs, and SLA metrics verbatim across translations.", "提示：所有命令行、链接与 SLA 指标在译文中请保持原样。"),
                ("Best regards,", "祝好，"),
                ("| Workstream | Owner | Target Date | Status |", "| 工作流 | 负责人 | 目标日期 | 状态 |"),
                ("| Bilingual Templates |", "| 双语模板 |"), ("| Security Compliance |", "| 安全合规 |"),
                ("| Ready |", "| 已就绪 |"), ("| In Progress |", "| 进行中 |"),
            ]
        case .en:
            return [
                ("发布评审议程", "Launch Review Agenda"),
                ("Q4 国际客户上线与 SLA 对齐", "Q4 Global Rollout & SLA Alignment"),
                ("你好 **Alex**，已整理好下周二 *10:00* 的关键确认项：", "Hi **Alex**, here are the key items for *Tuesday at 10:00 AM*:"),
                ("**Alex** 你好，以下是本季度 **Plume Mail** 企业版上线", "Hi **Alex**, here are the key milestones for our **Plume Mail** enterprise rollout"),
                ("目标可用率", "target uptime"), ("合同金额", "contract value"),
                ("完成 `send.enqueue` 多格式邮件端到端验证", "Verify `send.enqueue` multipart delivery"),
                ("完成 `Responses API` 流式输出压测", "Validate `Responses API` streaming stress test"),
                ("核对 [发布说明]", "Review the [Release Notes]"),
                ("审阅 [Q4 发布说明与回滚预案]", "Review the [Q4 Release Notes & Rollback Plan]"),
                ("与回滚预案", "and rollback plan"),
                ("确认客户端亮/暗色预览可读性", "Confirm Light & Dark mode preview readability"),
                ("提示：正式发出前请确认附件与收件人列表无误。", "Note: Please verify attachments and recipients before sending."),
                ("提示：所有终端命令与链接参数请在发送前保持原样，切勿手动改写。", "Note: Keep all CLI commands and URL parameters verbatim before sending."),
                ("祝好，", "Best regards,"),
                ("| 检查项 | 负责人 | 截止日期 | 状态 |", "| Workstream | Owner | Target Date | Status |"),
                ("| 双语邮件签名 |", "| Bilingual Signatures |"), ("| 安全合规审计 |", "| Security Compliance |"),
                ("| 已就绪 |", "| Ready |"), ("| 进行中 |", "| In Progress |"),
            ]
        case .ja:
            return [("Launch Review Agenda", "ローンチレビュー議題"), ("Q4 Enterprise Rollout & SLA Alignment", "Q4 エンタープライズ展開および SLA 整合"), ("发布评审议程", "ローンチレビュー議題"), ("Best regards,", "よろしくお願いいたします。"), ("祝好，", "よろしくお願いいたします。")]
        case .ko:
            return [("Launch Review Agenda", "출시 리뷰 안건"), ("Q4 Enterprise Rollout & SLA Alignment", "Q4 엔터프라이즈 배포 및 SLA 정렬"), ("发布评审议程", "출시 리뷰 안건"), ("Best regards,", "감사합니다."), ("祝好，", "감사합니다.")]
        case .fr:
            return [("Launch Review Agenda", "Ordre du jour de la revue de lancement"), ("Q4 Enterprise Rollout & SLA Alignment", "Déploiement Entreprise T4 et alignement SLA"), ("Best regards,", "Cordialement,")]
        case .de:
            return [("Launch Review Agenda", "Agenda für das Launch-Review"), ("Q4 Enterprise Rollout & SLA Alignment", "Q4 Enterprise-Rollout & SLA-Abstimmung"), ("Best regards,", "Mit freundlichen Grüßen,")]
        case .es:
            return [("Launch Review Agenda", "Agenda de revisión de lanzamiento"), ("Q4 Enterprise Rollout & SLA Alignment", "Despliegue empresarial T4 y alineación SLA"), ("Best regards,", "Saludos cordiales,")]
        }
    }

    private static func buildStructuralSuggestions(
        segments: [(kind: ComposeMarkdownBlockKind, raw: String, isFrozen: Bool)],
        integrity: ComposeMarkdownIntegrityReport,
        localeCode: String
    ) -> [String] {
        var suggestions: [String] = []
        if !segments.contains(where: { $0.kind == .heading }) && segments.count >= 2 {
            suggestions.append(ComposeMarkdownAiL10n.string("compose_md_ai.suggest.add_heading", localeCode: localeCode))
        }
        if segments.count >= 4 {
            suggestions.append(ComposeMarkdownAiL10n.string("compose_md_ai.suggest.add_tldr", localeCode: localeCode))
        }
        if segments.contains(where: { $0.kind == .paragraph && $0.raw.count > 260 }) {
            suggestions.append(ComposeMarkdownAiL10n.string("compose_md_ai.suggest.split_long_para", localeCode: localeCode))
        }
        if integrity.sourceCodeFenceCount > 0 {
            suggestions.append(ComposeMarkdownAiL10n.format("compose_md_ai.suggest.code_fences_locked_fmt", localeCode: localeCode, Int64(integrity.sourceCodeFenceCount)))
        }
        let totalFacts = integrity.totalSourceUrlCount + integrity.totalSourceNumberCount
        if totalFacts > 0 {
            suggestions.append(ComposeMarkdownAiL10n.format("compose_md_ai.suggest.links_preserved_fmt", localeCode: localeCode, Int64(totalFacts)))
        }
        return Array(suggestions.prefix(3))
    }

    private static func synthesizeDeterministicTldr(pairs: [ComposeMarkdownBlockPair]) -> String? {
        guard !pairs.isEmpty else { return nil }
        let rawHeading = pairs.first(where: { $0.kind == .heading })?.translatedMarkdown
        let heading = rawHeading.map { stripHeadingPrefix($0) } ?? ""
        let rawBody = pairs.first(where: { $0.kind == .paragraph || $0.kind == .listItem })?.translatedMarkdown
        let body = rawBody.map { stripListMarker($0) } ?? ""
        let combined = (!heading.isEmpty && !body.isEmpty) ? "\(heading) — \(body)" : (heading.isEmpty ? body : heading)
        let trimmed = combined.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return trimmed.count <= 140 ? trimmed : String(trimmed.prefix(137)) + "..."
    }

    // MARK: - Block Reconstruction & Integrity Utilities

    public static func reconstructMarkdown(from blocks: [String], kinds: [ComposeMarkdownBlockKind]) -> String {
        var output = ""
        for idx in blocks.indices {
            let block = blocks[idx].trimmingCharacters(in: .newlines)
            guard !block.isEmpty else { continue }
            if output.isEmpty {
                output = block
            } else {
                let prevKind = (idx > 0 && idx - 1 < kinds.count) ? kinds[idx - 1] : .paragraph
                let currKind = idx < kinds.count ? kinds[idx] : .paragraph
                output += ((prevKind == .listItem && currKind == .listItem) ? "\n" : "\n\n") + block
            }
        }
        return output
    }

    private static func matchingFencePrefix(for trimmed: String) -> String? {
        trimmed.hasPrefix("```") ? "```" : (trimmed.hasPrefix("~~~") ? "~~~" : nil)
    }

    private static func isDivider(_ trimmed: String) -> Bool {
        trimmed == "---" || trimmed == "***" || trimmed == "___"
    }

    private static func isHeadingLine(_ trimmed: String) -> Bool {
        (1...6).contains { trimmed.hasPrefix(String(repeating: "#", count: $0) + " ") }
    }

    private static func isTableStart(lines: [String], index: Int) -> Bool {
        guard index + 1 < lines.count else { return false }
        let header = lines[index].trimmingCharacters(in: .whitespaces)
        let separator = lines[index + 1].trimmingCharacters(in: .whitespaces)
        guard header.contains("|"), separator.contains("|"), separator.contains("-") else { return false }
        return separator.unicodeScalars.allSatisfy { CharacterSet(charactersIn: "|-: ").contains($0) }
    }

    private static func isListItemLine(_ trimmed: String) -> Bool {
        trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ") || parseOrderedPrefix(trimmed) != nil
    }

    private static func startsNewBlock(lines: [String], index: Int) -> Bool {
        let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
        return matchingFencePrefix(for: trimmed) != nil || isDivider(trimmed) || isHeadingLine(trimmed)
            || isTableStart(lines: lines, index: index) || trimmed.hasPrefix(">") || isListItemLine(trimmed)
    }

    private static func parseOrderedPrefix(_ trimmed: String) -> String? {
        guard let dot = trimmed.firstIndex(of: "."), dot > trimmed.startIndex,
              trimmed[..<dot].allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        let afterDot = trimmed.index(after: dot)
        guard afterDot < trimmed.endIndex, trimmed[afterDot] == " " else { return nil }
        return String(trimmed[...afterDot])
    }

    private static func stripHeadingPrefix(_ text: String) -> String {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasPrefix("#") { trimmed.removeFirst() }
        return trimmed.trimmingCharacters(in: .whitespaces)
    }

    private static func stripBlockquoteMarkers(_ text: String) -> String {
        text.components(separatedBy: "\n").map { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix(">") else { return line }
            let rest = trimmed.dropFirst()
            return rest.hasPrefix(" ") ? String(rest.dropFirst()) : String(rest)
        }.joined(separator: " ")
    }

    private static func extractListMarker(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("- ") { return "- " }
        if trimmed.hasPrefix("* ") { return "* " }
        if trimmed.hasPrefix("+ ") { return "+ " }
        return parseOrderedPrefix(trimmed) ?? "- "
    }

    private static func stripListMarker(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ") { return String(trimmed.dropFirst(2)) }
        if let ordered = parseOrderedPrefix(trimmed) { return String(trimmed.dropFirst(ordered.count)) }
        return trimmed
    }

    private static func countFencedCodeBlocks(in markdown: String) -> Int {
        var count = 0
        var inFence: String? = nil
        for rawLine in markdown.components(separatedBy: "\n") {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if let open = inFence { if trimmed.hasPrefix(open) { inFence = nil } }
            else if let prefix = matchingFencePrefix(for: trimmed) { inFence = prefix; count += 1 }
        }
        return count
    }

    private static func stripFencedCodeBlocks(from markdown: String) -> String {
        var kept: [String] = []
        var inFence: String? = nil
        for rawLine in markdown.components(separatedBy: "\n") {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if let open = inFence { if trimmed.hasPrefix(open) { inFence = nil } }
            else if let prefix = matchingFencePrefix(for: trimmed) { inFence = prefix }
            else { kept.append(rawLine) }
        }
        return kept.joined(separator: "\n")
    }

    private static func countHeadings(in markdown: String) -> Int {
        stripFencedCodeBlocks(from: markdown).components(separatedBy: "\n")
            .filter { isHeadingLine($0.trimmingCharacters(in: .whitespaces)) }.count
    }

    private static func extractUrls(in markdown: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"https?://[^\s\)\]>\"'`]+"#) else { return [] }
        let ns = markdown as NSString
        var seen: Set<String> = []
        var urls: [String] = []
        for match in regex.matches(in: markdown, range: NSRange(location: 0, length: ns.length)) {
            var raw = ns.substring(with: match.range)
            while let last = raw.last, [".", ",", ";", ":"].contains(String(last)) { raw.removeLast() }
            if !raw.isEmpty, seen.insert(raw).inserted { urls.append(raw) }
        }
        return urls
    }

    private static func extractNumericTokens(in markdown: String) -> [String] {
        let withoutUrls: String
        if let urlRegex = try? NSRegularExpression(pattern: #"https?://[^\s\)\]>\"'`]+"#) {
            let ns = markdown as NSString
            withoutUrls = urlRegex.stringByReplacingMatches(in: markdown, range: NSRange(location: 0, length: ns.length), withTemplate: " ")
        } else {
            withoutUrls = markdown
        }
        let pattern = #"(?:\$|€|£|¥)?\b\d+(?:[.,:/-]\d+)*(?:%|(?:ms|s|x|k|M|B)\b)?|\bQ[1-4]\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = withoutUrls as NSString
        var seen: Set<String> = []
        var tokens: [String] = []
        for match in regex.matches(in: withoutUrls, range: NSRange(location: 0, length: ns.length)) {
            let token = ns.substring(with: match.range)
            if !token.isEmpty, seen.insert(token).inserted { tokens.append(token) }
        }
        return tokens
    }

    private static func stripAccidentalCodeFence(_ text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("```") && s.hasSuffix("```") && s.components(separatedBy: "\n").count >= 3 {
            if let nl = s.firstIndex(of: "\n") { s = String(s[s.index(after: nl)...]) }
            if let closing = s.range(of: "```", options: .backwards) { s = String(s[..<closing.lowerBound]) }
        }
        return s
    }

    private static func extractJsonObjectString(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let thinkEnd = text.range(of: "</think>") {
            text = String(text[thinkEnd.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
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
                else if ch == "}" { depth -= 1; if depth == 0 { return String(text[start...idx]) } }
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    private static func escapeJson(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: "\\n")
    }

    private static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { hash ^= UInt64(byte); hash &*= 0x100000001b3 }
        return String(format: "%016llx", hash)
    }

    private struct AiMarkdownJsonPayload: Decodable {
        let translatedBlocks: [AiTranslatedBlock]?
        let tldrCallout: String?
        let structureSuggestions: [String]?

        enum CodingKeys: String, CodingKey {
            case translatedBlocks = "translated_blocks"
            case tldrCallout = "tldr_callout"
            case structureSuggestions = "structure_suggestions"
        }
    }

    private struct AiTranslatedBlock: Decodable {
        let index: Int
        let markdown: String
    }
}
