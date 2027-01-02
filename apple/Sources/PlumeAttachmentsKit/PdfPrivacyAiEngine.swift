import Foundation
import PlumeModels

/// Pure-Swift, `Sendable` engine for AI PDF privacy risk diagnostics, `[SEG N]` bilingual
/// metadata/comment translation, 6-hour SQLite KV cache envelopes, dual Evidence & Non-Leak
/// Fact Guard, and offline `--demo` / heuristic fallbacks.
public enum PdfPrivacyAiEngine: Sendable {
    public static let cacheTtlSeconds: TimeInterval = 6 * 3600

    public struct TranslatableSegmentSpec: Sendable, Equatable {
        public let id: String
        public let sourceKind: PdfAiSegmentSourceKind
        public let label: String
        public let pageIndex: Int?
        public let text: String
        public let severity: PdfRiskSeverity

        public init(
            id: String,
            sourceKind: PdfAiSegmentSourceKind,
            label: String,
            pageIndex: Int? = nil,
            text: String,
            severity: PdfRiskSeverity
        ) {
            self.id = id; self.sourceKind = sourceKind; self.label = label
            self.pageIndex = pageIndex; self.text = text; self.severity = severity
        }
    }

    private struct CacheEnvelope<Payload: Codable>: Codable {
        let cachedAt: Date
        let payload: Payload
    }

    // MARK: - Deterministic FNV-1a Fingerprinting & Cache Codecs

    public static func contentFingerprint(report: PdfPrivacyInspectionReport, scrubResult: PdfScrubResult? = nil) -> String {
        var parts: [String] = [
            report.filename, String(report.pageCount), String(report.byteSize),
            report.isEncrypted ? "1" : "0", String(report.outlineBookmarkCount), String(report.formFieldCount),
        ]
        for field in report.metadataFields { parts.append("\(field.kind.rawValue)=\(field.value)") }
        for note in report.annotationFindings {
            parts.append("p\(note.pageIndex):\(note.annotationType):\(note.userName ?? ""):\(note.contentsPreview ?? "")")
        }
        if let s = scrubResult {
            parts.append("scrub:\(s.after.overallSeverity.rawValue):\(s.removedMetadataCount):\(s.removedAnnotationCount):\(s.removedOutlineCount):\(s.removedFormFieldCount)")
        }
        return String(format: "%016llx", fnv1a64(parts.joined(separator: "\u{1F}")))
    }

    public static func auditCacheKey(report: PdfPrivacyInspectionReport, scrubResult: PdfScrubResult? = nil, targetLanguage: TranslationTargetLanguage) -> String {
        "pdf_ai_audit:\(contentFingerprint(report: report, scrubResult: scrubResult)):\(targetLanguage.rawValue)"
    }

    public static func bilingualCacheKey(report: PdfPrivacyInspectionReport, targetLanguage: TranslationTargetLanguage, glossaryFingerprint: String = "none") -> String {
        let base = "pdf_ai_bilingual:\(contentFingerprint(report: report)):\(targetLanguage.rawValue)"
        return glossaryFingerprint == "none" ? base : "\(base):\(glossaryFingerprint)"
    }

