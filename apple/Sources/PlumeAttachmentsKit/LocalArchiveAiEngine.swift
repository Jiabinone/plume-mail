import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Swift, `Sendable` engine powering the Local `.eml`/`.mbox` Archive AI Bilingual Historian,
/// Instant Paragraph Translator & Cross-Archive Cited Q&A Studio.
public enum LocalArchiveAiEngine: Sendable {
    public static let defaultMaxParagraphs = 24
    public static let defaultMaxMessageChars = 10_000
    public static let defaultMaxHistorianMessages = 16
    public static let cacheTtlSeconds: TimeInterval = 86_400
    private static let archiveNamePlaceholder = "archive.mbox"

    // MARK: - Fingerprinting & SQLite KV Cache Keys

    public static func messageFingerprint(for message: LocalArchiveMessage) -> String {
        let canonical = [message.id, message.messageId, message.subject, message.from, message.dateRaw, String(message.sanitizedPreviewText.prefix(8_000))].joined(separator: "\u{1F}")
        return String(format: "%016llx", fnv1a64(canonical))
    }

    public static func translationCacheKey(for message: LocalArchiveMessage, targetLanguage: TranslationTargetLanguage, glossaryFingerprint: String) -> String {
        "local_archive_tr:\(messageFingerprint(for: message)):\(targetLanguage.rawValue):\(glossaryFingerprint)"
    }

    public static func archiveDigestFingerprint(archiveName: String, messages: [LocalArchiveMessage]) -> String {
        let rows = messages.prefix(defaultMaxHistorianMessages).map { msg in
            [msg.id, msg.subject, msg.from, msg.dateRaw, String(msg.sanitizedPreviewText.prefix(1_200))].joined(separator: "\u{1E}")
        }
        return String(format: "%016llx", fnv1a64(([archiveName, String(messages.count)] + rows).joined(separator: "\u{1F}")))
    }

    public static func historianCacheKey(archiveName: String, messages: [LocalArchiveMessage], targetLanguage: TranslationTargetLanguage) -> String {
        "local_archive_hist:\(archiveDigestFingerprint(archiveName: archiveName, messages: messages)):\(targetLanguage.rawValue)"
    }

