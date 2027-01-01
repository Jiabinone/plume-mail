import Foundation
import PlumeModels

/// Zero-dependency engine for safely inspecting nested `.eml` (`message/rfc822`) attachments,
/// reusing `LocalArchiveParser` while adding recursion depth guards, RFC 5322 header unfolding,
/// spoofing/punycode security telemetry, and safe Markdown summary export.
public enum NestedEmlViewerEngine: Sendable {
    public static let maxNestingDepth = 3
    public static let maxParseBytes = 16 * 1024 * 1024

    // MARK: - Detection

    /// Returns `true` when the attachment filename ends in `.eml` or its MIME type is
    /// `message/rfc822` / `message/rfc2822` (case-insensitive, ignoring MIME parameters).
    public static func isNestedEmlAttachment(filename: String, contentType: String) -> Bool {
        let trimmedName = filename.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmedName.hasSuffix(".eml") {
            return true
        }
        let baseMime = contentType
            .split(separator: ";", maxSplits: 1)
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() ?? ""
        return baseMime == "message/rfc822" || baseMime == "message/rfc2822"
    }

    // MARK: - Inspection

    /// Parses and inspects an `.eml` payload up to `maxNestingDepth` and `maxParseBytes`.
    public static func inspect(
        data: Data,
        fileName: String,
        depth: Int = 0,
        localeCode: String = "en",
        isDemoSample: Bool = false
    ) throws -> NestedEmlInspection {
        guard depth >= 0 && depth <= maxNestingDepth else {
            throw NestedEmlError.maxDepthExceeded
        }
        guard !data.isEmpty else {
            throw NestedEmlError.emptyData
        }

        let parseFileName = fileName.lowercased().hasSuffix(".eml") ? fileName : "\(fileName).eml"
        let parsed = LocalArchiveParser.parse(
            data: data,
            fileName: parseFileName,
            maxFileBytes: maxParseBytes,
            maxMessages: 1,
            localeCode: localeCode
        )

        guard let message = parsed.messages.first else {
            throw NestedEmlError.parseFailed
        }

        let headers = extractHeaders(from: message.rawSource)
        let hasTextOrAttachments = !message.plainBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || message.hasHtml
            || !message.attachments.isEmpty
        if headers.isEmpty && (data.contains(0) || !hasTextOrAttachments) {
            throw NestedEmlError.parseFailed
        }

        let security = evaluateSecurity(message: message, headers: headers)

        return NestedEmlInspection(
            fileName: fileName,
            depth: depth,
            maxDepth: maxNestingDepth,
            sizeBytes: parsed.totalBytes,
            isTruncated: parsed.isTruncated,
            warnings: parsed.warnings,
            message: message,
            headers: headers,
            security: security,
            isDemoSample: isDemoSample
        )
    }

    /// Safely drills into a nested `.eml` attachment inside an already-inspected `.eml`.
    public static func inspectNestedAttachment(
        _ attachment: LocalArchiveAttachment,
        parentDepth: Int,
        localeCode: String = "en"
    ) throws -> NestedEmlInspection {
        try inspect(
            data: attachment.data,
            fileName: attachment.safeFilename,
            depth: parentDepth + 1,
            localeCode: localeCode
        )
    }

    // MARK: - Markdown Summary

