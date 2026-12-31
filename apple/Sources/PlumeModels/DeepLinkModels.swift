import Foundation

public typealias SmartView = SmartFolder

public enum PlumeDeepLink: Equatable, Sendable {
    case message(id: String, accountId: String?)
    case search(query: String)
    case smartView(SmartFolder)
    case compose(to: String, cc: String, bcc: String, subject: String, body: String)
}

public enum PlumeDeepLinkParseError: Error, Equatable, Sendable {
    case unsupportedScheme(String?)
    case missingRoute
    case unknownRoute(String)
    case invalidMessageId
    case emptySearchQuery
    case unknownSmartView(String)
    case invalidMailto
    case controlCharactersNotAllowed
}

public struct MessageReference: Equatable, Sendable {
    public let deepLink: String
    public let markdownLink: String
    public let taskSnippet: String

    public init(deepLink: String, markdownLink: String, taskSnippet: String) {
        self.deepLink = deepLink
        self.markdownLink = markdownLink
        self.taskSnippet = taskSnippet
    }
}

public enum PlumeDeepLinkParser {
    public static let maxSubjectLength = 512
    public static let maxQueryLength = 512
    public static let maxBodyBytes = 32 * 1024

    public static func parse(_ url: URL) -> PlumeDeepLink? {
        try? parseStrict(url).get()
    }

    public static func parse(_ urlString: String) -> PlumeDeepLink? {
        guard let url = URL(string: urlString) else { return nil }
        return parse(url)
    }

    public static func parseStrict(_ url: URL) -> Result<PlumeDeepLink, PlumeDeepLinkParseError> {
        guard !containsDisallowedControlCharacters(url.absoluteString, allowLineBreaksAndTab: false) else {
            return .failure(.controlCharactersNotAllowed)
        }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return .failure(.missingRoute)
        }
        guard let scheme = components.scheme?.lowercased() else {
            return .failure(.unsupportedScheme(nil))
        }

