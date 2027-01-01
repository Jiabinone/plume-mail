import CryptoKit
import Foundation
import PlumeModels

/// Deterministic, 100% offline cross-inbox credential & secret leak scanner,
/// zero-plaintext masker, and SHA-256 fingerprint deduplicator.
public enum CredentialLeakEngine: Sendable {

    private struct Candidate {
        let category: CredentialLeakCategory
        let severity: CredentialLeakSeverity
        let providerLabel: String
        let maskedPreview: String
        let normalizedMatch: String
        let utf16Range: NSRange
    }

    private struct TokenRule {
        let regex: NSRegularExpression?
        let category: CredentialLeakCategory
        let defaultSeverity: CredentialLeakSeverity
        let defaultProvider: String
        let fixedPrefix: String?
        let prefixLength: Int
        let minDistinctChars: Int
        let normalizePrefix: String
        let classify: (@Sendable (String) -> (String, CredentialLeakSeverity, String)?)?
    }

    // MARK: - Regexes

    private static let pemFullRegex = compile(
        #"-----BEGIN ((?:[A-Z0-9]+ )*)PRIVATE KEY-----([\s\S]{0,4096}?)-----END \1PRIVATE KEY-----"#
    )
    private static let pemTruncatedRegex = compile(
        #"-----BEGIN ((?:[A-Z0-9]+ )*)PRIVATE KEY-----([^\r\n]{0,200})"#
    )
    private static let dsnRegex = compile(
        #"(?i)\b(postgres(?:ql)?|mysql|mongodb(?:\+srv)?|rediss?)://([^\s:/@"'<>]+):([^\s/@"'<>]+)@([^\s/"'<>?#]+(?::\d{1,5})?(?:/[^\s"'<>?#]*)?)"#
    )
    private static let recoveryContextRegex = compile(
        #"(?i)(?:backup[ \t]+codes?|recovery[ \t]+codes?|two[- ]factor[ \t]+recovery|2fa[ \t]+(?:backup|recovery)|备用验证码|备用恢复码|恢复码|安全恢复码|应急代码)"#
    )
    private static let recoveryDashedCodeRegex = compile(
        #"\b([A-Za-z0-9]{4,6}-[A-Za-z0-9]{4,6}(?:-[A-Za-z0-9]{4,6})?)\b"#
    )
    private static let recoveryAlnumCodeRegex = compile(
        #"(?<![A-Za-z0-9-])(?=[A-Za-z0-9]{8,10}(?![A-Za-z0-9-]))(?=[A-Za-z0-9]*[0-9])(?=[A-Za-z0-9]*[A-Za-z])[A-Za-z0-9]{8,10}\b"#
    )