    public static func encodeEnvelope<Payload: Codable & Sendable>(_ payload: Payload) -> String? {
        guard let data = try? JSONEncoder().encode(LocalArchiveAiCacheEnvelope(cachedAt: Date(), payload: payload)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeEnvelope<Payload: Codable & Sendable>(_ json: String, as type: Payload.Type, ttl: TimeInterval = cacheTtlSeconds, now: Date = Date()) -> Payload? {
        guard let data = json.data(using: .utf8) else { return nil }
        if let envelope = try? JSONDecoder().decode(LocalArchiveAiCacheEnvelope<Payload>.self, from: data) {
            return envelope.isExpired(ttl: ttl, now: now) ? nil : envelope.payload
        }
        return try? JSONDecoder().decode(Payload.self, from: data)
    }

    // MARK: - Language Detection & Paragraph [SEG N] Translation

    public static func detectSourceLanguage(for text: String) -> TranslationTargetLanguage {
        let sample = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1_800))
        guard !sample.isEmpty else { return .en }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        if let dominant = recognizer.dominantLanguage {
            switch dominant {
            case .simplifiedChinese, .traditionalChinese: return .zhHans
            case .english: return .en
            case .japanese: return .ja
            case .korean: return .ko
            case .french: return .fr
            case .german: return .de
            case .spanish: return .es
            default: break
            }
        }

        var cjk = 0, kana = 0, hangul = 0
        for scalar in sample.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x30FF).contains(v) { kana += 1 }
            else if (0xAC00...0xD7AF).contains(v) { hangul += 1 }
            else if (0x4E00...0x9FFF).contains(v) { cjk += 1 }
        }
        if kana >= 2 { return .ja }
        if hangul >= 2 { return .ko }
        return cjk >= 2 ? .zhHans : .en
    }

    public static func splitParagraphs(
        from message: LocalArchiveMessage,
        maxParagraphs: Int = defaultMaxParagraphs,
        maxChars: Int = defaultMaxMessageChars
    ) -> (paragraphs: [String], wasTruncated: Bool) {
        let rawPreview = message.sanitizedPreviewText.trimmingCharacters(in: .whitespacesAndNewlines)
        let effective = rawPreview.isEmpty ? message.plainBody.trimmingCharacters(in: .whitespacesAndNewlines) : rawPreview
        guard !effective.isEmpty else { return ([], false) }

        let normalized = effective.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var candidates = normalized.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if candidates.count == 1, let only = candidates.first, only.contains("\n") {
            let lines = only.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if lines.count > 1 { candidates = lines }
        }

        let safeMaxP = max(1, maxParagraphs), safeMaxC = max(200, maxChars)
        var out: [String] = [], totalChars = 0, truncated = false
        for p in candidates {
            if out.count >= safeMaxP || totalChars >= safeMaxC { truncated = true; break }
            let remaining = safeMaxC - totalChars
            if p.count > remaining {
                if out.isEmpty { out.append(String(p.prefix(remaining))) }
                truncated = true; break
            }
            out.append(p)
            totalChars += p.count
        }
        return (out, truncated)
    }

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

    public static func encodeSegmentedBody(paragraphs: [String], glossaryEntries: [TranslationGlossaryEntry] = []) -> String {
        let directive = buildGlossaryDirective(entries: glossaryEntries)
        let segments = paragraphs.enumerated().map { "[SEG \($0.offset)]\n\($0.element)" }.joined(separator: "\n\n")
        return directive + segments
    }

    public static func parseSegmentedTranslation(_ raw: String, originalParagraphs: [String]) -> [LocalArchiveBilingualParagraph] {
        guard !originalParagraphs.isEmpty else { return [] }
        let cleaned = stripGlossaryEcho(raw)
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
            let parts = cleaned.replacingOccurrences(of: "\r\n", with: "\n")
                .components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            for (idx, part) in parts.enumerated() where idx < originalParagraphs.count { mapped[idx] = part }
        }

        return originalParagraphs.enumerated().map { idx, orig in
            let tr = mapped[idx] ?? (originalParagraphs.count == 1 ? cleaned : orig)
            return LocalArchiveBilingualParagraph(index: idx, sourceText: orig, translatedText: tr.isEmpty ? orig : tr)
        }
    }

    public static func buildMessageTranslationResult(
        message: LocalArchiveMessage,
        targetLanguage: TranslationTargetLanguage,
        translatedSubject: String,
        paragraphs: [LocalArchiveBilingualParagraph],
        glossaryTermCount: Int,
        wasTruncated: Bool,
        isHeuristicFallback: Bool
    ) -> LocalArchiveMessageAiTranslation {
        let detected = detectSourceLanguage(for: "\(message.subject)\n\(message.sanitizedPreviewText)")
        let sourceCombined = "\(message.subject)\n\(message.dateRaw)\n\(message.sanitizedPreviewText)"
        let translatedCombined = ([translatedSubject] + paragraphs.map(\.translatedText)).joined(separator: "\n")
        let facts = extractMessageKeyFacts(message: message, citedIndex: nil, targetLanguage: targetLanguage)
        let bullets = buildMessageBriefBullets(message: message, translatedSubject: translatedSubject, paragraphs: paragraphs, facts: facts, targetLanguage: targetLanguage)
        let guardReport = verifyArchiveFactGuard(sourceText: sourceCombined, generatedText: translatedCombined + "\n" + bullets.joined(separator: "\n"))
        return LocalArchiveMessageAiTranslation(
            messageId: message.id, detectedSourceLanguage: detected.rawValue, targetLanguage: targetLanguage,
            translatedSubject: translatedSubject.isEmpty ? message.subject : translatedSubject,
            paragraphs: paragraphs, briefBullets: bullets, keyFacts: facts, factGuard: guardReport,
            glossaryTermCount: glossaryTermCount, wasTruncated: wasTruncated, isHeuristicFallback: isHeuristicFallback
        )
    }

    public static func buildHeuristicMessageTranslation(
        message: LocalArchiveMessage,
        targetLanguage: TranslationTargetLanguage,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> LocalArchiveMessageAiTranslation {
        let split = splitParagraphs(from: message)
        let pairs = split.paragraphs.enumerated().map { LocalArchiveBilingualParagraph(index: $0.offset, sourceText: $0.element, translatedText: $0.element) }
        return buildMessageTranslationResult(
            message: message, targetLanguage: targetLanguage, translatedSubject: message.subject,
            paragraphs: pairs, glossaryTermCount: glossaryEntries.filter(\.isEnabled).count,
            wasTruncated: split.wasTruncated, isHeuristicFallback: true
        )
    }

    // MARK: - Deterministic Archive Fact Guard

    public static func verifyArchiveFactGuard(sourceText: String, generatedText: String) -> LocalArchiveFactGuardReport {
        let hayLower = generatedText.lowercased()
        let hayCompact = hayLower.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
        var candidates: [(LocalArchiveKeyFactKind, String)] = []
        var seen: Set<String> = []

        func collect(_ kind: LocalArchiveKeyFactKind, pattern: String) {
            for hit in allMatches(in: sourceText, pattern: pattern) {
                let trimmed = hit.trimmingCharacters(in: .whitespacesAndNewlines)
                guard trimmed.count >= 3, trimmed.count <= 48, seen.insert(trimmed.lowercased()).inserted else { continue }
                candidates.append((kind, trimmed))
            }
        }

        collect(.amount, pattern: #"(?i)(?:USD|EUR|GBP|JPY|CNY|RMB|\$|€|£|¥)\s?[0-9][0-9,]*(?:\.[0-9]{1,2})?"#)
        collect(.date, pattern: #"\b\d{1,2}\s+[A-Za-z]{3}\s+\d{4}\b|\b\d{4}[-/]\d{1,2}[-/]\d{1,2}\b|\b20\d{2}\s*年\s*\d{1,2}\s*月(?:\s*\d{1,2}\s*日)?|\bQ[1-4][-\s]20\d{2}\b|\b20\d{2}Q[1-4]\b"#)
        collect(.reference, pattern: #"#[A-Za-z0-9_-]{3,24}|\b(?:INV|APR|PO|MSA|REF)[-_][A-Za-z0-9_-]{2,20}\b"#)

        let items = candidates.prefix(12).enumerated().map { idx, pair -> LocalArchiveFactGuardToken in
            let (kind, raw) = pair
            let low = raw.lowercased()
            let unwrapped = low.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            let compact = unwrapped.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
            let numericDigits = String(raw.filter { $0.isNumber || $0 == "." })
            let preserved = hayLower.contains(low)
                || (unwrapped.count >= 3 && hayLower.contains(unwrapped))
                || (compact.count >= 3 && hayCompact.contains(compact))
                || (kind == .amount && numericDigits.count >= 3 && hayCompact.contains(numericDigits))
            return LocalArchiveFactGuardToken(id: "afg-\(idx)-\(compact.prefix(12))", kind: kind, token: raw, isPreserved: preserved)
        }
        return LocalArchiveFactGuardReport(items: items)
    }

    // MARK: - Bounded Archive Digest, Historian Prompts & Parsers

    public static func buildArchiveDigest(
        archiveName: String,
        messages: [LocalArchiveMessage],
        maxMessages: Int = defaultMaxHistorianMessages
    ) -> (digestText: String, scopedMessages: [LocalArchiveMessage], combinedSourceText: String) {
        let scoped = Array(messages.prefix(max(1, maxMessages)))
        var blocks: [String] = [], sourceChunks: [String] = [], budget = 9_500

        for (offset, msg) in scoped.enumerated() {
            let attSummary = msg.attachments.isEmpty ? "none" : msg.attachments.map { "\($0.safeFilename) (\($0.sizeBytes) B)" }.joined(separator: ", ")
            let excerpt = String(msg.sanitizedPreviewText.replacingOccurrences(of: "\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines).prefix(560))
            let block = "[#\(offset + 1)] Date: \(msg.dateRaw.isEmpty ? "unknown" : msg.dateRaw) | From: \(msg.from) | Subject: \(msg.subject) | Attachments: \(attSummary) | TrackersBlocked: \(msg.totalBlockedTrackerCount)\nExcerpt: \(excerpt)"
            if budget - block.count < 0 && !blocks.isEmpty { break }
            blocks.append(block)
            sourceChunks.append("\(msg.subject)\n\(msg.dateRaw)\n\(excerpt)")
            budget -= block.count
        }

        let header = "Archive: \(archiveName) (showing \(blocks.count) of \(messages.count) messages in current filter)\n"
        return (header + blocks.joined(separator: "\n---\n"), Array(scoped.prefix(blocks.count)), sourceChunks.joined(separator: "\n"))
    }

    public static func buildHistorianDossierPrompt(archiveName: String, messages: [LocalArchiveMessage], targetLanguage: TranslationTargetLanguage) -> String {
        let digest = buildArchiveDigest(archiveName: archiveName, messages: messages)
        return """
        You are an archival intelligence historian. Analyze the local email archive digest below and respond ONLY with valid JSON (no markdown fences) in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        Preserve exact monetary amounts, dates, and reference IDs verbatim. Cite supporting messages strictly using integer indices [1..N] matching [#N].
        \(digest.digestText)
        Schema: {"executiveOverview":"2-4 sentence overview","milestones":[{"dateLabel":"short date","title":"milestone title","detail":"1-2 sentence summary","citedMessageIndices":[1]}],"keyFacts":[{"kind":"amount|date|owner|decision|risk|reference","label":"short label","value":"exact figure or entity","context":"brief note","citedMessageIndices":[1]}]}
        """
    }

    public static func parseHistorianDossier(
        raw: String,
        archiveName: String,
        messages: [LocalArchiveMessage],
        targetLanguage: TranslationTargetLanguage
    ) -> LocalArchiveHistorianDossier {
        let digest = buildArchiveDigest(archiveName: archiveName, messages: messages)
        let scopedCount = digest.scopedMessages.count
        guard let jsonStr = extractFirstJsonObject(from: raw),
              let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let overview = firstNonEmpty(obj["executiveOverview"] as? String, obj["executive_overview"] as? String) else {
            return buildHeuristicDossier(archiveName: archiveName, messages: messages, targetLanguage: targetLanguage)
        }

        let milestones: [LocalArchiveTimelineMilestone] = ((obj["milestones"] as? [[String: Any]]) ?? []).prefix(12).enumerated().compactMap { idx, item in
            let title = firstNonEmpty(item["title"] as? String) ?? ""
            let detail = firstNonEmpty(item["detail"] as? String) ?? ""
            guard !title.isEmpty || !detail.isEmpty else { return nil }
            let cited = sanitizeIndices(parseIntArray(item["citedMessageIndices"] ?? item["cited_message_indices"]), maxIndex: scopedCount)
            return LocalArchiveTimelineMilestone(
                id: "ms-\(idx)", dateLabel: firstNonEmpty(item["dateLabel"] as? String, item["date_label"] as? String) ?? "",
                title: title.isEmpty ? detail : title, detail: detail.isEmpty ? title : detail,
                citedMessageIndices: cited.isEmpty && scopedCount > 0 ? [min(idx + 1, scopedCount)] : cited
            )
        }

        let rawFacts = (obj["keyFacts"] as? [[String: Any]]) ?? (obj["key_facts"] as? [[String: Any]]) ?? []
        let facts: [LocalArchiveKeyFactItem] = rawFacts.prefix(12).enumerated().compactMap { idx, item in
            let label = firstNonEmpty(item["label"] as? String) ?? ""
            let value = firstNonEmpty(item["value"] as? String) ?? ""
            guard !label.isEmpty || !value.isEmpty else { return nil }
            let kind = LocalArchiveKeyFactKind(rawValue: (item["kind"] as? String ?? "reference").lowercased()) ?? .reference
            let cited = sanitizeIndices(parseIntArray(item["citedMessageIndices"] ?? item["cited_message_indices"]), maxIndex: scopedCount)
            return LocalArchiveKeyFactItem(
                id: "fact-\(idx)", kind: kind, label: label.isEmpty ? value : label, value: value.isEmpty ? label : value,
                context: firstNonEmpty(item["context"] as? String) ?? "", citedMessageIndices: cited
            )
        }

        let fallback = buildHeuristicDossier(archiveName: archiveName, messages: messages, targetLanguage: targetLanguage)
        let finalMilestones = milestones.isEmpty ? fallback.milestones : milestones
        let finalFacts = facts.isEmpty ? fallback.keyFacts : facts
        let generated = ([overview] + finalMilestones.map { "\($0.dateLabel) \($0.title) \($0.detail)" } + finalFacts.map { "\($0.label) \($0.value) \($0.context)" }).joined(separator: "\n")
        return LocalArchiveHistorianDossier(
            archiveName: archiveName, targetLanguage: targetLanguage,
            messageCountAnalyzed: scopedCount, totalMessagesInScope: messages.count,
            executiveOverview: overview, milestones: finalMilestones, keyFacts: finalFacts,
            factGuard: verifyArchiveFactGuard(sourceText: digest.combinedSourceText, generatedText: generated),
            isHeuristicFallback: false
        )
    }

    public static func buildHeuristicDossier(
        archiveName: String,
        messages: [LocalArchiveMessage],
        targetLanguage: TranslationTargetLanguage
    ) -> LocalArchiveHistorianDossier {
        let isZh = targetLanguage == .zhHans
        let digest = buildArchiveDigest(archiveName: archiveName, messages: messages)
        let scoped = digest.scopedMessages
        let senders = Array(Set(scoped.map { shortSenderName($0.from) })).sorted()
        let attachmentCount = scoped.reduce(0) { $0 + $1.attachments.count }
        let blockedTrackers = scoped.reduce(0) { $0 + $1.totalBlockedTrackerCount }

        let overview = isZh
            ? "归档文件《\(archiveName)》当前范围共 \(messages.count) 封邮件（已分析前 \(scoped.count) 封），涉及 \(senders.count) 位发件方（\(senders.prefix(4).joined(separator: "、"))），含 \(attachmentCount) 个附件，离线共拦截 \(blockedTrackers) 项远程追踪器。"
            : "Archive \"\(archiveName)\" contains \(messages.count) message(s) in scope (\(scoped.count) analyzed) across \(senders.count) sender(s) (\(senders.prefix(4).joined(separator: ", "))), with \(attachmentCount) attachment(s) and \(blockedTrackers) remote tracker(s) blocked offline."

        let milestones = scoped.enumerated().map { idx, msg -> LocalArchiveTimelineMilestone in
            let lead = String(msg.sanitizedPreviewText.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines).prefix(140))
            return LocalArchiveTimelineMilestone(
                id: "local-ms-\(idx)", dateLabel: shortDateLabel(msg),
                title: msg.subject.isEmpty ? "(No Subject)" : msg.subject,
                detail: "\(shortSenderName(msg.from)): \(lead.isEmpty ? msg.dateRaw : lead)",
                citedMessageIndices: [idx + 1]
            )
        }

        var facts = scoped.enumerated().flatMap { extractMessageKeyFacts(message: $0.element, citedIndex: $0.offset + 1, targetLanguage: targetLanguage) }
        if blockedTrackers > 0 {
            facts.append(LocalArchiveKeyFactItem(
                id: "local-trackers", kind: .risk,
                label: isZh ? "已拦截追踪器" : "Blocked Trackers", value: "\(blockedTrackers)",
                context: isZh ? "包含远程像素与脚本拦截" : "Remote pixels & scripts neutralized offline",
                citedMessageIndices: scoped.enumerated().compactMap { $0.element.hasBlockedTrackers ? $0.offset + 1 : nil }
            ))
        }

        let dedupedFacts = dedupeFacts(facts, limit: 10)
        let generated = ([overview] + milestones.map { "\($0.dateLabel) \($0.title) \($0.detail)" } + dedupedFacts.map { "\($0.value) \($0.context)" }).joined(separator: "\n")
        return LocalArchiveHistorianDossier(
            archiveName: archiveName, targetLanguage: targetLanguage,
            messageCountAnalyzed: scoped.count, totalMessagesInScope: messages.count,
            executiveOverview: overview, milestones: milestones, keyFacts: dedupedFacts,
            factGuard: verifyArchiveFactGuard(sourceText: digest.combinedSourceText, generatedText: generated),
            isHeuristicFallback: true
        )
    }

    // MARK: - Cross-Archive Cited Q&A

    public static func buildArchiveQaPrompt(
        question: String,
        archiveName: String,
        messages: [LocalArchiveMessage],
        history: [LocalArchiveQaTurn],
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        let digest = buildArchiveDigest(archiveName: archiveName, messages: messages)
        let recent = history.suffix(4).map { "[\($0.role.rawValue.uppercased())]: \($0.text)" }.joined(separator: "\n")
        return """
        Answer the user's question strictly using the local email archive digest below in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        Every factual claim MUST cite [#N], preserving exact amounts, dates, and reference numbers verbatim.
        Return ONLY valid JSON (no fences): {"answer":"concise answer with [#N] citations","citedMessageIndices":[1,4]}
        \(digest.digestText)
        Recent Q&A: \(recent.isEmpty ? "(none)" : recent)
        Question: \(question)
        """
    }

    public static func parseArchiveQaAnswer(
        raw: String,
        question: String,
        messages: [LocalArchiveMessage],
        targetLanguage: TranslationTargetLanguage
    ) -> (answer: String, citedIndices: [Int], factGuard: LocalArchiveFactGuardReport) {
        let digest = buildArchiveDigest(archiveName: archiveNamePlaceholder, messages: messages)
        let maxIdx = digest.scopedMessages.count

        if let jsonStr = extractFirstJsonObject(from: raw),
           let data = jsonStr.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let answer = firstNonEmpty(obj["answer"] as? String, obj["reply"] as? String) {
            let merged = mergeOrderedUnique(
                sanitizeIndices(parseIntArray(obj["citedMessageIndices"] ?? obj["cited_message_indices"]), maxIndex: maxIdx)
                    + extractCitations(from: answer, maxIndex: maxIdx)
            )
            return (answer, merged, verifyArchiveFactGuard(sourceText: digest.combinedSourceText, generatedText: answer))
        }

        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && !trimmed.hasPrefix("{") {
            let cited = extractCitations(from: trimmed, maxIndex: maxIdx)
            return (trimmed, cited.isEmpty && maxIdx > 0 ? [1] : cited, verifyArchiveFactGuard(sourceText: digest.combinedSourceText, generatedText: trimmed))
        }
        return buildHeuristicQaAnswer(question: question, messages: messages, targetLanguage: targetLanguage)
    }

    public static func extractCitations(from text: String, maxIndex: Int) -> [Int] {
        guard maxIndex > 0, let regex = try? NSRegularExpression(pattern: #"\[#?(\d+)\]|(?<![A-Za-z0-9])#(\d+)\b"#) else { return [] }
        let ns = text as NSString
        var out: [Int] = []
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let rawNum = (1...2).compactMap { g -> String? in
                let r = match.range(at: g)
                return r.location != NSNotFound ? ns.substring(with: r) : nil
            }.first
            if let rawNum, let val = Int(rawNum), val >= 1, val <= maxIndex, !out.contains(val) { out.append(val) }
        }
        return out
    }

    public static func buildHeuristicQaAnswer(
        question: String,
        messages: [LocalArchiveMessage],
        targetLanguage: TranslationTargetLanguage
    ) -> (answer: String, citedIndices: [Int], factGuard: LocalArchiveFactGuardReport) {
        let isZh = targetLanguage == .zhHans
        let digest = buildArchiveDigest(archiveName: archiveNamePlaceholder, messages: messages)
        let scoped = digest.scopedMessages
        guard !scoped.isEmpty else {
            return (isZh ? "当前筛选范围下暂无可检索的归档邮件。" : "No archived messages match the current filter.", [], LocalArchiveFactGuardReport())
        }

        let tokens = question.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count >= 2 }
        let scored = scoped.enumerated().map { idx, msg -> (index: Int, score: Int, msg: LocalArchiveMessage) in
            let hay = "\(msg.subject) \(msg.from) \(msg.dateRaw) \(msg.sanitizedPreviewText) \(msg.attachments.map(\.safeFilename).joined(separator: " "))".lowercased()
            var score = tokens.reduce(0) { $0 + (hay.contains($1) ? 2 : 0) }
            if (question.contains("金额") || question.lowercased().contains("amount")) && firstMatch(in: hay, pattern: #"(?:\$|€|£|¥|usd|cny|rmb)\s?[0-9]"#) != nil { score += 3 }
            if (question.contains("待办") || question.lowercased().contains("commitment") || question.lowercased().contains("action")) && (hay.contains("action") || hay.contains("q1")) { score += 3 }
            if (question.contains("风险") || question.lowercased().contains("risk") || question.lowercased().contains("tracker")) && msg.hasBlockedTrackers { score += 3 }
            return (idx + 1, score, msg)
        }.sorted { $0.score != $1.score ? $0.score > $1.score : $0.index < $1.index }

        let chosen = Array((scored.filter { $0.score > 0 }.prefix(3)).isEmpty ? scored.prefix(3) : scored.filter { $0.score > 0 }.prefix(3))
        let bullets = chosen.map { item -> String in
            let excerpt = String(item.msg.sanitizedPreviewText.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines).prefix(110))
            return isZh
                ? "• [#\(item.index)] \(shortSenderName(item.msg.from))（\(shortDateLabel(item.msg))）—《\(item.msg.subject)》：\(excerpt)"
                : "• [#\(item.index)] \(shortSenderName(item.msg.from)) (\(shortDateLabel(item.msg))) — \"\(item.msg.subject)\": \(excerpt)"
        }
        let answer = ([isZh ? "基于当前本地档案检索，相关邮件如下：" : "Based on the local archive digest, here are the relevant records:"] + bullets).joined(separator: "\n")
        return (answer, chosen.map(\.index), verifyArchiveFactGuard(sourceText: digest.combinedSourceText, generatedText: answer))
    }

    // MARK: - Bilingual Markdown Dossier Compiler

    public static func compileMarkdownDossier(
        archiveName: String,
        dossier: LocalArchiveHistorianDossier?,
        qaTurns: [LocalArchiveQaTurn],
        messages: [LocalArchiveMessage],
        localeCode: String
    ) -> String {
        let l = { (key: String) in LocalArchiveAiL10n.string(key, localeCode: localeCode) }
        var lines: [String] = [
            "# \(l("local_archive_ai.md.dossier_title"))", "",
            "- **\(l("local_archive_ai.md.archive"))**: `\(LocalArchiveParser.sanitizeFilename(archiveName))`",
        ]
        if let dossier {
            lines.append("- **\(l("local_archive_ai.md.scope"))**: \(dossier.messageCountAnalyzed) / \(dossier.totalMessagesInScope)")
            lines.append("- **\(l("local_archive_ai.md.language"))**: \(dossier.targetLanguage.nativeName)")
            lines.append(contentsOf: ["", "## \(l("local_archive_ai.historian.overview_heading"))", "", dossier.executiveOverview])
            if !dossier.milestones.isEmpty {
                lines.append(contentsOf: ["", "## \(l("local_archive_ai.historian.timeline_heading"))", ""])
                for ms in dossier.milestones {
                    let cites = ms.citedMessageIndices.map { "[#\($0)]" }.joined(separator: " ")
                    let datePart = ms.dateLabel.isEmpty ? "" : "[\(ms.dateLabel)] "
                    lines.append("- **\(datePart)\(ms.title)** \(cites): \(ms.detail)")
                }
            }
            if !dossier.keyFacts.isEmpty {
                lines.append(contentsOf: ["", "## \(l("local_archive_ai.historian.facts_heading"))", ""])
                for f in dossier.keyFacts {
                    lines.append("- **[\(l(f.kind.l10nKey))] \(f.label)**: `\(f.value)` — \(f.context) \(f.citedMessageIndices.map { "[#\($0)]" }.joined(separator: " "))")
                }
            }
        } else {
            lines.append("- **\(l("local_archive_ai.md.scope"))**: \(messages.count)")
        }
        if !qaTurns.isEmpty {
            lines.append(contentsOf: ["", "## \(l("local_archive_ai.md.qa_heading"))", ""])
            for turn in qaTurns {
                let speaker = turn.role == .user ? l("local_archive_ai.qa.role_user") : l("local_archive_ai.qa.role_assistant")
                let cites = turn.citedMessageIndices.isEmpty ? "" : " (" + turn.citedMessageIndices.map { "[#\($0)]" }.joined(separator: " ") + ")"
                lines.append(contentsOf: ["### \(speaker)\(cites)", "", turn.text, ""])
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Offline --demo Fixtures

    public static func demoMessageTranslation(
        message: LocalArchiveMessage,
        targetLanguage: TranslationTargetLanguage,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> LocalArchiveMessageAiTranslation {
        let split = splitParagraphs(from: message)
        let pairs = split.paragraphs.enumerated().map { idx, orig in
            LocalArchiveBilingualParagraph(index: idx, sourceText: orig, translatedText: demoTranslatedParagraph(orig, targetLanguage: targetLanguage))
        }
        return buildMessageTranslationResult(
            message: message, targetLanguage: targetLanguage,
            translatedSubject: demoTranslatedSubject(for: message, targetLanguage: targetLanguage),
            paragraphs: pairs, glossaryTermCount: glossaryEntries.filter(\.isEnabled).count,
            wasTruncated: split.wasTruncated, isHeuristicFallback: false
        )
    }

    public static func demoHistorianDossier(
        archiveName: String,
        messages: [LocalArchiveMessage],
        targetLanguage: TranslationTargetLanguage
    ) -> LocalArchiveHistorianDossier {
        let scoped = Array(messages.prefix(defaultMaxHistorianMessages))
        let digest = buildArchiveDigest(archiveName: archiveName, messages: scoped)
        let idx = demoIndices(in: scoped)
        let isZh = targetLanguage == .zhHans

        let overview: String = switch targetLanguage {
        case .zhHans:
            "本归档《\(archiveName)》记录了 2025 年 12 月 14 日至 18 日期间的 5 项跨部门合规、财务与运维关键往来：财务收到供应商 12 月账单 #INV-88421（金额 $1,240.00），数据中心完成 12 ms 零丢包电源切换演练并安排 Q1 发电机巡检，安全团队完成 v2.8 离线快照校验与零信任密钥轮换，法务最终签发 2026 年 Q4 合规对账单（APAC 区域 18450.00，全签章离线核验通过）。"
        case .ja:
            "アーカイブ「\(archiveName)」には2025年12月14日〜18日の5件の重要記録が含まれています：請求書 #INV-88421（$1,240.00）、データセンター12 ms電源切替訓練、v2.8チェックサム検証、ゼロトラスト鍵ローテーション、および法務Q4照合（18450.00）の署名確認が完了しています。"
        default:
            "Archive \"\(archiveName)\" captures five cross-functional records from Dec 14–18, 2025: vendor invoice #INV-88421 ($1,240.00), datacenter drill #409 (12 ms UPS failover, Q1 generator inspection pending), v2.8 release checksum audit, zero-trust key rotation, and final Q4 APAC legal reconciliation (18450.00, all signatures verified offline)."
        }

        let milestones: [LocalArchiveTimelineMilestone] = [
            .init(id: "demo-ms-1", dateLabel: "14 Dec 2025", title: isZh ? "供应商 12 月账单 #INV-88421" : "December Vendor Invoice #INV-88421", detail: isZh ? "Cloud Vendor Billing 开具账单 #INV-88421，总额 $1,240.00（已离线拦截 1 个追踪像素）。" : "Cloud Vendor Billing issued invoice #INV-88421 totaling $1,240.00 (1 tracking pixel blocked).", citedMessageIndices: [idx.billing]),
            .init(id: "demo-ms-2", dateLabel: "15 Dec 2025", title: isZh ? "事件复盘 #409：电源故障切换演练" : "Incident Postmortem #409 — Power Failover Drill", detail: isZh ? "主 UPS 切换耗时 12 ms 且零丢包；遗留待办：在 Q1 轮换发电机燃油巡检排期。" : "Primary UPS transfer completed in 12 ms with zero packet loss; Q1 generator fuel inspection scheduled.", citedMessageIndices: [idx.ops]),
            .init(id: "demo-ms-3", dateLabel: "16 Dec 2025", title: isZh ? "Release v2.8 校验和与审计日志" : "Release v2.8 Checksums & Audit Log", detail: isZh ? "离线快照与全部校验和匹配，附带 audit-2026Q4.json。" : "Automated offline snapshot verified all checksums with audit-2026Q4.json attached.", citedMessageIndices: [idx.backup]),
            .init(id: "demo-ms-4", dateLabel: "17 Dec 2025", title: isZh ? "云安全与零信任密钥轮换通报" : "Cloud Security & Zero-Trust Key Rotation", detail: isZh ? "全区域完成零信任密钥轮换；归档浏览器自动拦截 3 处远程追踪脚本与像素。" : "Zero-trust key rotation completed across all regions; 3 remote trackers blocked offline.", citedMessageIndices: [idx.telemetry]),
            .init(id: "demo-ms-5", dateLabel: "18 Dec 2025", title: isZh ? "2026 年 Q4 法务合规与 APAC 对账归档" : "2026 Q4 Legal Compliance & Reconciliation", detail: isZh ? "Legal Compliance 确认全部签名离线校验通过，附件 对账单_2026Q4.csv 载明 APAC 金额 18450.00。" : "Legal Compliance verified all offline signatures with 对账单_2026Q4.csv (APAC, 18450.00).", citedMessageIndices: [idx.legal]),
        ]

        let facts: [LocalArchiveKeyFactItem] = [
            .init(id: "demo-f-1", kind: .amount, label: isZh ? "12 月账单总额" : "December Invoice Total", value: "$1,240.00", context: isZh ? "单据编号 #INV-88421（Cloud Vendor Billing）" : "Invoice #INV-88421 from Cloud Vendor Billing", citedMessageIndices: [idx.billing]),
            .init(id: "demo-f-2", kind: .reference, label: isZh ? "Q4 对账单附件与金额" : "Q4 Reconciliation Attachment", value: "18450.00", context: isZh ? "对账单_2026Q4.csv · Q4-2026 APAC 已核验" : "对账单_2026Q4.csv · Q4-2026 APAC verified", citedMessageIndices: [idx.legal]),
            .init(id: "demo-f-3", kind: .decision, label: isZh ? "Q1 未完结运维行动项" : "Unresolved Q1 Action Item", value: isZh ? "Q1 发电机燃油巡检" : "Q1 Generator Fuel Inspection", context: isZh ? "演练 #409（12 ms 零丢包）后待排期执行" : "Follow-up from Incident #409 (12 ms UPS drill)", citedMessageIndices: [idx.ops]),
            .init(id: "demo-f-4", kind: .risk, label: isZh ? "离线拦截远程追踪" : "Blocked Remote Trackers", value: "4", context: isZh ? "SaaS Telemetry 拦截 3 项，Billing 拦截 1 项" : "3 blocked in Telemetry Digest, 1 in Billing statement", citedMessageIndices: [idx.telemetry, idx.billing]),
        ]

        let generated = ([overview] + milestones.map { "\($0.dateLabel) \($0.title) \($0.detail)" } + facts.map { "\($0.value) \($0.context)" }).joined(separator: "\n")
        return LocalArchiveHistorianDossier(
            archiveName: archiveName, targetLanguage: targetLanguage,
            messageCountAnalyzed: scoped.count, totalMessagesInScope: messages.count,
            executiveOverview: overview, milestones: milestones, keyFacts: facts,
            factGuard: verifyArchiveFactGuard(sourceText: digest.combinedSourceText, generatedText: generated),
            isHeuristicFallback: false
        )
    }

    public static func demoQaAnswer(question: String, messages: [LocalArchiveMessage], targetLanguage: TranslationTargetLanguage) -> LocalArchiveQaTurn {
        let scoped = Array(messages.prefix(defaultMaxHistorianMessages))
        let digest = buildArchiveDigest(archiveName: archiveNamePlaceholder, messages: scoped)
        let idx = demoIndices(in: scoped)
        let q = question.lowercased(), isZh = targetLanguage == .zhHans
        let answer: String, cited: [Int]

        if q.contains("commitment") || q.contains("unresolved") || q.contains("todo") || q.contains("待办") || q.contains("承诺") || q.contains("q1") {
            cited = [idx.ops, idx.legal]
            answer = isZh
                ? "本归档中尚未完结的行动项与待跟进事项如下：\n• [#\(idx.ops)] 数据中心运维（15 Dec 2025）：UPS 切换演练 #409 虽已完成（12 ms 零丢包），但仍需在 Q1 轮换并落实发电机燃油巡检排期。\n• [#\(idx.legal)] 法务合规（18 Dec 2025）：已交付 2026 年 Q4 对账单附件（对账单_2026Q4.csv），待财务与审计方复核归档。"
                : "Unresolved commitments and follow-ups in this archive:\n• [#\(idx.ops)] Datacenter Ops (15 Dec 2025): Following Incident #409 (12 ms UPS transfer), rotating the generator fuel inspection schedule in Q1 remains pending.\n• [#\(idx.legal)] Legal Compliance (18 Dec 2025): Delivered Q4 reconciliation statement (对账单_2026Q4.csv) for Finance Ops & Audit review."
        } else if q.contains("sender") || q.contains("role") || q.contains("risk") || q.contains("发件人") || q.contains("角色") || q.contains("风险") || q.contains("tracker") {
            cited = [idx.legal, idx.telemetry, idx.backup, idx.ops, idx.billing]
            answer = isZh
                ? "档案共涵盖 5 位发件人及其角色/安全信号：\n1. [#\(idx.legal)] Legal Compliance (`legal@acme-global.example`) — 法务合规与 Q4 对账签章确认（无追踪器）。\n2. [#\(idx.telemetry)] Cloud Telemetry Digest (`newsletter@saas-telemetry.example`) — 零信任密钥轮换通报（已拦截 3 项远程追踪图与脚本）。\n3. [#\(idx.backup)] Repository Backup (`noreply@github-backup.example`) — Release v2.8 校验和与审计快照（无追踪器）。\n4. [#\(idx.ops)] Datacenter Ops (`ops@datacenter.example`) — 机房演练 #409 复盘（无追踪器）。\n5. [#\(idx.billing)] Cloud Vendor Billing (`vendor@billing.example`) — 12 月账单 #INV-88421，总额 $1,240.00（已拦截 1 个追踪像素）。"
                : "Five senders appear across the archive:\n1. [#\(idx.legal)] Legal Compliance (`legal@acme-global.example`) — Q4 compliance & signature verification (clean).\n2. [#\(idx.telemetry)] Cloud Telemetry Digest (`newsletter@saas-telemetry.example`) — Zero-trust key rotation brief (3 remote trackers/scripts blocked).\n3. [#\(idx.backup)] Repository Backup (`noreply@github-backup.example`) — Release v2.8 checksums & audit log (clean).\n4. [#\(idx.ops)] Datacenter Ops (`ops@datacenter.example`) — Incident #409 UPS drill report (clean).\n5. [#\(idx.billing)] Cloud Vendor Billing (`vendor@billing.example`) — Invoice #INV-88421 for $1,240.00 (1 pixel tracker blocked)."
        } else {
            cited = [idx.billing, idx.legal, idx.backup, idx.ops]
            answer = isZh
                ? "跨档案核心决策与金额汇总如下：\n• [#\(idx.billing)] 供应商账单 #INV-88421（14 Dec 2025）：确认 12 月应付金额为 $1,240.00。\n• [#\(idx.legal)] Q4 法务与财务对账（18 Dec 2025）：所有签章已离线核验，附件载明 APAC 区域金额 18450.00（Q4-2026）。\n• [#\(idx.backup)] Release v2.8 备份（16 Dec 2025）：离线快照校验和全部一致。\n• [#\(idx.ops)] 演练 #409（15 Dec 2025）：UPS 切换 12 ms 零丢包，确认 Q1 安排发电机燃油巡检。"
                : "Summary of key decisions and financial figures across the archive:\n• [#\(idx.billing)] Invoice #INV-88421 (14 Dec 2025): December billing total is $1,240.00.\n• [#\(idx.legal)] Q4 Legal Reconciliation (18 Dec 2025): All signatures verified offline; attached CSV records APAC amount 18450.00 (Q4-2026).\n• [#\(idx.backup)] Release v2.8 Backup (16 Dec 2025): All automated offline snapshot checksums matched.\n• [#\(idx.ops)] Incident #409 (15 Dec 2025): Primary UPS transferred in 12 ms with zero packet loss; Q1 generator fuel inspection scheduled."
        }
        return LocalArchiveQaTurn(role: .assistant, text: answer, citedMessageIndices: cited, factGuard: verifyArchiveFactGuard(sourceText: digest.combinedSourceText, generatedText: answer))
    }

    // MARK: - Private Helpers

    private static func demoIndices(in scoped: [LocalArchiveMessage]) -> (legal: Int, telemetry: Int, backup: Int, ops: Int, billing: Int) {
        let count = max(1, scoped.count)
        return (
            legal: findDemoIndex(in: scoped, matching: "legal@acme-global") ?? 1,
            telemetry: findDemoIndex(in: scoped, matching: "saas-telemetry") ?? min(2, count),
            backup: findDemoIndex(in: scoped, matching: "github-backup") ?? min(3, count),
            ops: findDemoIndex(in: scoped, matching: "datacenter") ?? min(4, count),
            billing: findDemoIndex(in: scoped, matching: "billing.example") ?? min(5, count)
        )
    }

    private static func extractMessageKeyFacts(message: LocalArchiveMessage, citedIndex: Int?, targetLanguage: TranslationTargetLanguage) -> [LocalArchiveKeyFactItem] {
        let isZh = targetLanguage == .zhHans
        let cites = citedIndex.map { [$0] } ?? []
        var items: [LocalArchiveKeyFactItem] = []
        if let amount = firstMatch(in: message.sanitizedPreviewText, pattern: #"(?i)(?:USD|EUR|GBP|JPY|CNY|RMB|\$|€|£|¥)\s?[0-9][0-9,]*(?:\.[0-9]{1,2})?"#) {
            items.append(.init(id: "kf-amt-\(message.id)", kind: .amount, label: isZh ? "金额" : "Amount", value: amount, context: shortSenderName(message.from), citedMessageIndices: cites))
        }
        if let ref = firstMatch(in: "\(message.subject) \(message.sanitizedPreviewText)", pattern: #"#[A-Za-z0-9_-]{3,24}"#) {
            items.append(.init(id: "kf-ref-\(message.id)", kind: .reference, label: isZh ? "编号" : "Reference", value: ref, context: message.subject, citedMessageIndices: cites))
        }
        if !message.attachments.isEmpty {
            items.append(.init(id: "kf-att-\(message.id)", kind: .owner, label: isZh ? "附件" : "Attachment", value: message.attachments.map(\.safeFilename).joined(separator: ", "), context: "\(message.attachments.count) file(s)", citedMessageIndices: cites))
        }
        return items
    }

    private static func buildMessageBriefBullets(
        message: LocalArchiveMessage,
        translatedSubject: String,
        paragraphs: [LocalArchiveBilingualParagraph],
        facts: [LocalArchiveKeyFactItem],
        targetLanguage: TranslationTargetLanguage
    ) -> [String] {
        let isZh = targetLanguage == .zhHans
        let lead = (paragraphs.first?.translatedText ?? message.sanitizedPreviewText).replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        var bullets = [isZh ? "\(shortSenderName(message.from))：\(lead.isEmpty ? translatedSubject : String(lead.prefix(110)))" : "\(shortSenderName(message.from)): \(lead.isEmpty ? translatedSubject : String(lead.prefix(110)))"]
        if let f = facts.first { bullets.append(isZh ? "关键条目（\(f.label)）：\(f.value)" : "Key item (\(f.label)): \(f.value)") }
        if message.hasBlockedTrackers {
            bullets.append(isZh ? "隐私拦截：已阻断 \(message.totalBlockedTrackerCount) 个远程追踪器。" : "Privacy shield: blocked \(message.totalBlockedTrackerCount) remote tracker(s).")
        }
        return Array(bullets.prefix(3))
    }

    private static func demoTranslatedSubject(for message: LocalArchiveMessage, targetLanguage: TranslationTargetLanguage) -> String {
        let subj = message.subject
        switch targetLanguage {
        case .zhHans:
            if subj.contains("Cloud Security") { return "每周云安全与遥测简报" }
            if subj.contains("Release v2.8") { return "v2.8 版本校验和与审计日志" }
            if subj.contains("409") { return "事件复盘 #409 — 电源故障切换演练" }
            if subj.contains("INV-88421") { return "12 月账单明细 #INV-88421" }
            return subj
        case .ja:
            if subj.contains("法务合规") { return "2026年Q4 法務コンプライアンス・照合アーカイブ" }
            if subj.contains("Cloud Security") { return "週間クラウドセキュリティ＆テレメトリダイジェスト" }
            if subj.contains("Release v2.8") { return "リリース v2.8 チェックサム＆監査ログ" }
            if subj.contains("409") { return "障害事後検証 #409 — 電源フェイルオーバー訓練" }
            if subj.contains("INV-88421") { return "12月請求明細書 #INV-88421" }
            return subj
        case .en: return subj.contains("法务合规") ? "2026 Q4 Legal Compliance & Reconciliation Archive" : subj
        default: return "[\(targetLanguage.nativeName)] \(subj)"
        }
    }

    private static func demoTranslatedParagraph(_ original: String, targetLanguage: TranslationTargetLanguage) -> String {
        switch targetLanguage {
        case .zhHans:
            if original.contains("您好，请查收") || original.contains("legal archive desk") { return original }
            if original.contains("Zero-trust key rotation") { return "云安全简报：全区域已完成零信任密钥轮换。" }
            if original.contains("Automated offline snapshot") { return "自动离线快照已完成。所有校验和均已匹配。" }
            if original.contains("Primary UPS transfer") { return "摘要：主 UPS 电源切换在 12 ms 内完成，零丢包。行动项：在 Q1 轮换发电机燃油巡检排期。" }
            if original.contains("INV-88421") { return "账单 #INV-88421 总额：$1,240.00。" }
            return "【译文】\(original)"
        case .en:
            if original.contains("您好，请查收") { return "Hello, please find attached this quarter's archived reconciliation statement." }
            if original.contains("legal archive desk") { return "From the legal archive desk: all signatures have been verified offline." }
            return original
        case .ja:
            if original.contains("您好，请查收") { return "今四半期のアーカイブ照合明細書をお送りいたします。" }
            if original.contains("Zero-trust key rotation") { return "全リージョンでゼロトラスト鍵ローテーションが完了しました。" }
            if original.contains("Primary UPS transfer") { return "概要：プライマリUPS切替は12 msで完了しパケット損失ゼロ。対応：Q1に発電機燃料点検を実施。" }
            if original.contains("INV-88421") { return "請求書 #INV-88421 合計：$1,240.00。" }
            return "【日本語訳】\(original)"
        default: return "[\(targetLanguage.nativeName)] \(original)"
        }
    }

    private static func findDemoIndex(in messages: [LocalArchiveMessage], matching token: String) -> Int? {
        messages.firstIndex {
            $0.from.localizedCaseInsensitiveContains(token) || $0.messageId.localizedCaseInsensitiveContains(token) || $0.subject.localizedCaseInsensitiveContains(token)
        }.map { $0 + 1 }
    }

    private static func shortSenderName(_ raw: String) -> String {
        if let lt = raw.firstIndex(of: "<") {
            let name = raw[..<lt].trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
            if !name.isEmpty { return name }
        }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func shortDateLabel(_ msg: LocalArchiveMessage) -> String {
        if let ts = msg.dateTs {
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = "d MMM yyyy"
            return df.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
        }
        return String(msg.dateRaw.prefix(16))
    }

    private static func dedupeFacts(_ facts: [LocalArchiveKeyFactItem], limit: Int) -> [LocalArchiveKeyFactItem] {
        var seen: Set<String> = [], out: [LocalArchiveKeyFactItem] = []
        for f in facts where seen.insert("\(f.kind.rawValue)::\(f.value.lowercased())").inserted {
            out.append(f)
            if out.count >= limit { break }
        }
        return out
    }

    private static func sanitizeIndices(_ raw: [Int], maxIndex: Int) -> [Int] {
        maxIndex > 0 ? mergeOrderedUnique(raw.filter { $0 >= 1 && $0 <= maxIndex }) : []
    }

    private static func mergeOrderedUnique(_ values: [Int]) -> [Int] {
        var out: [Int] = []
        for v in values where !out.contains(v) { out.append(v) }
        return out
    }

    private static func parseIntArray(_ value: Any?) -> [Int] {
        if let ints = value as? [Int] { return ints }
        if let nums = value as? [NSNumber] { return nums.map(\.intValue) }
        if let strs = value as? [String] { return strs.compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) } }
        return []
    }

    private static func stripGlossaryEcho(_ raw: String) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let endRange = text.range(of: "[END GLOSSARY]", options: [.caseInsensitive]) {
            return String(text[endRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }

    private static func extractFirstJsonObject(from text: String) -> String? {
        var depth = 0, inString = false, escaped = false
        var startIdx: String.Index?
        for idx in text.indices {
            let ch = text[idx]
            if inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "\"" { inString = false }
                continue
            }
            if ch == "\"" { inString = true }
            else if ch == "{" { if depth == 0 { startIdx = idx }; depth += 1 }
            else if ch == "}" { depth -= 1; if depth == 0, let s = startIdx { return String(text[s...idx]) } }
        }
        return nil
    }

    private static func firstNonEmpty(_ values: String?...) -> String? {
        for v in values { if let t = v?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return t } }
        return nil
    }

    private static func firstMatch(in text: String, pattern: String) -> String? { allMatches(in: text, pattern: pattern).first }

    private static func allMatches(in text: String, pattern: String) -> [String] {
        guard !text.isEmpty, let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }

    private static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { hash ^= UInt64(byte); hash = hash &* 0x00000100000001b3 }
        return hash
    }
}