        switch scheme {
        case "plume":
            return parsePlumeScheme(components)
        case "mailto":
            return parseMailtoScheme(components)
        default:
            return .failure(.unsupportedScheme(scheme))
        }
    }

    // MARK: - plume:// Routing

    private static func parsePlumeScheme(_ components: URLComponents) -> Result<PlumeDeepLink, PlumeDeepLinkParseError> {
        guard let rawHost = components.host?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawHost.isEmpty else {
            return .failure(.missingRoute)
        }
        guard !containsDisallowedControlCharacters(rawHost, allowLineBreaksAndTab: false) else {
            return .failure(.controlCharactersNotAllowed)
        }

        let route = rawHost.lowercased()
        let queryItems = components.queryItems ?? []

        switch route {
        case "message":
            guard let decodedId = decodeSinglePathSegment(components.percentEncodedPath) else {
                return .failure(.invalidMessageId)
            }
            guard !containsDisallowedControlCharacters(decodedId, allowLineBreaksAndTab: false) else {
                return .failure(.controlCharactersNotAllowed)
            }
            let cleanId = decodedId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanId.isEmpty else {
                return .failure(.invalidMessageId)
            }

            let rawAccount = firstQueryValue(named: "account", in: queryItems)
            if let rawAccount, containsDisallowedControlCharacters(rawAccount, allowLineBreaksAndTab: false) {
                return .failure(.controlCharactersNotAllowed)
            }
            let cleanAccount = rawAccount?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedAccount = (cleanAccount?.isEmpty == false) ? cleanAccount : nil
            return .success(.message(id: cleanId, accountId: resolvedAccount))

        case "search":
            guard let rawQuery = firstQueryValue(named: "q", in: queryItems) else {
                return .failure(.emptySearchQuery)
            }
            guard !containsDisallowedControlCharacters(rawQuery, allowLineBreaksAndTab: false) else {
                return .failure(.controlCharactersNotAllowed)
            }
            let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                return .failure(.emptySearchQuery)
            }
            return .success(.search(query: capCharacters(trimmed, maxLength: maxQueryLength)))

        case "view":
            guard let decodedView = decodeSinglePathSegment(components.percentEncodedPath) else {
                return .failure(.unknownSmartView(""))
            }
            guard !containsDisallowedControlCharacters(decodedView, allowLineBreaksAndTab: false) else {
                return .failure(.controlCharactersNotAllowed)
            }
            let trimmed = decodedView.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let folder = resolveSmartView(trimmed) else {
                return .failure(.unknownSmartView(trimmed))
            }
            return .success(.smartView(folder))

        case "compose":
            return parseComposeFields(pathRecipient: nil, queryItems: queryItems, requireAnyField: false)

        default:
            return .failure(.unknownRoute(route))
        }
    }

    // MARK: - mailto: Routing (RFC 6068)

    private static func parseMailtoScheme(_ components: URLComponents) -> Result<PlumeDeepLink, PlumeDeepLinkParseError> {
        if let host = components.host, !host.isEmpty {
            return .failure(.invalidMailto)
        }
        let encodedPath = components.percentEncodedPath
        guard let decodedPath = encodedPath.removingPercentEncoding else {
            return .failure(.invalidMailto)
        }
        guard !containsDisallowedControlCharacters(decodedPath, allowLineBreaksAndTab: false) else {
            return .failure(.controlCharactersNotAllowed)
        }
        let pathTo = decodedPath.trimmingCharacters(in: .whitespacesAndNewlines)
        return parseComposeFields(
            pathRecipient: pathTo.isEmpty ? nil : pathTo,
            queryItems: components.queryItems ?? [],
            requireAnyField: true
        )
    }

    // MARK: - Shared Compose / Header Sanitization

    private static func parseComposeFields(
        pathRecipient: String?,
        queryItems: [URLQueryItem],
        requireAnyField: Bool
    ) -> Result<PlumeDeepLink, PlumeDeepLinkParseError> {
        var toParts: [String] = []
        if let pathRecipient, !pathRecipient.isEmpty {
            toParts.append(pathRecipient)
        }
        var ccParts: [String] = []
        var bccParts: [String] = []
        var subject = ""
        var hasExplicitSubject = false
        var body = ""
        var hasExplicitBody = false

        for item in queryItems {
            let key = item.name.lowercased()
            let value = item.value ?? ""

            switch key {
            case "to":
                guard !containsDisallowedControlCharacters(value, allowLineBreaksAndTab: false) else {
                    return .failure(.controlCharactersNotAllowed)
                }
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    toParts.append(trimmed)
                }
            case "cc":
                guard !containsDisallowedControlCharacters(value, allowLineBreaksAndTab: false) else {
                    return .failure(.controlCharactersNotAllowed)
                }
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    ccParts.append(trimmed)
                }
            case "bcc":
                guard !containsDisallowedControlCharacters(value, allowLineBreaksAndTab: false) else {
                    return .failure(.controlCharactersNotAllowed)
                }
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    bccParts.append(trimmed)
                }
            case "subject":
                guard !containsDisallowedControlCharacters(value, allowLineBreaksAndTab: false) else {
                    return .failure(.controlCharactersNotAllowed)
                }
                if !hasExplicitSubject {
                    subject = capCharacters(value, maxLength: maxSubjectLength)
                    hasExplicitSubject = true
                }
            case "body":
                guard !containsDisallowedControlCharacters(value, allowLineBreaksAndTab: true) else {
                    return .failure(.controlCharactersNotAllowed)
                }
                if !hasExplicitBody {
                    let normalizedBody = value
                        .replacingOccurrences(of: "\r\n", with: "\n")
                        .replacingOccurrences(of: "\r", with: "\n")
                    body = capUTF8Bytes(normalizedBody, maxBytes: maxBodyBytes)
                    hasExplicitBody = true
                }
            default:
                continue
            }
        }

        let to = toParts.joined(separator: ", ")
        let cc = ccParts.joined(separator: ", ")
        let bcc = bccParts.joined(separator: ", ")

        if requireAnyField && to.isEmpty && cc.isEmpty && bcc.isEmpty && subject.isEmpty && body.isEmpty {
            return .failure(.invalidMailto)
        }

        return .success(.compose(to: to, cc: cc, bcc: bcc, subject: subject, body: body))
    }

    // MARK: - Helpers

    public static func resolveSmartView(_ raw: String) -> SmartFolder? {
        let norm = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
        if let direct = SmartFolder(rawValue: norm) {
            return direct
        }
        switch norm {
        case "inbox":
            return .unifiedInbox
        case "otp", "codes":
            return .verificationCodes
        case "tempmail", "temp":
            return .tempMail
        case "subs", "subscription":
            return .subscriptions
        case "attachment", "receipts":
            return .attachments
        case "followup", "followups":
            return .followUp
        case "needsreply", "reply":
            return .needsReply
        default:
            return nil
        }
    }

    /// Strips CR, LF, and all ASCII control characters from header-safe text.
    public static func stripControlCharacters(_ raw: String) -> String {
        String(raw.unicodeScalars.filter { scalar in
            let v = scalar.value
            return v >= 0x20 && v != 0x7F
        })
    }

    static func containsDisallowedControlCharacters(_ raw: String, allowLineBreaksAndTab: Bool) -> Bool {
        for scalar in raw.unicodeScalars {
            let v = scalar.value
            if v == 0x7F {
                return true
            }
            if v < 0x20 {
                if allowLineBreaksAndTab && (v == 0x09 || v == 0x0A || v == 0x0D) {
                    continue
                }
                return true
            }
        }
        return false
    }

    private static func decodeSinglePathSegment(_ percentEncodedPath: String) -> String? {
        let stripped = percentEncodedPath.hasPrefix("/")
            ? String(percentEncodedPath.dropFirst())
            : percentEncodedPath
        return stripped.removingPercentEncoding
    }

    private static func firstQueryValue(named name: String, in items: [URLQueryItem]) -> String? {
        let target = name.lowercased()
        return items.first(where: { $0.name.lowercased() == target })?.value
    }

    static func capCharacters(_ text: String, maxLength: Int) -> String {
        guard maxLength > 0 else { return "" }
        if text.count <= maxLength {
            return text
        }
        return String(text.prefix(maxLength))
    }

    static func capUTF8Bytes(_ text: String, maxBytes: Int) -> String {
        guard maxBytes > 0 else { return "" }
        if text.utf8.count <= maxBytes {
            return text
        }
        var result = ""
        result.reserveCapacity(min(text.count, maxBytes))
        var byteCount = 0
        for ch in text {
            let chBytes = ch.utf8.count
            if byteCount + chBytes > maxBytes {
                break
            }
            result.append(ch)
            byteCount += chBytes
        }
        return result
    }
}

