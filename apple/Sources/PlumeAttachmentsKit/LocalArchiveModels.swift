import Foundation
import PlumeModels

/// Archive container format supported by the offline Local Archive Inspector.
public enum LocalArchiveKind: String, Codable, Sendable, CaseIterable {
    case eml
    case mbox

    public var fileExtension: String { rawValue }

    public func localizedLabel(localeCode: String) -> String {
        switch self {
        case .eml:
            LocalArchiveL10n.string("local_archive.kind.eml", localeCode: localeCode)
        case .mbox:
            LocalArchiveL10n.string("local_archive.kind.mbox", localeCode: localeCode)
        }
    }
}

/// Sort options for browsing parsed messages inside an archive.
public enum LocalArchiveSort: String, CaseIterable, Identifiable, Sendable {
    case newest
    case oldest
    case largest

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .newest:
            LocalArchiveL10n.string("local_archive.sort.newest", localeCode: localeCode)
        case .oldest:
            LocalArchiveL10n.string("local_archive.sort.oldest", localeCode: localeCode)
        case .largest:
            LocalArchiveL10n.string("local_archive.sort.largest", localeCode: localeCode)
        }
    }
}

/// Decoded attachment extracted from a MIME part with a sanitized filename for safe disk export.
public struct LocalArchiveAttachment: Identifiable, Hashable, Sendable {
    public let id: String
    public let filename: String
    public let safeFilename: String
    public let contentType: String
    public let sizeBytes: Int
    public let data: Data

    public init(
        id: String,
        filename: String,
        safeFilename: String,
        contentType: String,
        sizeBytes: Int,
        data: Data
    ) {
        self.id = id
        self.filename = filename
        self.safeFilename = safeFilename
        self.contentType = contentType
        self.sizeBytes = sizeBytes
        self.data = data
    }
}

/// Parsed single message from an `.eml` file or an `.mbox` entry, with offline privacy telemetry.
public struct LocalArchiveMessage: Identifiable, Hashable, Sendable {
    public let id: String
    public let index: Int
    public let messageId: String
    public let subject: String
    public let from: String
    public let to: String
    public let cc: String
    public let dateRaw: String
    public let dateTs: Int64?
    public let sizeBytes: Int
    public let plainBody: String
    public let sanitizedPreviewText: String
    public let hasHtml: Bool
    public let blockedRemoteImageCount: Int
    public let blockedScriptCount: Int
    public let attachments: [LocalArchiveAttachment]
    public let rawSource: String

    public init(
        id: String,
        index: Int,
        messageId: String,
        subject: String,
        from: String,
        to: String,
        cc: String,
        dateRaw: String,
        dateTs: Int64?,
        sizeBytes: Int,
        plainBody: String,
        sanitizedPreviewText: String,
        hasHtml: Bool,
        blockedRemoteImageCount: Int,
        blockedScriptCount: Int,
        attachments: [LocalArchiveAttachment],
        rawSource: String
    ) {
        self.id = id
        self.index = index
        self.messageId = messageId
        self.subject = subject
        self.from = from
        self.to = to
        self.cc = cc
        self.dateRaw = dateRaw
        self.dateTs = dateTs
        self.sizeBytes = sizeBytes
        self.plainBody = plainBody
        self.sanitizedPreviewText = sanitizedPreviewText
        self.hasHtml = hasHtml
        self.blockedRemoteImageCount = blockedRemoteImageCount
        self.blockedScriptCount = blockedScriptCount
        self.attachments = attachments
        self.rawSource = rawSource
    }

    public var totalBlockedTrackerCount: Int {
        blockedRemoteImageCount + blockedScriptCount
    }

    public var hasBlockedTrackers: Bool {
        totalBlockedTrackerCount > 0
    }

    public func displaySubject(localeCode: String) -> String {
        let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty
            ? LocalArchiveL10n.string("local_archive.header.no_subject", localeCode: localeCode)
            : trimmed
    }

    public func displaySender(localeCode: String) -> String {
        let trimmed = from.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty
            ? LocalArchiveL10n.string("local_archive.header.unknown_sender", localeCode: localeCode)
            : trimmed
    }
}

/// Complete parse result for a local `.eml` or `.mbox` file, including truncation indicators and warnings.
public struct LocalArchiveParseResult: Equatable, Sendable {
    public let sourceName: String
    public let kind: LocalArchiveKind
    public let totalBytes: Int
    public let messages: [LocalArchiveMessage]
    public let isTruncated: Bool
    public let warnings: [String]

    public init(
        sourceName: String,
        kind: LocalArchiveKind,
        totalBytes: Int,
        messages: [LocalArchiveMessage],
        isTruncated: Bool,
        warnings: [String]
    ) {
        self.sourceName = sourceName
        self.kind = kind
        self.totalBytes = totalBytes
        self.messages = messages
        self.isTruncated = isTruncated
        self.warnings = warnings
    }