    /// Builds a clean, shareable Markdown summary containing metadata, privacy telemetry,
    /// sanitized body excerpt, and nested attachments.
    public static func buildMarkdownSummary(_ inspection: NestedEmlInspection, localeCode: String = "en") -> String {
        let l = { (key: String) in NestedEmlViewerL10n.string(key, localeCode: localeCode) }
        let msg = inspection.message
        let subject = msg.displaySubject(localeCode: localeCode)
        let fromDisplay = msg.displaySender(localeCode: localeCode)
        let sizeText = AttachmentSizeFormatter.format(bytes: UInt64(max(0, inspection.sizeBytes)), localeCode: localeCode)

        var lines: [String] = [
            "# \(subject)",
            "",
            "- **\(l("nested_eml.md.file"))**: `\(LocalArchiveParser.sanitizeFilename(inspection.fileName))`",
            "- **\(l("nested_eml.md.depth"))**: \(inspection.depth) / \(inspection.maxDepth)",
            "- **\(l("nested_eml.md.size"))**: \(sizeText)",
            "- **\(l("nested_eml.meta.from"))**: \(fromDisplay)",
            "- **\(l("nested_eml.meta.to"))**: \(msg.to.isEmpty ? "-" : msg.to)",
        ]

        if !msg.cc.isEmpty {
            lines.append("- **\(l("nested_eml.meta.cc"))**: \(msg.cc)")
        }
        if !msg.dateRaw.isEmpty {
            lines.append("- **\(l("nested_eml.meta.date"))**: \(msg.dateRaw)")
        }
        if !msg.messageId.isEmpty {
            lines.append("- **\(l("nested_eml.meta.message_id"))**: `\(msg.messageId)`")
        }

        let sec = inspection.security
        var securityParts: [String] = []
        if sec.blockedRemoteImageCount > 0 {
            securityParts.append(NestedEmlViewerL10n.format("nested_eml.security.blocked_images", localeCode: localeCode, Int64(sec.blockedRemoteImageCount)))
        }
        if sec.blockedScriptCount > 0 {
            securityParts.append(NestedEmlViewerL10n.format("nested_eml.security.blocked_scripts", localeCode: localeCode, Int64(sec.blockedScriptCount)))
        }
        if sec.replyToMismatch, let replyTo = sec.replyToAddress {
            securityParts.append(NestedEmlViewerL10n.format("nested_eml.security.reply_to_mismatch", localeCode: localeCode, replyTo))
        }
        if !sec.suspiciousHostHints.isEmpty {
            securityParts.append(NestedEmlViewerL10n.format("nested_eml.security.punycode_hint", localeCode: localeCode, sec.suspiciousHostHints.joined(separator: ", ")))
        }
        let securityLine = securityParts.isEmpty ? l("nested_eml.security.clean") : securityParts.joined(separator: " · ")
        lines.append("- **\(l("nested_eml.md.privacy"))**: \(securityLine)")

        if let auth = sec.authResultsSnippet, !auth.isEmpty {
            lines.append("- **\(l("nested_eml.md.auth"))**: `\(auth)`")
        }

        if !msg.attachments.isEmpty {
            let attSummary = msg.attachments.map { att in
                let attSize = AttachmentSizeFormatter.format(bytes: UInt64(max(0, att.sizeBytes)), localeCode: localeCode)
                return "`\(att.safeFilename)` (\(att.contentType), \(attSize))"
            }.joined(separator: ", ")
            lines.append("- **\(l("nested_eml.md.attachments"))**: \(attSummary)")
        }

        lines.append("")
        lines.append("## \(l("nested_eml.md.body"))")
        lines.append("")
        let excerpt = msg.sanitizedPreviewText.trimmingCharacters(in: .whitespacesAndNewlines)
        if excerpt.isEmpty {
            lines.append(l("nested_eml.preview.empty"))
        } else if excerpt.count > 4_000 {
            lines.append(String(excerpt.prefix(4_000)) + "\n…")
        } else {
            lines.append(excerpt)
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Demo Sample

    /// Generates a realistic UTF-8 RFC 5322 multipart `.eml` demonstrating folded headers,
    /// `Authentication-Results`, `Reply-To` domain mismatch, blocked tracking pixel,
    /// sanitized plain-text body, embedded CSV attachment, and a drillable nested `.eml`.
    public static func makeDemoEml() -> Data {
        let csvData = Data("quarter,vendor,amount_usd,status\n2026-Q4,Acme Cloud Ltd,14280.00,pending_review\n".utf8)
            .base64EncodedString()
        let nestedInnerEml = """
        From: Legal Counsel <counsel@acme-partner.example>
        To: Finance Ops <finance@plume.local>
        Subject: Prior Approval Reference #APR-902
        Date: Thu, 18 Dec 2025 10:15:00 +0000
        Message-ID: <inner-approval-902@acme-partner.example>
        Authentication-Results: mx.plume.local; spf=pass; dkim=pass; dmarc=pass
        MIME-Version: 1.0
        Content-Type: text/plain; charset="utf-8"

        Confirmed: Q4 settlement approved up to $15,000 USD under MSA-2025.
        No banking coordinate changes were authorized.
        """
        let nestedEmlB64 = Data(nestedInnerEml.utf8).base64EncodedString()
        let subjectB64 = Data("Re: Q4 供应商对账单与付款确认（含嵌套审批邮件）".utf8).base64EncodedString()

        let raw = """
        Return-Path: <bounce+q4@acme-partner.example>
        Authentication-Results: mx.plume.local;
         spf=pass (sender IP is 198.51.100.24) smtp.mailfrom=acme-partner.example;
         dkim=pass header.d=acme-partner.example; dmarc=pass
        DKIM-Signature: v=1; a=rsa-sha256; d=acme-partner.example; s=mail2025;
         bh=47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU=; b=demoSignatureToken
        ARC-Authentication-Results: i=1; mx.plume.local; spf=pass
        From: Acme Billing Desk <billing@acme-partner.example>
        Reply-To: Wire Settlement Desk <settlement@urgent-wire.xn--pple-43d.example>
        To: Finance Ops <finance@plume.local>
        Cc: Audit Team <audit@plume.local>
        Subject: =?UTF-8?B?\(subjectB64)?=
        Date: Thu, 18 Dec 2025 14:42:00 +0800
        Message-ID: <nested-demo-20251218@acme-partner.example>
        MIME-Version: 1.0
        Content-Type: multipart/mixed; boundary="PLUME_NESTED_MIXED"

        --PLUME_NESTED_MIXED
        Content-Type: multipart/alternative; boundary="PLUME_NESTED_ALT"

        --PLUME_NESTED_ALT
        Content-Type: text/plain; charset="utf-8"

        您好，请复核附件中的 Q4 对账单与原始审批邮件。
        注意：请核对 Reply-To 域名是否与发件人一致后再执行打款操作。

        --PLUME_NESTED_ALT
        Content-Type: text/html; charset="utf-8"

        <html>
          <body>
            <p>您好，请复核附件中的 Q4 对账单与原始审批邮件。</p>
            <img src="https://pixel.tracker-example.invalid/open.gif?id=42" width="1" height="1" />
          </body>
        </html>

        --PLUME_NESTED_ALT--

        --PLUME_NESTED_MIXED
        Content-Type: text/csv; name="reconciliation-q4.csv"
        Content-Disposition: attachment; filename="reconciliation-q4.csv"
        Content-Transfer-Encoding: base64

        \(csvData)

        --PLUME_NESTED_MIXED
        Content-Type: message/rfc822; name="prior-approval.eml"
        Content-Disposition: attachment; filename="prior-approval.eml"
        Content-Transfer-Encoding: base64

        \(nestedEmlB64)

        --PLUME_NESTED_MIXED--
        """

        return Data(raw.utf8)
    }

    // MARK: - Internal Helpers

    private static func extractHeaders(from rawSource: String) -> [NestedEmlHeaderEntry] {
        let normalized = LocalArchiveParser.normalizeNewlines(rawSource)
        let (headerBlock, _) = LocalArchiveParser.splitRawHeaderBodyPreserveOrder(normalized)

        var unfoldedLines: [String] = []
        for rawLineSub in headerBlock.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLineSub)
            if (line.hasPrefix(" ") || line.hasPrefix("\t")), !unfoldedLines.isEmpty {
                let continuation = line.trimmingCharacters(in: .whitespaces)
                if !continuation.isEmpty {
                    unfoldedLines[unfoldedLines.count - 1] += " " + continuation
                }
            } else if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                unfoldedLines.append(line)
            }
        }

