import Foundation
import PlumeModels

/// Pure local engine that compiles an email thread into a print-ready light-paper HTML5
/// archival dossier with optional PII redaction, participant roster, and attachment manifest.
public enum ThreadCaseFileEngine: Sendable {
    public static let maxHydrationCount: Int = 40

    private static let publicEmailDomains: Set<String> = [
        "gmail.com", "googlemail.com", "outlook.com", "hotmail.com", "live.com",
        "icloud.com", "me.com", "mac.com", "yahoo.com", "qq.com", "163.com",
        "126.com", "foxmail.com", "proton.me", "protonmail.com", "aol.com",
    ]

    // MARK: - Participants & Sanitization

    /// Aggregates thread senders into a deterministic participant roster sorted by
    /// message count descending, then domain and name ascending.
    public static func buildParticipants(
        from messages: [MessageSummary],
        internalDomains: Set<String> = []
    ) -> [ThreadCaseFileParticipant] {
        guard !messages.isEmpty else { return [] }
        let ordered = ThreadTimelineHelper.orderedChronologically(messages)

        struct Bucket {
            var email: String
            var displayName: String
            var domain: String
            var count: Int
            var firstOrder: Int
        }

        var buckets: [String: Bucket] = [:]
        var domainCounts: [String: Int] = [:]
        var domainFirstSeen: [String: Int] = [:]

        for (idx, msg) in ordered.enumerated() {
            let normalized = SenderPreference.normalizedAddress(msg.from.address)
            let fallbackEmail = msg.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let email = normalized.isEmpty ? fallbackEmail : normalized
            guard !email.isEmpty else { continue }

            let domain = extractDomain(from: email)
            let candidateName = resolvedDisplayName(for: msg.from, fallbackEmail: email)

            if var existing = buckets[email] {
                existing.count += 1
                if existing.displayName == existing.email, candidateName != email {
                    existing.displayName = candidateName
                }
                buckets[email] = existing
            } else {
                buckets[email] = Bucket(email: email, displayName: candidateName, domain: domain, count: 1, firstOrder: idx)
            }

            if !domain.isEmpty {
                domainCounts[domain, default: 0] += 1
                if domainFirstSeen[domain] == nil { domainFirstSeen[domain] = idx }
            }
        }

        let resolvedInternal = resolveInternalDomains(
            explicit: internalDomains,
            domainCounts: domainCounts,
            domainFirstSeen: domainFirstSeen
        )

        return buckets.values
            .map { bucket in
                let isExt = bucket.domain.isEmpty ? false : !resolvedInternal.contains(bucket.domain)
                return ThreadCaseFileParticipant(
                    displayName: bucket.displayName,
                    email: bucket.email,
                    domain: bucket.domain,
                    messageCount: bucket.count,
                    isExternal: isExt
                )
            }
            .sorted { lhs, rhs in
                if lhs.messageCount != rhs.messageCount { return lhs.messageCount > rhs.messageCount }
                if lhs.domain != rhs.domain { return lhs.domain < rhs.domain }
                if lhs.displayName.caseInsensitiveCompare(rhs.displayName) != .orderedSame {
                    return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
                }
                return lhs.email < rhs.email
            }
    }