    public var totalBlockedTrackers: Int {
        messages.reduce(0) { $0 + $1.totalBlockedTrackerCount }
    }
}

/// Errors thrown when opening a local archive URL from disk.
public enum LocalArchiveParserError: Error, LocalizedError, Equatable, Sendable {
    case unreadableFile(String)
    case emptyArchive

    public var errorDescription: String? {
        switch self {
        case .unreadableFile(let path):
            "Unable to read archive file at \(path)"
        case .emptyArchive:
            "The selected file is empty."
        }
    }
}

// MARK: - Filtering, Exporting, Filename Safety & Sample Archive

extension LocalArchiveParser {
    /// Sanitizes an untrusted MIME filename against path traversal (`../`), drive/colon separators,
    /// leading hidden dots, and control characters before disk export.
    public static func sanitizeFilename(_ raw: String) -> String {
        let cleanedScalars = raw.unicodeScalars.filter { scalar in
            !CharacterSet.controlCharacters.contains(scalar) && scalar.value != 0
        }
        let cleaned = String(String.UnicodeScalarView(cleanedScalars))
            .replacingOccurrences(of: "\\", with: "/")
        let lastComponent = cleaned.split(separator: "/").last.map(String.init) ?? ""
        var safe = lastComponent
            .replacingOccurrences(of: "..", with: "")
            .replacingOccurrences(of: ":", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        while safe.hasPrefix(".") {
            safe.removeFirst()
        }
        safe = safe.trimmingCharacters(in: .whitespacesAndNewlines)
        if safe.isEmpty {
            return "attachment.bin"
        }
        if safe.count > 180 {
            let ext = (safe as NSString).pathExtension
            let stem = (safe as NSString).deletingPathExtension
            let suffix = ext.isEmpty ? "" : ".\(ext.prefix(16))"
            return String(stem.prefix(max(1, 180 - suffix.count))) + suffix
        }
        return safe
    }

    /// Filters messages by keyword and attachment presence, then applies the chosen sort order.
    public static func filterAndSort(
        _ messages: [LocalArchiveMessage],
        query: String,
        attachmentsOnly: Bool,
        sort: LocalArchiveSort
    ) -> [LocalArchiveMessage] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = messages.filter { msg in
            if attachmentsOnly && msg.attachments.isEmpty {
                return false
            }
            guard !trimmedQuery.isEmpty else { return true }
            let haystacks = [
                msg.subject, msg.from, msg.to, msg.cc,
                msg.messageId, msg.sanitizedPreviewText, msg.plainBody,
            ] + msg.attachments.map(\.safeFilename)
            return haystacks.contains { $0.localizedCaseInsensitiveContains(trimmedQuery) }
        }

        return filtered.sorted { lhs, rhs in
            switch sort {
            case .newest:
                let lTs = lhs.dateTs ?? Int64.min
                let rTs = rhs.dateTs ?? Int64.min
                return lTs != rTs ? lTs > rTs : lhs.index < rhs.index
            case .oldest:
                let lTs = lhs.dateTs ?? Int64.max
                let rTs = rhs.dateTs ?? Int64.max
                return lTs != rTs ? lTs < rTs : lhs.index < rhs.index
            case .largest:
                return lhs.sizeBytes != rhs.sizeBytes ? lhs.sizeBytes > rhs.sizeBytes : lhs.index < rhs.index
            }
        }
    }

    /// Renders a structured Markdown summary for a single archive message.
    public static func exportMarkdown(for message: LocalArchiveMessage, localeCode: String) -> String {
        let subject = message.displaySubject(localeCode: localeCode)
        var lines: [String] = [
            "# \(subject)",
            "",
            "- **\(LocalArchiveL10n.string("local_archive.header.from", localeCode: localeCode))**: \(message.displaySender(localeCode: localeCode))",
            "- **\(LocalArchiveL10n.string("local_archive.header.to", localeCode: localeCode))**: \(message.to.isEmpty ? "-" : message.to)",
        ]
        if !message.cc.isEmpty {
            lines.append("- **\(LocalArchiveL10n.string("local_archive.header.cc", localeCode: localeCode))**: \(message.cc)")
        }
        if !message.dateRaw.isEmpty {
            lines.append("- **\(LocalArchiveL10n.string("local_archive.header.date", localeCode: localeCode))**: \(message.dateRaw)")
        }
        if !message.messageId.isEmpty {
            lines.append("- **\(LocalArchiveL10n.string("local_archive.header.message_id", localeCode: localeCode))**: `\(message.messageId)`")
        }

        let privacyText = message.hasBlockedTrackers
            ? LocalArchiveL10n.format(
                "local_archive.privacy.blocked_summary",
                localeCode: localeCode,
                Int64(message.blockedRemoteImageCount),
                Int64(message.blockedScriptCount)
            )
            : LocalArchiveL10n.string("local_archive.privacy.clean", localeCode: localeCode)
        lines.append("- **\(LocalArchiveL10n.string("local_archive.markdown.privacy", localeCode: localeCode))**: \(privacyText)")

        if !message.attachments.isEmpty {
            let names = message.attachments.map { "`\($0.safeFilename)` (\($0.sizeBytes) B)" }.joined(separator: ", ")
            lines.append("- **\(LocalArchiveL10n.string("local_archive.markdown.attachments", localeCode: localeCode))**: \(names)")
        }

        lines.append("")
        lines.append("## \(LocalArchiveL10n.string("local_archive.markdown.body", localeCode: localeCode))")
        lines.append("")
        lines.append(message.sanitizedPreviewText)
        return lines.joined(separator: "\n")
    }

