import Foundation

public struct ProviderUIProfile: Sendable {
    public let id: String
    public let shortBadgeText: String?
    public let symbolName: String?
    public let emailPlaceholder: String
    public let domainHint: String
    public let secretLabelKey: String
    public let helpURL: URL?
    public let recommendsProxyHint: Bool

    public init(
        id: String,
        shortBadgeText: String?,
        symbolName: String?,
        emailPlaceholder: String,
        domainHint: String,
        secretLabelKey: String,
        helpURL: URL?,
        recommendsProxyHint: Bool
    ) {
        self.id = id
        self.shortBadgeText = shortBadgeText
        self.symbolName = symbolName
        self.emailPlaceholder = emailPlaceholder
        self.domainHint = domainHint
        self.secretLabelKey = secretLabelKey
        self.helpURL = helpURL
        self.recommendsProxyHint = recommendsProxyHint
    }
}

public enum AccountOnboardingHelper {
    public static func profile(for presetId: String) -> ProviderUIProfile {
        switch presetId {
        case "gmail":
            return ProviderUIProfile(
                id: "gmail",
                shortBadgeText: "G",
                symbolName: nil,
                emailPlaceholder: "name@gmail.com",
                domainHint: "gmail.com",
                secretLabelKey: "onboarding.secret.gmail",
                helpURL: URL(string: "https://myaccount.google.com/apppasswords"),
                recommendsProxyHint: true
            )
        case "outlook":
            return ProviderUIProfile(
                id: "outlook",
                shortBadgeText: "365",
                symbolName: nil,
                emailPlaceholder: "name@outlook.com",
                domainHint: "outlook.com",
                secretLabelKey: "onboarding.oauth.client_id",
                helpURL: URL(string: "https://portal.azure.com/#view/Microsoft_AAD_RegisteredApps/ApplicationsListBlade"),
                recommendsProxyHint: true
            )
        case "icloud":
            return ProviderUIProfile(
                id: "icloud",
                shortBadgeText: nil,
                symbolName: "icloud.fill",
                emailPlaceholder: "name@icloud.com",
                domainHint: "icloud.com / me.com",
                secretLabelKey: "onboarding.secret.icloud",
                helpURL: URL(string: "https://account.apple.com/account/manage"),
                recommendsProxyHint: false
            )
        case "qq":
            return ProviderUIProfile(
                id: "qq",
                shortBadgeText: "QQ",
                symbolName: nil,
                emailPlaceholder: "123456@qq.com",
                domainHint: "qq.com / foxmail.com",
                secretLabelKey: "onboarding.secret.qq",
                helpURL: URL(string: "https://mail.qq.com"),
                recommendsProxyHint: false
            )
        case "exmail":
            return ProviderUIProfile(
                id: "exmail",
                shortBadgeText: "EX",
                symbolName: nil,
                emailPlaceholder: "name@company.com",
                domainHint: "exmail.qq.com",
                secretLabelKey: "onboarding.secret.exmail",
                helpURL: URL(string: "https://exmail.qq.com"),
                recommendsProxyHint: false
            )
        case "linuxdo":
            return ProviderUIProfile(
                id: "linuxdo",
                shortBadgeText: "LD",
                symbolName: nil,
                emailPlaceholder: "name@linux.do",
                domainHint: "linux.do",
                secretLabelKey: "onboarding.secret.linuxdo",
                helpURL: URL(string: "https://webmail.linux.do"),
                recommendsProxyHint: true
            )
        case "netease163":
            return ProviderUIProfile(
                id: "netease163",
                shortBadgeText: "163",
                symbolName: nil,
                emailPlaceholder: "name@163.com",
                domainHint: "163.com",
                secretLabelKey: "onboarding.secret.netease",
                helpURL: URL(string: "https://mail.163.com"),
                recommendsProxyHint: false
            )
        case "netease126":
            return ProviderUIProfile(
                id: "netease126",
                shortBadgeText: "126",
                symbolName: nil,
                emailPlaceholder: "name@126.com",
                domainHint: "126.com",
                secretLabelKey: "onboarding.secret.netease",
                helpURL: URL(string: "https://mail.126.com"),
                recommendsProxyHint: false
            )
        case "alimail":
            return ProviderUIProfile(
                id: "alimail",
                shortBadgeText: "Ali",
                symbolName: nil,
                emailPlaceholder: "name@company.com",
                domainHint: "qiye.aliyun.com",
                secretLabelKey: "onboarding.secret.alimail",
                helpURL: URL(string: "https://qiye.aliyun.com"),
                recommendsProxyHint: false
            )
        default:
            return ProviderUIProfile(
                id: "custom",
                shortBadgeText: nil,
                symbolName: "server.rack",
                emailPlaceholder: "name@example.com",
                domainHint: "IMAP / SMTP",
                secretLabelKey: "onboarding.secret.custom",
                helpURL: nil,
                recommendsProxyHint: false
            )
        }
    }