    public static func encodeAuditCache(_ report: PdfAiAuditReport, now: Date = Date()) -> String? {
        (try? JSONEncoder().encode(CacheEnvelope(cachedAt: now, payload: report))).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeAuditCache(_ json: String, now: Date = Date()) -> PdfAiAuditReport? {
        guard let data = json.data(using: .utf8),
              let env = try? JSONDecoder().decode(CacheEnvelope<PdfAiAuditReport>.self, from: data),
              now.timeIntervalSince(env.cachedAt) <= cacheTtlSeconds else { return nil }
        var report = env.payload; report.fromCache = true; return report
    }

    public static func encodeBilingualCache(_ translation: PdfAiBilingualTranslation, now: Date = Date()) -> String? {
        (try? JSONEncoder().encode(CacheEnvelope(cachedAt: now, payload: translation))).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeBilingualCache(_ json: String, now: Date = Date()) -> PdfAiBilingualTranslation? {
        guard let data = json.data(using: .utf8),
              let env = try? JSONDecoder().decode(CacheEnvelope<PdfAiBilingualTranslation>.self, from: data),
              now.timeIntervalSince(env.cachedAt) <= cacheTtlSeconds else { return nil }
        var tr = env.payload; tr.fromCache = true; return tr
    }

    private static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { hash ^= UInt64(byte); hash = hash &* 0x00000100000001b3 }
        return hash
    }

    // MARK: - Audit Prompt & Fault-Tolerant Parser

    public static func buildAuditPrompt(report: PdfPrivacyInspectionReport, scrubResult: PdfScrubResult?, targetLanguage: TranslationTargetLanguage) -> String {
        let metaLines = report.metadataFields.map { "- \($0.rawKey) (\($0.kind.rawValue)): \($0.value)" }.joined(separator: "\n")
        let noteLines = report.annotationFindings.map {
            "- Page \($0.pageIndex + 1) [\($0.annotationType)] author=\($0.userName ?? "none") link=\($0.hasExternalLink): \($0.contentsPreview ?? "(no text)")"
        }.joined(separator: "\n")
        let scrubSummary = scrubResult.map {
            "ScrubApplied=true; removedMeta=\($0.removedMetadataCount), removedNotes=\($0.removedAnnotationCount), removedOutlines=\($0.removedOutlineCount), removedForms=\($0.removedFormFieldCount), afterSeverity=\($0.after.overallSeverity.rawValue)"
        } ?? "ScrubApplied=false"
        return """
        You are a senior PDF privacy & compliance auditor. Return ONLY valid JSON (no markdown fences) in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        Document: file="\(report.filename)", pages=\(report.pageCount), bytes=\(report.byteSize), encrypted=\(report.isEncrypted), outlines=\(report.outlineBookmarkCount), forms=\(report.formFieldCount), overallSeverity=\(report.overallSeverity.rawValue)
        \(scrubSummary)
        Metadata:
        \(metaLines.isEmpty ? "(none)" : metaLines)
        Annotations:
        \(noteLines.isEmpty ? "(none)" : noteLines)
        JSON schema: {"riskScore":0,"verdict":"safe_to_share|scrub_recommended|do_not_share_unscrubbed","executiveSummary":"2-3 sentences","findings":[{"category":"identity_leak|hidden_commentary|toolchain_fingerprint|timeline_trace|external_link|interactive_structure","severity":"clean|low|medium|high","sourceRef":"Author or Page 1 · Text","pageIndex":0,"title":"short title","explanation":"why risky","remediationHint":"action"}],"recommendedPolicy":{"stripAuthorAndSubject":true,"stripSoftwareIdentity":true,"stripTimestamps":true,"removeCommentAnnotations":true,"stripOutlineBookmarks":false,"stripFormFields":false,"rationale":"short rationale"}}
        """
    }

    public static func parseAuditReport(raw: String, report: PdfPrivacyInspectionReport, scrubResult: PdfScrubResult?, targetLanguage: TranslationTargetLanguage) -> PdfAiAuditReport {
        let fallback = heuristicAuditReport(report: report, scrubResult: scrubResult, targetLanguage: targetLanguage)
        guard let jsonStr = extractFirstJsonObject(from: raw),
              let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return fallback }

        let summary = firstNonEmpty(obj["executiveSummary"] as? String, obj["executive_summary"] as? String) ?? ""
        guard !summary.isEmpty else { return fallback }

        let score = (obj["riskScore"] as? Int) ?? (obj["risk_score"] as? Int) ?? fallback.riskScore
        let verdict = mapVerdict(firstNonEmpty(obj["verdict"] as? String) ?? "") ?? fallback.verdict

        var findings: [PdfAiExposureFinding] = []
        if let rawFindings = obj["findings"] as? [[String: Any]] {
            for (idx, item) in rawFindings.prefix(10).enumerated() {
                let title = firstNonEmpty(item["title"] as? String) ?? ""
                let explanation = firstNonEmpty(item["explanation"] as? String) ?? ""
                guard !title.isEmpty || !explanation.isEmpty else { continue }
                let cat = mapCategory(firstNonEmpty(item["category"] as? String) ?? "") ?? .hiddenCommentary
                let sev = mapSeverity(firstNonEmpty(item["severity"] as? String) ?? "") ?? .medium
                let sourceRef = firstNonEmpty(item["sourceRef"] as? String, item["source_ref"] as? String) ?? "PDF"
                let pageIdx = (item["pageIndex"] as? Int) ?? (item["page_index"] as? Int)
                let hint = firstNonEmpty(item["remediationHint"] as? String, item["remediation_hint"] as? String) ?? ""
                findings.append(PdfAiExposureFinding(
                    id: "ai-finding-\(idx)", category: cat, severity: sev, sourceRef: sourceRef, pageIndex: pageIdx,
                    title: title.isEmpty ? sourceRef : title, explanation: explanation,
                    remediationHint: hint.isEmpty ? fallback.recommendedPolicy.rationale : hint
                ))
            }
        }

        let policyObj = (obj["recommendedPolicy"] as? [String: Any]) ?? (obj["recommended_policy"] as? [String: Any])
        let fbPol = fallback.recommendedPolicy
        let policy = policyObj.map { p in
            PdfAiRecommendedPolicy(
                stripAuthorAndSubject: (p["stripAuthorAndSubject"] as? Bool) ?? (p["strip_author_and_subject"] as? Bool) ?? fbPol.stripAuthorAndSubject,
                stripSoftwareIdentity: (p["stripSoftwareIdentity"] as? Bool) ?? (p["strip_software_identity"] as? Bool) ?? fbPol.stripSoftwareIdentity,
                stripTimestamps: (p["stripTimestamps"] as? Bool) ?? (p["strip_timestamps"] as? Bool) ?? fbPol.stripTimestamps,
                removeCommentAnnotations: (p["removeCommentAnnotations"] as? Bool) ?? (p["remove_comment_annotations"] as? Bool) ?? fbPol.removeCommentAnnotations,
                stripOutlineBookmarks: (p["stripOutlineBookmarks"] as? Bool) ?? (p["strip_outline_bookmarks"] as? Bool) ?? fbPol.stripOutlineBookmarks,
                stripFormFields: (p["stripFormFields"] as? Bool) ?? (p["strip_form_fields"] as? Bool) ?? fbPol.stripFormFields,
                rationale: firstNonEmpty(p["rationale"] as? String) ?? fbPol.rationale
            )
        } ?? fbPol

        return PdfAiAuditReport(
            riskScore: score, verdict: verdict, executiveSummary: summary,
            findings: findings.isEmpty ? fallback.findings : findings, recommendedPolicy: policy,
            targetLanguage: targetLanguage, isDemo: report.isDemoSample, isHeuristic: false, fromCache: false
        )
    }