    /// Exports messages into standard `.mbox` format, escaping body `From ` lines as `>From `.
    public static func exportMbox(messages: [LocalArchiveMessage]) -> String {
        messages.map { msg in
            let envelopeSender = extractEnvelopeEmail(from: msg.from)
            let envelopeDate = formatMboxEnvelopeDate(ts: msg.dateTs)
            let normalized = normalizeNewlines(msg.rawSource)
            let (headerBlock, bodyBlock) = splitRawHeaderBodyPreserveOrder(normalized)

            let escapedBodyLines = bodyBlock
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { lineSub -> String in
                    let line = String(lineSub)
                    if line.hasPrefix("From ") || isEscapedFromLine(line) {
                        return ">" + line
                    }
                    return line
                }
                .joined(separator: "\n")

            let reconstructed = headerBlock + (bodyBlock.isEmpty && !normalized.contains("\n\n") ? "" : "\n\n" + escapedBodyLines)
            return "From \(envelopeSender) \(envelopeDate)\n\(reconstructed)\n"
        }
        .joined(separator: "\n")
    }

    /// Exports a single message as raw RFC 5322 `.eml` bytes.
    public static func exportEml(for message: LocalArchiveMessage) -> Data {
        Data(message.rawSource.utf8)
    }

    /// Builds a realistic 5-message `.mbox` archive and parses it through the real `parse(...)` pipeline.
    public static func sampleDemoArchive(localeCode: String) -> LocalArchiveParseResult {
        let invoiceB64 = Data("quarter,region,amount_usd,status\nQ4-2026,APAC,18450.00,verified\n".utf8)
            .base64EncodedString()
        let auditJsonB64 = Data(#"{"audit":"2026-Q4","signed":true,"sha256":"e3b0c44298fc"}"#.utf8)
            .base64EncodedString()
        let cnSubjectB64 = Data("2026年Q4法务合规与对账归档".utf8).base64EncodedString()
        let cnFileB64 = Data("对账单_2026Q4.csv".utf8).base64EncodedString()

        let sampleMbox = """
        From legal@acme-global.example Thu Dec 18 09:30:00 2025
        From: Legal Compliance <legal@acme-global.example>
        To: Finance Ops <finance@plume.local>
        Cc: audit@plume.local
        Subject: =?UTF-8?B?\(cnSubjectB64)?=
        Date: Thu, 18 Dec 2025 17:30:00 +0800
        Message-ID: <demo-archive-1@acme-global.example>
        MIME-Version: 1.0
        Content-Type: multipart/mixed; boundary="DEMO_B1"

        --DEMO_B1
        Content-Type: text/plain; charset="utf-8"

        您好，请查收本季度归档对账单。
        >From the legal archive desk: all signatures have been verified offline.

        --DEMO_B1
        Content-Type: text/csv; name="reconcile.csv"
        Content-Disposition: attachment; filename="=?UTF-8?B?\(cnFileB64)?="
        Content-Transfer-Encoding: base64

        \(invoiceB64)

        --DEMO_B1--

        From newsletter@saas-telemetry.example Wed Dec 17 14:10:00 2025
        From: Cloud Telemetry Digest <newsletter@saas-telemetry.example>
        To: Engineering <eng@plume.local>
        Subject: Weekly Cloud Security & Telemetry Digest
        Date: Wed, 17 Dec 2025 14:10:00 +0000
        Message-ID: <demo-archive-2@saas-telemetry.example>
        MIME-Version: 1.0
        Content-Type: text/html; charset="utf-8"

        <html>
          <head>
            <style>.banner { background: url("https://track.saas-telemetry.example/open.css.png"); }</style>
            <script>window.fetch("https://track.saas-telemetry.example/ping");</script>
          </head>
          <body>
            <h2>Cloud Security Digest</h2>
            <p>Zero-trust key rotation completed across all regions.</p>
            <img src="https://pixel.saas-telemetry.example/t.gif?m=2025" width="1" height="1" />
            <img src="https://cdn.saas-telemetry.example/chart.png" alt="chart" />
          </body>
        </html>

        From noreply@github-backup.example Tue Dec 16 11:05:00 2025
        From: Repository Backup <noreply@github-backup.example>
        To: Security <security@plume.local>
        Subject: =?ISO-8859-1?Q?Release_v2.8_Checksums_=26_Audit_Log?=
        Date: Tue, 16 Dec 2025 11:05:00 +0000
        Message-ID: <demo-archive-3@github-backup.example>
        MIME-Version: 1.0
        Content-Type: multipart/mixed; boundary="DEMO_B3"

        --DEMO_B3
        Content-Type: text/plain; charset="utf-8"
        Content-Transfer-Encoding: quoted-printable

        Automated offline snapshot completed=2E=\r\nAll checksums matched=2E

        --DEMO_B3
        Content-Type: application/json; name="audit-2026Q4.json"
        Content-Disposition: attachment; filename="audit-2026Q4.json"
        Content-Transfer-Encoding: base64

        \(auditJsonB64)

        --DEMO_B3--

        From ops@datacenter.example Mon Dec 15 08:00:00 2025
        From: Datacenter Ops <ops@datacenter.example>
        To: Infra <infra@plume.local>
        Subject: Incident Postmortem #409 — Power Failover Drill
        Date: Mon, 15 Dec 2025 08:00:00 +0000
        Message-ID: <demo-archive-4@datacenter.example>
        Content-Type: text/plain; charset="utf-8"

        Summary: Primary UPS transfer completed in 12 ms with zero packet loss.
        Action items: Rotate generator fuel inspection schedule in Q1.

        From vendor@billing.example Sun Dec 14 19:45:00 2025
        From: Cloud Vendor Billing <vendor@billing.example>
        To: Finance <finance@plume.local>
        Subject: December Invoice Statement #INV-88421
        Date: Sun, 14 Dec 2025 19:45:00 +0000
        Message-ID: <demo-archive-5@billing.example>
        Content-Type: text/html; charset="utf-8"

        <html><body><p>Invoice #INV-88421 total: <strong>$1,240.00</strong>.</p><img src="https://billing-track.example/pixel.png" /></body></html>
        """

        return parse(
            data: Data(sampleMbox.utf8),
            fileName: "plume-sample-takeout.mbox",
            localeCode: localeCode
        )
    }

    private static func extractEnvelopeEmail(from header: String) -> String {
        if let start = header.firstIndex(of: "<"),
           let end = header[start...].firstIndex(of: ">")
        {
            let email = header[header.index(after: start)..<end].trimmingCharacters(in: .whitespaces)
            if !email.isEmpty { return email }
        }
        let firstToken = header.split(separator: " ").first.map(String.init) ?? ""
        return firstToken.contains("@") ? firstToken : "MAILER-DAEMON"
    }

    private static func formatMboxEnvelopeDate(ts: Int64?) -> String {
        let date = ts.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? Date(timeIntervalSince1970: 0)
        return dateParserBox.formatEnvelope(date)
    }
}

internal final class LocalArchiveDateFormatterBox: @unchecked Sendable {
    private let lock = NSLock()
    private let inputFormatters: [DateFormatter]
    private let envelopeFormatter: DateFormatter