        var entries: [NestedEmlHeaderEntry] = []
        for (index, line) in unfoldedLines.enumerated() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            let rawValue = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            let decodedValue = LocalArchiveParser.decodeRFC2047(rawValue)
            entries.append(NestedEmlHeaderEntry(
                id: "\(index)-\(name.lowercased())",
                name: name,
                value: decodedValue,
                isSecurityRelevant: isSecurityRelevantHeader(name)
            ))
        }
        return entries
    }

    private static func isSecurityRelevantHeader(_ name: String) -> Bool {
        let lower = name.trimmingCharacters(in: .whitespaces).lowercased()
        switch lower {
        case "authentication-results",
             "authentication-results-original",
             "received-spf",
             "dkim-signature",
             "dmarc",
             "return-path",
             "reply-to":
            return true
        default:
            return lower.hasPrefix("arc-")
                || lower.hasPrefix("x-spam-")
                || lower.hasPrefix("dmarc-")
                || lower.hasPrefix("x-dmarc-")
        }
    }

    private static func evaluateSecurity(
        message: LocalArchiveMessage,
        headers: [NestedEmlHeaderEntry]
    ) -> NestedEmlSecuritySummary {
        let replyToHeader = headers.first(where: { $0.name.caseInsensitiveCompare("Reply-To") == .orderedSame })?.value
        let fromAddresses = extractEmails(from: message.from)
        let replyToAddresses = extractEmails(from: replyToHeader ?? "")

        let fromDomains = Set(fromAddresses.map(\.domain))
        let replyToDomains = Set(replyToAddresses.map(\.domain))
        let replyToMismatch = !fromDomains.isEmpty && !replyToDomains.isEmpty && !replyToDomains.isSubset(of: fromDomains)

        let trimmedReplyTo = replyToHeader?.trimmingCharacters(in: .whitespacesAndNewlines)
        let replyToAddress = replyToAddresses.first?.email ?? (trimmedReplyTo?.isEmpty == false ? trimmedReplyTo : nil)

        let authHeader = headers.first(where: { $0.name.caseInsensitiveCompare("Authentication-Results") == .orderedSame })?.value
            ?? headers.first(where: { $0.name.caseInsensitiveCompare("Received-SPF") == .orderedSame })?.value
        let authResultsSnippet: String? = authHeader.flatMap { raw in
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return trimmed.count > 240 ? String(trimmed.prefix(240)) + "…" : trimmed
        }

        let returnPathValues = headers
            .filter { $0.name.caseInsensitiveCompare("Return-Path") == .orderedSame }
            .map(\.value)
        let authValues = headers
            .filter { $0.name.caseInsensitiveCompare("Authentication-Results") == .orderedSame }
            .map(\.value)

        let hintSources = [
            message.from,
            replyToHeader ?? "",
            message.plainBody,
            message.sanitizedPreviewText,
            message.rawSource,
        ] + returnPathValues + authValues

        let suspiciousHostHints = extractPunycodeHosts(from: hintSources)

        return NestedEmlSecuritySummary(
            blockedRemoteImageCount: message.blockedRemoteImageCount,
            blockedScriptCount: message.blockedScriptCount,
            replyToMismatch: replyToMismatch,
            replyToAddress: replyToAddress,
            authResultsSnippet: authResultsSnippet,
            suspiciousHostHints: suspiciousHostHints
        )
    }

    private static func extractEmails(from text: String) -> [(email: String, domain: String)] {
        guard !text.isEmpty,
              let regex = try? NSRegularExpression(pattern: #"[A-Za-z0-9._%+'-]+@([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+)"#)
        else {
            return []
        }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { match in
            let email = ns.substring(with: match.range).lowercased()
            let domain = ns.substring(with: match.range(at: 1)).lowercased()
            return (email, domain)
        }
    }

    private static func extractPunycodeHosts(from inputs: [String]) -> [String] {
        guard let regex = try? NSRegularExpression(
            pattern: #"(?:^|[^A-Za-z0-9.-])((?:[A-Za-z0-9-]+\.)*xn--[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*)"#,
            options: [.caseInsensitive]
        ) else {
            return []
        }
        var seen: Set<String> = []
        var ordered: [String] = []
        for text in inputs where text.localizedCaseInsensitiveContains("xn--") {
            let ns = text as NSString
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let range = match.range(at: 1)
                guard range.location != NSNotFound else { continue }
                let host = ns.substring(with: range).lowercased()
                if seen.insert(host).inserted {
                    ordered.append(host)
                }
            }
        }
        return ordered
    }
}