    public static func shortTitle(for preset: ProviderPreset, localeCode: String) -> String {
        let key = "preset.\(preset.id).short"
        let value = L10n.string(key, localeCode: localeCode)
        return value == key ? preset.localizedName(localeCode: localeCode) : value
    }

    private static let bundledIconPresetIds: Set<String> = [
        "gmail", "outlook", "icloud", "qq", "exmail", "linuxdo", "netease163", "netease126", "alimail",
    ]

    public static func providerIconURL(for presetId: String) -> URL? {
        guard bundledIconPresetIds.contains(presetId) else { return nil }
        let resourceName = "provider-\(presetId)"
        var candidates: [Bundle] = []
        if let resURL = Bundle.main.resourceURL?.appendingPathComponent("PlumeApple_PlumeModels.bundle"),
           let spmBundle = Bundle(url: resURL) {
            candidates.append(spmBundle)
        }
        candidates.append(Bundle.module)
        candidates.append(Bundle.main)
        for bundle in candidates {
            if let url = bundle.url(forResource: resourceName, withExtension: "png", subdirectory: "ProviderIcons")
                ?? bundle.url(forResource: resourceName, withExtension: "png") {
                return url
            }
        }
        return nil
    }

    public static func providerPresetId(
        forEmail email: String,
        protocolType: AccountProtocol,
        in presets: [ProviderPreset] = []
    ) -> String? {
        switch protocolType {
        case .microsoftGraph:
            return "outlook"
        case .gmailApi:
            return "gmail"
        case .imapSmtp, .jmap:
            break
        }
        if let matched = detectPreset(forEmail: email, in: presets),
           bundledIconPresetIds.contains(matched.id) {
            return matched.id
        }
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let atIdx = trimmed.lastIndex(of: "@") else { return nil }
        let domain = String(trimmed[trimmed.index(after: atIdx)...])
        switch domain {
        case "gmail.com", "googlemail.com":
            return "gmail"
        case "outlook.com", "hotmail.com", "live.com", "msn.com":
            return "outlook"
        case "icloud.com", "me.com", "mac.com":
            return "icloud"
        case "qq.com", "foxmail.com", "vip.qq.com":
            return "qq"
        case "exmail.qq.com":
            return "exmail"
        case "linux.do":
            return "linuxdo"
        case "163.com", "vip.163.com":
            return "netease163"
        case "126.com", "vip.126.com":
            return "netease126"
        case "aliyun.com":
            return "alimail"
        default:
            return nil
        }
    }