    init() {
        let formats = [
            "EEE, d MMM yyyy HH:mm:ss Z",
            "d MMM yyyy HH:mm:ss Z",
            "EEE, d MMM yyyy HH:mm Z",
            "EEE, d MMM yyyy HH:mm:ss z",
            "d MMM yyyy HH:mm:ss z",
            "EEE MMM d HH:mm:ss yyyy",
            "yyyy-MM-dd'T'HH:mm:ssZ",
        ]
        self.inputFormatters = formats.map { fmt in
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = fmt
            return df
        }
        let env = DateFormatter()
        env.locale = Locale(identifier: "en_US_POSIX")
        env.timeZone = TimeZone(secondsFromGMT: 0)
        env.dateFormat = "EEE MMM dd HH:mm:ss yyyy"
        self.envelopeFormatter = env
    }

    func parse(_ raw: String) -> Int64? {
        let stripped = raw.replacingOccurrences(
            of: #"\s*\([^)]*\)"#,
            with: "",
            options: .regularExpression
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stripped.isEmpty else { return nil }

        lock.lock()
        defer { lock.unlock() }
        for formatter in inputFormatters {
            if let date = formatter.date(from: stripped) {
                return Int64(date.timeIntervalSince1970)
            }
        }
        return nil
    }

    func formatEnvelope(_ date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        return envelopeFormatter.string(from: date)
    }
}