    /// Produces a cross-platform safe `.pdf` filename from an arbitrary case title.
    public static func sanitizeFilename(title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "case-file.pdf" }
        let sanitized = MessageExportHelper.sanitizeFilename(subject: trimmed, extension: "pdf", maxStemLength: 116)
        if sanitized == "message.pdf" && !trimmed.lowercased().contains("message") {
            return "case-file.pdf"
        }
        return sanitized
    }

    /// Escapes HTML special characters (`& < > " '`) to prevent XSS injection.
    public static func escapeHTML(_ value: String) -> String {
        MessageExportHelper.htmlEscape(value)
    }

    // MARK: - Document Compilation

    /// Compiles selected messages and hydrated details into a complete archival dossier
    /// with self-contained light-paper HTML5 output.
    public static func buildDocument(
        messages: [MessageSummary],
        detailsById: [String: MessageDetail] = [:],
        options: ThreadCaseFileOptions = ThreadCaseFileOptions(),
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        localeCode: String = "en"
    ) -> ThreadCaseFileDocument {
        let ordered = ThreadTimelineHelper.orderedChronologically(messages)
        let participants = buildParticipants(from: ordered)

        let customTitle = options.caseTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstSubject = ordered.map { $0.subject.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
        let fallbackTitle = ThreadCaseFileL10n.string("case_file.doc.untitled", localeCode: localeCode)
        let title = customTitle.isEmpty ? (firstSubject ?? fallbackTitle) : customTitle
        let dateRangeText = formatDateRange(messages: ordered)

        var entries: [ThreadCaseFileEntry] = []
        var attachmentManifest: [ThreadCaseFileAttachmentRow] = []
        var totalRedactionCount = 0
        entries.reserveCapacity(ordered.count)

        for (offset, msg) in ordered.enumerated() {
            let entryIndex = offset + 1
            let detail = detailsById[msg.id]
            let rawSubject = msg.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let baseSubject = rawSubject.isEmpty ? fallbackTitle : rawSubject
            let baseBody = resolveBodyText(summary: msg, detail: detail)

            let finalSubject: String
            let finalBody: String
            let redactionCount: Int

            if options.redactPII {
                let subjFindings = MessageRedactionEngine.scanText(baseSubject, target: .subject)
                let bodyFindings = MessageRedactionEngine.scanText(baseBody, target: .body)
                finalSubject = MessageRedactionEngine.applyRedaction(to: baseSubject, findings: subjFindings, style: .labeledTag)
                finalBody = MessageRedactionEngine.applyRedaction(to: baseBody, findings: bodyFindings, style: .labeledTag)
                redactionCount = subjFindings.count + bodyFindings.count
            } else {
                finalSubject = baseSubject
                finalBody = baseBody
                redactionCount = 0
            }

            totalRedactionCount += redactionCount
            let attachments = detail?.attachments ?? []
            for att in attachments {
                attachmentManifest.append(
                    ThreadCaseFileAttachmentRow(messageIndex: entryIndex, filename: att.filename, contentType: att.contentType, sizeBytes: att.sizeBytes)
                )
            }

            entries.append(
                ThreadCaseFileEntry(
                    id: msg.id, index: entryIndex, subject: finalSubject,
                    from: msg.from, to: msg.to, cc: detail?.cc ?? [],
                    dateTs: msg.dateTs, messageIdHeader: detail?.summary.messageIdHeader ?? msg.messageIdHeader,
                    bodyText: finalBody, attachments: attachments, redactionCount: redactionCount
                )
            )
        }

        let html = renderHTML(
            title: title, options: options, generatedAtTs: nowTs, dateRangeText: dateRangeText,
            participants: participants, entries: entries, attachmentManifest: attachmentManifest,
            totalRedactionCount: totalRedactionCount, localeCode: localeCode
        )

        return ThreadCaseFileDocument(
            title: title, preset: options.preset, generatedAtTs: nowTs, dateRangeText: dateRangeText,
            participants: participants, entries: entries, attachmentManifest: attachmentManifest,
            totalRedactionCount: totalRedactionCount, html: html
        )
    }

    /// Renders a concise Markdown executive summary for clipboard sharing.
    public static func renderMarkdownSummary(document: ThreadCaseFileDocument, localeCode: String = "en") -> String {
        var lines: [String] = [
            "# \(document.title)", "",
            "- **\(l("case_file.doc.date_range", localeCode)):** \(document.dateRangeText)",
            "- **\(l("case_file.messages.section", localeCode)):** \(document.entries.count)",
            "- **\(l("case_file.doc.participants_title", localeCode)):** \(document.participants.count)",
            "- **\(l("case_file.doc.attachments_title", localeCode)):** \(document.attachmentManifest.count)",
        ]
        if document.totalRedactionCount > 0 {
            lines.append("- **\(l("case_file.options.redact_pii", localeCode)):** \(document.totalRedactionCount)")
        }
        lines.append(contentsOf: ["", "## \(l("case_file.doc.messages_title", localeCode))", ""])
        for entry in document.entries {
            let sender = formatDisplayAddress(entry.from)
            let ts = formatTimestamp(entry.dateTs)
            lines.append("### [\(String(format: "%02d", entry.index))] \(entry.subject)")
            lines.append("_\(sender) · \(ts)_")
            lines.append("")
            let excerpt = entry.bodyText.split(separator: "\n", omittingEmptySubsequences: true).prefix(4).joined(separator: "\n")
            lines.append(excerpt.isEmpty ? l("case_file.doc.no_body", localeCode) : excerpt)
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Demo Data

    /// Provides a realistic multi-party thread with attachments and PII for `--demo` mode.
    public static func demoSampleThread(
        localeCode: String = "en",
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> (messages: [MessageSummary], detailsById: [String: MessageDetail]) {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let t1 = nowTs - 86_400 * 3
        let t2 = nowTs - 86_400 * 2 + 5_400
        let t3 = nowTs - 86_400 + 3_600
        let t4 = nowTs - 7_200

        let alice = EmailAddress(name: isZh ? "林嘉怡 (法务部)" : "Alice Lin (Legal)", address: "alice@acme.io")
        let bob = EmailAddress(name: isZh ? "陈博远 (供应商法务)" : "Bob Chen (Vendor Counsel)", address: "bob@northstar-vendor.com")
        let carol = EmailAddress(name: isZh ? "王晨 (财务审核)" : "Carol Wang (Finance)", address: "carol@acme.io")
        let baseSubj = isZh ? "年度云服务主协议 (MSA-2027-04) 补充条款与报销归档" : "Annual Cloud MSA (MSA-2027-04) Amendment & Invoice Dossier"
        let reSubj = isZh ? "回复：\(baseSubj)" : "Re: \(baseSubj)"

        func msg(_ id: String, uid: UInt32, subject: String, from: EmailAddress, to: [EmailAddress], ts: Int64, snippet: String, hasAtt: Bool, vip: Bool = false) -> MessageSummary {
            MessageSummary(
                id: id, accountId: "demo-work", folderPath: "INBOX", uid: uid,
                messageIdHeader: "<\(id)@acme.io>", threadId: "demo-case-thread",
                subject: subject, from: from, to: to, dateTs: ts, snippet: snippet,
                isRead: true, isStarred: uid == 901, isDraft: false,
                hasAttachments: hasAtt, needsReply: false, isVip: vip
            )
        }

        let m1 = msg("demo-case-1", uid: 901, subject: baseSubj, from: alice, to: [bob, carol], ts: t1, snippet: isZh ? "附上初稿协议与服务等级上限条款，请审阅。" : "Attached initial redline with SLA liability cap for review.", hasAtt: true, vip: true)
        let m2 = msg("demo-case-2", uid: 902, subject: reSubj, from: bob, to: [alice], ts: t2, snippet: isZh ? "同意第 4.2 条赔偿上限调整为 ¥120,000，附上盖章修订版。" : "Agreed on Section 4.2 cap at $48,500; counter-signed redline attached.", hasAtt: true)
        let m3 = msg("demo-case-3", uid: 903, subject: reSubj, from: carol, to: [alice, bob], ts: t3, snippet: isZh ? "财务已核对发票号 INV-2027-8841，请确认紧急联系人信息。" : "Finance verified invoice INV-2027-8841; confirming billing contact.", hasAtt: true)
        let m4 = msg("demo-case-4", uid: 904, subject: reSubj, from: alice, to: [carol, bob], ts: t4, snippet: isZh ? "全部条款已最终确认并封存归档。" : "All clauses finalized and archived for audit sign-off.", hasAtt: false, vip: true)

        let d1 = MessageDetail(
            summary: m1, cc: [],
            textBody: isZh
                ? "陈律师、王晨：\n\n附上《年度云服务主协议补充条款 v1》，请重点确认第 4.2 条 SLA 违约上限及季度结算账户。\n紧急联络邮箱：ops-escalation@acme.io，值班电话：+86 138 0013 8000。\n\n林嘉怡"
                : "Hi Bob and Carol,\n\nPlease review the attached MSA Amendment v1, focusing on Section 4.2 SLA cap and quarterly billing schedule.\nEscalation contact: ops-escalation@acme.io, hotline: +1 415 555 0199.\n\nBest,\nAlice",
            attachments: [AttachmentMeta(partId: "1.1", filename: "MSA-2027-04_Draft_v1.pdf", contentType: "application/pdf", sizeBytes: 318_420, contentId: nil, isInline: false)]
        )
        let d2 = MessageDetail(
            summary: m2, cc: [carol],
            textBody: isZh
                ? "林律师好：\n\n我方已确认接受第 4.2 条将年度赔偿上限设定为 ¥120,000，并保留 15 个工作日的验收窗口。\n同时请通知测试环境团队轮换临时沙盒凭证（示例令牌 sk-proj-demo1234567890abcdef1234）。\n\n陈博远"
                : "Hi Alice,\n\nWe accept the Section 4.2 annual liability cap of $48,500 with a 15-business-day acceptance window.\nPlease also rotate the staging webhook credential (sample key sk-proj-demo1234567890abcdef1234) prior to cutover.\n\nRegards,\nBob",
            attachments: [AttachmentMeta(partId: "2.1", filename: "MSA-2027-04_Redline_Signed.docx", contentType: "application/vnd.openxmlformats-officedocument.wordprocessingml.document", sizeBytes: 142_880, contentId: nil, isInline: false)]
        )
        let d3 = MessageDetail(
            summary: m3, cc: [],
            textBody: isZh
                ? "财务稽核已通过采购单 PO-2027-091 与增值税发票 INV-2027-8841，总金额 ¥120,000。\n对账联系人：billing-audit@northstar-vendor.com，归档完成后即可放款。"
                : "Finance audit cleared PO-2027-091 and invoice INV-2027-8841 totaling $48,500.\nBilling audit contact: billing-audit@northstar-vendor.com. Ready for final sign-off.",
            attachments: [
                AttachmentMeta(partId: "3.1", filename: "INV-2027-8841_Receipt.pdf", contentType: "application/pdf", sizeBytes: 86_540, contentId: nil, isInline: false),
                AttachmentMeta(partId: "3.2", filename: "Cost_Allocation_Sheet.xlsx", contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", sizeBytes: 39_120, contentId: nil, isInline: false),
            ]
        )
        let d4 = MessageDetail(
            summary: m4, cc: [],
            textBody: isZh
                ? "收到，法务与财务均已签批。本邮件会话将作为完整案卷归档保存。"
                : "Confirmed. Legal and Finance approvals are complete. Archiving this correspondence thread as the final case record.",
            attachments: []
        )

        return ([m1, m2, m3, m4], [m1.id: d1, m2.id: d2, m3.id: d3, m4.id: d4])
    }

    // MARK: - Private Helpers

    private static func resolveInternalDomains(
        explicit: Set<String>,
        domainCounts: [String: Int],
        domainFirstSeen: [String: Int]
    ) -> Set<String> {
        let cleanedExplicit = Set(explicit.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.filter { !$0.isEmpty })
        if !cleanedExplicit.isEmpty { return cleanedExplicit }
        guard !domainCounts.isEmpty else { return [] }
        if domainCounts.count == 1 { return Set(domainCounts.keys) }

        let corporate = domainCounts.keys.filter { !publicEmailDomains.contains($0) }
        let pool = corporate.isEmpty ? Array(domainCounts.keys) : corporate
        let primary = pool.min { lhs, rhs in
            let lc = domainCounts[lhs, default: 0], rc = domainCounts[rhs, default: 0]
            if lc != rc { return lc > rc }
            let lf = domainFirstSeen[lhs, default: Int.max], rf = domainFirstSeen[rhs, default: Int.max]
            if lf != rf { return lf < rf }
            return lhs < rhs
        }
        return primary.map { [$0] } ?? []
    }

    private static func extractDomain(from email: String) -> String {
        guard let atIdx = email.lastIndex(of: "@") else { return "" }
        return String(email[email.index(after: atIdx)...]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func resolvedDisplayName(for addr: EmailAddress, fallbackEmail: String) -> String {
        if let raw = addr.name?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty { return raw }
        return fallbackEmail
    }

    private static func resolveBodyText(summary: MessageSummary, detail: MessageDetail?) -> String {
        if let detail {
            if !detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return detail.textBody.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let rawHtml = nonEmpty(detail.sanitizedHtml) ?? nonEmpty(detail.htmlBody) {
                let stripped = MessageExportHelper.stripHTMLToPlainText(rawHtml)
                if !stripped.isEmpty { return stripped }
            }
        }
        return summary.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return value
    }

    private static func formatTimestamp(_ ts: Int64) -> String {
        PlumeDateFormatterPool.shared.string(
            from: Date(timeIntervalSince1970: TimeInterval(ts)),
            dateFormat: "yyyy-MM-dd HH:mm",
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: TimeZone(secondsFromGMT: 0) ?? .gmt
        ) + " UTC"
    }

    private static func formatDateRange(messages: [MessageSummary]) -> String {
        guard let first = messages.first else { return "—" }
        guard let last = messages.last, last.dateTs != first.dateTs else { return formatTimestamp(first.dateTs) }
        return "\(formatTimestamp(first.dateTs)) — \(formatTimestamp(last.dateTs))"
    }

    private static func formatDisplayAddress(_ addr: EmailAddress) -> String {
        let cleanAddress = addr.address.trimmingCharacters(in: .whitespacesAndNewlines)
        if let rawName = addr.name?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawName.isEmpty, rawName.caseInsensitiveCompare(cleanAddress) != .orderedSame {
            return "\(rawName) <\(cleanAddress)>"
        }
        return cleanAddress
    }

    private static func l(_ key: String, _ localeCode: String) -> String {
        ThreadCaseFileL10n.string(key, localeCode: localeCode)
    }

    // MARK: - Self-Contained Light-Paper HTML5 Rendering

    private static func renderHTML(
        title: String, options: ThreadCaseFileOptions, generatedAtTs: Int64, dateRangeText: String,
        participants: [ThreadCaseFileParticipant], entries: [ThreadCaseFileEntry],
        attachmentManifest: [ThreadCaseFileAttachmentRow], totalRedactionCount: Int, localeCode: String
    ) -> String {
        let htmlLang = localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
        let presetClass = "preset-\(options.preset.rawValue)"
        let escapedTitle = escapeHTML(title)
        let escapedNote = escapeHTML(options.referenceNote.trimmingCharacters(in: .whitespacesAndNewlines))
        let generatedText = escapeHTML(formatTimestamp(generatedAtTs))
        let rangeText = escapeHTML(dateRangeText)
        let presetTitle = escapeHTML(options.preset.localizedTitle(localeCode: localeCode))

        var sections: [String] = []
        if options.includeCover {
            sections.append(renderCoverSection(
                escapedTitle: escapedTitle, escapedNote: escapedNote, presetTitle: presetTitle,
                generatedText: generatedText, rangeText: rangeText, messageCount: entries.count,
                participantCount: participants.count, attachmentCount: attachmentManifest.count,
                totalRedactionCount: totalRedactionCount, redactPII: options.redactPII, localeCode: localeCode
            ))
        } else {
            let countBadge = escapeHTML(ThreadCaseFileL10n.formatted("case_file.kpi.messages", localeCode: localeCode, Int64(entries.count)))
            sections.append("<header class=\"compact-banner\"><div class=\"banner-kicker\">\(presetTitle)</div><h1 class=\"banner-title\">\(escapedTitle)</h1><div class=\"banner-meta\">\(rangeText) · \(countBadge)</div></header>")
        }
        if options.includeTOC && !entries.isEmpty { sections.append(renderTOCSection(entries: entries, localeCode: localeCode)) }
        if options.includeParticipants && !participants.isEmpty { sections.append(renderParticipantsSection(participants: participants, localeCode: localeCode)) }
        if options.includeAttachments { sections.append(renderAttachmentsSection(manifest: attachmentManifest, localeCode: localeCode)) }
        sections.append(renderCorrespondenceSection(entries: entries, includeHeaders: options.includeHeaders, localeCode: localeCode))

        return """
        <!DOCTYPE html>
        <html lang="\(htmlLang)">
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <title>\(escapedTitle)</title>
          <style>\(stylesheetCSS())</style>
        </head>
        <body class="\(presetClass)">
          <main class="dossier-page">
            \(sections.joined(separator: "\n"))
            <footer class="dossier-footer">\(escapeHTML(l("case_file.doc.footer_note", localeCode))) · \(generatedText)</footer>
          </main>
        </body>
        </html>
        """
    }

    private static func renderCoverSection(
        escapedTitle: String, escapedNote: String, presetTitle: String, generatedText: String, rangeText: String,
        messageCount: Int, participantCount: Int, attachmentCount: Int, totalRedactionCount: Int, redactPII: Bool, localeCode: String
    ) -> String {
        let noteRow = escapedNote.isEmpty ? "" : "<tr><th>\(escapeHTML(l("case_file.doc.reference_note", localeCode)))</th><td>\(escapedNote)</td></tr>"
        let redactionPill = redactPII ? "<span class=\"redaction-pill\">\(escapeHTML(ThreadCaseFileL10n.formatted("case_file.doc.redaction_badge", localeCode: localeCode, Int64(totalRedactionCount))))</span>" : ""
        return """
        <section class="cover-page">
          <div class="cover-top-row"><span class="preset-badge">\(presetTitle)</span>\(redactionPill)</div>
          <h1 class="cover-title">\(escapedTitle)</h1>
          <table class="cover-meta-table">
            <tr><th>\(escapeHTML(l("case_file.doc.date_range", localeCode)))</th><td>\(rangeText)</td></tr>
            <tr><th>\(escapeHTML(l("case_file.doc.generated_at", localeCode)))</th><td>\(generatedText)</td></tr>
            \(noteRow)
          </table>
          <div class="kpi-grid">
            <div class="kpi-box"><div class="kpi-num">\(messageCount)</div><div class="kpi-label">\(escapeHTML(l("case_file.messages.section", localeCode)))</div></div>
            <div class="kpi-box"><div class="kpi-num">\(participantCount)</div><div class="kpi-label">\(escapeHTML(l("case_file.doc.participants_title", localeCode)))</div></div>
            <div class="kpi-box"><div class="kpi-num">\(attachmentCount)</div><div class="kpi-label">\(escapeHTML(l("case_file.doc.attachments_title", localeCode)))</div></div>
          </div>
        </section>
        """
    }

    private static func renderTOCSection(entries: [ThreadCaseFileEntry], localeCode: String) -> String {
        let rows = entries.map { entry in
            let idxLabel = String(format: "%02d", entry.index)
            return "<li><a href=\"#msg-\(entry.index)\" class=\"toc-link\"><span class=\"toc-num\">[\(idxLabel)]</span><span class=\"toc-subject\">\(escapeHTML(entry.subject))</span><span class=\"toc-meta\">\(escapeHTML(entry.from.displayLabel)) · \(escapeHTML(formatTimestamp(entry.dateTs)))</span></a></li>"
        }.joined(separator: "\n")
        return "<nav class=\"toc-section section-card\"><h2 class=\"section-heading\">\(escapeHTML(l("case_file.doc.toc_title", localeCode)))</h2><ol class=\"toc-list\">\(rows)</ol></nav>"
    }

    private static func renderParticipantsSection(participants: [ThreadCaseFileParticipant], localeCode: String) -> String {
        let rows = participants.map { p in
            let scopeText = l(p.isExternal ? "case_file.doc.scope_external" : "case_file.doc.scope_internal", localeCode)
            let scopeClass = p.isExternal ? "scope-ext" : "scope-int"
            return "<tr><td>\(escapeHTML(p.displayName))</td><td class=\"mono\">\(escapeHTML(p.email))</td><td class=\"mono\">\(escapeHTML(p.domain))</td><td class=\"num\">\(p.messageCount)</td><td><span class=\"scope-badge \(scopeClass)\">\(escapeHTML(scopeText))</span></td></tr>"
        }.joined(separator: "\n")
        return """
        <section class="participants-section section-card">
          <h2 class="section-heading">\(escapeHTML(l("case_file.doc.participants_title", localeCode)))</h2>
          <table class="data-table">
            <thead><tr><th>\(escapeHTML(l("case_file.doc.col_name", localeCode)))</th><th>\(escapeHTML(l("case_file.doc.col_email", localeCode)))</th><th>\(escapeHTML(l("case_file.doc.col_domain", localeCode)))</th><th class="num">\(escapeHTML(l("case_file.doc.col_count", localeCode)))</th><th>\(escapeHTML(l("case_file.doc.col_scope", localeCode)))</th></tr></thead>
            <tbody>\(rows)</tbody>
          </table>
        </section>
        """
    }

    private static func renderAttachmentsSection(manifest: [ThreadCaseFileAttachmentRow], localeCode: String) -> String {
        let bodyHTML: String
        if manifest.isEmpty {
            bodyHTML = "<p class=\"empty-note\">—</p>"
        } else {
            let rows = manifest.map { row in
                "<tr><td class=\"mono\">#\(String(format: "%02d", row.messageIndex))</td><td>\(escapeHTML(row.filename))</td><td class=\"mono\">\(escapeHTML(row.contentType))</td><td class=\"num\">\(escapeHTML(MessageExportHelper.formatByteSize(row.sizeBytes)))</td></tr>"
            }.joined(separator: "\n")
            bodyHTML = """
            <table class="data-table">
              <thead><tr><th>\(escapeHTML(l("case_file.doc.col_msg_index", localeCode)))</th><th>\(escapeHTML(l("case_file.doc.col_filename", localeCode)))</th><th>\(escapeHTML(l("case_file.doc.col_type", localeCode)))</th><th class="num">\(escapeHTML(l("case_file.doc.col_size", localeCode)))</th></tr></thead>
              <tbody>\(rows)</tbody>
            </table>
            """
        }
        return "<section class=\"attachments-section section-card\"><h2 class=\"section-heading\">\(escapeHTML(l("case_file.doc.attachments_title", localeCode)))</h2>\(bodyHTML)</section>"
    }

    private static func renderCorrespondenceSection(entries: [ThreadCaseFileEntry], includeHeaders: Bool, localeCode: String) -> String {
        let cards = entries.map { entry in
            let idxLabel = String(format: "%02d", entry.index)
            let fromStr = escapeHTML(formatDisplayAddress(entry.from))
            let toStr = escapeHTML(entry.to.map(formatDisplayAddress).joined(separator: ", "))
            let ccStr = escapeHTML(entry.cc.map(formatDisplayAddress).joined(separator: ", "))
            let dateStr = escapeHTML(formatTimestamp(entry.dateTs))

            let headerBlock: String
            if includeHeaders {
                var rows = [
                    "<tr><th>\(escapeHTML(l("case_file.doc.header.from", localeCode)))</th><td>\(fromStr)</td></tr>",
                    "<tr><th>\(escapeHTML(l("case_file.doc.header.date", localeCode)))</th><td class=\"mono\">\(dateStr)</td></tr>",
                ]
                if !toStr.isEmpty { rows.append("<tr><th>\(escapeHTML(l("case_file.doc.header.to", localeCode)))</th><td>\(toStr)</td></tr>") }
                if !ccStr.isEmpty { rows.append("<tr><th>\(escapeHTML(l("case_file.doc.header.cc", localeCode)))</th><td>\(ccStr)</td></tr>") }
                if let msgId = entry.messageIdHeader?.trimmingCharacters(in: .whitespacesAndNewlines), !msgId.isEmpty {
                    rows.append("<tr><th>\(escapeHTML(l("case_file.doc.header.message_id", localeCode)))</th><td class=\"mono\">\(escapeHTML(msgId))</td></tr>")
                }
                headerBlock = "<table class=\"msg-meta-table\">\(rows.joined(separator: "\n"))</table>"
            } else {
                headerBlock = "<div class=\"msg-compact-meta\">\(fromStr) · <span class=\"mono\">\(dateStr)</span></div>"
            }

            let attachmentStrip = entry.attachments.isEmpty ? "" : "<div class=\"msg-attachments\"><strong>\(escapeHTML(l("case_file.doc.msg_attachments", localeCode))):</strong> " + entry.attachments.map { "<span class=\"msg-att-chip\">\(escapeHTML($0.filename)) (\(escapeHTML(MessageExportHelper.formatByteSize($0.sizeBytes))))</span>" }.joined(separator: " ") + "</div>"
            let trimmedBody = entry.bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
            let bodyHTML = trimmedBody.isEmpty ? "<p class=\"empty-note\">\(escapeHTML(l("case_file.doc.no_body", localeCode)))</p>" : "<pre class=\"msg-body\">\(escapeHTML(entry.bodyText))</pre>"

            return """
            <article id="msg-\(entry.index)" class="message-card">
              <header class="message-header">
                <div class="message-title-row"><span class="exhibit-badge">[\(idxLabel)]</span><h3 class="message-subject">\(escapeHTML(entry.subject))</h3></div>
                \(headerBlock)
              </header>
              \(attachmentStrip)
              <div class="message-body-wrap">\(bodyHTML)</div>
            </article>
            """
        }.joined(separator: "\n")
        return "<section class=\"correspondence-section\"><h2 class=\"section-heading\">\(escapeHTML(l("case_file.doc.messages_title", localeCode)))</h2>\(cards)</section>"
    }

    private static func stylesheetCSS() -> String {
        """
        :root { color-scheme: light only; --accent: #1e3a5f; --accent-soft: #eef2f7; --border: #d6d3d1; --surface: #fafaf9; }
        body.preset-briefing { --accent: #2563eb; --accent-soft: #eff6ff; --border: #dbeafe; --surface: #f8fafc; }
        body.preset-reimbursement { --accent: #0f766e; --accent-soft: #f0fdfa; --border: #ccfbf1; --surface: #f8fafc; }
        * { box-sizing: border-box; }
        html, body { margin: 0; padding: 0; background: #ffffff; color: #1c1917; font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Helvetica Neue", sans-serif; font-size: 12.5px; line-height: 1.55; -webkit-font-smoothing: antialiased; }
        .dossier-page { max-width: 760px; margin: 0 auto; padding: 24px 28px; background: #ffffff; }
        .mono { font-family: "SF Mono", ui-monospace, Menlo, monospace; font-size: 11px; }
        .num { text-align: right; font-variant-numeric: tabular-nums; }
        .cover-page { border: 1.5px solid var(--accent); border-radius: 6px; padding: 22px 24px; margin-bottom: 18px; background: var(--surface); break-inside: avoid; }
        body.preset-legal .cover-page { border-radius: 2px; border-style: double; border-width: 3px; }
        .cover-top-row { display: flex; justify-content: space-between; align-items: center; gap: 8px; margin-bottom: 10px; }
        .preset-badge { display: inline-block; padding: 2px 9px; border-radius: 999px; background: var(--accent); color: #ffffff; font-size: 10.5px; font-weight: 600; letter-spacing: 0.3px; }
        .redaction-pill { display: inline-block; padding: 2px 8px; border-radius: 999px; background: #fef2f2; border: 1px solid #fecaca; color: #b91c1c; font-size: 10.5px; font-weight: 600; }
        .cover-title, .banner-title { margin: 0 0 12px 0; font-size: 20px; font-weight: 700; color: #1c1917; line-height: 1.3; word-break: break-word; }
        body.preset-legal .cover-title { font-family: Georgia, "Songti SC", serif; }
        .compact-banner { border-bottom: 2px solid var(--accent); padding-bottom: 10px; margin-bottom: 16px; }
        .banner-kicker { font-size: 10.5px; font-weight: 700; color: var(--accent); text-transform: uppercase; letter-spacing: 0.4px; margin-bottom: 4px; }
        .banner-meta { font-size: 11.5px; color: #57534e; }
        .cover-meta-table, .msg-meta-table { width: 100%; border-collapse: collapse; font-size: 11.5px; }
        .cover-meta-table th, .msg-meta-table th { text-align: left; vertical-align: top; width: 110px; padding: 2.5px 8px 2.5px 0; color: #57534e; font-weight: 600; white-space: nowrap; }
        .cover-meta-table td, .msg-meta-table td { padding: 2.5px 0; color: #1c1917; word-break: break-word; }
        .kpi-grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: 10px; margin-top: 14px; }
        .kpi-box { background: #ffffff; border: 1px solid var(--border); border-radius: 6px; padding: 8px 10px; }
        .kpi-num { font-size: 16px; font-weight: 700; color: var(--accent); font-variant-numeric: tabular-nums; }
        .kpi-label { font-size: 10.5px; color: #57534e; }
        .section-card { border: 1px solid var(--border); border-radius: 6px; padding: 14px 16px; margin-bottom: 16px; background: #ffffff; break-inside: avoid; }
        .section-heading { margin: 0 0 10px 0; font-size: 13px; font-weight: 700; color: var(--accent); border-bottom: 1px solid var(--border); padding-bottom: 5px; }
        .toc-list { margin: 0; padding: 0; list-style: none; }
        .toc-link { display: flex; align-items: baseline; gap: 8px; padding: 4px 0; text-decoration: none; color: #1c1917; border-bottom: 1px dashed #e7e5e4; }
        .toc-num { font-family: "SF Mono", ui-monospace, monospace; font-size: 11px; color: var(--accent); font-weight: 600; flex-shrink: 0; }
        .toc-subject { font-weight: 600; flex: 1; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
        .toc-meta { font-size: 11px; color: #78716c; flex-shrink: 0; }
        .data-table { width: 100%; border-collapse: collapse; font-size: 11.5px; }
        .data-table th { text-align: left; padding: 6px 8px; background: var(--surface); border-bottom: 1px solid var(--border); color: #44403c; font-weight: 600; }
        .data-table td { padding: 5px 8px; border-bottom: 1px solid #f5f5f4; color: #1c1917; word-break: break-word; }
        .scope-badge { display: inline-block; padding: 1px 6px; border-radius: 4px; font-size: 10px; font-weight: 600; }
        .scope-int { background: var(--accent-soft); color: var(--accent); }
        .scope-ext { background: #fff7ed; color: #c2410c; border: 1px solid #fed7aa; }
        .message-card { border: 1px solid #e7e5e4; border-left: 3px solid var(--accent); border-radius: 6px; padding: 12px 14px; margin-bottom: 14px; background: #ffffff; break-inside: avoid; page-break-inside: avoid; }
        .message-header { border-bottom: 1px solid #f5f5f4; padding-bottom: 8px; margin-bottom: 8px; break-after: avoid; }
        .message-title-row { display: flex; align-items: baseline; gap: 7px; margin-bottom: 6px; }
        .exhibit-badge { font-family: "SF Mono", ui-monospace, monospace; font-size: 11.5px; font-weight: 700; color: var(--accent); flex-shrink: 0; }
        .message-subject { margin: 0; font-size: 13.5px; font-weight: 600; color: #1c1917; word-break: break-word; }
        .msg-compact-meta { font-size: 11.5px; color: #57534e; }
        .msg-attachments { margin-bottom: 8px; padding: 5px 8px; border-radius: 4px; background: var(--surface); font-size: 11px; color: #44403c; }
        .msg-att-chip { display: inline-block; margin-right: 6px; padding: 1px 6px; background: #ffffff; border: 1px solid #d6d3d1; border-radius: 4px; }
        .msg-body { margin: 0; white-space: pre-wrap; word-break: break-word; font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", sans-serif; font-size: 12.5px; line-height: 1.6; color: #1c1917; }
        .empty-note { margin: 4px 0; color: #78716c; font-style: italic; }
        .dossier-footer { margin-top: 20px; padding-top: 10px; border-top: 1px solid #e7e5e4; font-size: 10.5px; color: #78716c; text-align: center; }
        @media print {
          @page { size: A4; margin: 15mm 14mm 17mm 14mm; }
          html, body { background: #ffffff !important; color: #1c1917 !important; }
          .dossier-page { max-width: none; padding: 0; }
          .cover-page { page-break-after: always; }
        }
        """
    }
}