    public static func isValidEmail(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: { $0.isWhitespace }) else { return false }
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }
        let local = parts[0]
        let domain = parts[1]
        guard !local.isEmpty, !domain.isEmpty, domain.contains(".") else { return false }
        let labels = domain.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.allSatisfy({ !$0.isEmpty }), let tld = labels.last, tld.count >= 2 else { return false }
        return true
    }

    public static func parseRecipientAddress(_ raw: String) -> EmailAddress? {
        let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return nil }
        if let open = token.lastIndex(of: "<"),
           let close = token.lastIndex(of: ">"),
           open < close {
            let trailing = token[token.index(after: close)...]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard trailing.isEmpty else {
                return EmailAddress(name: nil, address: token)
            }
            var name = token[..<open]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if name.count >= 2, name.first == "\"", name.last == "\"" {
                name = String(name.dropFirst().dropLast())
                    .replacingOccurrences(of: "\\\"", with: "\"")
                    .replacingOccurrences(of: "\\\\", with: "\\")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                name = name
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let addr = token[token.index(after: open)..<close]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return EmailAddress(name: name.isEmpty ? nil : name, address: addr)
        }
        return EmailAddress(name: nil, address: token)
    }

    /// Splits a comma/semicolon-delimited recipient list while respecting RFC 5322
    /// double-quoted display names (e.g. `"Doe, Jane" <jane@acme.com>`) and angle-bracketed addresses.
    public static func splitRecipientList(_ raw: String) -> [String] {
        var segments: [String] = []
        var current = ""
        var inQuotes = false
        var escaped = false
        var angleDepth = 0

        for ch in raw {
            if escaped {
                current.append(ch)
                escaped = false
                continue
            }
            if ch == "\\" && inQuotes {
                current.append(ch)
                escaped = true
                continue
            }
            if ch == "\"" {
                inQuotes.toggle()
                current.append(ch)
                continue
            }
            if !inQuotes {
                if ch == "<" {
                    angleDepth += 1
                    current.append(ch)
                    continue
                }
                if ch == ">" && angleDepth > 0 {
                    angleDepth -= 1
                    current.append(ch)
                    continue
                }
                if (ch == "," || ch == ";") && angleDepth == 0 {
                    let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        segments.append(trimmed)
                    }
                    current = ""
                    continue
                }
            }
            current.append(ch)
        }

        let tail = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty {
            segments.append(tail)
        }
        return segments
    }

    /// Returns true if `raw` contains an unquoted, outside-angle-bracket `,` or `;` delimiter.
    public static func hasUnquotedRecipientDelimiter(_ raw: String) -> Bool {
        var inQuotes = false
        var escaped = false
        var angleDepth = 0

        for ch in raw {
            if escaped {
                escaped = false
                continue
            }
            if ch == "\\" && inQuotes {
                escaped = true
                continue
            }
            if ch == "\"" {
                inQuotes.toggle()
                continue
            }
            if !inQuotes {
                if ch == "<" {
                    angleDepth += 1
                } else if ch == ">" && angleDepth > 0 {
                    angleDepth -= 1
                } else if (ch == "," || ch == ";") && angleDepth == 0 {
                    return true
                }
            }
        }
        return false
    }

    /// Returns true if `raw` (ignoring trailing whitespace) ends with an unquoted,
    /// outside-angle-bracket `,` or `;` delimiter.
    public static func endsWithUnquotedRecipientDelimiter(_ raw: String) -> Bool {
        var inQuotes = false
        var escaped = false
        var angleDepth = 0
        var lastNonWhitespaceWasDelimiter = false

        for ch in raw {
            if escaped {
                escaped = false
                lastNonWhitespaceWasDelimiter = false
                continue
            }
            if ch == "\\" && inQuotes {
                escaped = true
                lastNonWhitespaceWasDelimiter = false
                continue
            }
            if ch == "\"" {
                inQuotes.toggle()
                lastNonWhitespaceWasDelimiter = false
                continue
            }
            if !inQuotes {
                if ch == "<" {
                    angleDepth += 1
                    lastNonWhitespaceWasDelimiter = false
                    continue
                }
                if ch == ">" && angleDepth > 0 {
                    angleDepth -= 1
                    lastNonWhitespaceWasDelimiter = false
                    continue
                }
                if (ch == "," || ch == ";") && angleDepth == 0 {
                    lastNonWhitespaceWasDelimiter = true
                    continue
                }
                if ch.isWhitespace {
                    continue
                }
            }
            lastNonWhitespaceWasDelimiter = false
        }

        return lastNonWhitespaceWasDelimiter
    }

    public static func parseRecipientAddresses(_ raw: String) -> [EmailAddress] {
        splitRecipientList(raw).compactMap { parseRecipientAddress($0) }
    }

    public static func detectPreset(forEmail email: String, in presets: [ProviderPreset]) -> ProviderPreset? {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let atIdx = trimmed.lastIndex(of: "@") else { return nil }
        let domain = String(trimmed[trimmed.index(after: atIdx)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !domain.isEmpty else { return nil }
        return presets.first { preset in
            preset.domains.contains { $0.lowercased() == domain }
        }
    }

    public static func suggestedPresetSwitch(
        forEmail email: String,
        currentPresetId: String,
        dismissedPresetId: String?,
        userEditedServer: Bool,
        in presets: [ProviderPreset]
    ) -> ProviderPreset? {
        guard !userEditedServer else { return nil }
        guard let matched = detectPreset(forEmail: email, in: presets),
              matched.id != currentPresetId,
              matched.id != dismissedPresetId else {
            return nil
        }
        return matched
    }

    public static func generateAccountId(email: String, existingIds: Set<String>) -> String {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let parts = trimmed.split(separator: "@", maxSplits: 1)
        let localRaw = parts.first.map(String.init) ?? "mail"
        let domainRaw = parts.count > 1 ? String(parts[1].split(separator: ".").first ?? "") : ""

        func slugify(_ s: String) -> String {
            let allowed = CharacterSet.alphanumerics
            let scalars = s.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
            return String(scalars)
                .split(separator: "-")
                .filter { !$0.isEmpty }
                .joined(separator: "-")
        }

        let localSlug = slugify(localRaw)
        let domainSlug = slugify(domainRaw)
        let base: String
        if !localSlug.isEmpty && !domainSlug.isEmpty {
            base = "\(localSlug)-\(domainSlug)"
        } else if !localSlug.isEmpty {
            base = localSlug
        } else {
            base = "mail"
        }

        if !existingIds.contains(base) {
            return base
        }
        var suffix = 2
        while existingIds.contains("\(base)-\(suffix)") {
            suffix += 1
        }
        return "\(base)-\(suffix)"
    }

    public static func defaultDisplayName(forEmail email: String, preset: ProviderPreset, localeCode: String) -> String {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if let atIdx = trimmed.firstIndex(of: "@") {
            let prefix = String(trimmed[..<atIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !prefix.isEmpty {
                return prefix
            }
        }
        return shortTitle(for: preset, localeCode: localeCode)
    }

    public static func friendlyErrorMessage(rawError: String, presetId: String, localeCode: String) -> String {
        let lower = rawError.lowercased()
        if lower.contains("auth")
            || lower.contains("login")
            || lower.contains("credential")
            || lower.contains("password")
            || lower.contains("535")
            || lower.contains("unauthorized")
            || lower.contains("invalid")
        {
            if presetId == "outlook" {
                return L10n.string("onboarding.error.auth_outlook", localeCode: localeCode)
            }
            return L10n.string("onboarding.error.auth", localeCode: localeCode)
        }
        if lower.contains("tls")
            || lower.contains("ssl")
            || lower.contains("cert")
            || lower.contains("handshake")
        {
            return L10n.string("onboarding.error.tls", localeCode: localeCode)
        }
        if lower.contains("timed out")
            || lower.contains("timeout")
            || lower.contains("refused")
            || lower.contains("dns")
            || lower.contains("lookup")
            || lower.contains("network")
            || lower.contains("eof")
            || lower.contains("reset")
            || lower.contains("unreachable")
        {
            if profile(for: presetId).recommendsProxyHint {
                return L10n.string("onboarding.error.network_proxy", localeCode: localeCode)
            }
            return L10n.string("onboarding.error.network", localeCode: localeCode)
        }
        return L10n.format("onboarding.error.generic", localeCode: localeCode, rawError)
    }
}
