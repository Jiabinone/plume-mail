import Foundation
import PlumeModels

// MARK: - AI Cross-Language Label Taxonomy & Auto-Tagger Engine

public enum LabelAiTaxonomyEngine: Sendable {
    /// 6-hour SQLite KV cache TTL.
    public static let cacheTTLSeconds: TimeInterval = 6 * 3600

    private struct CacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
        let cachedAtTs: TimeInterval
        let payload: Payload
    }

    // MARK: - Deterministic Cache Keys & 6h TTL Envelope

    public static func taxonomyCacheKey(labels: [MailLabel], messages: [MessageSummary], targetLanguage: TranslationTargetLanguage) -> String {
        var raw = "tax-v1|\(targetLanguage.rawValue)|"
        for label in labels.sorted(by: { $0.id < $1.id }) {
            raw += "\(label.id)#\(label.name)#\(label.color)#\(label.messageCount);"
        }
        raw += "|M:"
        for msg in messages.prefix(20) {
            let lIds = msg.labels.map(\.id).sorted().joined(separator: ",")
            raw += "\(msg.id)#\(msg.subject)#\(msg.from.address)#[\(lIds)];"
        }
        return "label_ai_tax:\(fnv1aHex(raw)):\(targetLanguage.rawValue)"
    }

    public static func bilingualGlossCacheKey(labels: [MailLabel], targetLanguage: TranslationTargetLanguage, glossaryFingerprint: String) -> String {
        var raw = "gloss-v1|\(targetLanguage.rawValue)|\(glossaryFingerprint)|"
        for label in labels.sorted(by: { $0.id < $1.id }) {
            raw += "\(label.id)#\(label.name)#\(label.color)#\(label.messageCount);"
        }
        return "label_ai_gloss:\(fnv1aHex(raw)):\(targetLanguage.rawValue)"
    }

    public static func encodeCache<T: Codable & Sendable>(_ payload: T, now: Date = Date()) -> String? {
        let envelope = CacheEnvelope(cachedAtTs: now.timeIntervalSince1970, payload: payload)
        guard let data = try? JSONEncoder().encode(envelope) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCache<T: Codable & Sendable>(_ json: String, as type: T.Type, now: Date = Date()) -> T? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(CacheEnvelope<T>.self, from: data) else {
            return nil
        }
        let age = now.timeIntervalSince1970 - envelope.cachedAtTs
        guard age >= -60, age <= cacheTTLSeconds else { return nil }
        return envelope.payload
    }

    // MARK: - Candidate Message Selection

    public static func candidateMessages(from messages: [MessageSummary], scope: LabelAiAutoTagScope, limit: Int = 18) -> [MessageSummary] {
        guard limit > 0 else { return [] }
        switch scope {
        case .unlabeledFirst:
            return Array((messages.filter { $0.labels.isEmpty } + messages.filter { !$0.labels.isEmpty }).prefix(limit))
        case .allRecent:
            return Array(messages.prefix(limit))
        }
    }

    // MARK: - Prompt Builders

    public static func buildTaxonomyAuditPrompt(
        labels: [MailLabel],
        messages: [MessageSummary],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        let labelLines = labels.map {
            "- id=\"\($0.id)\" | name=\"\(sanitizeLine($0.name))\" | color=\($0.color) | count=\($0.messageCount)"
        }.joined(separator: "\n")
        let msgSample = messages.prefix(20).map { msg in
            let existing = msg.labels.map(\.name).joined(separator: ", ")
            return "- id=\"\(msg.id)\" | from=\"\(sanitizeLine(msg.from.displayLabel)) <\(msg.from.address)>\" | subject=\"\(sanitizeLine(msg.subject))\" | labels=[\(existing)]"
        }.joined(separator: "\n")
        let presetList = MailLabel.presetColors.joined(separator: ", ")

        return """
        You are Plume Mail's Cross-Language Label Taxonomy Architect.
        Audit the user's custom label taxonomy alongside recent inbox messages.
        Write ALL human-facing text (`executiveSummary`, `rationale`) in \(targetLanguage.nativeName) (\(targetLanguage.rawValue)) (UI locale: \(localeCode)).
        Detect:
        1. Cross-language or semantic duplicate labels (e.g. "Invoices" vs "发票/报销", "Urgent" vs "紧急待办", "Travel" vs "差旅", "Billing" vs "账单") using ONLY exact `id` values from LABELS.
        2. Up to 3 missing high-value labels inferred from unlabeled recent messages, using a color from [\(presetList)] and concise names (<= 28 chars).

        Return STRICT JSON ONLY (no markdown fences, no commentary):
        {
          "healthScore": 82,
          "executiveSummary": "2 concise sentences summarizing taxonomy clarity and cross-language overlap.",
          "mergeProposals": [{ "id": "merge-1", "sourceLabelIds": ["exact-source-label-id"], "targetLabelId": "exact-surviving-label-id", "rationale": "Why these labels are semantically equivalent across languages.", "confidence": 92 }],
          "suggestedLabels": [{ "id": "suggest-1", "name": "Concise Label Name", "color": "indigo", "rationale": "Why recent unlabeled emails benefit from this label.", "sampleMessageCount": 3 }]
        }

        LABELS (\(labels.count)):
        \(labelLines.isEmpty ? "(none)" : labelLines)

        RECENT_MESSAGES (\(min(messages.count, 20))):
        \(msgSample.isEmpty ? "(none)" : msgSample)
        """
    }

    public static func buildBilingualGlossPayload(
        labels: [MailLabel],
        targetLanguage: TranslationTargetLanguage,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> (subject: String, body: String) {
        let activeGlossary = glossaryEntries.filter {
            $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        var headerLines: [String] = [
            "Translate each [SEG N] email label name into \(targetLanguage.nativeName) (\(targetLanguage.rawValue)).",
            "Format EVERY line strictly as: [SEG N] <translated gloss> ||| <standardized concise label name (max 24 chars)>",
            "Keep technical acronyms/brands intact. Do NOT omit any [SEG N] index."
        ]
        if !activeGlossary.isEmpty {
            let terms = activeGlossary.prefix(12).map {
                $0.effectivePreserveOriginal ? "\"\($0.source)\" -> keep verbatim" : "\"\($0.source)\" -> \"\($0.target)\""
            }.joined(separator: "; ")
            headerLines.append("Glossary constraints: \(terms)")
        }
        let segLines = labels.enumerated().map { "[SEG \($0.offset)] \(sanitizeLine($0.element.name))" }
        return ("Plume Label Taxonomy Gloss (\(targetLanguage.rawValue))", (headerLines + [""] + segLines).joined(separator: "\n"))
    }

    public static func buildAutoTaggerPrompt(
        labels: [MailLabel],
        messages: [MessageSummary],
        scope: LabelAiAutoTagScope,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        let candidates = candidateMessages(from: messages, scope: scope, limit: 18)
        let catalog = labels.map { "- labelId=\"\($0.id)\" | name=\"\(sanitizeLine($0.name))\" | color=\($0.color)" }.joined(separator: "\n")
        let messageLines = candidates.map { msg in
            let currentIds = msg.labels.map(\.id).joined(separator: ", ")
            let snippet = String(sanitizeLine(msg.snippet).prefix(140))
            return "- messageId=\"\(msg.id)\" | from=\"\(sanitizeLine(msg.from.displayLabel)) <\(msg.from.address)>\" | subject=\"\(sanitizeLine(msg.subject))\" | snippet=\"\(snippet)\" | existingLabelIds=[\(currentIds)]"
        }.joined(separator: "\n")

        return """
        You are Plume Mail's Cross-Language Inbox Auto-Tagger.
        Match each candidate message to 1-2 fitting labels using ONLY exact `labelId` values from LABEL_CATALOG.
        Never recommend a labelId that is already in `existingLabelIds`, and never invent new labelIds.
        Write `rationale` in \(targetLanguage.nativeName) (\(targetLanguage.rawValue)) (UI locale: \(localeCode)).

        Return STRICT JSON ONLY:
        {
          "proposals": [{ "messageId": "exact-message-id", "recommendedLabelIds": ["exact-label-id"], "confidence": 88, "rationale": "1 concise sentence explaining why the message fits these label(s).", "detectedLanguageCode": "en | zh-Hans | ja | ko | fr | de | es" }]
        }

        LABEL_CATALOG (\(labels.count)):
        \(catalog)

        CANDIDATE_MESSAGES (\(candidates.count)):
        \(messageLines)
        """
    }

    // MARK: - Fault-Tolerant Parsers & Strict Validators

    public static func parseTaxonomyAuditResponse(
        _ rawText: String,
        labels: [MailLabel],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> LabelAiTaxonomyAudit? {
        let cleaned = extractJsonObjectString(from: rawText)
        guard let data = cleaned.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        let healthScore = intVal(json, ["healthScore", "health_score", "score"]) ?? computeBaselineHealthScore(labels: labels)
        let summary = str(json, ["executiveSummary", "executive_summary", "summary"]) ?? ""

        var rawMerges: [LabelAiSemanticMergeProposal] = []
        for (idx, item) in (arr(json, ["mergeProposals", "merge_proposals"]) ?? []).enumerated() {
            guard let targetId = str(item, ["targetLabelId", "target_label_id", "targetId"]) else { continue }
            rawMerges.append(LabelAiSemanticMergeProposal(
                id: str(item, ["id"]) ?? "ai-merge-\(idx)",
                sourceLabelIds: strArray(item, ["sourceLabelIds", "source_label_ids", "sourceIds"]),
                targetLabelId: targetId,
                rationale: str(item, ["rationale", "reason"]) ?? "",
                confidence: intVal(item, ["confidence"]) ?? 82
            ))
        }
        let validMerges = validatedMergeProposals(rawMerges, validLabels: labels)

        let existingNormalized = Set(labels.map { normalizeNameKey($0.name) })
        var seenSuggested = Set<String>()
        var suggested: [LabelAiSuggestedNewLabel] = []
        for (idx, item) in (arr(json, ["suggestedLabels", "suggested_labels"]) ?? []).enumerated() {
            guard let name = str(item, ["name"])?.trimmingCharacters(in: .whitespacesAndNewlines),
                  MailLabel.isValidName(name) else { continue }
            let norm = normalizeNameKey(name)
            guard !existingNormalized.contains(norm), seenSuggested.insert(norm).inserted else { continue }
            suggested.append(LabelAiSuggestedNewLabel(
                id: str(item, ["id"]) ?? "ai-suggest-\(idx)",
                name: name,
                color: MailLabel.normalizedColor(str(item, ["color"]) ?? MailLabel.presetColors[idx % MailLabel.presetColors.count]),
                rationale: str(item, ["rationale", "reason"]) ?? "",
                sampleMessageCount: intVal(item, ["sampleMessageCount", "sample_message_count"]) ?? 2
            ))
        }

        let resolvedSummary = summary.isEmpty
            ? defaultExecutiveSummary(labels: labels, merges: validMerges, suggestions: suggested, targetLanguage: targetLanguage, localeCode: localeCode)
            : summary

        return LabelAiTaxonomyAudit(
            healthScore: healthScore, executiveSummary: resolvedSummary, mergeProposals: validMerges,
            suggestedLabels: Array(suggested.prefix(4)), targetLanguage: targetLanguage.rawValue, generatedAt: Date()
        )
    }

    public static func validatedMergeProposals(_ proposals: [LabelAiSemanticMergeProposal], validLabels: [MailLabel]) -> [LabelAiSemanticMergeProposal] {
        let validIds = Set(validLabels.map(\.id))
        var seenSignatures = Set<String>()
        var result: [LabelAiSemanticMergeProposal] = []
        for proposal in proposals where validIds.contains(proposal.targetLabelId) {
            var uniqueSources: [String] = []
            var seenSources = Set<String>()
            for src in proposal.sourceLabelIds where src != proposal.targetLabelId && validIds.contains(src) {
                if seenSources.insert(src).inserted { uniqueSources.append(src) }
            }
            guard !uniqueSources.isEmpty else { continue }
            let sig = "\(proposal.targetLabelId)|\(uniqueSources.sorted().joined(separator: ","))"
            guard seenSignatures.insert(sig).inserted else { continue }
            result.append(LabelAiSemanticMergeProposal(
                id: proposal.id, sourceLabelIds: uniqueSources, targetLabelId: proposal.targetLabelId,
                rationale: proposal.rationale, confidence: min(100, max(0, proposal.confidence))
            ))
        }
        return result
    }

    public static func parseBilingualGlossResponse(
        _ rawText: String, labels: [MailLabel], targetLanguage: TranslationTargetLanguage, glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> LabelAiBilingualGlossReport {
        let segMap = parseSegLines(rawText)
        let entries: [LabelAiBilingualEntry] = labels.enumerated().map { idx, label in
            let fallback = fallbackGlossEntry(for: label, targetLanguage: targetLanguage)
            guard let rawSeg = segMap[idx]?.trimmingCharacters(in: .whitespacesAndNewlines), !rawSeg.isEmpty else { return fallback }
            let parts = rawSeg.components(separatedBy: "|||")
            let rawGloss = parts.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let rawStd = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let gloss = rawGloss.isEmpty ? fallback.translatedGloss : rawGloss
            let candidateStd = rawStd.isEmpty ? fallback.standardizedName : String(rawStd.prefix(MailLabel.maxNameLength))
            let needsNorm = MailLabel.isValidName(candidateStd) && candidateStd.trimmingCharacters(in: .whitespacesAndNewlines) != label.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return LabelAiBilingualEntry(
                labelId: label.id, originalName: label.name, color: label.color, messageCount: Int64(label.messageCount),
                translatedGloss: gloss, standardizedName: MailLabel.isValidName(candidateStd) ? candidateStd : label.name, needsNormalization: needsNorm
            )
        }
        return LabelAiBilingualGlossReport(entries: entries, targetLanguage: targetLanguage.rawValue, glossaryAppliedCount: glossaryEntries.filter(\.isEnabled).count, generatedAt: Date())
    }

    public static func parseAutoTaggerResponse(
        _ rawText: String, labels: [MailLabel], messages: [MessageSummary], scope: LabelAiAutoTagScope, targetLanguage: TranslationTargetLanguage, localeCode: String
    ) -> LabelAiAutoTagBatchReport? {
        let cleaned = extractJsonObjectString(from: rawText)
        guard let data = cleaned.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rawItems = arr(json, ["proposals", "assignments", "items"]) else { return nil }

        let candidates = candidateMessages(from: messages, scope: scope, limit: 18)
        let messagesById = Dictionary(uniqueKeysWithValues: candidates.map { ($0.id, $0) })
        var rawProposals: [LabelAiAutoTagProposal] = []
        for item in rawItems {
            guard let msgId = str(item, ["messageId", "message_id"]), let msg = messagesById[msgId] else { continue }
            let langCode = str(item, ["detectedLanguageCode", "detected_language_code", "language"])
                ?? (EmailTranslationHelper.detectSourceLanguageIdentifier(for: "\(msg.subject)\n\(msg.snippet)") ?? "en")
            rawProposals.append(LabelAiAutoTagProposal(
                messageId: msg.id, subject: msg.subject, senderDisplay: msg.from.displayLabel,
                existingLabelIds: msg.labels.map(\.id),
                recommendedLabelIds: strArray(item, ["recommendedLabelIds", "recommended_label_ids", "labelIds"]),
                confidence: intVal(item, ["confidence"]) ?? 80, rationale: str(item, ["rationale", "reason"]) ?? "", detectedLanguageCode: langCode
            ))
        }
        let validated = validatedAutoTagProposals(rawProposals, validLabels: labels, messagesById: messagesById)
        return LabelAiAutoTagBatchReport(proposals: validated, targetLanguage: targetLanguage.rawValue, scope: scope, evaluatedCount: candidates.count, generatedAt: Date())
    }

    public static func validatedAutoTagProposals(
        _ proposals: [LabelAiAutoTagProposal], validLabels: [MailLabel], messagesById: [String: MessageSummary]
    ) -> [LabelAiAutoTagProposal] {
        let validLabelIds = Set(validLabels.map(\.id))
        var seenMessageIds = Set<String>()
        var result: [LabelAiAutoTagProposal] = []
        for proposal in proposals {
            guard seenMessageIds.insert(proposal.messageId).inserted, let msg = messagesById[proposal.messageId] else { continue }
            let existingIds = Set(msg.labels.map(\.id))
            var cleanRecs: [String] = []
            var seenRecs = Set<String>()
            for labelId in proposal.recommendedLabelIds where validLabelIds.contains(labelId) && !existingIds.contains(labelId) {
                if seenRecs.insert(labelId).inserted { cleanRecs.append(labelId) }
            }
            guard !cleanRecs.isEmpty else { continue }
            result.append(LabelAiAutoTagProposal(
                messageId: msg.id, subject: msg.subject, senderDisplay: msg.from.displayLabel, existingLabelIds: msg.labels.map(\.id),
                recommendedLabelIds: Array(cleanRecs.prefix(3)), confidence: min(100, max(0, proposal.confidence)),
                rationale: proposal.rationale, detectedLanguageCode: proposal.detectedLanguageCode
            ))
        }
        return result
    }

    // MARK: - Batch Grouping for store.batchSetMessageLabels

    public static func groupAssignmentsByLabelId(_ proposals: [LabelAiAutoTagProposal]) -> [(labelId: String, messageIds: [String])] {
        var map: [String: [String]] = [:]
        var seenPerLabel: [String: Set<String>] = [:]
        for proposal in proposals {
            for labelId in proposal.recommendedLabelIds {
                var seen = seenPerLabel[labelId] ?? []
                if seen.insert(proposal.messageId).inserted {
                    seenPerLabel[labelId] = seen
                    map[labelId, default: []].append(proposal.messageId)
                }
            }
        }
        return map
            .map { (labelId: $0.key, messageIds: $0.value) }
            .sorted { $0.messageIds.count != $1.messageIds.count ? $0.messageIds.count > $1.messageIds.count : $0.labelId < $1.labelId }
    }

    // MARK: - Deterministic Demo & Local Heuristic Generators

    public static func demoTaxonomyAudit(
        labels: [MailLabel], messages: [MessageSummary], targetLanguage: TranslationTargetLanguage, localeCode: String
    ) -> LabelAiTaxonomyAudit {
        let base = heuristicTaxonomyAudit(labels: labels, messages: messages, targetLanguage: targetLanguage, localeCode: localeCode)
        let isZh = prefersChinese(targetLanguage: targetLanguage, localeCode: localeCode)
        var merges = base.mergeProposals
        if merges.isEmpty && labels.count >= 2 {
            let sorted = labels.sorted { $0.messageCount > $1.messageCount }
            let target = sorted[0], source = sorted[sorted.count - 1]
            let rationale = isZh
                ? "“\(source.name)”与“\(target.name)”在近期收件箱语境中承载高度重叠的跟进主题，建议合并以减少人工筛选分歧。"
                : "“\(source.name)” and “\(target.name)” overlap semantically across recent bilingual threads; consolidating keeps triage consistent."
            merges = validatedMergeProposals([
                LabelAiSemanticMergeProposal(id: "demo-merge-pair", sourceLabelIds: [source.id], targetLabelId: target.id, rationale: rationale, confidence: 87)
            ], validLabels: labels)
        }
        var suggestions = base.suggestedLabels
        if suggestions.isEmpty {
            let existing = Set(labels.map { normalizeNameKey($0.name) })
            let candidates: [(String, String, String, String, Int)] = [
                ("Travel & Visas", "差旅与签证", "teal", isZh ? "覆盖机票确认、酒店预订与签证进度邮件。" : "Covers flight itineraries, hotel bookings, and visa updates.", 4),
                ("Legal & NDA", "法务合同", "purple", isZh ? "聚焦保密协议、条款评审与合规审批邮件。" : "Groups NDAs, redlines, and legal compliance reviews.", 3),
                ("Cloud Invoices", "云服务账单", "amber", isZh ? "聚合月度云账单、税务发票与续费提醒。" : "Collects monthly cloud statements, tax invoices, and renewals.", 5)
            ]
            for (idx, item) in candidates.enumerated() {
                let name = isZh ? item.1 : item.0
                if !existing.contains(normalizeNameKey(name)) {
                    suggestions.append(LabelAiSuggestedNewLabel(id: "demo-suggest-\(idx)", name: name, color: item.2, rationale: item.3, sampleMessageCount: item.4))
                }
            }
        }
        let summary = isZh
            ? "共评估 \(labels.count) 个标签与 \(min(messages.count, 20)) 封近期邮件：发现 \(merges.count) 组跨语种语义合并机会与 \(suggestions.count) 个高价值待补充分类。"
            : "Audited \(labels.count) labels across \(min(messages.count, 20)) recent emails: found \(merges.count) cross-language consolidation candidate(s) and \(suggestions.count) missing theme(s)."
        return LabelAiTaxonomyAudit(
            healthScore: min(96, max(62, base.healthScore)), executiveSummary: summary, mergeProposals: merges,
            suggestedLabels: Array(suggestions.prefix(3)), targetLanguage: targetLanguage.rawValue, generatedAt: Date(), isDemo: true
        )
    }

    public static func heuristicTaxonomyAudit(
        labels: [MailLabel], messages: [MessageSummary], targetLanguage: TranslationTargetLanguage, localeCode: String
    ) -> LabelAiTaxonomyAudit {
        let isZh = prefersChinese(targetLanguage: targetLanguage, localeCode: localeCode)
        let merges = detectSemanticDuplicateMerges(labels: labels, targetLanguage: targetLanguage, localeCode: localeCode)
        let suggestions = inferMissingLabels(labels: labels, messages: messages, targetLanguage: targetLanguage, localeCode: localeCode)
        let score = max(35, computeBaselineHealthScore(labels: labels) - merges.count * 7 - suggestions.count * 4)
        let summary = (merges.isEmpty && suggestions.isEmpty)
            ? (isZh ? "本地跨语种诊断完成：现有 \(labels.count) 个标签语义边界清晰，暂未发现明显跨语言冲突。" : "Local cross-language audit complete: \(labels.count) label(s) show clean boundaries with no semantic overlap detected.")
            : (isZh ? "本地跨语种启发式诊断发现 \(merges.count) 组语义重复标签与 \(suggestions.count) 个近期高频未覆盖主题。" : "Local cross-language heuristic found \(merges.count) semantic overlap(s) and \(suggestions.count) uncovered inbox theme(s).")
        return LabelAiTaxonomyAudit(healthScore: score, executiveSummary: summary, mergeProposals: merges, suggestedLabels: suggestions, targetLanguage: targetLanguage.rawValue, generatedAt: Date(), isHeuristic: true)
    }

    public static func demoBilingualGloss(
        labels: [MailLabel], targetLanguage: TranslationTargetLanguage, glossaryEntries: [TranslationGlossaryEntry], localeCode: String
    ) -> LabelAiBilingualGlossReport {
        var report = heuristicBilingualGloss(labels: labels, targetLanguage: targetLanguage, glossaryEntries: glossaryEntries, localeCode: localeCode)
        report.isDemo = true
        report.isHeuristic = false
        return report
    }

    public static func heuristicBilingualGloss(
        labels: [MailLabel], targetLanguage: TranslationTargetLanguage, glossaryEntries: [TranslationGlossaryEntry], localeCode: String
    ) -> LabelAiBilingualGlossReport {
        let activeGlossary = glossaryEntries.filter(\.isEnabled)
        let entries = labels.map { label -> LabelAiBilingualEntry in
            var entry = fallbackGlossEntry(for: label, targetLanguage: targetLanguage)
            for g in activeGlossary {
                let src = g.source.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !src.isEmpty, label.name.localizedCaseInsensitiveContains(src) else { continue }
                if g.effectivePreserveOriginal { entry.standardizedName = label.name; entry.needsNormalization = false }
                else if MailLabel.isValidName(g.target) { entry.translatedGloss = g.target }
                break
            }
            return entry
        }
        return LabelAiBilingualGlossReport(entries: entries, targetLanguage: targetLanguage.rawValue, glossaryAppliedCount: activeGlossary.count, generatedAt: Date(), isHeuristic: true)
    }

    public static func demoAutoTagBatch(
        labels: [MailLabel], messages: [MessageSummary], scope: LabelAiAutoTagScope, targetLanguage: TranslationTargetLanguage, localeCode: String
    ) -> LabelAiAutoTagBatchReport {
        var report = heuristicAutoTagBatch(labels: labels, messages: messages, scope: scope, targetLanguage: targetLanguage, localeCode: localeCode)
        let candidates = candidateMessages(from: messages, scope: scope, limit: 18)
        if report.proposals.isEmpty, !labels.isEmpty, !candidates.isEmpty {
            let isZh = prefersChinese(targetLanguage: targetLanguage, localeCode: localeCode)
            var synthetic: [LabelAiAutoTagProposal] = []
            for (idx, msg) in candidates.prefix(min(4, candidates.count)).enumerated() {
                let existing = Set(msg.labels.map(\.id))
                guard let picked = labels.first(where: { !existing.contains($0.id) }) else { continue }
                let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: "\(msg.subject)\n\(msg.snippet)") ?? "en"
                let rationale = isZh ? "主题“\(String(msg.subject.prefix(24)))”与现有标签“\(picked.name)”具有高度上下文关联。" : "Subject context aligns with your existing “\(picked.name)” workflow label."
                synthetic.append(LabelAiAutoTagProposal(
                    messageId: msg.id, subject: msg.subject, senderDisplay: msg.from.displayLabel, existingLabelIds: msg.labels.map(\.id),
                    recommendedLabelIds: [picked.id], confidence: 86 - idx * 4, rationale: rationale, detectedLanguageCode: detected
                ))
            }
            report.proposals = validatedAutoTagProposals(synthetic, validLabels: labels, messagesById: Dictionary(uniqueKeysWithValues: candidates.map { ($0.id, $0) }))
        }
        report.isDemo = true
        report.isHeuristic = false
        return report
    }

    public static func heuristicAutoTagBatch(
        labels: [MailLabel],
        messages: [MessageSummary],
        scope: LabelAiAutoTagScope,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> LabelAiAutoTagBatchReport {
        let candidates = candidateMessages(from: messages, scope: scope, limit: 18)
        let isZh = prefersChinese(targetLanguage: targetLanguage, localeCode: localeCode)
        let byId = Dictionary(uniqueKeysWithValues: candidates.map { ($0.id, $0) })
        var rawProposals: [LabelAiAutoTagProposal] = []

        for msg in candidates {
            let haystack = "\(msg.subject) \(msg.snippet) \(msg.from.displayLabel) \(msg.from.address)".lowercased()
            let existingIds = Set(msg.labels.map(\.id))
            var scored: [(label: MailLabel, score: Int, matchedKeyword: String)] = []

            for label in labels where !existingIds.contains(label.id) {
                let nameLower = label.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if !nameLower.isEmpty && haystack.contains(nameLower) {
                    scored.append((label, 92, label.name))
                    continue
                }
                if let concept = matchingConcept(for: label.name),
                   let hit = concept.keywords.first(where: { haystack.contains($0) }) {
                    scored.append((label, 85, hit))
                }
            }

            guard !scored.isEmpty else { continue }
            scored.sort { $0.score > $1.score }
            let top = Array(scored.prefix(2))
            let matchedNames = top.map(\.label.name).joined(separator: ", ")
            let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: "\(msg.subject)\n\(msg.snippet)") ?? "en"
            let rationale = isZh
                ? "命中关键词“\(top[0].matchedKeyword)”，匹配标签：\(matchedNames)。"
                : "Matched cross-language keyword “\(top[0].matchedKeyword)” for label(s): \(matchedNames)."

            rawProposals.append(LabelAiAutoTagProposal(
                messageId: msg.id,
                subject: msg.subject,
                senderDisplay: msg.from.displayLabel,
                existingLabelIds: msg.labels.map(\.id),
                recommendedLabelIds: top.map(\.label.id),
                confidence: top[0].score,
                rationale: rationale,
                detectedLanguageCode: detected
            ))
        }

        return LabelAiAutoTagBatchReport(
            proposals: validatedAutoTagProposals(rawProposals, validLabels: labels, messagesById: byId),
            targetLanguage: targetLanguage.rawValue,
            scope: scope,
            evaluatedCount: candidates.count,
            generatedAt: Date(),
            isHeuristic: true
        )
    }

    // MARK: - Markdown Exporter

    public static func exportBilingualTaxonomyMarkdown(
        labels: [MailLabel],
        audit: LabelAiTaxonomyAudit?,
        gloss: LabelAiBilingualGlossReport?,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        var lines: [String] = [
            LabelAiTaxonomyL10n.string("labels_ai.export.heading", localeCode: localeCode),
            LabelAiTaxonomyL10n.formatted("labels_ai.export.meta", localeCode: localeCode, targetLanguage.nativeName, targetLanguage.rawValue, Int64(labels.count)),
            ""
        ]

        if let audit {
            lines.append(LabelAiTaxonomyL10n.string("labels_ai.export.audit_section", localeCode: localeCode))
            lines.append(LabelAiTaxonomyL10n.formatted("labels_ai.export.health_line", localeCode: localeCode, Int64(audit.healthScore)))
            lines.append(audit.executiveSummary)
            lines.append("")
            if !audit.mergeProposals.isEmpty {
                let byId = Dictionary(uniqueKeysWithValues: labels.map { ($0.id, $0.name) })
                lines.append(LabelAiTaxonomyL10n.string("labels_ai.export.merges_section", localeCode: localeCode))
                for m in audit.mergeProposals {
                    let src = m.sourceLabelIds.compactMap { byId[$0] }.joined(separator: ", ")
                    let tgt = byId[m.targetLabelId] ?? m.targetLabelId
                    lines.append("- **\(src)** → **\(tgt)** (\(m.confidence)%): \(m.rationale)")
                }
                lines.append("")
            }
            if !audit.suggestedLabels.isEmpty {
                lines.append(LabelAiTaxonomyL10n.string("labels_ai.export.suggested_section", localeCode: localeCode))
                for s in audit.suggestedLabels {
                    lines.append("- **\(s.name)** (`\(s.color)`): \(s.rationale)")
                }
                lines.append("")
            }
        }

        let resolvedGloss = gloss ?? heuristicBilingualGloss(labels: labels, targetLanguage: targetLanguage, glossaryEntries: [], localeCode: localeCode)
        lines.append(LabelAiTaxonomyL10n.string("labels_ai.export.bilingual_section", localeCode: localeCode))
        lines.append(LabelAiTaxonomyL10n.formatted("labels_ai.export.table_header", localeCode: localeCode, targetLanguage.nativeName))
        lines.append(LabelAiTaxonomyL10n.string("labels_ai.export.table_sep", localeCode: localeCode))
        for entry in resolvedGloss.entries {
            lines.append("| \(entry.originalName) | \(entry.color) | \(entry.messageCount) | \(entry.translatedGloss) | \(entry.standardizedName) |")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Private Cross-Language Concept & Parsing Helpers

    private struct SemanticConcept {
        let id: String
        let enName: String
        let zhName: String
        let color: String
        let keywords: [String]
        let glosses: [TranslationTargetLanguage: String]
    }

    private static let semanticConcepts: [SemanticConcept] = [
        SemanticConcept(id: "invoice", enName: "Invoices", zhName: "发票与报销", color: "amber",
                        keywords: ["invoice", "invoices", "receipt", "billing", "reimbursement", "发票", "报销", "收据", "請求書", "청구서", "facture", "rechnung", "factura"],
                        glosses: [.zhHans: "发票与报销", .en: "Invoices & Receipts", .ja: "請求書・領収書", .ko: "청구서 및 영수증", .fr: "Factures", .de: "Rechnungen", .es: "Facturas"]),
        SemanticConcept(id: "urgent", enName: "Urgent", zhName: "紧急待办", color: "red",
                        keywords: ["urgent", "asap", "action required", "critical", "紧急", "加急", "待办", "重要", "至急", "긴급", "dringend", "urgente"],
                        glosses: [.zhHans: "紧急待办", .en: "Urgent Action", .ja: "至急対応", .ko: "긴급 처리", .fr: "Urgent", .de: "Dringend", .es: "Urgente"]),
        SemanticConcept(id: "travel", enName: "Travel", zhName: "差旅出行", color: "teal",
                        keywords: ["travel", "flight", "hotel", "itinerary", "boarding", "visa", "差旅", "出差", "机票", "酒店", "行程", "出張", "출장", "voyage", "reise", "viaje"],
                        glosses: [.zhHans: "差旅出行", .en: "Travel & Trips", .ja: "出張・旅程", .ko: "출장 및 여행", .fr: "Voyages", .de: "Reisen", .es: "Viajes"]),
        SemanticConcept(id: "legal", enName: "Legal", zhName: "法务合同", color: "purple",
                        keywords: ["legal", "contract", "nda", "agreement", "compliance", "法务", "合同", "协议", "合规", "法務", "契約", "법무", "juridique", "recht"],
                        glosses: [.zhHans: "法务合同", .en: "Legal & Contracts", .ja: "法務・契約", .ko: "법무 및 계약", .fr: "Juridique", .de: "Recht & Verträge", .es: "Legal y Contratos"]),
        SemanticConcept(id: "finance", enName: "Finance", zhName: "财务账单", color: "green",
                        keywords: ["finance", "tax", "payroll", "statement", "budget", "payment", "财务", "账单", "税务", "付款", "経理", "財務", "재무", "finances", "finanzen", "finanzas"],
                        glosses: [.zhHans: "财务账单", .en: "Finance & Billing", .ja: "財務・経理", .ko: "재무 및 정산", .fr: "Finances", .de: "Finanzen", .es: "Finanzas"]),
        SemanticConcept(id: "vip", enName: "VIP Clients", zhName: "重点客户", color: "indigo",
                        keywords: ["vip", "key account", "client", "executive", "partner", "重点", "关键客户", "大客户", "重要顧客", "핵심 고객", "client clé"],
                        glosses: [.zhHans: "重点客户", .en: "VIP Clients", .ja: "重要顧客", .ko: "핵심 고객", .fr: "Clients Clés", .de: "VIP-Kunden", .es: "Clientes VIP"]),
        SemanticConcept(id: "shipping", enName: "Logistics", zhName: "物流快递", color: "blue",
                        keywords: ["shipping", "tracking", "delivery", "customs", "parcel", "shipment", "物流", "快递", "清关", "包裹", "配送", "배송", "livraison", "versand", "envío"],
                        glosses: [.zhHans: "物流快递", .en: "Shipping & Logistics", .ja: "配送・物流", .ko: "배송 및 물류", .fr: "Livraison", .de: "Versand", .es: "Envíos"]),
        SemanticConcept(id: "hr", enName: "Recruiting", zhName: "人事招聘", color: "pink",
                        keywords: ["hr", "recruiting", "candidate", "interview", "onboarding", "人事", "招聘", "面试", "入职", "採用", "인사", "채용"],
                        glosses: [.zhHans: "人事招聘", .en: "HR & Recruiting", .ja: "人事・採用", .ko: "인사 및 채용", .fr: "Recrutement", .de: "Personal & Recruiting", .es: "RR. HH."]),
        SemanticConcept(id: "security", enName: "Security", zhName: "安全与验证", color: "slate",
                        keywords: ["security", "otp", "2fa", "verification", "alert", "password", "安全", "验证码", "告警", "セキュリティ", "보안", "sécurité", "sicherheit", "seguridad"],
                        glosses: [.zhHans: "安全与验证", .en: "Security & Alerts", .ja: "セキュリティ", .ko: "보안 및 인증", .fr: "Sécurité", .de: "Sicherheit", .es: "Seguridad"]),
    ]

    private static func matchingConcept(for labelName: String) -> SemanticConcept? {
        let lower = labelName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return nil }
        return semanticConcepts.first { concept in
            concept.keywords.contains { kw in
                lower == kw || lower.contains(kw) || (kw.contains(lower) && lower.count >= 2)
            }
        }
    }

    private static func detectSemanticDuplicateMerges(
        labels: [MailLabel],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> [LabelAiSemanticMergeProposal] {
        let isZh = prefersChinese(targetLanguage: targetLanguage, localeCode: localeCode)
        var buckets: [String: [MailLabel]] = [:]
        for label in labels {
            if let concept = matchingConcept(for: label.name) { buckets[concept.id, default: []].append(label) }
        }
        var raw: [LabelAiSemanticMergeProposal] = []
        for (conceptId, group) in buckets where group.count >= 2 {
            let sorted = group.sorted { $0.messageCount != $1.messageCount ? $0.messageCount > $1.messageCount : $0.position < $1.position }
            let target = sorted[0]
            let sources = sorted.dropFirst()
            let sourceNames = sources.map(\.name).joined(separator: ", ")
            let rationale = isZh
                ? "“\(sourceNames)”与“\(target.name)”属于同一跨语种概念，合并后可避免邮件分散在不同标签下。"
                : "“\(sourceNames)” and “\(target.name)” map to the same cross-language concept; merging prevents split filing."
            raw.append(LabelAiSemanticMergeProposal(id: "heur-merge-\(conceptId)", sourceLabelIds: sources.map(\.id), targetLabelId: target.id, rationale: rationale, confidence: 91))
        }
        return validatedMergeProposals(raw, validLabels: labels)
    }

    private static func inferMissingLabels(
        labels: [MailLabel],
        messages: [MessageSummary],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> [LabelAiSuggestedNewLabel] {
        let isZh = prefersChinese(targetLanguage: targetLanguage, localeCode: localeCode)
        let existingKeys = Set(labels.compactMap { matchingConcept(for: $0.name)?.id })
        let existingNames = Set(labels.map { normalizeNameKey($0.name) })
        var counts: [String: Int] = [:]
        for msg in messages.filter({ $0.labels.isEmpty }).prefix(25) {
            let text = "\(msg.subject) \(msg.snippet)".lowercased()
            for concept in semanticConcepts where !existingKeys.contains(concept.id) {
                if concept.keywords.contains(where: { text.contains($0) }) { counts[concept.id, default: 0] += 1 }
            }
        }
        var suggestions: [LabelAiSuggestedNewLabel] = []
        for (conceptId, count) in counts.sorted(by: { $0.value > $1.value }).prefix(3) where count > 0 {
            guard let concept = semanticConcepts.first(where: { $0.id == conceptId }) else { continue }
            let name = isZh ? concept.zhName : concept.enName
            guard !existingNames.contains(normalizeNameKey(name)) else { continue }
            let rationale = isZh
                ? "在最近 \(count) 封未打标邮件中检测到高频相关主题，建议补充统一标签。"
                : "Detected \(count) recent unlabeled message(s) matching this workflow theme."
            suggestions.append(LabelAiSuggestedNewLabel(id: "heur-suggest-\(concept.id)", name: name, color: concept.color, rationale: rationale, sampleMessageCount: count))
        }
        return suggestions
    }

    private static func fallbackGlossEntry(for label: MailLabel, targetLanguage: TranslationTargetLanguage) -> LabelAiBilingualEntry {
        let concept = matchingConcept(for: label.name)
        let gloss = concept?.glosses[targetLanguage] ?? label.name
        let compactStd: String = if let concept {
            targetLanguage == .zhHans ? concept.zhName : (targetLanguage == .en ? concept.enName : gloss)
        } else {
            label.name.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let cleanStd = String(compactStd.prefix(MailLabel.maxNameLength))
        let trimmedOrig = label.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let needsNorm = MailLabel.isValidName(cleanStd)
            && cleanStd.caseInsensitiveCompare(trimmedOrig) != .orderedSame
            && (label.name.contains("_") || label.name.contains("/") || label.name == label.name.lowercased() || concept != nil)

        return LabelAiBilingualEntry(
            labelId: label.id,
            originalName: label.name,
            color: label.color,
            messageCount: Int64(label.messageCount),
            translatedGloss: gloss,
            standardizedName: MailLabel.isValidName(cleanStd) ? cleanStd : label.name,
            needsNormalization: needsNorm
        )
    }

    private static func computeBaselineHealthScore(labels: [MailLabel]) -> Int {
        guard !labels.isEmpty else { return 100 }
        let overview = LabelManagerEngine.overview(for: labels)
        return max(30, min(100, 95 - min(25, overview.emptyLabelCount * 6) - min(25, overview.duplicateGroupCount * 10)))
    }

    private static func defaultExecutiveSummary(
        labels: [MailLabel],
        merges: [LabelAiSemanticMergeProposal],
        suggestions: [LabelAiSuggestedNewLabel],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        if prefersChinese(targetLanguage: targetLanguage, localeCode: localeCode) {
            return "共审计 \(labels.count) 个标签：识别出 \(merges.count) 组跨语言合并建议与 \(suggestions.count) 个推荐补充标签。"
        }
        return "Audited \(labels.count) label(s): identified \(merges.count) cross-language merge candidate(s) and \(suggestions.count) recommended label(s)."
    }

    private static func prefersChinese(targetLanguage: TranslationTargetLanguage, localeCode: String) -> Bool {
        if targetLanguage == .zhHans { return true }
        if targetLanguage == .en { return false }
        return localeCode.lowercased().hasPrefix("zh")
    }

    // MARK: - Low-Level String, JSON & [SEG N] Helpers

    private static func parseSegLines(_ rawText: String) -> [Int: String] {
        var result: [Int: String] = [:]
        let lines = rawText.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        for line in lines {
            guard line.uppercased().hasPrefix("[SEG "), let closeBracket = line.firstIndex(of: "]") else { continue }
            let numStart = line.index(line.startIndex, offsetBy: 5)
            guard numStart < closeBracket, let index = Int(String(line[numStart..<closeBracket]).trimmingCharacters(in: .whitespaces)) else { continue }
            let content = String(line[line.index(after: closeBracket)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !content.isEmpty { result[index] = content }
        }
        return result
    }

    private static func extractJsonObjectString(from raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") { text = String(text[text.index(after: nl)...]) }
            if let endFence = text.range(of: "```", options: .backwards) { text = String(text[..<endFence.lowerBound]) }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let first = text.firstIndex(of: "{"), let last = text.lastIndex(of: "}") {
            return String(text[first...last])
        }
        return text
    }

    private static func sanitizeLine(_ text: String) -> String {
        text.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func normalizeNameKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func fnv1aHex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x00000100000001b3 }
        return String(format: "%016llx", hash)
    }

    private static func str(_ dict: [String: Any], _ keys: [String]) -> String? {
        for k in keys {
            if let val = dict[k] as? String {
                let trimmed = val.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }
        return nil
    }

    private static func intVal(_ dict: [String: Any], _ keys: [String]) -> Int? {
        for k in keys {
            if let val = dict[k] as? Int { return val }
            if let val = dict[k] as? Double { return Int(val.rounded()) }
            if let val = dict[k] as? String, let parsed = Int(val) { return parsed }
        }
        return nil
    }

    private static func arr(_ dict: [String: Any], _ keys: [String]) -> [[String: Any]]? {
        for k in keys { if let val = dict[k] as? [[String: Any]] { return val } }
        return nil
    }

    private static func strArray(_ dict: [String: Any], _ keys: [String]) -> [String] {
        for k in keys {
            if let val = dict[k] as? [String] {
                return val.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            }
        }
        return []
    }
}