    // MARK: - Bilingual [SEG N] Translation

    public static func collectSegmentSpecs(from report: PdfPrivacyInspectionReport) -> [TranslatableSegmentSpec] {
        var specs: [TranslatableSegmentSpec] = []
        for kind in [PdfMetadataFieldKind.title, .subject, .keywords, .author] {
            if let field = report.metadataFields.first(where: { $0.kind == kind }),
               !field.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                specs.append(TranslatableSegmentSpec(
                    id: "meta-\(field.kind.rawValue)", sourceKind: .metadata, label: field.rawKey,
                    pageIndex: nil, text: field.value, severity: field.severity
                ))
            }
        }
        for note in report.annotationFindings {
            if let preview = note.contentsPreview?.trimmingCharacters(in: .whitespacesAndNewlines), !preview.isEmpty {
                let authorSuffix = note.userName.map { " · \($0)" } ?? ""
                specs.append(TranslatableSegmentSpec(
                    id: "ann-\(note.id)", sourceKind: .annotation, label: "\(note.annotationType)\(authorSuffix)",
                    pageIndex: note.pageIndex, text: preview, severity: note.severity
                ))
            }
        }
        return specs
    }

    public static func encodeSegmentedPayload(specs: [TranslatableSegmentSpec], glossaryEntries: [TranslationGlossaryEntry] = []) -> String {
        let active = glossaryEntries.filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        var prefix = ""
        if !active.isEmpty {
            let rules = active.prefix(20).map { entry -> String in
                let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
                return entry.effectivePreserveOriginal
                    ? "- Keep \"\(src)\" verbatim."
                    : "- Translate \"\(src)\" as \"\(entry.target.trimmingCharacters(in: .whitespacesAndNewlines))\"."
            }.joined(separator: "\n")
            prefix = "[GLOSSARY RULES - DO NOT ECHO THIS HEADER]\n\(rules)\n[END GLOSSARY]\n\n"
        }
        let body = specs.enumerated().map { "[SEG \($0.offset)]\n\($0.element.text)" }.joined(separator: "\n\n")
        return prefix + body
    }

    public static func parseSegmentedTranslation(_ raw: String, specs: [TranslatableSegmentSpec], targetLanguage: TranslationTargetLanguage, glossaryTermCount: Int) -> PdfAiBilingualTranslation {
        let cleaned = stripGlossaryEcho(stripCodeFences(raw))
        var mapped: [Int: String] = [:]

        if let regex = try? NSRegularExpression(pattern: #"\[SEG\s*(\d+)\]\s*:?"#, options: [.caseInsensitive]) {
            let ns = cleaned as NSString
            let matches = regex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length))
            for (idx, match) in matches.enumerated() {
                guard match.numberOfRanges >= 2, let segId = Int(ns.substring(with: match.range(at: 1))) else { continue }
                let start = match.range.location + match.range.length
                let end = (idx + 1 < matches.count) ? matches[idx + 1].range.location : ns.length
                guard end >= start else { continue }
                let slice = ns.substring(with: NSRange(location: start, length: end - start)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !slice.isEmpty { mapped[segId] = slice }
            }
        }
        if mapped.isEmpty {
            let parts = cleaned.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            for (idx, part) in parts.enumerated() where idx < specs.count { mapped[idx] = part }
        }

        let segments = specs.enumerated().map { idx, spec in
            let tr = mapped[idx] ?? (specs.count == 1 ? cleaned : spec.text)
            return PdfAiTranslatedSegment(
                id: spec.id, sourceKind: spec.sourceKind, label: spec.label, pageIndex: spec.pageIndex,
                originalText: spec.text, translatedText: tr.isEmpty ? spec.text : tr, severity: spec.severity
            )
        }
        let note = targetLanguage == .zhHans
            ? "已完成 \(segments.count) 条 PDF 元数据与隐藏批注的双语对照翻译。"
            : "Translated \(segments.count) PDF metadata field(s) and hidden annotation comment(s)."
        return PdfAiBilingualTranslation(targetLanguage: targetLanguage, segments: segments, summaryNote: note, glossaryTermCount: glossaryTermCount)
    }

    // MARK: - Clearance Prompt, Parser & Dual Evidence + Non-Leak Fact Guard

    public static func buildClearancePrompt(
        report: PdfPrivacyInspectionReport, audit: PdfAiAuditReport?, scrubResult: PdfScrubResult?,
        intent: PdfAiClearanceIntent, tone: PdfAiClearanceTone, targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage, userInstruction: String, glossaryEntries: [TranslationGlossaryEntry]
    ) -> String {
        let activeFilename = scrubResult?.suggestedFilename ?? report.filename
        let itemCount = resolvedActionItemCount(report: report, scrubResult: scrubResult)
        let glossaryBlock = glossaryEntries.isEmpty ? "" : encodeSegmentedPayload(specs: [], glossaryEntries: glossaryEntries)
        let privacyRule = intent.isExternalFacing
            ? "STRICT NON-LEAK RULE: NEVER quote or repeat sensitive scrubbed author names, internal handles, or sticky-note comment text verbatim in the subject or body."
            : "Internal compliance memo: you may reference verified finding categories and remediation counts for Legal/Security."
        let extra = userInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        return """
        Draft a PDF privacy compliance email in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)) and provide a back-translation in \(nativeLanguage.nativeName) (\(nativeLanguage.aiLanguageCode)).
        Return ONLY valid JSON (no markdown fences): {"subject":"...","body":"...","backTranslationSubject":"...","backTranslationBody":"..."}
        Intent: \(intent.rawValue) | Tone: \(tone.rawValue)
        REQUIRED VERBATIM FACTS: exact filename "\(activeFilename)", page count "\(report.pageCount)", and item/scrub count "\(itemCount)".
        \(privacyRule)
        Audit context: verdict=\(audit?.verdict.rawValue ?? "scrub_recommended"), metadataFields=\(report.metadataFields.count), annotations=\(report.annotationFindings.count), outlines=\(report.outlineBookmarkCount), forms=\(report.formFieldCount).
        \(extra.isEmpty ? "" : "User instruction: \(extra)")
        \(glossaryBlock)
        """
    }

    public static func parseClearanceDraft(
        raw: String, fallbackSubject: String, report: PdfPrivacyInspectionReport, scrubResult: PdfScrubResult?,
        intent: PdfAiClearanceIntent, tone: PdfAiClearanceTone, targetLanguage: TranslationTargetLanguage, recipientSuggestion: String
    ) -> PdfAiClearanceDraft? {
        guard let jsonStr = extractFirstJsonObject(from: raw),
              let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let body = firstNonEmpty(obj["body"] as? String) ?? ""
        guard !body.isEmpty else { return nil }
        let subject = firstNonEmpty(obj["subject"] as? String) ?? fallbackSubject
        let btSubject = firstNonEmpty(obj["backTranslationSubject"] as? String, obj["back_translation_subject"] as? String) ?? subject
        let btBody = firstNonEmpty(obj["backTranslationBody"] as? String, obj["back_translation_body"] as? String) ?? body
        let guardReport = evaluateFactGuard(subject: subject, body: body, report: report, scrubResult: scrubResult, intent: intent)
        return PdfAiClearanceDraft(
            intent: intent, tone: tone, targetLanguage: targetLanguage, recipientSuggestion: recipientSuggestion,
            subject: subject, body: body, backTranslationSubject: btSubject, backTranslationBody: btBody,
            factGuard: guardReport, isDemo: report.isDemoSample, isHeuristic: false
        )
    }

    public static func evaluateFactGuard(draft: PdfAiClearanceDraft, report: PdfPrivacyInspectionReport, scrubResult: PdfScrubResult?, intent: PdfAiClearanceIntent) -> PdfAiFactGuardReport {
        evaluateFactGuard(subject: draft.subject, body: draft.body, report: report, scrubResult: scrubResult, intent: intent)
    }

    public static func evaluateFactGuard(subject: String, body: String, report: PdfPrivacyInspectionReport, scrubResult: PdfScrubResult?, intent: PdfAiClearanceIntent) -> PdfAiFactGuardReport {
        let combined = "\(subject)\n\(body)"
        var preserved: [String] = []
        var missing: [String] = []

        let targetFilename = scrubResult?.suggestedFilename ?? report.filename
        if combined.localizedCaseInsensitiveContains(targetFilename) || combined.localizedCaseInsensitiveContains(report.filename) {
            preserved.append(targetFilename)
        } else {
            missing.append(targetFilename)
        }

        let pageToken = "\(report.pageCount)"
        if containsNumericToken(pageToken, in: combined) { preserved.append("\(pageToken)p") } else { missing.append("\(pageToken)p") }

        let countVal = resolvedActionItemCount(report: report, scrubResult: scrubResult)
        if countVal > 0 {
            let countToken = "\(countVal)"
            if containsNumericToken(countToken, in: combined) { preserved.append("\(countToken) items") } else { missing.append("\(countToken) items") }
        }

        var leaked: [String] = []
        if intent.isExternalFacing {
            var sensitiveCandidates: [String] = []
            for field in report.metadataFields where field.kind == .author {
                let v = field.value.trimmingCharacters(in: .whitespacesAndNewlines)
                if v.count > 6 { sensitiveCandidates.append(v) }
            }
            for note in report.annotationFindings {
                if let author = note.userName?.trimmingCharacters(in: .whitespacesAndNewlines), author.count > 6 { sensitiveCandidates.append(author) }
                if let preview = note.contentsPreview?.trimmingCharacters(in: .whitespacesAndNewlines), preview.count > 6 { sensitiveCandidates.append(preview) }
            }
            var seen = Set<String>()
            for candidate in sensitiveCandidates where seen.insert(candidate.lowercased()).inserted {
                if combined.localizedCaseInsensitiveContains(candidate) {
                    leaked.append(candidate.count > 34 ? String(candidate.prefix(33)) + "…" : candidate)
                }
            }
        }
        return PdfAiFactGuardReport(preservedFacts: preserved, missingFacts: missing, leakedSensitiveTokens: leaked)
    }

    // MARK: - Heuristic & Demo Fixtures

    public static func demoAuditReport(report: PdfPrivacyInspectionReport, scrubResult: PdfScrubResult?, targetLanguage: TranslationTargetLanguage) -> PdfAiAuditReport {
        let base = heuristicAuditReport(report: report, scrubResult: scrubResult, targetLanguage: targetLanguage)
        return PdfAiAuditReport(
            riskScore: base.riskScore, verdict: base.verdict, executiveSummary: base.executiveSummary,
            findings: base.findings, recommendedPolicy: base.recommendedPolicy, targetLanguage: targetLanguage,
            generatedAt: base.generatedAt, isDemo: true, isHeuristic: false, fromCache: false
        )
    }

    public static func heuristicAuditReport(report: PdfPrivacyInspectionReport, scrubResult: PdfScrubResult?, targetLanguage: TranslationTargetLanguage) -> PdfAiAuditReport {
        let isZh = targetLanguage == .zhHans
        let activeReport = scrubResult?.after ?? report
        let hasHighNote = activeReport.annotationFindings.contains { $0.severity == .high }
        let hasAuthor = activeReport.metadataFields.contains { $0.kind == .author }

        var score = min(45, activeReport.annotationFindings.count * 22) + min(30, activeReport.metadataFields.count * 5)
            + (activeReport.outlineBookmarkCount > 0 ? 10 : 0) + (activeReport.formFieldCount > 0 ? 8 : 0)
        if hasHighNote { score = max(score, 84) } else if hasAuthor && !activeReport.metadataFields.isEmpty { score = max(score, 48) }
        score = min(100, activeReport.isAlreadyClean ? 0 : score)

        let verdict: PdfAiClearanceVerdict = (activeReport.isAlreadyClean || score <= 12) ? .safeToShare
            : ((hasHighNote || score >= 70) ? .doNotShareUnscrubbed : .scrubRecommended)

        let summary: String = switch verdict {
        case .safeToShare:
            isZh ? "复检确认「\(activeReport.filename)」无高风险隐藏批注或个人作者元数据，已达到对外合规共享标准。"
                 : "Re-inspection confirms \"\(activeReport.filename)\" contains no high-risk sticky notes or personal author metadata and is ready to share externally."
        case .scrubRecommended:
            isZh ? "「\(activeReport.filename)」包含 \(activeReport.metadataFields.count) 项文档元数据及 \(activeReport.outlineBookmarkCount) 项结构痕迹，建议脱敏后再外发。"
                 : "\"\(activeReport.filename)\" carries \(activeReport.metadataFields.count) metadata attribute(s) and \(activeReport.outlineBookmarkCount) structural trace(s); scrub before external distribution."
        case .doNotShareUnscrubbed:
            isZh ? "高危预警：「\(activeReport.filename)」含 \(activeReport.annotationFindings.count) 条未清理审阅批注及内部作者身份指纹，直接外发将暴露内部谈判底线与人员信息。"
                 : "High risk: \"\(activeReport.filename)\" embeds \(activeReport.annotationFindings.count) review annotation(s) and internal author fingerprints that expose negotiation positions if shared unscrubbed."
        }

        var findings: [PdfAiExposureFinding] = []
        if let author = activeReport.metadataFields.first(where: { $0.kind == .author }) {
            findings.append(PdfAiExposureFinding(
                id: "meta-author", category: .identityLeak, severity: .high, sourceRef: author.rawKey,
                title: isZh ? "内部作者身份与部门暴露" : "Internal Author & Department Exposure",
                explanation: isZh ? "Author 字段保留了「\(author.value)」，会向外部收件人直接披露内部经办人与组织架构。"
                                  : "The Author attribute exposes \"\(author.value)\", revealing internal legal/finance personnel to external recipients.",
                remediationHint: isZh ? "启用「移除作者、标题、主题与关键词」" : "Enable Strip Author, Title, Subject & Keywords"
            ))
        }
        for (idx, note) in activeReport.annotationFindings.enumerated() {
            findings.append(PdfAiExposureFinding(
                id: "note-\(idx)-\(note.id)", category: note.hasExternalLink ? .externalLink : .hiddenCommentary,
                severity: note.severity,
                sourceRef: isZh ? "第 \(note.pageIndex + 1) 页 · \(note.annotationType)" : "Page \(note.pageIndex + 1) · \(note.annotationType)",
                pageIndex: note.pageIndex,
                title: isZh ? "隐藏便签批注（第 \(note.pageIndex + 1) 页）" : "Hidden Review Comment (Page \(note.pageIndex + 1))",
                explanation: isZh ? "审阅人「\(note.userName ?? "内部人员")」留下了内嵌批注，可能包含内部议价或待办提示。"
                                  : "Embedded annotation by \(note.userName ?? "internal reviewer") carries margin commentary that remains readable in standard PDF viewers.",
                remediationHint: isZh ? "启用「清除隐藏批注与便签评论」" : "Enable Remove Comments & Sticky-Note Annotations"
            ))
        }
        if activeReport.metadataFields.contains(where: { $0.kind == .creator || $0.kind == .producer }) {
            findings.append(PdfAiExposureFinding(
                id: "meta-toolchain", category: .toolchainFingerprint, severity: .low, sourceRef: "Creator / Producer",
                title: isZh ? "办公软件与生成工具链指纹" : "Authoring Toolchain Fingerprint",
                explanation: isZh ? "Creator / Producer 字段暴露了内部办公套件版本与操作系统平台。" : "Creator and Producer fields reveal internal office suite versions and OS build toolchain.",
                remediationHint: isZh ? "启用「移除创建软件与生成器标识」" : "Enable Strip Creator & Producer Software"
            ))
        }
        if activeReport.metadataFields.contains(where: { $0.kind == .creationDate || $0.kind == .modificationDate }) {
            findings.append(PdfAiExposureFinding(
                id: "meta-timestamps", category: .timelineTrace, severity: .low, sourceRef: "CreationDate / ModDate",
                title: isZh ? "文档起草与修改时间线" : "Drafting & Revision Timestamps",
                explanation: isZh ? "精确 UTC 创建与修改时间可被用于推断内部审批节奏。" : "Exact UTC creation and modification timestamps leak internal drafting and review timelines.",
                remediationHint: isZh ? "启用「移除创建与最后修改时间戳」" : "Enable Strip Creation & Modification Timestamps"
            ))
        }
        if activeReport.outlineBookmarkCount > 0 || activeReport.formFieldCount > 0 {
            findings.append(PdfAiExposureFinding(
                id: "structure-items", category: .interactiveStructure, severity: .low, sourceRef: "Outline / Forms",
                title: isZh ? "目录大纲或交互表单残留" : "Outline Bookmarks / Form Widgets",
                explanation: isZh ? "包含 \(activeReport.outlineBookmarkCount) 个书签与 \(activeReport.formFieldCount) 个表单域。"
                                  : "Contains \(activeReport.outlineBookmarkCount) outline bookmark(s) and \(activeReport.formFieldCount) interactive form widget(s).",
                remediationHint: isZh ? "按需清理大纲书签与表单域" : "Strip outline bookmarks or form widgets if unneeded"
            ))
        }

        let policy = PdfAiRecommendedPolicy(
            stripAuthorAndSubject: activeReport.metadataFields.contains { [.author, .subject, .title, .keywords].contains($0.kind) },
            stripSoftwareIdentity: activeReport.metadataFields.contains { [.creator, .producer].contains($0.kind) },
            stripTimestamps: activeReport.metadataFields.contains { [.creationDate, .modificationDate].contains($0.kind) },
            removeCommentAnnotations: !activeReport.annotationFindings.isEmpty,
            stripOutlineBookmarks: activeReport.outlineBookmarkCount > 0,
            stripFormFields: activeReport.formFieldCount > 0,
            rationale: isZh ? "一键清除作者/主题元数据、工具链指纹、时间线及全部隐藏便签批注，同步剥离大纲书签。"
                            : "Strips personal author/subject metadata, software fingerprints, timestamps, all hidden review comments, and outline bookmarks."
        )
        return PdfAiAuditReport(
            riskScore: score, verdict: verdict, executiveSummary: summary, findings: findings,
            recommendedPolicy: policy, targetLanguage: targetLanguage, isDemo: report.isDemoSample, isHeuristic: true
        )
    }

    public static func demoBilingualTranslation(report: PdfPrivacyInspectionReport, targetLanguage: TranslationTargetLanguage, glossaryEntries: [TranslationGlossaryEntry] = []) -> PdfAiBilingualTranslation {
        let specs = collectSegmentSpecs(from: report)
        let segments = specs.map { spec in
            PdfAiTranslatedSegment(
                id: spec.id, sourceKind: spec.sourceKind, label: spec.label, pageIndex: spec.pageIndex,
                originalText: spec.text, translatedText: demoTranslateString(spec.text, to: targetLanguage), severity: spec.severity
            )
        }
        let note = targetLanguage == .zhHans
            ? "已完成 \(segments.count) 条隐藏元数据与批注的双语对照翻译（演示样本）。"
            : "Translated \(segments.count) metadata field(s) and hidden sticky-note comment(s) (Demo)."
        return PdfAiBilingualTranslation(
            targetLanguage: targetLanguage, segments: segments, summaryNote: note,
            glossaryTermCount: glossaryEntries.count, isDemo: true
        )
    }

    public static func demoClearanceDraft(
        report: PdfPrivacyInspectionReport, audit: PdfAiAuditReport?, scrubResult: PdfScrubResult?,
        intent: PdfAiClearanceIntent, tone: PdfAiClearanceTone, targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage, recipientSuggestion: String, isHeuristic: Bool = false
    ) -> PdfAiClearanceDraft {
        let activeFile = scrubResult?.suggestedFilename ?? report.filename
        let countVal = resolvedActionItemCount(report: report, scrubResult: scrubResult)
        let targetText = renderTemplateDraft(intent: intent, tone: tone, language: targetLanguage, filename: activeFile, pageCount: report.pageCount, itemCount: countVal, audit: audit)
        let backText = renderTemplateDraft(intent: intent, tone: tone, language: nativeLanguage, filename: activeFile, pageCount: report.pageCount, itemCount: countVal, audit: audit)
        let guardReport = evaluateFactGuard(subject: targetText.subject, body: targetText.body, report: report, scrubResult: scrubResult, intent: intent)
        return PdfAiClearanceDraft(
            intent: intent, tone: tone, targetLanguage: targetLanguage, recipientSuggestion: recipientSuggestion,
            subject: targetText.subject, body: targetText.body,
            backTranslationSubject: backText.subject, backTranslationBody: backText.body,
            factGuard: guardReport, isDemo: report.isDemoSample, isHeuristic: isHeuristic
        )
    }

    public static func exportBilingualAuditMarkdown(
        report: PdfPrivacyInspectionReport, audit: PdfAiAuditReport?,
        translation: PdfAiBilingualTranslation?, scrubResult: PdfScrubResult?, localeCode: String
    ) -> String {
        let l = { (key: String) in PdfPrivacyAiL10n.string(key, localeCode: localeCode) }
        var lines: [String] = ["## \(l("pdf_ai.report.title")) — `\(report.filename)`", ""]
        if let audit {
            lines += ["- **\(l("pdf_ai.report.verdict"))**: \(l(audit.verdict.l10nKey))", "- **\(l("pdf_ai.report.score"))**: \(audit.riskScore)/100", "", "### \(l("pdf_ai.report.summary"))", audit.executiveSummary]
            if !audit.findings.isEmpty {
                lines += ["", "### \(l("pdf_ai.report.findings"))"]
                for f in audit.findings { lines.append("- **[\(f.severity.rawValue.uppercased())]** `\(f.sourceRef)` — \(f.title): \(f.explanation)") }
            }
        }
        if let translation, !translation.segments.isEmpty {
            lines += ["", "### \(l("pdf_ai.report.bilingual")) (\(translation.targetLanguage.nativeName))"]
            for seg in translation.segments {
                let prefix = seg.pageIndex.map { "Page \($0 + 1) · \(seg.label)" } ?? seg.label
                lines += ["- **\(prefix)**", "  - Original: \(seg.originalText)", "  - \(translation.targetLanguage.nativeName): \(seg.translatedText)"]
            }
        }
        if let s = scrubResult {
            lines += ["", "### \(l("pdf_ai.report.scrub_delta"))", "- Output: `\(s.suggestedFilename)` (metadata -\(s.removedMetadataCount), annotations -\(s.removedAnnotationCount), outlines -\(s.removedOutlineCount))"]
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Private Helpers

    private static func resolvedActionItemCount(report: PdfPrivacyInspectionReport, scrubResult: PdfScrubResult?) -> Int {
        scrubResult.map { $0.removedMetadataCount + $0.removedAnnotationCount + $0.removedOutlineCount + $0.removedFormFieldCount } ?? report.sensitiveFieldCount
    }

    private static func renderTemplateDraft(
        intent: PdfAiClearanceIntent, tone: PdfAiClearanceTone, language: TranslationTargetLanguage,
        filename: String, pageCount: Int, itemCount: Int, audit: PdfAiAuditReport?
    ) -> (subject: String, body: String) {
        switch language {
        case .zhHans:
            switch intent {
            case .clearanceCoverNote:
                let opening = tone == .politePartner ? "您好，" : "尊敬的合作方："
                return ("【合规清关外发】\(filename)（共 \(pageCount) 页 · 已清理 \(itemCount) 项隐私痕迹）",
                        "\(opening)\n\n随信附上已完成隐私脱敏复检的 PDF 文件 \(filename)（共 \(pageCount) 页）。本次共清理了 \(itemCount) 项隐藏元数据、审阅批注与结构指纹，确保正文条款与排版完整无损。\n\n请查收，如有任何疑问请随时告知。")
            case .senderCleanCopyRequest:
                return ("【请协助提供纯净版】\(filename)（共 \(pageCount) 页）",
                        "您好，\n\n我们在对收到的 \(filename)（共 \(pageCount) 页）进行合规预检时，检测到文件内仍附带 \(itemCount) 项未清理的隐藏元数据或审阅批注痕迹。为确保信息安全，烦请移除内嵌批注与历史元数据后重新发送正式纯净版 PDF。\n\n感谢您的配合！")
            case .internalComplianceMemo:
                let scoreText = audit.map { "风险评分 \($0.riskScore)/100" } ?? "已完成本地隐私扫描"
                return ("【内部合规备忘】\(filename) 隐私鉴证与处置报告（\(pageCount) 页）",
                        "安全与法务团队：\n\n附件 \(filename)（共 \(pageCount) 页）已完成 AI 隐私风险鉴证（\(scoreText)），共识别并处置 \(itemCount) 项敏感痕迹（含隐藏审阅批注与作者指纹）。外发前请确认仅传递脱敏后的干净副本。")
            }
        case .ja:
            switch intent {
            case .clearanceCoverNote:
                return ("【清浄化完了】\(filename)（全\(pageCount)ページ・\(itemCount)件削除済み）",
                        "関係各位\n\n非表示データの削除を完了したPDFファイル「\(filename)」（全\(pageCount)ページ）をお送りいたします。計\(itemCount)件のメタデータ・非表示注釈を除去済みですのでご確認ください。")
            case .senderCleanCopyRequest:
                return ("【クリーン版ご送付のお願い】\(filename)（全\(pageCount)ページ）",
                        "お世話になっております。「\(filename)」（全\(pageCount)ページ）に\(itemCount)件の非表示メタデータまたは注釈が残存しておりました。注釈・メタデータを削除したクリーン版をご送付いただけますでしょうか。")
            case .internalComplianceMemo:
                return ("【社内コンプライアンス報告】\(filename)（全\(pageCount)ページ・\(itemCount)件検出）",
                        "法務・セキュリティご担当者様\n\n「\(filename)」（全\(pageCount)ページ）の監査で\(itemCount)件のプライバシー痕跡を特定・処理しました。外部共有時は必ずクリーン版をご使用ください。")
            }
        default:
            switch intent {
            case .clearanceCoverNote:
                let salutation = tone == .politePartner ? "Hello," : "Dear Partner,"
                return ("Sanitized PDF Attached: \(filename) (\(pageCount) pages · \(itemCount) traces cleared)",
                        "\(salutation)\n\nPlease find attached the sanitized PDF copy \(filename) (\(pageCount) pages). Before sharing externally, we stripped \(itemCount) hidden metadata fields, sticky-note annotations, and structural traces while preserving full document fidelity.\n\nBest regards")
            case .senderCleanCopyRequest:
                return ("Request for Clean PDF Copy: \(filename) (\(pageCount) pages)",
                        "Hello,\n\nDuring pre-review of \(filename) (\(pageCount) pages), our local compliance check flagged \(itemCount) embedded metadata/comment items. Could you please export and resend a clean copy of \(filename) with hidden comments and metadata removed?\n\nThank you for your help.")
            case .internalComplianceMemo:
                let scoreText = audit.map { "Exposure score \($0.riskScore)/100" } ?? "Local privacy scan complete"
                return ("Internal Compliance Memo: \(filename) (\(pageCount) pages · \(itemCount) findings)",
                        "Legal & Security Team,\n\nAutomated PDF privacy auditing on \(filename) (\(pageCount) pages) flagged \(itemCount) privacy traces (\(scoreText)). Ensure only the scrubbed output copy is distributed externally.")
            }
        }
    }

    private static func demoTranslateString(_ original: String, to lang: TranslationTargetLanguage) -> String {
        let lower = original.lowercased()
        switch lang {
        case .zhHans:
            if lower.contains("series a term sheet (confidential)") { return "Acme 公司 — A 轮投资条款清单（机密）" }
            if lower.contains("series a term sheet draft") { return "A 轮投资条款清单草案 v3" }
            if lower.contains("alice chen") { return "Alice Chen（内部法务部）" }
            if lower.contains("confidential, valuation") { return "机密、估值、仅限内部传阅" }
            if lower.contains("18% option pool") { return "内部批注：若估值低于 4200 万美元，创始人已同意接受 18% 的期权池下限。" }
            if lower.contains("clause 4.2") { return "外发前待办：务必删除第 4.2 条款旁边的内部谈判底线批注。" }
            return "【中文译文】\(original)"
        case .ja:
            if lower.contains("18% option pool") { return "社内メモ：評価額が4,200万ドルを下回る場合、創業者は18%のストックオプション枠下限に同意済み。" }
            if lower.contains("clause 4.2") { return "社外送信前TODO：第4.2条の交渉マージンに関する注釈を必ず削除すること。" }
            if lower.contains("alice chen") { return "Alice Chen（社内法務部）" }
            return "【日本語訳】\(original)"
        case .ko:
            if lower.contains("18% option pool") { return "내부 메모: 기업가치가 4,200만 달러 미만일 경우 창업자는 18% 스톡옵션 풀 하한에 동의함." }
            if lower.contains("clause 4.2") { return "외부 발송 전 할 일: 제4.2조 협상 마진 주석을 반드시 제거할 것." }
            return "[한국어 번역] \(original)"
        case .fr:
            if lower.contains("18% option pool") { return "Note interne : le fondateur accepte un plancher de 18 % pour le pool d'options sous 42 M$." }
            if lower.contains("clause 4.2") { return "À faire avant envoi externe : supprimer les commentaires de négociation sur la clause 4.2." }
            return "[FR] \(original)"
        case .de:
            if lower.contains("18% option pool") { return "Interne Notiz: Gründer stimmt 18 % Optionspool-Untergrenze unter 42 Mio. USD zu." }
            if lower.contains("clause 4.2") { return "TODO vor externem Versand: Verhandlungsrandnotizen zu Klausel 4.2 entfernen." }
            return "[DE] \(original)"
        case .es:
            if lower.contains("18% option pool") { return "Nota interna: el fundador aceptó un piso del 18 % del pool de opciones por debajo de 42 M$." }
            if lower.contains("clause 4.2") { return "Pendiente antes de enviar externamente: eliminar comentarios de negociación de la cláusula 4.2." }
            return "[ES] \(original)"
        case .en: return original
        }
    }

    private static func containsNumericToken(_ token: String, in text: String) -> Bool {
        let pattern = "(?<![0-9])\(NSRegularExpression.escapedPattern(for: token))(?![0-9])"
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func stripCodeFences(_ raw: String) -> String {
        var working = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if working.hasPrefix("```"), let nl = working.firstIndex(of: "\n") {
            working = String(working[working.index(after: nl)...])
        }
        if working.hasSuffix("```") { working = String(working.dropLast(3)) }
        return working.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripGlossaryEcho(_ raw: String) -> String {
        if let endRange = raw.range(of: "[END GLOSSARY]") {
            return String(raw[endRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return raw
    }

    private static func extractFirstJsonObject(from raw: String) -> String? {
        let cleaned = stripCodeFences(raw)
        guard let start = cleaned.firstIndex(of: "{") else { return nil }
        var depth = 0, inString = false, escape = false
        for idx in cleaned[start...].indices {
            let ch = cleaned[idx]
            if escape { escape = false; continue }
            if ch == "\\" && inString { escape = true; continue }
            if ch == "\"" { inString.toggle(); continue }
            if !inString {
                if ch == "{" { depth += 1 }
                else if ch == "}" { depth -= 1; if depth == 0 { return String(cleaned[start...idx]) } }
            }
        }
        return nil
    }

    private static func firstNonEmpty(_ values: String?...) -> String? {
        for v in values { if let t = v?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return t } }
        return nil
    }

    private static func mapVerdict(_ raw: String) -> PdfAiClearanceVerdict? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "safe_to_share", "safetoshare", "safe": .safeToShare
        case "scrub_recommended", "scrubrecommended", "scrub": .scrubRecommended
        case "do_not_share_unscrubbed", "donotshareunscrubbed", "blocked": .doNotShareUnscrubbed
        default: nil
        }
    }

    private static func mapCategory(_ raw: String) -> PdfAiExposureCategory? {
        PdfAiExposureCategory(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    private static func mapSeverity(_ raw: String) -> PdfRiskSeverity? {
        PdfRiskSeverity(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }
}