    private static let tokenRules: [TokenRule] = [
        TokenRule(
            regex: compile(#"\b((?:AKIA|ASIA)[0-9A-Z]{16})\b"#),
            category: .cloudAccessKey, defaultSeverity: .critical, defaultProvider: "AWS Access Key",
            fixedPrefix: nil, prefixLength: 4, minDistinctChars: 5, normalizePrefix: "", classify: nil
        ),
        TokenRule(
            regex: compile(#"\b(LTAI[0-9A-Za-z]{16,22})\b"#),
            category: .cloudAccessKey, defaultSeverity: .critical, defaultProvider: "Alibaba Cloud Access Key",
            fixedPrefix: "LTAI", prefixLength: 4, minDistinctChars: 5, normalizePrefix: "", classify: nil
        ),
        TokenRule(
            regex: compile(#"\b((?:sk|rk)_live_[0-9A-Za-z]{16,})\b"#),
            category: .apiKey, defaultSeverity: .critical, defaultProvider: "Stripe Live Key",
            fixedPrefix: nil, prefixLength: 8, minDistinctChars: 5, normalizePrefix: "", classify: nil
        ),
        TokenRule(
            regex: compile(#"\b(sk-(?:proj-|live-|svcacct-|ant-api\d*-)?[A-Za-z0-9_-]{20,})\b"#),
            category: .apiKey, defaultSeverity: .high, defaultProvider: "OpenAI / Secret API Key",
            fixedPrefix: nil, prefixLength: 3, minDistinctChars: 5, normalizePrefix: "",
            classify: { classifySkPrefix($0) }
        ),
        TokenRule(
            regex: compile(#"\b((?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,})\b"#),
            category: .apiKey, defaultSeverity: .high, defaultProvider: "GitHub Token",
            fixedPrefix: nil, prefixLength: 4, minDistinctChars: 5, normalizePrefix: "", classify: nil
        ),
        TokenRule(
            regex: compile(#"\b(github_pat_[A-Za-z0-9_]{20,})\b"#),
            category: .apiKey, defaultSeverity: .high, defaultProvider: "GitHub Token",
            fixedPrefix: "github_pat_", prefixLength: 11, minDistinctChars: 5, normalizePrefix: "", classify: nil
        ),
        TokenRule(
            regex: compile(#"\b(xox[baprs]-[0-9A-Za-z-]{12,})\b"#),
            category: .apiKey, defaultSeverity: .high, defaultProvider: "Slack Token",
            fixedPrefix: nil, prefixLength: 5, minDistinctChars: 5, normalizePrefix: "", classify: nil
        ),
        TokenRule(
            regex: compile(#"\b(SG\.[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,})\b"#),
            category: .apiKey, defaultSeverity: .high, defaultProvider: "SendGrid API Key",
            fixedPrefix: "SG.", prefixLength: 3, minDistinctChars: 5, normalizePrefix: "", classify: nil
        ),
        TokenRule(
            regex: compile(#"\b(AIza[0-9A-Za-z_-]{20,})\b"#),
            category: .apiKey, defaultSeverity: .high, defaultProvider: "Google API Key",
            fixedPrefix: "AIza", prefixLength: 4, minDistinctChars: 5, normalizePrefix: "", classify: nil
        ),
        TokenRule(
            regex: compile(#"\b(eyJ[A-Za-z0-9_-]{8,}\.eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,})\b"#),
            category: .bearerOrJwt, defaultSeverity: .high, defaultProvider: "JWT Token",
            fixedPrefix: "eyJ", prefixLength: 3, minDistinctChars: 6, normalizePrefix: "", classify: nil
        ),
        TokenRule(
            regex: compile(#"(?i)\bBearer[ \t]+([A-Za-z0-9._~+/=-]{16,})\b"#),
            category: .bearerOrJwt, defaultSeverity: .high, defaultProvider: "Bearer Token",
            fixedPrefix: "Bearer ", prefixLength: 7, minDistinctChars: 5, normalizePrefix: "bearer:",
            classify: { token in
                if token.hasPrefix("eyJ") && token.split(separator: ".").count == 3 {
                    return nil
                }
                return ("Bearer Token", .high, "Bearer ")
            }
        ),
    ]

    private static let placeholderTokens: [String] = [
        "your_api_key", "your-api-key", "your_key", "your-key", "your_token",
        "your_secret", "your_password", "your-password", "placeholder", "changeme",
        "change_me", "example", "sample", "dummy", "redacted", "insert_key",
        "replace_me", "fake_key", "test_only", "xxxx", "000000", "111111",
        "******", "••••",
    ]

    private static let dsnPlaceholderPasswords: Set<String> = [
        "pass", "password", "passwd", "pwd", "secret", "changeme", "change_me",
        "example", "placeholder", "dummy", "test", "your_password", "your-password",
        "user", "root", "none", "null", "xxx", "xxxx", "123456",
    ]

    private static let recoveryPlaceholderCodes: Set<String> = [
        "0000-0000", "1111-1111", "1234-5678", "abcd-efgh", "xxxx-xxxx",
        "00000-00000", "11111-11111", "aaaaa-aaaaa", "12345-67890",
    ]

    // MARK: - Fingerprinting

    /// Computes a deterministic SHA-256 hex prefix (24 chars) without retaining plaintext.
    public static func fingerprint(
        messageId: String,
        category: CredentialLeakCategory,
        normalizedMatch: String
    ) -> String {
        let input = "\(messageId):\(category.rawValue):\(normalizedMatch)"
        let digest = SHA256.hash(data: Data(input.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return String(hex.prefix(24))
    }

    // MARK: - Scanning

    /// Scans cached message metadata/snippets plus optional full bodies across accounts & folders.
    public static func scanMessages(
        _ messages: [MessageSummary],
        bodiesByMessageId: [String: String] = [:],
        states: [String: CredentialLeakStatus] = [:]
    ) -> [CredentialLeakFinding] {
        var dedupedByFingerprint: [String: CredentialLeakFinding] = [:]

        for msg in messages {
            let trimmedId = msg.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedId.isEmpty else { continue }

            let lowerFolder = msg.folderPath.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if lowerFolder == "trash" || lowerFolder == "spam" || lowerFolder == "junk" {
                continue
            }

            let senderAddr = msg.from.address.trimmingCharacters(in: .whitespacesAndNewlines)
            var targets: [(String, CredentialLeakMatchLocation)] = [
                (msg.subject, .subject),
                (msg.snippet, .snippet),
            ]
            if let body = bodiesByMessageId[trimmedId], !body.isEmpty {
                targets.append((body, .body))
            }

            for (text, location) in targets {
                let findings = scanText(
                    text,
                    messageId: trimmedId,
                    accountId: msg.accountId,
                    folderPath: msg.folderPath,
                    subject: msg.subject,
                    senderAddr: senderAddr,
                    receivedAtTs: msg.dateTs,
                    matchLocation: location,
                    states: states
                )
                for finding in findings {
                    if let existing = dedupedByFingerprint[finding.fingerprint] {
                        if shouldReplace(existing: existing, with: finding) {
                            dedupedByFingerprint[finding.fingerprint] = finding
                        }
                    } else {
                        dedupedByFingerprint[finding.fingerprint] = finding
                    }
                }
            }
        }

        return sortFindings(Array(dedupedByFingerprint.values))
    }

    /// Scans a single text field for credential leaks and returns deduplicated findings.
    public static func scanText(
        _ text: String,
        messageId: String,
        accountId: String = "",
        folderPath: String = "INBOX",
        subject: String = "",
        senderAddr: String = "",
        receivedAtTs: Int64 = 0,
        matchLocation: CredentialLeakMatchLocation = .body,
        states: [String: CredentialLeakStatus] = [:]
    ) -> [CredentialLeakFinding] {
        guard !text.isEmpty else { return [] }
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)

        var candidates: [Candidate] = []
        collectPrivateKeys(in: text, nsText: nsText, fullRange: fullRange, into: &candidates)
        collectConnectionStrings(nsText: nsText, fullRange: fullRange, into: &candidates)
        collectTokenRules(in: text, nsText: nsText, fullRange: fullRange, into: &candidates)
        collectRecoveryCodes(nsText: nsText, fullRange: fullRange, into: &candidates)

        let resolved = resolveOverlaps(candidates)
        var byFingerprint: [String: CredentialLeakFinding] = [:]

        for candidate in resolved {
            let fp = fingerprint(messageId: messageId, category: candidate.category, normalizedMatch: candidate.normalizedMatch)
            let status = states[fp] ?? states[fp.lowercased()] ?? .active
            let finding = CredentialLeakFinding(
                fingerprint: fp, messageId: messageId, accountId: accountId, folderPath: folderPath,
                subject: subject, senderAddr: senderAddr, receivedAtTs: receivedAtTs,
                category: candidate.category, severity: candidate.severity, providerLabel: candidate.providerLabel,
                maskedPreview: candidate.maskedPreview, matchLocation: matchLocation, status: status, isDemoSample: false
            )
            if let existing = byFingerprint[fp] {
                if shouldReplace(existing: existing, with: finding) {
                    byFingerprint[fp] = finding
                }
            } else {
                byFingerprint[fp] = finding
            }
        }

        return sortFindings(Array(byFingerprint.values))
    }

    // MARK: - Filtering & Sorting

    public static func filterFindings(
        _ findings: [CredentialLeakFinding],
        status: CredentialLeakStatus? = nil,
        category: CredentialLeakCategory? = nil,
        query: String = ""
    ) -> [CredentialLeakFinding] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return findings.filter { finding in
            if let status, finding.status != status { return false }
            if let category, finding.category != category { return false }
            if !trimmedQuery.isEmpty {
                let haystack = [
                    finding.providerLabel, finding.subject, finding.senderAddr,
                    finding.fingerprint, finding.maskedPreview, finding.folderPath, finding.accountId,
                ].joined(separator: "\n").lowercased()
                if !haystack.contains(trimmedQuery) { return false }
            }
            return true
        }
    }

    public static func sortFindings(_ findings: [CredentialLeakFinding]) -> [CredentialLeakFinding] {
        findings.sorted { lhs, rhs in
            if lhs.severity != rhs.severity { return lhs.severity > rhs.severity }
            if lhs.receivedAtTs != rhs.receivedAtTs { return lhs.receivedAtTs > rhs.receivedAtTs }
            return lhs.fingerprint < rhs.fingerprint
        }
    }

    // MARK: - Demo Showcase Samples (Zero Plaintext)

    /// Provides 5 high-fidelity pre-masked showcase findings for `--demo` mode when no live matches exist.
    public static func demoShowcaseFindings(
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        localeCode: String = "en",
        states: [String: CredentialLeakStatus] = [:]
    ) -> [CredentialLeakFinding] {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        typealias Seed = (
            fp: String, messageId: String, accountId: String, folder: String,
            en: String, zh: String, sender: String, offset: Int64,
            cat: CredentialLeakCategory, sev: CredentialLeakSeverity,
            provider: String, masked: String, loc: CredentialLeakMatchLocation
        )

        let seeds: [Seed] = [
            ("9a3f1c8d40e27b1105c83a9e", "demo:work:INBOX:leak-1", "demo-work", "INBOX",
             "Prod checkout hotfix — temporary Stripe key", "生产支付热修 — 临时 Stripe 密钥配置",
             "devops@acme-cloud.io", 7_200, .apiKey, .critical, "Stripe Live Key", "sk_live_••••7f4c", .body),
            ("4e8b2109fa77c3d21b604e18", "demo:work:Sent:leak-2", "demo-work", "Sent",
             "Re: S3 artifact bucket IAM credentials", "回复：S3 构建产物存储桶 IAM 访问密钥",
             "alex.lin@acme-cloud.io", 86_400, .cloudAccessKey, .critical, "AWS Access Key", "AKIA••••MPLE", .body),
            ("c17d9044be52a81f39d0227b", "demo:work:INBOX:leak-3", "demo-work", "INBOX",
             "Staging read-replica connection URI", "预发只读库连接串与迁移说明",
             "dba-alerts@acme-cloud.io", 172_800, .connectionString, .critical, "PostgreSQL DSN", "postgres://app:••••@db.prod.internal:5432", .snippet),
            ("7b20e55a19d34f8c6a1109e4", "demo:personal:Sent:leak-4", "demo-personal", "Sent",
             "CI runner personal access token rotation", "CI Runner GitHub 个人访问令牌轮换",
             "alex@personal.dev", 345_600, .apiKey, .high, "GitHub Token", "ghp_••••8e1a", .body),
            ("f52a89c1304e7d6b2891ac03", "demo:personal:INBOX:leak-5", "demo-personal", "INBOX",
             "Cloudflare & GitHub 2FA recovery backup codes", "Cloudflare 与 GitHub 两步验证备用恢复码清单",
             "security-vault@personal.dev", 604_800, .recoveryCodes, .medium, "2FA Recovery Codes", "2FA ×6 ••••9k2p", .body),
        ]

        let mapped = seeds.map { s in
            CredentialLeakFinding(
                fingerprint: s.fp, messageId: s.messageId, accountId: s.accountId, folderPath: s.folder,
                subject: isZh ? s.zh : s.en, senderAddr: s.sender, receivedAtTs: max(0, nowTs - s.offset),
                category: s.cat, severity: s.sev, providerLabel: s.provider, maskedPreview: s.masked,
                matchLocation: s.loc, status: states[s.fp] ?? .active, isDemoSample: true
            )
        }
        return sortFindings(mapped)
    }

    // MARK: - Category Collectors

    private static func collectPrivateKeys(
        in text: String,
        nsText: NSString,
        fullRange: NSRange,
        into out: inout [Candidate]
    ) {
        var matchedRanges: [NSRange] = []

        if let regex = pemFullRegex {
            for match in regex.matches(in: text, options: [], range: fullRange) {
                let kind = nsText.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                let body = nsText.substring(with: match.range(at: 2))
                guard !isPlaceholderPrivateKeyBody(body) else { continue }
                let compactBody = body.filter { !$0.isWhitespace }
                guard compactBody.count >= 12 else { continue }

                let headerText = kind.isEmpty ? "-----BEGIN PRIVATE KEY-----" : "-----BEGIN \(kind) PRIVATE KEY-----"
                out.append(Candidate(
                    category: .privateKey,
                    severity: .critical,
                    providerLabel: privateKeyLabel(kind: kind),
                    maskedPreview: "\(headerText) ••••\(String(compactBody.suffix(4)))",
                    normalizedMatch: "pem:\(kind):\(compactBody)",
                    utf16Range: match.range
                ))
                matchedRanges.append(match.range)
            }
        }

        if let regex = pemTruncatedRegex {
            for match in regex.matches(in: text, options: [], range: fullRange) {
                if matchedRanges.contains(where: { NSIntersectionRange($0, match.range).length > 0 }) { continue }
                let kind = nsText.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                let tail = nsText.substring(with: match.range(at: 2))
                guard !isPlaceholderPrivateKeyBody(tail) else { continue }
                let compactTail = tail.filter { !$0.isWhitespace }
                let suffix = compactTail.count >= 4 ? String(compactTail.suffix(4)) : ""
                let headerText = kind.isEmpty ? "-----BEGIN PRIVATE KEY-----" : "-----BEGIN \(kind) PRIVATE KEY-----"
                out.append(Candidate(
                    category: .privateKey,
                    severity: .critical,
                    providerLabel: privateKeyLabel(kind: kind),
                    maskedPreview: suffix.isEmpty ? "\(headerText) ••••" : "\(headerText) ••••\(suffix)",
                    normalizedMatch: "pem_trunc:\(kind):\(compactTail)",
                    utf16Range: match.range
                ))
            }
        }
    }

    private static func collectConnectionStrings(
        nsText: NSString,
        fullRange: NSRange,
        into out: inout [Candidate]
    ) {
        guard let regex = dsnRegex else { return }
        let rawText = nsText as String
        for match in regex.matches(in: rawText, options: [], range: fullRange) {
            let scheme = nsText.substring(with: match.range(at: 1)).lowercased()
            let user = nsText.substring(with: match.range(at: 2))
            let password = nsText.substring(with: match.range(at: 3))
            let hostAndPath = nsText.substring(with: match.range(at: 4))

            guard isNonPlaceholderDsnPassword(password) else { continue }
            guard !isPlaceholderSecret(user + ":" + password, minDistinctChars: 3) || password.count >= 6 else { continue }

            let provider: String = switch scheme {
            case "postgres", "postgresql": "PostgreSQL DSN"
            case "mysql": "MySQL DSN"
            case "mongodb", "mongodb+srv": "MongoDB DSN"
            case "redis", "rediss": "Redis DSN"
            default: "Database DSN"
            }

            out.append(Candidate(
                category: .connectionString,
                severity: .critical,
                providerLabel: provider,
                maskedPreview: "\(scheme)://\(user):••••@\(hostAndPath)",
                normalizedMatch: "\(scheme)://\(user):\(password)@\(hostAndPath)",
                utf16Range: match.range
            ))
        }
    }

    private static func collectTokenRules(
        in text: String,
        nsText: NSString,
        fullRange: NSRange,
        into out: inout [Candidate]
    ) {
        for rule in tokenRules {
            guard let regex = rule.regex else { continue }
            for match in regex.matches(in: text, options: [], range: fullRange) {
                let value = nsText.substring(with: match.range(at: 1))
                guard !isPlaceholderSecret(value, minDistinctChars: rule.minDistinctChars) else { continue }

                let label: String
                let severity: CredentialLeakSeverity
                let prefix: String
                if let classify = rule.classify {
                    guard let classified = classify(value) else { continue }
                    (label, severity, prefix) = classified
                } else {
                    label = rule.defaultProvider
                    severity = rule.defaultSeverity
                    prefix = rule.fixedPrefix ?? String(value.prefix(rule.prefixLength))
                }

                let preview = "\(prefix)••••\(String(value.suffix(4)))"
                out.append(Candidate(
                    category: rule.category,
                    severity: severity,
                    providerLabel: label,
                    maskedPreview: preview,
                    normalizedMatch: "\(rule.normalizePrefix)\(value)",
                    utf16Range: match.range(at: 1)
                ))
            }
        }
    }

    private static func collectRecoveryCodes(
        nsText: NSString,
        fullRange: NSRange,
        into out: inout [Candidate]
    ) {
        guard let contextRegex = recoveryContextRegex else { return }
        let rawText = nsText as String
        let contextMatches = contextRegex.matches(in: rawText, options: [], range: fullRange)
        guard !contextMatches.isEmpty else { return }

        var coveredUntil = 0
        for contextMatch in contextMatches {
            let start = max(0, contextMatch.range.location - 40)
            if contextMatch.range.location < coveredUntil { continue }
            let length = min(nsText.length - start, 560)
            let windowText = nsText.substring(with: NSRange(location: start, length: length))
            let windowNs = windowText as NSString
            let windowFull = NSRange(location: 0, length: windowNs.length)

            var codes: [String] = []
            var seenLower = Set<String>()

            if let dashed = recoveryDashedCodeRegex {
                for m in dashed.matches(in: windowText, options: [], range: windowFull) {
                    let code = windowNs.substring(with: m.range(at: 1))
                    let lower = code.lowercased()
                    guard !recoveryPlaceholderCodes.contains(lower),
                          !isPlaceholderSecret(code, minDistinctChars: 3),
                          !seenLower.contains(lower) else { continue }
                    seenLower.insert(lower)
                    codes.append(code)
                }
            }

            if codes.count < 2, let alnum = recoveryAlnumCodeRegex {
                for m in alnum.matches(in: windowText, options: [], range: windowFull) {
                    let code = windowNs.substring(with: m.range)
                    let lower = code.lowercased()
                    guard !isPlaceholderSecret(code, minDistinctChars: 4),
                          !seenLower.contains(lower) else { continue }
                    seenLower.insert(lower)
                    codes.append(code)
                }
            }

            guard codes.count >= 2 else { continue }
            coveredUntil = start + length
            let sortedNorm = codes.map { $0.lowercased() }.sorted().joined(separator: ",")
            let last4 = String(codes.last!.suffix(4))
            out.append(Candidate(
                category: .recoveryCodes,
                severity: .medium,
                providerLabel: "2FA Recovery Codes",
                maskedPreview: "2FA ×\(codes.count) ••••\(last4)",
                normalizedMatch: "recovery:\(sortedNorm)",
                utf16Range: contextMatch.range
            ))
        }
    }

    // MARK: - Guardrails & Deduplication

    private static func isPlaceholderPrivateKeyBody(_ body: String) -> Bool {
        let lower = body.lowercased()
        return placeholderTokens.contains { lower.contains($0) }
    }

    private static func isNonPlaceholderDsnPassword(_ password: String) -> Bool {
        let trimmed = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3 else { return false }
        if (trimmed.hasPrefix("<") && trimmed.hasSuffix(">"))
            || (trimmed.hasPrefix("{") && trimmed.hasSuffix("}"))
            || trimmed.hasPrefix("${") {
            return false
        }
        let lower = trimmed.lowercased()
        if dsnPlaceholderPasswords.contains(lower) || Set(lower).count <= 1 {
            return false
        }
        return !placeholderTokens.contains { lower.contains($0) }
    }

    private static func isPlaceholderSecret(_ value: String, minDistinctChars: Int) -> Bool {
        let lower = value.lowercased()
        if placeholderTokens.contains(where: { lower.contains($0) }) { return true }
        let alnum = lower.filter { $0.isLetter || $0.isNumber }
        return Set(alnum).count < minDistinctChars
    }

    private static func privateKeyLabel(kind: String) -> String {
        let upper = kind.uppercased()
        if upper.contains("OPENSSH") { return "OpenSSH Private Key" }
        if upper.contains("RSA") { return "RSA Private Key" }
        if upper.contains("EC") { return "EC Private Key" }
        if upper.contains("DSA") { return "DSA Private Key" }
        return "PEM Private Key"
    }

    private static func classifySkPrefix(_ value: String) -> (String, CredentialLeakSeverity, String) {
        if value.hasPrefix("sk-ant-") { return ("Anthropic API Key", .critical, "sk-ant-") }
        if value.hasPrefix("sk-proj-") { return ("OpenAI API Key", .critical, "sk-proj-") }
        if value.hasPrefix("sk-svcacct-") { return ("OpenAI Service Key", .critical, "sk-svcacct-") }
        if value.hasPrefix("sk-live-") { return ("Live Secret Key", .critical, "sk-live-") }
        return ("OpenAI / Secret API Key", .high, "sk-")
    }

    private static func resolveOverlaps(_ candidates: [Candidate]) -> [Candidate] {
        let sorted = candidates.sorted { lhs, rhs in
            if lhs.category.priority != rhs.category.priority { return lhs.category.priority > rhs.category.priority }
            if lhs.utf16Range.length != rhs.utf16Range.length { return lhs.utf16Range.length > rhs.utf16Range.length }
            return lhs.utf16Range.location < rhs.utf16Range.location
        }

        var accepted: [Candidate] = []
        for candidate in sorted {
            if !accepted.contains(where: { NSIntersectionRange($0.utf16Range, candidate.utf16Range).length > 0 }) {
                accepted.append(candidate)
            }
        }
        return accepted
    }

    private static func shouldReplace(existing: CredentialLeakFinding, with incoming: CredentialLeakFinding) -> Bool {
        if incoming.severity != existing.severity { return incoming.severity > existing.severity }
        return incoming.matchLocation.priority > existing.matchLocation.priority
    }

    private static func compile(_ pattern: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: [])
    }
}
