import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Swift, `Sendable` engine powering the ZIP Archive AI Bilingual Manifest,
/// Deliverable Audit & Cross-Language Reply Studio: FNV-1a 64-bit cache keys with 24h TTL,
/// glossary-aware `[SEG N]` entry/path translation preserving extensions & version tags,
/// Responses API manifest & reply prompts/parsers, Manifest Fact Guard, Markdown export,
/// local heuristic fallback, and offline `--demo` fixtures.
public enum ZipArchiveAiEngine: Sendable {
    public static let maxTranslatableEntries = 80
    public static let cacheTtlSeconds: TimeInterval = 24 * 60 * 60

    private struct CacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
        let cachedAt: Date
        let payload: Payload
    }

    // MARK: - Fingerprinting & Cache Keys (24h TTL)

    /// Stable FNV-1a 64-bit fingerprint over archive filename and sorted entry paths/sizes/crc32/findings.
    public static func archiveFingerprint(for report: ZipArchiveInspectionReport) -> String {
        let sorted = report.entries.sorted { $0.entryPath != $1.entryPath ? $0.entryPath < $1.entryPath : $0.id < $1.id }
        let entrySummary = sorted.map { entry in
            "\(entry.entryPath)|\(entry.uncompressedSize)|\(entry.crc32)|\(entry.findings.map(\.rawValue).sorted().joined(separator: ","))"
        }.joined(separator: "\n")
        return String(format: "%016llx", fnv1a64("\(report.filename)\u{1F}\(report.entryCount)\u{1F}\(entrySummary)"))
    }

    public static func briefCacheKey(for report: ZipArchiveInspectionReport, targetLanguage: TranslationTargetLanguage) -> String {
        "zip_ai_brief:\(archiveFingerprint(for: report)):\(targetLanguage.rawValue)"
    }

    public static func translationCacheKey(
        for report: ZipArchiveInspectionReport,
        targetLanguage: TranslationTargetLanguage,
        glossaryFingerprint: String
    ) -> String {
        "zip_ai_trans:\(archiveFingerprint(for: report)):\(targetLanguage.rawValue):\(glossaryFingerprint)"
    }

    public static func encodeBrief(_ brief: ZipAiManifestBrief, now: Date = Date()) -> String? { encodeCached(brief, now: now) }
    public static func encodeTranslation(_ translation: ZipAiFilenameTranslation, now: Date = Date()) -> String? { encodeCached(translation, now: now) }

    public static func decodeBrief(_ json: String, now: Date = Date()) -> ZipAiManifestBrief? {
        guard var decoded: ZipAiManifestBrief = decodeCached(json, now: now, legacyDate: { $0.generatedAt }) else { return nil }
        decoded.fromCache = true; return decoded
    }

    public static func decodeTranslation(_ json: String, now: Date = Date()) -> ZipAiFilenameTranslation? {
        guard var decoded: ZipAiFilenameTranslation = decodeCached(json, now: now, legacyDate: { $0.generatedAt }) else { return nil }
        decoded.fromCache = true; return decoded
    }

    // MARK: - Source Language Detection

    public static func detectSourceLanguage(
        report: ZipArchiveInspectionReport,
        parentContext: ZipAiParentContext? = nil
    ) -> TranslationTargetLanguage {
        let entrySample = report.entries.prefix(40).map {
            $0.entryPath.replacingOccurrences(of: "/", with: " ").replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
        }.joined(separator: "\n")
        let sample = [report.filename, parentContext?.subject ?? "", String((parentContext?.snippet ?? "").prefix(400)), entrySample]
            .filter { !$0.isEmpty }.joined(separator: "\n")
        guard !sample.isEmpty else { return .en }

        var cjk = 0, kana = 0, hangul = 0
        for scalar in sample.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x30FF).contains(v) { kana += 1 }
            else if (0xAC00...0xD7AF).contains(v) { hangul += 1 }
            else if (0x4E00...0x9FFF).contains(v) { cjk += 1 }
        }
        if kana >= 2 { return .ja }
        if hangul >= 2 { return .ko }
        if cjk >= 3 { return .zhHans }

        let recognizer = NLLanguageRecognizer(); recognizer.processString(sample)
        switch recognizer.dominantLanguage {
        case .simplifiedChinese, .traditionalChinese: return .zhHans
        case .english: return .en; case .japanese: return .ja; case .korean: return .ko
        case .french: return .fr; case .german: return .de; case .spanish: return .es
        default: return .en
        }
    }

    // MARK: - Glossary-Aware [SEG N] Filename & Path Translation

    public static func buildGlossaryDirective(entries: [TranslationGlossaryEntry]) -> String {
        let active = entries.filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !active.isEmpty else { return "" }
        let rules = active.prefix(20).map { entry -> String in
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            return entry.effectivePreserveOriginal
                ? "- Keep \"\(src)\" verbatim."
                : "- Translate \"\(src)\" as \"\(entry.target.trimmingCharacters(in: .whitespacesAndNewlines))\"."
        }.joined(separator: "\n")
        return "[GLOSSARY RULES - DO NOT ECHO THIS HEADER]\n\(rules)\n[END GLOSSARY]\n\n"
    }

    /// Builds a `[SEG N]` batch translation payload (max 80 entries) preserving extensions, version tags, and `/` delimiters.
    public static func buildSegmentedTranslationPayload(
        report: ZipArchiveInspectionReport,
        glossaryEntries: [TranslationGlossaryEntry] = [],
        maxEntries: Int = maxTranslatableEntries
    ) -> (payload: String, entries: [ZipEntryInfo], wasTruncated: Bool) {
        let selected = Array(report.entries.prefix(max(1, maxEntries)))
        let glossary = buildGlossaryDirective(entries: glossaryEntries)
        let rules = """
        [ZIP PATH TRANSLATION RULES - DO NOT ECHO]
        - Translate only human-readable folder/file words for each [SEG N] line.
        - Keep exact path delimiters (/), trailing slash for folders, version tags (v2.3, Q4, 2026), and exact file extensions (.pdf, .xlsx, .docx, .md, .txt, .zip, .sh, .command, .exe) unchanged.
        - Output strictly one [SEG N] marker per line matching the input index.
        [END RULES]

        """
        let lines = selected.enumerated().map { "[SEG \($0.offset)] \($0.element.entryPath)" }.joined(separator: "\n")
        return (glossary + rules + lines, selected, report.entries.count > selected.count)
    }

    public static func parseSegmentedFilenameTranslation(
        raw: String, entries: [ZipEntryInfo], targetLanguage: TranslationTargetLanguage,
        glossaryTermsApplied: Int = 0, wasTruncated: Bool = false
    ) -> ZipAiFilenameTranslation {
        let cleaned = stripDirectiveHeaders(raw)
        var parsedByIndex: [Int: String] = [:]
        if let regex = try? NSRegularExpression(pattern: #"\[SEG\s*(\d+)\]\s*:?\s*"#, options: [.caseInsensitive]) {
            let ns = cleaned as NSString
            let matches = regex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length))
            for (idx, match) in matches.enumerated() {
                guard match.numberOfRanges >= 2, let segId = Int(ns.substring(with: match.range(at: 1))) else { continue }
                let start = match.range.location + match.range.length
                let end = (idx + 1 < matches.count) ? matches[idx + 1].range.location : ns.length
                guard end >= start else { continue }
                let rawLine = ns.substring(with: NSRange(location: start, length: end - start))
                    .components(separatedBy: .newlines).first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !rawLine.isEmpty { parsedByIndex[segId] = rawLine }
            }
        }
        if parsedByIndex.isEmpty {
            let lines = cleaned.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            for (idx, line) in lines.enumerated() where idx < entries.count { parsedByIndex[idx] = line }
        }
        var translatedMap: [Int: String] = [:]
        for (idx, entry) in entries.enumerated() {
            translatedMap[entry.id] = parsedByIndex[idx].map {
                preserveExtensionAndSlashes(translated: $0, original: entry.entryPath, isDirectory: entry.isDirectory)
            } ?? entry.entryPath
        }
        return ZipAiFilenameTranslation(
            targetLanguage: targetLanguage, translatedPathsByEntryId: translatedMap,
            glossaryTermsApplied: glossaryTermsApplied, wasTruncated: wasTruncated, generatedAt: Date(), fromCache: false
        )
    }

    /// Ensures translated ZIP paths keep exact original trailing `/` and file extension (including double extensions).
    public static func preserveExtensionAndSlashes(translated: String, original: String, isDirectory: Bool) -> String {
        var result = translated.trimmingCharacters(in: CharacterSet(charactersIn: "`\"' ")).replacingOccurrences(of: "\\", with: "/")
        guard !result.isEmpty else { return original }
        if isDirectory || original.hasSuffix("/") {
            while result.hasSuffix("/") && result.count > 1 { result.removeLast() }
            return result + "/"
        }
        let origExt = exactExtensionSuffix(of: original)
        guard !origExt.isEmpty else { return result }
        if result.lowercased().hasSuffix(origExt.lowercased()) {
            return String(result.prefix(result.count - origExt.count)) + origExt
        }
        var parts = result.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard !parts.isEmpty else { return original }
        let leaf = parts[parts.count - 1]
        if let dotIdx = leaf.lastIndex(of: "."), dotIdx > leaf.startIndex {
            parts[parts.count - 1] = String(leaf[..<dotIdx]) + origExt
        } else {
            parts[parts.count - 1] = leaf + origExt
        }
        return parts.joined(separator: "/")
    }

    // MARK: - Manifest Brief Prompt, Parser & Heuristic Fallback

    public static func buildManifestBriefPrompt(
        report: ZipArchiveInspectionReport,
        parentContext: ZipAiParentContext?,
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        let detected = detectSourceLanguage(report: report, parentContext: parentContext)
        let entryLines = report.entries.prefix(60).map { entry in
            let riskTag = entry.findings.isEmpty ? "safe" : entry.findings.map(\.rawValue).joined(separator: ",")
            return "#\(entry.id) \(entry.entryPath) [\(entry.isDirectory ? "dir" : "\(entry.uncompressedSize)B, \(String(format: "%.1fx", entry.compressionRatio))")] risks=\(riskTag)"
        }.joined(separator: "\n")

        return """
        Audit this ZIP archive manifest against the parent email context. Return ONLY valid JSON (no markdown fences) in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        Archive: filename="\(report.filename)", entries=\(report.entryCount), dirs=\(report.directoryCount), compressed=\(report.totalCompressedBytes)B, uncompressed=\(report.totalUncompressedBytes)B, ratio=\(String(format: "%.1fx", report.overallRatio)), severity=\(report.overallSeverity.rawValue), detectedLang=\(detected.rawValue)
        ParentEmail: Subject="\(parentContext?.subject ?? "")", From="\(parentContext?.senderName ?? "") <\(parentContext?.senderEmail ?? "")>", Snippet="\(String((parentContext?.snippet ?? "").prefix(320)))"
        Entries:
        \(entryLines)
        JSON schema: {"packageType":"short archetype","headline":"1-line executive verdict","summary":"2-3 sentence summary","extractionGuidance":"safe_all|selective_safe_only|quarantine_reject","guidanceRationale":"plain-language rationale","detectedSourceLanguage":"en|zh-Hans|ja|ko|fr|de|es","categories":[{"categoryName":"...","fileCount":2,"summary":"..."}],"riskInsights":[{"entryId":4,"entryPath":"exact path","severity":"safe|caution|high","plainExplanation":"...","recommendedAction":"..."}],"deliverableChecks":[{"label":"...","status":"present|missing_suspected|needs_review","note":"...","matchedEntryId":1}]}
        """
    }

    public static func parseManifestBrief(
        raw: String,
        report: ZipArchiveInspectionReport,
        parentContext: ZipAiParentContext?,
        targetLanguage: TranslationTargetLanguage
    ) -> ZipAiManifestBrief {
        let fallback = heuristicBrief(
            report: report, subject: parentContext?.subject ?? "",
            localeCode: targetLanguage == .zhHans ? "zh-Hans" : "en", targetLanguage: targetLanguage
        )
        guard let jsonStr = extractFirstJsonObject(from: raw),
              let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return fallback }

        let headline = firstNonEmpty(obj["headline"] as? String) ?? ""
        let summary = firstNonEmpty(obj["summary"] as? String) ?? ""
        guard !headline.isEmpty || !summary.isEmpty else { return fallback }

        let parsedGuidance = mapGuidance(firstNonEmpty(obj["extractionGuidance"] as? String, obj["extraction_guidance"] as? String) ?? "") ?? fallback.extractionGuidance
        let floorGuidance = minimumGuidance(for: report)
        let finalGuidance = parsedGuidance.sortRank >= floorGuidance.sortRank ? parsedGuidance : floorGuidance

        let categories = parseCategories(obj["categories"] as? [[String: Any]])
        let risks = parseRiskInsights(obj["riskInsights"] as? [[String: Any]] ?? obj["risk_insights"] as? [[String: Any]], report: report)
        let checks = parseDeliverableChecks(obj["deliverableChecks"] as? [[String: Any]] ?? obj["deliverable_checks"] as? [[String: Any]], report: report)

        return ZipAiManifestBrief(
            packageType: firstNonEmpty(obj["packageType"] as? String, obj["package_type"] as? String) ?? fallback.packageType,
            headline: headline.isEmpty ? fallback.headline : headline,
            summary: summary.isEmpty ? fallback.summary : summary,
            extractionGuidance: finalGuidance,
            guidanceRationale: firstNonEmpty(obj["guidanceRationale"] as? String, obj["guidance_rationale"] as? String) ?? fallback.guidanceRationale,
            detectedSourceLanguage: firstNonEmpty(obj["detectedSourceLanguage"] as? String, obj["detected_source_language"] as? String) ?? fallback.detectedSourceLanguage,
            categories: categories.isEmpty ? fallback.categories : categories,
            riskInsights: risks.isEmpty ? fallback.riskInsights : risks,
            deliverableChecks: checks.isEmpty ? fallback.deliverableChecks : checks,
            generatedAt: Date(), fromCache: false, isHeuristicFallback: false
        )
    }

    /// Deterministic local heuristic audit used when AI is disabled or JSON parsing fails.
    public static func heuristicBrief(
        report: ZipArchiveInspectionReport,
        subject: String,
        localeCode: String,
        targetLanguage: TranslationTargetLanguage? = nil
    ) -> ZipAiManifestBrief {
        let isZh = (targetLanguage == .zhHans) || (targetLanguage == nil && localeCode.lowercased().hasPrefix("zh"))
        let detected = detectSourceLanguage(report: report, parentContext: ZipAiParentContext(subject: subject))
        let guidance = minimumGuidance(for: report)
        let fileCount = report.entries.filter { !$0.isDirectory }.count

        let headline: String = switch guidance {
        case .safeAll: isZh ? "安全交付包：共 \(fileCount) 个文件，未发现危险可执行项或路径穿越" : "Clean deliverable bundle: \(fileCount) file(s) scanned with zero security flags"
        case .selectiveSafeOnly: isZh ? "混合风险包：含 \(report.riskyEntryCount) 个需隔离条目，建议仅单文件提取安全文档" : "Mixed-risk archive: \(report.riskyEntryCount) flagged entry(s) — extract verified documents only"
        case .quarantineReject: isZh ? "高危隔离预警：检测到路径穿越或压缩炸弹特征，请退回压缩包" : "Quarantine alert: path-traversal or zip-bomb signature detected — reject this archive"
        }
        let summary = isZh
            ? "压缩包 `\(report.filename)` 包含 \(report.entryCount) 条记录（\(report.directoryCount) 个目录、\(fileCount) 个文件），压缩率 \(String(format: "%.1f×", report.overallRatio))。\(subject.isEmpty ? "" : "关联邮件主题：「\(subject)」。")\(report.riskyEntryCount > 0 ? "Threat Radar 标出 \(report.riskyEntryCount) 个风险条目，建议核查后再决定提取或退回。" : "所有条目均通过本地中央目录安全扫描。")"
            : "Archive `\(report.filename)` bundles \(report.entryCount) entries (\(report.directoryCount) folder(s), \(fileCount) file(s)) at \(String(format: "%.1f×", report.overallRatio)) ratio.\(subject.isEmpty ? "" : " Parent thread: \"\(subject)\".") \(report.riskyEntryCount > 0 ? "Threat Radar flagged \(report.riskyEntryCount) entry(s) requiring review before extraction." : "All entries passed local Central Directory inspection.")"
        let rationale: String = switch guidance {
        case .safeAll: isZh ? "所有文件均为常规可读格式且无加密、嵌套或可执行扩展名，可放心提取。" : "No executable extensions, double-extension lures, traversal paths, or encrypted entries found."
        case .selectiveSafeOnly: isZh ? "压缩包混入脚本/嵌套归档或加密项，切勿全量解压；请使用左侧安全单文件提取功能仅导出文档。" : "Archive mixes normal documents with flagged scripts, nested archives, or encrypted entries. Avoid Extract All and selectively extract safe files only."
        case .quarantineReject: isZh ? "包含目录穿越（Zip-Slip）、伪装双后缀或高倍率压缩炸弹特征，建议拒绝接收并要求对方重新打包。" : "Contains Zip-Slip traversal, double-extension lure, or extreme compression ratio. Quarantine the package and request a clean re-upload."
        }
        let riskInsights = report.entries.filter { !$0.findings.isEmpty }.prefix(12).map { entry in
            let primary = entry.findings.first ?? .nestedArchive
            return ZipAiFindingInsight(
                id: "local-risk-\(entry.id)", entryId: entry.id, entryPath: entry.entryPath, severity: entry.highestSeverity,
                plainExplanation: localRiskExplanation(for: primary, entry: entry, isZh: isZh),
                recommendedAction: localRiskAction(for: primary, isZh: isZh)
            )
        }
        return ZipAiManifestBrief(
            packageType: inferPackageArchetype(report: report, subject: subject, isZh: isZh),
            headline: headline, summary: summary, extractionGuidance: guidance, guidanceRationale: rationale,
            detectedSourceLanguage: detected.rawValue, categories: buildCategoryRollups(report: report, isZh: isZh),
            riskInsights: riskInsights, deliverableChecks: buildHeuristicChecks(report: report, isZh: isZh),
            generatedAt: Date(), fromCache: false, isHeuristicFallback: true
        )
    }

    // MARK: - Cross-Language Reply Studio & Manifest Fact Guard

    public static func buildReplyPrompt(
        report: ZipArchiveInspectionReport, brief: ZipAiManifestBrief?, parentContext: ZipAiParentContext?,
        selectedEntries: [ZipEntryInfo], selectedChecks: [ZipAiDeliverableCheck],
        intent: ZipAiReplyIntent, tone: ZipAiReplyTone,
        targetLanguage: TranslationTargetLanguage, nativeLanguage: TranslationTargetLanguage
    ) -> String {
        let entryBullets = selectedEntries.prefix(12).map {
            "- \($0.entryPath) (leaf: \(ZipArchiveInspectorEngine.sanitizeLeafFilename($0.entryPath)), risks: \($0.findings.isEmpty ? "safe" : $0.findings.map(\.rawValue).joined(separator: ",")))"
        }.joined(separator: "\n")
        let checkBullets = selectedChecks.prefix(8).map { "- [\($0.status.rawValue)] \($0.label): \($0.note)" }.joined(separator: "\n")
        return """
        Draft a concise cross-language email reply regarding a received ZIP archive. Return ONLY valid JSON (no markdown fences).
        Intent=\(intent.rawValue), Tone=\(tone.rawValue), TargetLang=\(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)), BackTransLang=\(nativeLanguage.nativeName) (\(nativeLanguage.aiLanguageCode))
        Archive: filename="\(report.filename)", totalEntries=\(report.entryCount), riskyEntries=\(report.riskyEntryCount), severity=\(report.overallSeverity.rawValue)
        ParentEmail: Subject="\(parentContext?.subject ?? "")", Sender="\(parentContext?.senderName ?? "") <\(parentContext?.senderEmail ?? "")>"
        AuditSummary: \(brief?.summary ?? "")
        Cited Entries (MUST include exact archive filename "\(report.filename)" and each selected leaf filename verbatim):
        \(entryBullets.isEmpty ? "- Archive \(report.filename) (\(report.entryCount) entries)" : entryBullets)
        Deliverable Checks:
        \(checkBullets.isEmpty ? "- None" : checkBullets)
        JSON schema: {"subject":"...","body":"...","backTranslationSubject":"...","backTranslationBody":"..."}
        """
    }

    public static func parseReplyDraft(
        raw: String, fallbackSubject: String, report: ZipArchiveInspectionReport, parentContext: ZipAiParentContext?,
        selectedEntries: [ZipEntryInfo], intent: ZipAiReplyIntent, tone: ZipAiReplyTone,
        targetLanguage: TranslationTargetLanguage, nativeLanguage: TranslationTargetLanguage
    ) -> ZipAiReplyDraft? {
        guard let jsonStr = extractFirstJsonObject(from: raw), let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let body = firstNonEmpty(obj["body"] as? String) else { return nil }
        let subject = firstNonEmpty(obj["subject"] as? String) ?? fallbackSubject
        let backSubj = firstNonEmpty(obj["backTranslationSubject"] as? String, obj["back_translation_subject"] as? String) ?? subject
        let backBody = firstNonEmpty(obj["backTranslationBody"] as? String, obj["back_translation_body"] as? String) ?? body
        return ZipAiReplyDraft(
            intent: intent, tone: tone, targetLanguage: targetLanguage, nativeLanguage: nativeLanguage,
            recipientEmail: parentContext?.senderEmail ?? "", subject: subject, body: body,
            backTranslationSubject: backSubj, backTranslationBody: backBody,
            factGuard: verifyManifestFactGuard(
                draftText: "\(subject)\n\(body)", archiveFilename: report.filename,
                selectedEntryPaths: selectedEntries.map(\.entryPath), totalEntryCount: report.entryCount
            )
        )
    }

    public static func verifyManifestFactGuard(
        draftText: String, archiveFilename: String, selectedEntryPaths: [String], totalEntryCount: Int
    ) -> ZipAiFactGuardResult {
        let haystack = draftText.lowercased()
        var candidates: [String] = [], seen: Set<String> = []
        func appendCandidate(_ token: String) {
            let t = token.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty && seen.insert(t.lowercased()).inserted { candidates.append(t) }
        }
        appendCandidate(archiveFilename)
        for path in selectedEntryPaths.prefix(8) {
            let leaf = ZipArchiveInspectorEngine.sanitizeLeafFilename(path)
            appendCandidate(leaf.isEmpty ? path : leaf)
        }
        var verified: [String] = [], missing: [String] = []
        for token in candidates { if haystack.contains(token.lowercased()) { verified.append(token) } else { missing.append(token) } }
        if selectedEntryPaths.isEmpty && totalEntryCount > 0 {
            if haystack.contains("\(totalEntryCount)") { verified.append("\(totalEntryCount) entries") }
            else { missing.append("\(totalEntryCount) entries") }
        }
        return ZipAiFactGuardResult(verifiedTokens: verified, missingTokens: missing)
    }

    // MARK: - Bilingual Manifest Markdown Export

    public static func exportBilingualManifestMarkdown(
        report: ZipArchiveInspectionReport, translation: ZipAiFilenameTranslation?,
        brief: ZipAiManifestBrief?, localeCode: String
    ) -> String {
        let l = { (key: String) in ZipArchiveAiL10n.string(key, localeCode: localeCode) }
        var lines: [String] = [
            "# \(l("zip_ai.md.title"))", "",
            "- **\(l("zip_ai.md.archive"))**: `\(report.filename)`",
            "- **\(l("zip_ai.md.entries"))**: \(report.entryCount) (\(report.directoryCount) dir)",
        ]
        if let brief {
            lines.append("- **\(l("zip_ai.md.package_type"))**: \(brief.packageType)")
            lines.append("- **\(l("zip_ai.md.guidance"))**: **\(l(brief.extractionGuidance.l10nKey))** — \(brief.headline)")
            lines.append(contentsOf: ["", "## \(l("zip_ai.md.summary"))", "", brief.summary, "", brief.guidanceRationale])
            if !brief.categories.isEmpty {
                lines.append(contentsOf: ["", "## \(l("zip_ai.md.categories"))", ""])
                lines.append(contentsOf: brief.categories.map { "- **\($0.categoryName)** (\($0.fileCount)): \($0.summary)" })
            }
            if !brief.riskInsights.isEmpty {
                lines.append(contentsOf: ["", "## \(l("zip_ai.md.risks"))", ""])
                lines.append(contentsOf: brief.riskInsights.map { "- `\($0.entryPath)` [\($0.severity.rawValue.uppercased())]: \($0.plainExplanation) → \($0.recommendedAction)" })
            }
            if !brief.deliverableChecks.isEmpty {
                lines.append(contentsOf: ["", "## \(l("zip_ai.md.checks"))", ""])
                lines.append(contentsOf: brief.deliverableChecks.map { "- [\(l($0.status.l10nKey))] **\($0.label)**: \($0.note)" })
            }
        }
        lines.append(contentsOf: ["", "## \(l("zip_ai.md.tree"))", "", l("zip_ai.md.table_header"), "| --- | --- | --- | --- |"])
        for entry in report.entries.prefix(200) {
            let orig = entry.entryPath.replacingOccurrences(of: "|", with: "\\|")
            let tr = (translation?.translatedPathsByEntryId[entry.id] ?? entry.entryPath).replacingOccurrences(of: "|", with: "\\|")
            let size = entry.isDirectory ? "—" : AttachmentSizeFormatter.format(bytes: entry.uncompressedSize, localeCode: localeCode)
            let verdict = entry.findings.isEmpty
                ? ZipArchiveInspectorL10n.string("zip_inspector.severity.safe", localeCode: localeCode)
                : entry.findings.map { ZipArchiveInspectorL10n.string("zip_inspector.risk.\($0.rawValue)", localeCode: localeCode) }.joined(separator: ", ")
            lines.append("| `\(orig)` | `\(tr)` | \(size) | \(verdict) |")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Rich Offline --demo Fixtures (EN & ZH-Hans)

    public static func demoManifestBrief(
        report: ZipArchiveInspectionReport, parentContext: ZipAiParentContext?,
        targetLanguage: TranslationTargetLanguage
    ) -> ZipAiManifestBrief {
        let isZh = targetLanguage == .zhHans
        let hasDemoEntries = report.entries.contains { $0.entryPath.contains("Release-Notes.md") || $0.entryPath.contains("verify-install.command") }
        guard hasDemoEntries else {
            var local = heuristicBrief(report: report, subject: parentContext?.subject ?? "", localeCode: isZh ? "zh-Hans" : "en", targetLanguage: targetLanguage)
            local.isHeuristicFallback = false
            return local
        }

        let releaseId = report.entries.first { $0.entryPath.contains("Release-Notes.md") }?.id
        let checksumId = report.entries.first { $0.entryPath.contains("Signing-Checksums.txt") }?.id
        let nestedZipId = report.entries.first { $0.entryPath.contains("legacy-icons.zip") }?.id
        let scriptId = report.entries.first { $0.entryPath.contains("verify-install.command") }?.id

        let categories: [ZipAiCategoryRollup] = isZh
            ? [
                .init(id: "demo-cat-docs", categoryName: "发布文档与校验", fileCount: 2, summary: "包含 Q4 发布说明与 SHA-256 签名校验和文本。"),
                .init(id: "demo-cat-scripts", categoryName: "可执行脚本", fileCount: 1, summary: "含 macOS `.command` 终端脚本，需严格审计。"),
                .init(id: "demo-cat-archives", categoryName: "嵌套归档资源", fileCount: 1, summary: "内嵌 `legacy-icons.zip` 旧版图标包。"),
            ]
            : [
                .init(id: "demo-cat-docs", categoryName: "Release Docs & Checksums", fileCount: 2, summary: "Q4 release notes and SHA-256 signing checksum verification file."),
                .init(id: "demo-cat-scripts", categoryName: "Executable Scripts", fileCount: 1, summary: "macOS `.command` shell script requiring security review."),
                .init(id: "demo-cat-archives", categoryName: "Nested Archives", fileCount: 1, summary: "Embedded `legacy-icons.zip` icon asset bundle."),
            ]

        var riskInsights: [ZipAiFindingInsight] = []
        if let scriptEntry = report.entries.first(where: { $0.id == scriptId }) {
            riskInsights.append(.init(
                id: "demo-risk-script", entryId: scriptEntry.id, entryPath: scriptEntry.entryPath, severity: .high,
                plainExplanation: isZh ? "`.command` 文件在 macOS 上双击会直接呼起终端执行 Shell 命令，属于高危可执行载荷，不应随文档压缩包分发。"
                                       : "`.command` files launch Terminal and run shell commands immediately on double-click in macOS — high-risk payload inside a release bundle.",
                recommendedAction: isZh ? "切勿解压或运行；在回复中要求发件人移除该脚本并重新上传纯文档包。"
                                        : "Do not extract or execute; ask the sender to strip the script and re-upload a clean package."
            ))
        }
        if let nestedEntry = report.entries.first(where: { $0.id == nestedZipId }) {
            riskInsights.append(.init(
                id: "demo-risk-nested", entryId: nestedEntry.id, entryPath: nestedEntry.entryPath, severity: .caution,
                plainExplanation: isZh ? "嵌套压缩包 `legacy-icons.zip` 可能隐藏未扫描文件，且在发布交付中通常应平铺提供资源清单。"
                                       : "Nested archive `legacy-icons.zip` hides inner files from first-level inspection and can mask stale assets.",
                recommendedAction: isZh ? "先向发件人确认是否仍需旧版图标包，必要时单独提取后再审计。"
                                        : "Confirm with sender whether legacy icons are still required before extracting separately."
            ))
        }

        let checks: [ZipAiDeliverableCheck] = isZh
            ? [
                .init(id: "demo-chk-release", label: "Q4 发布说明文档", status: .present, note: "`docs/Release-Notes.md` 已包含且可安全单文件提取。", matchedEntryId: releaseId),
                .init(id: "demo-chk-checksum", label: "安装包 SHA-256 校验和", status: .present, note: "`docs/Signing-Checksums.txt` 已提供校验值，但未随附 `.dmg` 主程序或外部下载链接。", matchedEntryId: checksumId),
                .init(id: "demo-chk-signature", label: "独立 GPG / 代码签名证书", status: .missingSuspected, note: "压缩包缺少 `.sig` 或公证回执文件，建议回复索取。", matchedEntryId: nil),
                .init(id: "demo-chk-script", label: "移除高危可执行脚本", status: .needsReview, note: "`scripts/verify-install.command` 触发安全红旗，建议要求发件人提供干净版本。", matchedEntryId: scriptId),
            ]
            : [
                .init(id: "demo-chk-release", label: "Q4 Release Notes", status: .present, note: "`docs/Release-Notes.md` is present and safe for isolated extraction.", matchedEntryId: releaseId),
                .init(id: "demo-chk-checksum", label: "SHA-256 Signing Checksums", status: .present, note: "`docs/Signing-Checksums.txt` included, though the referenced binary lives externally.", matchedEntryId: checksumId),
                .init(id: "demo-chk-signature", label: "Detached GPG / Notarization Receipt", status: .missingSuspected, note: "No `.sig` or notarization ticket bundled alongside the checksum file.", matchedEntryId: nil),
                .init(id: "demo-chk-script", label: "Executable Script Clearance", status: .needsReview, note: "`scripts/verify-install.command` triggers a high-risk executable alert.", matchedEntryId: scriptId),
            ]

        return ZipAiManifestBrief(
            packageType: isZh ? "技术发布交付包" : "Technical Release Pack",
            headline: isZh ? "含 2 份可信发布文档，但夹带 1 个高危 `.command` 可执行脚本与 1 个嵌套归档"
                           : "2 clean release docs bundled alongside 1 high-risk `.command` script and 1 nested archive",
            summary: isZh
                ? "该压缩包对应 Q4 版本发布交付，包含 `Release-Notes.md` 与 `Signing-Checksums.txt` 两份安全文本，但同时混入了高危终端脚本 `scripts/verify-install.command` 与嵌套归档 `assets/legacy-icons.zip`。建议仅单文件提取 `docs/` 下的文档，并退回脚本项要求重新打包。"
                : "This archive delivers Q4 release documentation (`Release-Notes.md`, `Signing-Checksums.txt`), but also bundles a high-risk macOS terminal script (`scripts/verify-install.command`) and nested archive (`assets/legacy-icons.zip`). Extract only the safe `docs/` files and request a clean re-upload.",
            extractionGuidance: .selectiveSafeOnly,
            guidanceRationale: isZh
                ? "仅安全提取 `docs/Release-Notes.md` 与 `docs/Signing-Checksums.txt`；严禁全量解压，避免误触 `scripts/verify-install.command`。"
                : "Selectively extract `docs/Release-Notes.md` and `docs/Signing-Checksums.txt` only. Avoid Extract All due to `scripts/verify-install.command`.",
            detectedSourceLanguage: "en", categories: categories, riskInsights: riskInsights, deliverableChecks: checks,
            generatedAt: Date(), fromCache: false, isHeuristicFallback: false
        )
    }

    public static func demoFilenameTranslation(
        report: ZipArchiveInspectionReport, targetLanguage: TranslationTargetLanguage,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> ZipAiFilenameTranslation {
        let demoZhMap = [
            "docs/": "文档/", "docs/Release-Notes.md": "文档/发布说明.md",
            "docs/Signing-Checksums.txt": "文档/签名校验和.txt", "assets/legacy-icons.zip": "资源/旧版图标包.zip",
            "scripts/verify-install.command": "脚本/验证安装脚本.command",
        ]
        let demoJaMap = [
            "docs/": "ドキュメント/", "docs/Release-Notes.md": "ドキュメント/リリースノート.md",
            "docs/Signing-Checksums.txt": "ドキュメント/署名チェックサム.txt", "assets/legacy-icons.zip": "アセット/旧アイコン集.zip",
            "scripts/verify-install.command": "スクリプト/インストール検証.command",
        ]
        let demoEnMap = [
            "docs/": "Documents/", "docs/Release-Notes.md": "Documents/Release Notes.md",
            "docs/Signing-Checksums.txt": "Documents/Signing Checksums.txt", "assets/legacy-icons.zip": "Assets/Legacy Icons Archive.zip",
            "scripts/verify-install.command": "Scripts/Verify Install Script.command",
        ]
        var map: [Int: String] = [:]
        for entry in report.entries.prefix(maxTranslatableEntries) {
            let candidate: String = switch targetLanguage {
            case .zhHans: demoZhMap[entry.entryPath] ?? demoTranslateGenericPath(entry.entryPath, isDirectory: entry.isDirectory, prefix: "译")
            case .ja: demoJaMap[entry.entryPath] ?? entry.entryPath
            default: demoEnMap[entry.entryPath] ?? entry.entryPath
            }
            map[entry.id] = preserveExtensionAndSlashes(translated: candidate, original: entry.entryPath, isDirectory: entry.isDirectory)
        }
        return ZipAiFilenameTranslation(
            targetLanguage: targetLanguage, translatedPathsByEntryId: map,
            glossaryTermsApplied: glossaryEntries.filter(\.isEnabled).count,
            wasTruncated: report.entries.count > maxTranslatableEntries, generatedAt: Date(), fromCache: false
        )
    }

    public static func demoReplyDraft(
        report: ZipArchiveInspectionReport, brief: ZipAiManifestBrief?, parentContext: ZipAiParentContext?,
        selectedEntries: [ZipEntryInfo], selectedChecks: [ZipAiDeliverableCheck],
        intent: ZipAiReplyIntent, tone: ZipAiReplyTone,
        targetLanguage: TranslationTargetLanguage, nativeLanguage: TranslationTargetLanguage
    ) -> ZipAiReplyDraft {
        let (subjEn, bodyEn) = buildReplyTemplate(report: report, selectedEntries: selectedEntries, selectedChecks: selectedChecks, intent: intent, tone: tone, isZh: false)
        let (subjZh, bodyZh) = buildReplyTemplate(report: report, selectedEntries: selectedEntries, selectedChecks: selectedChecks, intent: intent, tone: tone, isZh: true)
        let subject = targetLanguage == .zhHans ? subjZh : subjEn
        let body = targetLanguage == .zhHans ? bodyZh : bodyEn
        return ZipAiReplyDraft(
            intent: intent, tone: tone, targetLanguage: targetLanguage, nativeLanguage: nativeLanguage,
            recipientEmail: parentContext?.senderEmail.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            subject: subject, body: body,
            backTranslationSubject: nativeLanguage == .zhHans ? subjZh : subjEn,
            backTranslationBody: nativeLanguage == .zhHans ? bodyZh : bodyEn,
            factGuard: verifyManifestFactGuard(
                draftText: "\(subject)\n\(body)", archiveFilename: report.filename,
                selectedEntryPaths: selectedEntries.map(\.entryPath), totalEntryCount: report.entryCount
            )
        )
    }

    // MARK: - Private Helpers

    private static func encodeCached<T: Codable & Sendable>(_ payload: T, now: Date) -> String? {
        (try? JSONEncoder().encode(CacheEnvelope(cachedAt: now, payload: payload))).flatMap { String(data: $0, encoding: .utf8) }
    }

    private static func decodeCached<T: Codable & Sendable>(_ json: String, now: Date, legacyDate: (T) -> Date) -> T? {
        guard let data = json.data(using: .utf8) else { return nil }
        if let env = try? JSONDecoder().decode(CacheEnvelope<T>.self, from: data) {
            return now.timeIntervalSince(env.cachedAt) <= cacheTtlSeconds ? env.payload : nil
        }
        if let legacy = try? JSONDecoder().decode(T.self, from: data) {
            return now.timeIntervalSince(legacyDate(legacy)) <= cacheTtlSeconds ? legacy : nil
        }
        return nil
    }

    private static func buildReplyTemplate(
        report: ZipArchiveInspectionReport, selectedEntries: [ZipEntryInfo], selectedChecks: [ZipAiDeliverableCheck],
        intent: ZipAiReplyIntent, tone: ZipAiReplyTone, isZh: Bool
    ) -> (String, String) {
        let archive = report.filename
        let entryList = selectedEntries.map { "• \(ZipArchiveInspectorEngine.sanitizeLeafFilename($0.entryPath)) (\($0.entryPath))" }.joined(separator: "\n")
        let checkList = selectedChecks.map { "• \($0.label): \($0.note)" }.joined(separator: "\n")
        let closing: String = switch (tone, isZh) {
        case (.complianceStrict, true): "依据公司信息安全与交付合规要求，请于回复中一并确认上述事项。谢谢配合。"
        case (.complianceStrict, false): "Per our security and deliverable compliance policy, please confirm the above items before sign-off."
        case (.direct, true): "麻烦尽快确认并更新，谢谢。"
        case (.direct, false): "Please confirm and send an updated package at your earliest convenience."
        case (.diplomatic, true): "感谢您的支持与配合，期待您的回复。"
        case (.diplomatic, false): "Thank you very much for your help and quick turnaround."
        }
        switch intent {
        case .confirmReceipt:
            let lines = entryList.isEmpty ? "• \(archive) (\(report.entryCount) entries)" : entryList
            return isZh
                ? ("确认收到压缩包：\(archive)", "您好，\n\n我们已收到并完成压缩包 \(archive)（共 \(report.entryCount) 条记录）的清点，核对核心文件如下：\n\(lines)\n\n我们已开始审阅其中的文档内容。\(closing)")
                : ("Receipt Confirmed: \(archive)", "Hello,\n\nWe received and inspected \(archive) (\(report.entryCount) entries). Key items verified in the manifest:\n\(lines)\n\nOur team has started reviewing the deliverables. \(closing)")
        case .requestMissing:
            let missingBlock = [entryList, checkList].filter { !$0.isEmpty }.joined(separator: "\n")
            let fallbackLine = isZh ? "• 请补充缺失的正式签名/配套交付文件" : "• Missing supporting signature / deliverable document"
            return isZh
                ? ("请补充缺失交付物：\(archive)", "您好，\n\n我们在核对压缩包 \(archive)（共 \(report.entryCount) 条记录）时发现以下交付项疑似缺失或需补充：\n\(missingBlock.isEmpty ? fallbackLine : missingBlock)\n\n烦请补充完整后重新发送。\(closing)")
                : ("Follow-Up on Missing Deliverables: \(archive)", "Hello,\n\nWhile auditing \(archive) (\(report.entryCount) entries), we noticed the following items appear missing or incomplete:\n\(missingBlock.isEmpty ? fallbackLine : missingBlock)\n\nCould you please share the missing files? \(closing)")
        case .flagUnsafeReupload:
            let riskBlock = entryList.isEmpty ? "• \(archive)" : entryList
            return isZh
                ? ("安全提示：请移除 \(archive) 中的高危文件并重新上传", "您好，\n\n我们在对压缩包 \(archive) 执行安全清单检查时，发现以下条目触发高危安全警报（暂未解压）：\n\(riskBlock)\n\n为确保交付安全，请移除可执行脚本/可疑嵌套条目后重新打包上传干净版本。\(closing)")
                : ("Action Required: Please Remove Flagged Files in \(archive) & Re-Upload", "Hello,\n\nOur archive security inspection flagged the following entries inside \(archive) (quarantined before extraction):\n\(riskBlock)\n\nPlease remove any executable scripts or risky entries and re-upload a clean archive. \(closing)")
        case .clarifyVersion:
            let focusBlock = [entryList, checkList].filter { !$0.isEmpty }.joined(separator: "\n")
            return isZh
                ? ("请确认 \(archive) 的文件名与版本信息", "您好，\n\n在审阅压缩包 \(archive)（共 \(report.entryCount) 条记录）时，烦请帮忙确认以下条目的最新版本号及用途：\n\(focusBlock.isEmpty ? "• \(archive)" : focusBlock)\n\n确认无误后我们将立即进入下一步处理。\(closing)")
                : ("Filename & Version Clarification: \(archive)", "Hello,\n\nWhile reviewing \(archive) (\(report.entryCount) entries), could you please confirm the exact version and purpose of the following items?\n\(focusBlock.isEmpty ? "• \(archive)" : focusBlock)\n\nOnce confirmed, we will proceed right away. \(closing)")
        }
    }

    private static func minimumGuidance(for report: ZipArchiveInspectionReport) -> ZipAiExtractionGuidance {
        let quarantineKinds: Set<ZipRiskKind> = [.zipSlipPath, .absolutePath, .nullByteOrControl, .zipBombRatio, .doubleExtensionLure]
        if report.summaryFindings.contains(where: { quarantineKinds.contains($0) }) { return .quarantineReject }
        return (report.riskyEntryCount > 0 || report.overallSeverity != .safe) ? .selectiveSafeOnly : .safeAll
    }

    private static func buildCategoryRollups(report: ZipArchiveInspectionReport, isZh: Bool) -> [ZipAiCategoryRollup] {
        var docs = 0, dataFiles = 0, scripts = 0, media = 0, archives = 0
        let dataExts: Set<String> = ["csv", "xls", "xlsx", "json", "xml", "yaml", "yml", "numbers", "tsv"]
        let scriptExts: Set<String> = ["sh", "command", "exe", "bat", "cmd", "ps1", "js", "py", "rb", "swift", "ts", "dmg", "pkg"]
        let mediaExts: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "svg", "heic", "mp4", "mov", "mp3", "wav"]
        let archiveExts: Set<String> = ["zip", "tar", "gz", "tgz", "7z", "rar"]

        for entry in report.entries where !entry.isDirectory {
            let ext = URL(fileURLWithPath: entry.entryPath).pathExtension.lowercased()
            if dataExts.contains(ext) { dataFiles += 1 }
            else if scriptExts.contains(ext) { scripts += 1 }
            else if mediaExts.contains(ext) { media += 1 }
            else if archiveExts.contains(ext) { archives += 1 }
            else { docs += 1 }
        }
        var out: [ZipAiCategoryRollup] = []
        if docs > 0 { out.append(.init(id: "cat-docs", categoryName: isZh ? "文档与合同" : "Contracts & Docs", fileCount: docs, summary: isZh ? "PDF、Markdown、文本或办公文档。" : "PDF, Markdown, text, and office documents.")) }
        if dataFiles > 0 { out.append(.init(id: "cat-data", categoryName: isZh ? "财务与数据表" : "Financials & Data", fileCount: dataFiles, summary: isZh ? "表格或结构化数据文件。" : "Spreadsheets and structured data tables.")) }
        if scripts > 0 { out.append(.init(id: "cat-scripts", categoryName: isZh ? "代码与脚本" : "Code & Scripts", fileCount: scripts, summary: isZh ? "可执行脚本或安装载荷，需安全复核。" : "Scripts or executables requiring review.")) }
        if media > 0 { out.append(.init(id: "cat-media", categoryName: isZh ? "图片与媒体" : "Media & Assets", fileCount: media, summary: isZh ? "视觉设计图或音视频素材。" : "Visual assets and media files.")) }
        if archives > 0 { out.append(.init(id: "cat-archives", categoryName: isZh ? "嵌套归档" : "Nested Archives", fileCount: archives, summary: isZh ? "内嵌压缩包，建议逐层检查。" : "Embedded archives needing inspection.")) }
        return out
    }

    private static func inferPackageArchetype(report: ZipArchiveInspectionReport, subject: String, isZh: Bool) -> String {
        let lower = "\(report.filename) \(subject)".lowercased()
        if report.overallSeverity == .high && report.summaryFindings.contains(.doubleExtensionLure) { return isZh ? "可疑混合压缩包" : "Suspicious / Mixed Archive" }
        if ["contract", "legal", "msa", "合同", "契約"].contains(where: { lower.contains($0) }) { return isZh ? "法务与合同交付包" : "Legal / Contract Bundle" }
        if ["invoice", "q4", "close", "finance", "对账"].contains(where: { lower.contains($0) }) { return isZh ? "财务结算资料包" : "Financial Close Pack" }
        if ["release", "build", "sdk", "发布"].contains(where: { lower.contains($0) }) { return isZh ? "技术发布交付包" : "Technical Release" }
        return isZh ? "供应商交付资料包" : "Vendor Deliverables"
    }

    private static func buildHeuristicChecks(report: ZipArchiveInspectionReport, isZh: Bool) -> [ZipAiDeliverableCheck] {
        var checks: [ZipAiDeliverableCheck] = []
        let safeDocs = report.entries.filter { !$0.isDirectory && $0.findings.isEmpty }
        if let firstSafe = safeDocs.first {
            checks.append(.init(id: "chk-safe-docs", label: isZh ? "可安全提取文档" : "Safe Extractable Files", status: .present,
                                note: isZh ? "共 \(safeDocs.count) 个安全文件可直接单文件提取。" : "\(safeDocs.count) clean file(s) ready for isolated extraction.", matchedEntryId: firstSafe.id))
        }
        for entry in report.entries.filter({ !$0.findings.isEmpty }).prefix(4) {
            checks.append(.init(id: "chk-risk-\(entry.id)", label: ZipArchiveInspectorEngine.sanitizeLeafFilename(entry.entryPath), status: .needsReview,
                                note: isZh ? "触发 \(entry.findings.count) 项 Threat Radar 风险提示。" : "Triggered \(entry.findings.count) Threat Radar finding(s).", matchedEntryId: entry.id))
        }
        if report.isTruncated {
            checks.append(.init(id: "chk-truncated", label: isZh ? "超大条目列表截断" : "Entry Inspection Cap Reached", status: .needsReview,
                                note: isZh ? "压缩包超过单次扫描上限，建议拆包交付。" : "Archive exceeded max single-pass entry cap; request split delivery.", matchedEntryId: nil))
        }
        return checks
    }

    private static func localRiskExplanation(for kind: ZipRiskKind, entry: ZipEntryInfo, isZh: Bool) -> String {
        switch kind {
        case .dangerousExecutable: isZh ? "检测到可执行扩展名，直接运行可能执行未受控代码。" : "Executable file extension can run arbitrary commands if opened."
        case .doubleExtensionLure: isZh ? "双后缀伪装成文档，实为高危可执行载荷。" : "Double-extension decoy masquerades as a document while executing code."
        case .nestedArchive: isZh ? "嵌套压缩包会遮蔽内部文件，无法在首层目录中直接核验。" : "Nested archive hides inner entries from first-level manifest inspection."
        case .encryptedEntry: isZh ? "加密条目无法离线安全审计，需确认密码来源。" : "Password-protected entry cannot be audited offline."
        case .zipSlipPath, .absolutePath: isZh ? "异常路径可能将文件写入目标目录之外（Zip-Slip 攻击）。" : "Malicious traversal or absolute path can overwrite files outside the target folder."
        case .zipBombRatio: isZh ? "压缩倍率异常偏高（\(String(format: "%.1f×", entry.compressionRatio))），存在压缩炸弹风险。" : "Extreme compression ratio (\(String(format: "%.1f×", entry.compressionRatio))) indicates a potential zip bomb."
        case .oversizedUncompressed: isZh ? "解压体积异常庞大，可能耗尽本地磁盘空间。" : "Oversized uncompressed payload could exhaust disk space."
        case .nullByteOrControl: isZh ? "文件名包含控制或双向文字欺骗字符。" : "Filename embeds control or bidirectional spoofing characters."
        case .tooManyEntries: isZh ? "压缩包条目数量过多，已触发安全上限。" : "Archive contains an unusually high entry count."
        }
    }

    private static func localRiskAction(for kind: ZipRiskKind, isZh: Bool) -> String {
        switch kind {
        case .dangerousExecutable, .doubleExtensionLure, .zipSlipPath, .absolutePath, .zipBombRatio, .nullByteOrControl:
            isZh ? "切勿提取，回复发件人要求移除并重传干净包。" : "Do not extract; ask sender to strip this entry and re-upload."
        case .nestedArchive, .encryptedEntry, .oversizedUncompressed, .tooManyEntries:
            isZh ? "先向发件人核实用途，确认后再单独审查。" : "Verify purpose with the sender before extracting separately."
        }
    }

    private static func parseCategories(_ raw: [[String: Any]]?) -> [ZipAiCategoryRollup] {
        (raw ?? []).prefix(6).enumerated().compactMap { idx, item in
            guard let name = firstNonEmpty(item["categoryName"] as? String, item["category_name"] as? String, item["name"] as? String) else { return nil }
            let count = (item["fileCount"] as? Int) ?? (item["file_count"] as? Int) ?? 1
            return ZipAiCategoryRollup(id: "ai-cat-\(idx)", categoryName: name, fileCount: max(0, count), summary: firstNonEmpty(item["summary"] as? String) ?? "")
        }
    }

    private static func parseRiskInsights(_ raw: [[String: Any]]?, report: ZipArchiveInspectionReport) -> [ZipAiFindingInsight] {
        (raw ?? []).prefix(12).enumerated().compactMap { idx, item in
            let path = firstNonEmpty(item["entryPath"] as? String, item["entry_path"] as? String) ?? ""
            let rawId = (item["entryId"] as? Int) ?? (item["entry_id"] as? Int)
            let matched = rawId.flatMap { id in report.entries.first { $0.id == id } }
                ?? report.entries.first { $0.entryPath.caseInsensitiveCompare(path) == .orderedSame }
                ?? report.entries.first { !path.isEmpty && $0.entryPath.localizedCaseInsensitiveContains(path) }
            let resolvedPath = matched?.entryPath ?? path
            let explanation = firstNonEmpty(item["plainExplanation"] as? String, item["plain_explanation"] as? String) ?? ""
            let action = firstNonEmpty(item["recommendedAction"] as? String, item["recommended_action"] as? String) ?? ""
            guard !resolvedPath.isEmpty, (!explanation.isEmpty || !action.isEmpty) else { return nil }
            let parsedSev: ZipRiskSeverity = switch (item["severity"] as? String ?? "").lowercased() {
            case "high", "critical": .high
            case "caution", "medium", "warning": .caution
            case "safe", "low": .safe
            default: matched?.highestSeverity ?? .caution
            }
            return ZipAiFindingInsight(
                id: "ai-risk-\(idx)", entryId: matched?.id, entryPath: resolvedPath,
                severity: matched.map { max($0.highestSeverity, parsedSev) } ?? parsedSev,
                plainExplanation: explanation, recommendedAction: action
            )
        }
    }

    private static func parseDeliverableChecks(_ raw: [[String: Any]]?, report: ZipArchiveInspectionReport) -> [ZipAiDeliverableCheck] {
        (raw ?? []).prefix(10).enumerated().compactMap { idx, item in
            guard let label = firstNonEmpty(item["label"] as? String) else { return nil }
            let statusStr = (item["status"] as? String ?? "needs_review").lowercased().replacingOccurrences(of: "-", with: "_")
            let status: ZipAiDeliverableStatus = switch statusStr {
            case "present", "ok", "verified": .present
            case "missing_suspected", "missing", "missingsuspected": .missingSuspected
            default: .needsReview
            }
            let rawId = (item["matchedEntryId"] as? Int) ?? (item["matched_entry_id"] as? Int)
            let matchedId = rawId.flatMap { id in report.entries.contains(where: { $0.id == id }) ? id : nil }
            return ZipAiDeliverableCheck(id: "ai-chk-\(idx)", label: label, status: status, note: firstNonEmpty(item["note"] as? String) ?? "", matchedEntryId: matchedId)
        }
    }

    private static func mapGuidance(_ raw: String) -> ZipAiExtractionGuidance? {
        switch raw.lowercased().replacingOccurrences(of: "-", with: "_").replacingOccurrences(of: " ", with: "_") {
        case "safe_all", "safeall", "safe": .safeAll
        case "selective_safe_only", "selectivesafeonly", "selective": .selectiveSafeOnly
        case "quarantine_reject", "quarantinereject", "quarantine", "reject": .quarantineReject
        default: nil
        }
    }

    private static func exactExtensionSuffix(of path: String) -> String {
        let leaf = path.split(separator: "/").last.map(String.init) ?? path
        let parts = leaf.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2 else { return "" }
        if parts.count >= 3, ["tar", "pdf", "doc", "docx", "xls", "xlsx", "txt"].contains(parts[parts.count - 2].lowercased()) {
            return ".\(parts[parts.count - 2]).\(parts[parts.count - 1])"
        }
        let last = parts[parts.count - 1]
        return (!last.isEmpty && last.count <= 12 && !last.contains(" ")) ? ".\(last)" : ""
    }

    private static func demoTranslateGenericPath(_ path: String, isDirectory: Bool, prefix: String) -> String {
        if isDirectory { return "\(prefix)/\(path)" }
        let ext = exactExtensionSuffix(of: path)
        return "\(ext.isEmpty ? path : String(path.dropLast(ext.count)))（\(prefix)）\(ext)"
    }

    private static func stripDirectiveHeaders(_ raw: String) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let endRules = text.range(of: "[END RULES]", options: [.caseInsensitive]) {
            return String(text[endRules.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let endGlossary = text.range(of: "[END GLOSSARY]", options: [.caseInsensitive]) {
            return String(text[endGlossary.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }

    private static func firstNonEmpty(_ values: String?...) -> String? {
        for v in values { if let t = v?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return t } }
        return nil
    }

    private static func extractFirstJsonObject(from text: String) -> String? {
        var depth = 0, inString = false, escaped = false; var startIdx: String.Index?
        for idx in text.indices {
            let ch = text[idx]
            if inString {
                if escaped { escaped = false } else if ch == "\\" { escaped = true } else if ch == "\"" { inString = false }
                continue
            }
            if ch == "\"" { inString = true }
            else if ch == "{" { if depth == 0 { startIdx = idx }; depth += 1 }
            else if ch == "}" { depth -= 1; if depth == 0, let s = startIdx { return String(text[s...idx]) } }
        }
        return nil
    }

    private static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { hash ^= UInt64(byte); hash = hash &* 0x00000100000001b3 }
        return hash
    }
}