public enum PlumeDeepLinkBuilder: Sendable {
    private static let unreservedPathChars = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    public static func messageURL(id: String, accountId: String? = nil) -> URL? {
        let cleanId = PlumeDeepLinkParser.stripControlCharacters(id)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty,
              let encodedId = cleanId.addingPercentEncoding(withAllowedCharacters: unreservedPathChars) else {
            return nil
        }

        var urlString = "plume://message/\(encodedId)"
        if let accountId {
            let cleanAcct = PlumeDeepLinkParser.stripControlCharacters(accountId)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanAcct.isEmpty,
               let encodedAcct = cleanAcct.addingPercentEncoding(withAllowedCharacters: unreservedPathChars) {
                urlString += "?account=\(encodedAcct)"
            }
        }
        return URL(string: urlString)
    }

    public static func messageURLString(id: String, accountId: String? = nil) -> String {
        messageURL(id: id, accountId: accountId)?.absoluteString ?? "plume://message/"
    }

    public static func searchURL(query: String) -> URL? {
        let cleanQuery = PlumeDeepLinkParser.capCharacters(
            PlumeDeepLinkParser.stripControlCharacters(query).trimmingCharacters(in: .whitespacesAndNewlines),
            maxLength: PlumeDeepLinkParser.maxQueryLength
        )
        guard !cleanQuery.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "plume"
        components.host = "search"
        components.queryItems = [URLQueryItem(name: "q", value: cleanQuery)]
        return components.url
    }

    public static func smartViewURL(_ view: SmartFolder) -> URL? {
        var components = URLComponents()
        components.scheme = "plume"
        components.host = "view"
        components.path = "/\(view.rawValue)"
        return components.url
    }

    public static func composeURL(
        to: String = "",
        cc: String = "",
        bcc: String = "",
        subject: String = "",
        body: String = ""
    ) -> URL? {
        var components = URLComponents()
        components.scheme = "plume"
        components.host = "compose"

        var items: [URLQueryItem] = []
        let cleanTo = PlumeDeepLinkParser.stripControlCharacters(to).trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCc = PlumeDeepLinkParser.stripControlCharacters(cc).trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBcc = PlumeDeepLinkParser.stripControlCharacters(bcc).trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSubject = PlumeDeepLinkParser.capCharacters(
            PlumeDeepLinkParser.stripControlCharacters(subject),
            maxLength: PlumeDeepLinkParser.maxSubjectLength
        )
        let cleanBody = PlumeDeepLinkParser.capUTF8Bytes(
            body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n"),
            maxBytes: PlumeDeepLinkParser.maxBodyBytes
        )

        if !cleanTo.isEmpty { items.append(URLQueryItem(name: "to", value: cleanTo)) }
        if !cleanCc.isEmpty { items.append(URLQueryItem(name: "cc", value: cleanCc)) }
        if !cleanBcc.isEmpty { items.append(URLQueryItem(name: "bcc", value: cleanBcc)) }
        if !cleanSubject.isEmpty { items.append(URLQueryItem(name: "subject", value: cleanSubject)) }
        if !cleanBody.isEmpty { items.append(URLQueryItem(name: "body", value: cleanBody)) }
        components.queryItems = items.isEmpty ? nil : items
        return components.url
    }
}

public enum MessageReferenceFormatter: Sendable {
    public static func format(
        id: String,
        accountId: String? = nil,
        subject: String,
        senderName: String,
        receivedDateText: String,
        emptySubjectFallback: String = "(No Subject)"
    ) -> MessageReference {
        let deepLink = PlumeDeepLinkBuilder.messageURLString(id: id, accountId: accountId)

        let flatSubject = flattenToSingleLine(subject)
        let resolvedSubject = flatSubject.isEmpty ? emptySubjectFallback : flatSubject
        let flatSender = flattenToSingleLine(senderName)
        let flatDate = flattenToSingleLine(receivedDateText)

        let escapedSubject = escapeMarkdownLinkLabel(resolvedSubject)
        let escapedSender = escapeMarkdownLinkLabel(flatSender)
        let markdownLabel = escapedSender.isEmpty
            ? escapedSubject
            : "\(escapedSubject) — \(escapedSender)"
        let markdownLink = "[\(markdownLabel)](\(deepLink))"

        let metadataParts = [flatSender, flatDate].filter { !$0.isEmpty }
        let metadataSuffix = metadataParts.isEmpty ? "" : " (\(metadataParts.joined(separator: ", ")))"
        let taskSnippet = "- [ ] \(resolvedSubject)\(metadataSuffix) — [Plume](\(deepLink))"

        return MessageReference(
            deepLink: deepLink,
            markdownLink: markdownLink,
            taskSnippet: taskSnippet
        )
    }

    public static func format(summary: MessageSummary, localeCode: String) -> MessageReference {
        let fallbackSubject = L10n.string("common.no_subject", localeCode: localeCode)
        let dateText = summary.date.formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: localeCode))
        )
        return format(
            id: summary.id,
            accountId: nil,
            subject: summary.subject,
            senderName: summary.from.displayLabel,
            receivedDateText: dateText,
            emptySubjectFallback: fallbackSubject
        )
    }

    public static func flattenToSingleLine(_ text: String) -> String {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
        let clean = PlumeDeepLinkParser.stripControlCharacters(normalized)
        return clean
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    public static func escapeMarkdownLinkLabel(_ text: String) -> String {
        let flat = flattenToSingleLine(text)
        return flat
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
            .replacingOccurrences(of: "(", with: "\\(")
            .replacingOccurrences(of: ")", with: "\\)")
    }
}
