import Foundation
import PlumeModels

/// Deterministic, 100% offline registration & email alias footprint engine.
///
/// Scans cached inbox metadata across accounts for strong account-lifecycle signals
/// (onboarding, email verification, 2FA, login alerts, password resets), normalizes
/// multi-level notification subdomains to root service domains, maps `+tag` aliases,
/// and provides demo showcase records.
public enum ServiceFootprintEngine: Sendable {

    // MARK: - Signal Dictionaries

    private static let welcomeSignals: [String] = [
        "welcome to ", "verify your email", "verify email address", "confirm your email",
        "confirm your account", "activate your account", "account created", "account has been created",
        "complete your registration", "finish setting up your account", "thanks for signing up",
        "thank you for signing up", "welcome aboard",
        "欢迎使用", "欢迎加入", "欢迎注册", "验证您的邮箱", "验证邮箱", "激活账号",
        "激活您的账号", "激活账户", "注册成功", "邮箱确认", "确认您的邮箱", "完成注册",
    ]

    private static let strictVerificationSignals: [String] = [
        "verify your email", "verify email address", "confirm your email", "confirm your account",
        "activate your account", "account created", "account has been created", "complete your registration",
        "验证您的邮箱", "验证邮箱", "激活账号", "激活您的账号", "激活账户",
        "注册成功", "邮箱确认", "确认您的邮箱", "完成注册",
    ]

    private static let securitySignals: [String] = [
        "password reset", "reset your password", "reset password", "forgot your password",
        "new sign-in", "new sign in", "new login", "unusual sign-in", "unusual login",
        "security alert", "two-factor", "two factor", "2fa", "multi-factor", "mfa",
        "verification code", "one-time passcode", "one-time password", "passkey",
        "login alert", "recovery code", "backup code",
        "重置密码", "找回密码", "密码重置", "新设备登录", "异地登录", "安全提醒",
        "安全警报", "登录提醒", "登录通知", "两步验证", "双重验证", "通行密钥", "验证码", "动态密码",
    ]

    private static let marketingNoiseMarkers: [String] = [
        "newsletter", "weekly digest", "monthly digest", "daily digest",
        "周报", "月报", "双周报", "% off", "flash sale", "promo code",
        "coupon code", "black friday", "cyber monday", "限时折扣", "特惠促销",
    ]

    private static let personalWebmailDomains: Set<String> = [
        "gmail.com", "googlemail.com", "yahoo.com", "yahoo.co.jp", "yahoo.co.uk",
        "outlook.com", "hotmail.com", "live.com", "msn.com", "icloud.com", "me.com",
        "mac.com", "qq.com", "foxmail.com", "163.com", "126.com", "yeah.net",
        "sina.com", "sohu.com", "proton.me", "protonmail.com", "pm.me",
        "fastmail.com", "hey.com", "aol.com", "zoho.com",
    ]

    private static let twoPartPublicSuffixes: Set<String> = [
        "co.uk", "org.uk", "ac.uk", "gov.uk", "me.uk",
        "com.cn", "net.cn", "org.cn", "gov.cn", "edu.cn",
        "com.hk", "com.tw", "com.au", "net.au", "org.au",
        "co.jp", "ne.jp", "or.jp", "com.sg", "com.br",
        "co.kr", "co.nz", "co.in", "co.za", "com.mx",
    ]

    // MARK: - Unified Known Services Table

    private static let knownServices: [String: (name: String, category: ServiceCategory)] = [
        // Dev & Cloud
        "github.com": ("GitHub", .devCloud), "gitlab.com": ("GitLab", .devCloud),
        "bitbucket.org": ("Bitbucket", .devCloud), "aws.amazon.com": ("AWS", .devCloud),
        "cloudflare.com": ("Cloudflare", .devCloud), "vercel.com": ("Vercel", .devCloud),
        "netlify.com": ("Netlify", .devCloud), "heroku.com": ("Heroku", .devCloud),
        "digitalocean.com": ("DigitalOcean", .devCloud), "linode.com": ("Linode", .devCloud),
        "hetzner.com": ("Hetzner", .devCloud), "supabase.com": ("Supabase", .devCloud),
        "planetscale.com": ("PlanetScale", .devCloud), "neon.tech": ("Neon", .devCloud),
        "railway.app": ("Railway", .devCloud), "fly.io": ("Fly.io", .devCloud),
        "render.com": ("Render", .devCloud), "linear.app": ("Linear", .devCloud),
        "sentry.io": ("Sentry", .devCloud), "datadoghq.com": ("Datadog", .devCloud),
        "docker.com": ("Docker", .devCloud), "npmjs.com": ("npm", .devCloud),
        "pypi.org": ("PyPI", .devCloud), "crates.io": ("crates.io", .devCloud),
        "aliyun.com": ("阿里云 / Alibaba Cloud", .devCloud), "alibabacloud.com": ("Alibaba Cloud", .devCloud),
        "tencentcloud.com": ("腾讯云", .devCloud), "huaweicloud.com": ("华为云", .devCloud),
        "qiniu.com": ("七牛云", .devCloud), "namecheap.com": ("Namecheap", .devCloud),
        "porkbun.com": ("Porkbun", .devCloud), "godaddy.com": ("GoDaddy", .devCloud),
        "twilio.com": ("Twilio", .devCloud), "resend.com": ("Resend", .devCloud),
        "postmarkapp.com": ("Postmark", .devCloud), "sendgrid.net": ("SendGrid", .devCloud),
        // AI Tools
        "openai.com": ("OpenAI", .aiTools), "chatgpt.com": ("ChatGPT", .aiTools),
        "anthropic.com": ("Anthropic", .aiTools), "claude.ai": ("Claude", .aiTools),
        "cursor.com": ("Cursor", .aiTools), "cursor.sh": ("Cursor", .aiTools),
        "huggingface.co": ("Hugging Face", .aiTools), "midjourney.com": ("Midjourney", .aiTools),
        "perplexity.ai": ("Perplexity", .aiTools), "replicate.com": ("Replicate", .aiTools),
        "runwayml.com": ("Runway", .aiTools), "elevenlabs.io": ("ElevenLabs", .aiTools),
        "cohere.com": ("Cohere", .aiTools), "mistral.ai": ("Mistral", .aiTools),
        "deepseek.com": ("DeepSeek", .aiTools), "moonshot.cn": ("Moonshot", .aiTools),
        "minimax.io": ("MiniMax", .aiTools), "zhipuai.cn": ("智谱 AI", .aiTools),
        "poe.com": ("Poe", .aiTools), "stability.ai": ("Stability AI", .aiTools),
        // Finance & Bank
        "stripe.com": ("Stripe", .financeBank), "wise.com": ("Wise", .financeBank),
        "mercury.com": ("Mercury", .financeBank), "paypal.com": ("PayPal", .financeBank),
        "brex.com": ("Brex", .financeBank), "ramp.com": ("Ramp", .financeBank),
        "revolut.com": ("Revolut", .financeBank), "chase.com": ("Chase", .financeBank),
        "bankofamerica.com": ("Bank of America", .financeBank), "citibank.com": ("Citibank", .financeBank),
        "hsbc.com": ("HSBC", .financeBank), "cmbchina.com": ("招商银行", .financeBank),
        "icbc.com.cn": ("工商银行", .financeBank), "alipay.com": ("支付宝", .financeBank),
        "coinbase.com": ("Coinbase", .financeBank), "kraken.com": ("Kraken", .financeBank),
        "binance.com": ("Binance", .financeBank), "schwab.com": ("Charles Schwab", .financeBank),
        "fidelity.com": ("Fidelity", .financeBank), "robinhood.com": ("Robinhood", .financeBank),
        "paddle.com": ("Paddle", .financeBank), "lemonsqueezy.com": ("Lemon Squeezy", .financeBank),
        // Productivity
        "notion.so": ("Notion", .productivity), "figma.com": ("Figma", .productivity),
        "slack.com": ("Slack", .productivity), "zoom.us": ("Zoom", .productivity),
        "google.com": ("Google", .productivity), "1password.com": ("1Password", .productivity),
        "bitwarden.com": ("Bitwarden", .productivity), "atlassian.com": ("Atlassian", .productivity),
        "trello.com": ("Trello", .productivity), "asana.com": ("Asana", .productivity),
        "clickup.com": ("ClickUp", .productivity), "monday.com": ("monday.com", .productivity),
        "dropbox.com": ("Dropbox", .productivity), "box.com": ("Box", .productivity),
        "raycast.com": ("Raycast", .productivity), "obsidian.md": ("Obsidian", .productivity),
        "miro.com": ("Miro", .productivity), "loom.com": ("Loom", .productivity),
        "calendly.com": ("Calendly", .productivity), "airtable.com": ("Airtable", .productivity),
        "feishu.cn": ("飞书", .productivity), "larksuite.com": ("Lark", .productivity),
        "dingtalk.com": ("钉钉", .productivity),
        // Work SaaS
        "salesforce.com": ("Salesforce", .workSaas), "hubspot.com": ("HubSpot", .workSaas),
        "zendesk.com": ("Zendesk", .workSaas), "intercom.io": ("Intercom", .workSaas),
        "intercom.com": ("Intercom", .workSaas), "rippling.com": ("Rippling", .workSaas),
        "gusto.com": ("Gusto", .workSaas), "deel.com": ("Deel", .workSaas),
        "workday.com": ("Workday", .workSaas), "docusign.com": ("DocuSign", .workSaas),
        "docusign.net": ("DocuSign", .workSaas), "okta.com": ("Okta", .workSaas),
        "auth0.com": ("Auth0", .workSaas), "shopify.com": ("Shopify", .workSaas),
        "mailchimp.com": ("Mailchimp", .workSaas), "mixpanel.com": ("Mixpanel", .workSaas),
        "amplitude.com": ("Amplitude", .workSaas), "segment.com": ("Segment", .workSaas),
        "freshworks.com": ("Freshworks", .workSaas),
        // Shopping & Travel
        "amazon.com": ("Amazon", .shoppingTravel), "ebay.com": ("eBay", .shoppingTravel),
        "taobao.com": ("淘宝", .shoppingTravel), "tmall.com": ("天猫", .shoppingTravel),
        "jd.com": ("京东", .shoppingTravel), "pinduoduo.com": ("拼多多", .shoppingTravel),
        "apple.com": ("Apple", .shoppingTravel), "uber.com": ("Uber", .shoppingTravel),
        "lyft.com": ("Lyft", .shoppingTravel), "airbnb.com": ("Airbnb", .shoppingTravel),
        "booking.com": ("Booking.com", .shoppingTravel), "expedia.com": ("Expedia", .shoppingTravel),
        "trip.com": ("Trip.com", .shoppingTravel), "ctrip.com": ("携程", .shoppingTravel),
        "12306.cn": ("铁路 12306", .shoppingTravel), "delta.com": ("Delta", .shoppingTravel),
        "united.com": ("United", .shoppingTravel), "marriott.com": ("Marriott", .shoppingTravel),
        "hilton.com": ("Hilton", .shoppingTravel), "doordash.com": ("DoorDash", .shoppingTravel),
        "instacart.com": ("Instacart", .shoppingTravel),
        // Social & Community
        "x.com": ("X", .socialCommunity), "twitter.com": ("X (Twitter)", .socialCommunity),
        "reddit.com": ("Reddit", .socialCommunity), "discord.com": ("Discord", .socialCommunity),
        "linkedin.com": ("LinkedIn", .socialCommunity), "instagram.com": ("Instagram", .socialCommunity),
        "facebook.com": ("Facebook", .socialCommunity), "meta.com": ("Meta", .socialCommunity),
        "threads.net": ("Threads", .socialCommunity), "bsky.app": ("Bluesky", .socialCommunity),
        "mastodon.social": ("Mastodon", .socialCommunity), "tiktok.com": ("TikTok", .socialCommunity),
        "youtube.com": ("YouTube", .socialCommunity), "twitch.tv": ("Twitch", .socialCommunity),
        "bilibili.com": ("哔哩哔哩", .socialCommunity), "xiaohongshu.com": ("小红书", .socialCommunity),
        "zhihu.com": ("知乎", .socialCommunity), "weibo.com": ("微博", .socialCommunity),
        "substack.com": ("Substack", .socialCommunity), "medium.com": ("Medium", .socialCommunity),
        "v2ex.com": ("V2EX", .socialCommunity), "ycombinator.com": ("Hacker News", .socialCommunity),
    ]

    // MARK: - Domain & Alias Helpers

    /// Normalizes a sender email or host string (including multi-level notification subdomains
    /// and common two-part public suffixes such as `.co.uk` / `.com.cn`) to its root service domain.
    public static func normalizeServiceDomain(fromEmailOrHost raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return nil }

        let hostPart: String
        if let atIndex = trimmed.lastIndex(of: "@") {
            hostPart = String(trimmed[trimmed.index(after: atIndex)...])
        } else {
            hostPart = trimmed
        }

        let cleanedHost = hostPart.trimmingCharacters(in: CharacterSet(charactersIn: " <>[]()\"'."))
        guard !cleanedHost.isEmpty, cleanedHost.contains("."), !cleanedHost.contains(" ") else {
            return nil
        }

        if cleanedHost == "aws.amazon.com" || cleanedHost.hasSuffix(".aws.amazon.com") {
            return "aws.amazon.com"
        }

        let labels = cleanedHost.split(separator: ".").map(String.init).filter { !$0.isEmpty }
        guard labels.count >= 2 else { return nil }

        let suffix2 = "\(labels[labels.count - 2]).\(labels[labels.count - 1])"
        if labels.count >= 3 && twoPartPublicSuffixes.contains(suffix2) {
            return "\(labels[labels.count - 3]).\(suffix2)"
        }
        return suffix2
    }

    /// Parses an email address and extracts optional `+tag` sub-addressing metadata.
    public static func parseEmailAlias(_ rawEmail: String) -> (email: String, isPlusAlias: Bool, plusTag: String?) {
        let normalized = rawEmail
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "<>\"'"))
            .lowercased()
        guard let atIdx = normalized.firstIndex(of: "@") else {
            return (normalized, false, nil)
        }
        let local = String(normalized[..<atIdx])
        if let plusIdx = local.firstIndex(of: "+") {
            let beforePlus = local[..<plusIdx]
            let tag = String(local[local.index(after: plusIdx)...])
            if !beforePlus.isEmpty && !tag.isEmpty {
                return (normalized, true, tag)
            }
        }
        return (normalized, false, nil)
    }

    /// Strips `+tag` from an email address so `alice+dev@fastmail.com` matches `alice@fastmail.com`.
    public static func baseEmailAddress(_ rawEmail: String) -> String {
        let parsed = parseEmailAlias(rawEmail)
        guard let atIdx = parsed.email.firstIndex(of: "@"),
              let plusIdx = parsed.email[..<atIdx].firstIndex(of: "+") else {
            return parsed.email
        }
        return String(parsed.email[..<plusIdx]) + String(parsed.email[atIdx...])
    }

    /// Returns a clean brand display name for a normalized service domain.
    public static func displayName(forNormalizedDomain domain: String) -> String {
        let norm = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let known = knownServices[norm] {
            return known.name
        }
        let firstLabel = norm.split(separator: ".").first.map(String.init) ?? norm
        let words = firstLabel
            .split(whereSeparator: { $0 == "-" || $0 == "_" })
            .map { part -> String in
                guard let first = part.first else { return "" }
                return first.uppercased() + part.dropFirst()
            }
            .filter { !$0.isEmpty }
        return words.isEmpty ? norm : words.joined(separator: " ")
    }

    /// Categorizes a service domain (with keyword fallback on domain/subject/snippet).
    public static func categorize(domain: String, subject: String = "", snippet: String = "") -> ServiceCategory {
        let norm = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = knownServices[norm] {
            return exact.category
        }

        let context = "\(norm) \(subject) \(snippet)".lowercased()
        if containsAny(context, ["bank", "pay", "card", "billing", "invoice", "wallet", "brokerage", "银行", "支付", "证券", "账单"]) {
            return .financeBank
        }
        if containsAny(context, ["openai", "anthropic", "claude", "copilot", "llm", "huggingface", "ai.", ".ai", "大模型", "智能体"]) {
            return .aiTools
        }
        if containsAny(context, ["github", "gitlab", "cloud", "deploy", "devops", "kubernetes", "docker", "api", "sdk", "registry", "开发者", "云服务"]) {
            return .devCloud
        }
        if containsAny(context, ["workspace", "notion", "figma", "calendar", "notes", "collaboration", "协同", "办公"]) {
            return .productivity
        }
        if containsAny(context, ["crm", "erp", "hr", "payroll", "sso", "saas", "enterprise", "企业"]) {
            return .workSaas
        }
        if containsAny(context, ["shop", "store", "order", "flight", "hotel", "travel", "delivery", "商城", "订单", "出行", "机票", "酒店"]) {
            return .shoppingTravel
        }
        if containsAny(context, ["forum", "community", "social", "club", "社区", "论坛"]) {
            return .socialCommunity
        }
        return .other
    }

    // MARK: - Signal Evaluation & Scanning

    public struct SignalAssessment: Sendable, Equatable {
        public let isAccountSignal: Bool
        public let hasWelcomeSignal: Bool
        public let hasSecuritySignal: Bool
        public let hasPasswordResetSignal: Bool
    }

    public static func evaluateSignals(for message: MessageSummary) -> SignalAssessment {
        let folder = message.folderPath.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if message.isDraft || folder == "trash" || folder == "spam" || folder == "junk" {
            return SignalAssessment(isAccountSignal: false, hasWelcomeSignal: false, hasSecuritySignal: false, hasPasswordResetSignal: false)
        }

        let subjectLower = message.subject.lowercased()
        let combined = "\(subjectLower)\n\(message.snippet.lowercased())"

        let hasOtpMetadata = !(message.otpCode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            || !(message.otpService?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let hasSecurityMatch = hasOtpMetadata || containsAny(combined, securitySignals)
        let hasPasswordReset = containsAny(combined, [
            "password reset", "reset your password", "reset password", "forgot your password",
            "重置密码", "找回密码", "密码重置",
        ])
        let hasStrictVerification = containsAny(combined, strictVerificationSignals)
        let hasWelcomeMatch = containsAny(combined, welcomeSignals)

        let hasMarketingNoise = message.category == .newsletters
            || message.category == .promotions
            || containsAny(subjectLower, marketingNoiseMarkers)

        if hasMarketingNoise && !hasSecurityMatch && !hasStrictVerification {
            return SignalAssessment(isAccountSignal: false, hasWelcomeSignal: false, hasSecuritySignal: false, hasPasswordResetSignal: false)
        }

        return SignalAssessment(
            isAccountSignal: hasWelcomeMatch || hasSecurityMatch,
            hasWelcomeSignal: hasWelcomeMatch,
            hasSecuritySignal: hasSecurityMatch,
            hasPasswordResetSignal: hasPasswordReset
        )
    }

    public static func scan(
        messages: [MessageSummary],
        accounts: [AccountInfo] = [],
        statusOverrides: [String: ServiceMigrationStatus] = [:]
    ) -> [ServiceAccountRecord] {
        let accountById = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })
        let accountBaseEmails = Set(accounts.map { baseEmailAddress($0.email.address) }.filter { $0.contains("@") })

        struct Acc {
            var domain: String
            var aliases: Set<String> = []
            var accountIds: Set<String> = []
            var firstSeenTs: Int64
            var lastActivityTs: Int64
            var emailCount: Int = 0
            var securitySignalCount: Int = 0
            var hasPasswordResetSignal: Bool = false
            var hasWelcomeSignal: Bool = false
            var latestMessageId: String
            var latestSubject: String
            var latestSnippet: String
        }

        var buckets: [String: Acc] = [:]

        for msg in messages {
            guard let domain = normalizeServiceDomain(fromEmailOrHost: msg.from.address),
                  !personalWebmailDomains.contains(domain) else { continue }
            let signal = evaluateSignals(for: msg)
            guard signal.isAccountSignal else { continue }

            let aliases = extractRecipientAliases(for: msg, accountById: accountById, accountBaseEmails: accountBaseEmails)

            if var existing = buckets[domain] {
                existing.aliases.formUnion(aliases)
                if !msg.accountId.isEmpty { existing.accountIds.insert(msg.accountId) }
                existing.firstSeenTs = min(existing.firstSeenTs, msg.dateTs)
                if msg.dateTs > existing.lastActivityTs || (msg.dateTs == existing.lastActivityTs && msg.id > existing.latestMessageId) {
                    existing.lastActivityTs = msg.dateTs
                    existing.latestMessageId = msg.id
                    existing.latestSubject = msg.subject
                    existing.latestSnippet = msg.snippet
                }
                existing.emailCount += 1
                if signal.hasSecuritySignal { existing.securitySignalCount += 1 }
                if signal.hasPasswordResetSignal { existing.hasPasswordResetSignal = true }
                if signal.hasWelcomeSignal { existing.hasWelcomeSignal = true }
                buckets[domain] = existing
            } else {
                var acc = Acc(
                    domain: domain, firstSeenTs: msg.dateTs, lastActivityTs: msg.dateTs,
                    latestMessageId: msg.id, latestSubject: msg.subject, latestSnippet: msg.snippet
                )
                acc.aliases.formUnion(aliases)
                if !msg.accountId.isEmpty { acc.accountIds.insert(msg.accountId) }
                acc.emailCount = 1
                acc.securitySignalCount = signal.hasSecuritySignal ? 1 : 0
                acc.hasPasswordResetSignal = signal.hasPasswordResetSignal
                acc.hasWelcomeSignal = signal.hasWelcomeSignal
                buckets[domain] = acc
            }
        }

        let records = buckets.values.map { acc in
            ServiceAccountRecord(
                id: acc.domain,
                serviceDomain: acc.domain,
                displayName: displayName(forNormalizedDomain: acc.domain),
                category: categorize(domain: acc.domain, subject: acc.latestSubject, snippet: acc.latestSnippet),
                aliasesUsed: acc.aliases.sorted(),
                accountIds: acc.accountIds.sorted(),
                firstSeenTs: acc.firstSeenTs,
                lastActivityTs: acc.lastActivityTs,
                emailCount: acc.emailCount,
                securitySignalCount: acc.securitySignalCount,
                hasPasswordResetSignal: acc.hasPasswordResetSignal,
                hasWelcomeSignal: acc.hasWelcomeSignal,
                latestMessageId: acc.latestMessageId,
                latestSubject: acc.latestSubject,
                migrationStatus: statusOverrides[acc.domain] ?? .unreviewed,
                isDemoSample: false
            )
        }
        return sortRecords(records)
    }

    /// Combines live scan results with `--demo` showcase records when demo mode is active.
    public static func effectiveRecords(
        messages: [MessageSummary],
        accounts: [AccountInfo],
        statusOverrides: [String: ServiceMigrationStatus],
        isDemoActive: Bool,
        localeCode: String
    ) -> (records: [ServiceAccountRecord], usesDemoShowcase: Bool) {
        let live = scan(messages: messages, accounts: accounts, statusOverrides: statusOverrides)
        guard isDemoActive else { return (live, false) }
        if live.isEmpty {
            return (demoShowcaseRecords(localeCode: localeCode, statusOverrides: statusOverrides), true)
        }
        if live.count < 3 {
            let existing = Set(live.map(\.serviceDomain))
            let extras = demoShowcaseRecords(localeCode: localeCode, statusOverrides: statusOverrides)
                .filter { !existing.contains($0.serviceDomain) }
            return (sortRecords(live + extras), true)
        }
        return (live, false)
    }

    private static func extractRecipientAliases(
        for message: MessageSummary,
        accountById: [String: AccountInfo],
        accountBaseEmails: Set<String>
    ) -> [String] {
        let validRecipients = message.to.map { parseEmailAlias($0.address).email }.filter { $0.contains("@") && !$0.contains(" ") }
        if !validRecipients.isEmpty {
            if !accountBaseEmails.isEmpty {
                let owned = validRecipients.filter { accountBaseEmails.contains(baseEmailAddress($0)) }
                if !owned.isEmpty { return Array(Set(owned)).sorted() }
            }
            return Array(Set(validRecipients)).sorted()
        }
        if let fallback = accountById[message.accountId]?.email.address {
            let parsed = parseEmailAlias(fallback).email
            if parsed.contains("@") { return [parsed] }
        }
        return []
    }

    // MARK: - Grouping, Filtering & Summary

    public static func sortRecords(_ records: [ServiceAccountRecord]) -> [ServiceAccountRecord] {
        records.sorted { lhs, rhs in
            if lhs.lastActivityTs != rhs.lastActivityTs { return lhs.lastActivityTs > rhs.lastActivityTs }
            return lhs.serviceDomain < rhs.serviceDomain
        }
    }

    public static func filterRecords(
        _ records: [ServiceAccountRecord],
        category: ServiceCategory? = nil,
        status: ServiceMigrationStatus? = nil,
        query: String = ""
    ) -> [ServiceAccountRecord] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return records.filter { rec in
            if let category, rec.category != category { return false }
            if let status, rec.migrationStatus != status { return false }
            if !trimmed.isEmpty {
                let haystack = [
                    rec.displayName, rec.serviceDomain, rec.latestSubject,
                    rec.aliasesUsed.joined(separator: " "), rec.accountIds.joined(separator: " "),
                ].joined(separator: "\n").lowercased()
                if !haystack.contains(trimmed) { return false }
            }
            return true
        }
    }

    public static func groupByAlias(_ records: [ServiceAccountRecord]) -> [AliasExposureBucket] {
        var servicesByAlias: [String: [ServiceAccountRecord]] = [:]
        for record in records {
            for alias in record.aliasesUsed {
                let parsed = parseEmailAlias(alias)
                guard !parsed.email.isEmpty else { continue }
                servicesByAlias[parsed.email, default: []].append(record)
            }
        }
        return servicesByAlias.map { alias, services in
            let parsed = parseEmailAlias(alias)
            let sorted = sortRecords(services)
            return AliasExposureBucket(
                aliasEmail: parsed.email, isPlusAlias: parsed.isPlusAlias, plusTag: parsed.plusTag,
                serviceCount: sorted.count, services: sorted
            )
        }.sorted { lhs, rhs in
            if lhs.serviceCount != rhs.serviceCount { return lhs.serviceCount > rhs.serviceCount }
            if lhs.isPlusAlias != rhs.isPlusAlias { return lhs.isPlusAlias && !rhs.isPlusAlias }
            return lhs.aliasEmail < rhs.aliasEmail
        }
    }

    public static func summarize(_ records: [ServiceAccountRecord]) -> ServiceFootprintSummary {
        guard !records.isEmpty else { return .empty }
        var uniqueAliasSet = Set<String>()
        var plusAliasSet = Set<String>()
        var withSecurity = 0, unreviewed = 0, keep = 0, migrate = 0, close = 0

        for record in records {
            for alias in record.aliasesUsed {
                let parsed = parseEmailAlias(alias)
                guard !parsed.email.isEmpty else { continue }
                uniqueAliasSet.insert(parsed.email)
                if parsed.isPlusAlias { plusAliasSet.insert(parsed.email) }
            }
            if record.securitySignalCount > 0 { withSecurity += 1 }
            switch record.migrationStatus {
            case .unreviewed: unreviewed += 1
            case .keep: keep += 1
            case .migrate: migrate += 1
            case .close: close += 1
            }
        }
        let ratio = Double(keep + migrate + close) / Double(records.count)
        return ServiceFootprintSummary(
            totalServices: records.count, uniqueAliases: uniqueAliasSet.count,
            plusAliasCount: plusAliasSet.count, withSecurityCount: withSecurity,
            unreviewedCount: unreviewed, keepCount: keep, migrateCount: migrate,
            closeCount: close, completionRatio: ratio
        )
    }

    // MARK: - Demo Showcase Samples

    public static func demoShowcaseRecords(
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        localeCode: String = "en",
        statusOverrides: [String: ServiceMigrationStatus] = [:]
    ) -> [ServiceAccountRecord] {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        typealias Seed = (
            domain: String, nameEn: String, nameZh: String, category: ServiceCategory,
            aliases: [String], accounts: [String], firstOffset: Int64, lastOffset: Int64,
            emails: Int, security: Int, reset: Bool, welcome: Bool,
            msgId: String, subjectEn: String, subjectZh: String, defaultStatus: ServiceMigrationStatus
        )
        let seeds: [Seed] = [
            ("github.com", "GitHub", "GitHub", .devCloud, ["alice+dev@plume.demo", "alice@old-studio.io"], ["demo-work"],
             18_000_000, 3_600, 9, 4, false, true, "demo-svc-github",
             "[GitHub] New passkey added and 2FA verified", "[GitHub] 已新增通行密钥并通过两步验证", .keep),
            ("cloudflare.com", "Cloudflare", "Cloudflare", .devCloud, ["alice+dev@plume.demo"], ["demo-work"],
             15_000_000, 14_400, 6, 3, true, true, "demo-svc-cloudflare",
             "Cloudflare Security Alert: DNS & Zero Trust login from macOS", "Cloudflare 安全提醒：macOS 新设备登录 Zero Trust", .keep),
            ("openai.com", "OpenAI", "OpenAI", .aiTools, ["alice+ai@plume.demo"], ["demo-work"],
             9_000_000, 28_800, 5, 2, false, true, "demo-svc-openai",
             "Verify your email to activate OpenAI API organization", "验证您的邮箱以激活 OpenAI API 组织账号", .migrate),
            ("stripe.com", "Stripe", "Stripe", .financeBank, ["alice+billing@plume.demo"], ["demo-work"],
             22_000_000, 43_200, 7, 3, true, true, "demo-svc-stripe",
             "Stripe 2FA verification code & payout bank confirmation", "Stripe 两步验证动态码与结算账户确认", .keep),
            ("notion.so", "Notion", "Notion", .productivity, ["alice+saas@plume.demo", "alice@old-studio.io"], ["demo-personal"],
             12_000_000, 86_400, 4, 1, false, true, "demo-svc-notion",
             "Welcome to Notion — confirm your workspace email", "欢迎使用 Notion — 请确认工作区绑定邮箱", .migrate),
            ("linear.app", "Linear", "Linear", .devCloud, ["alice+saas@plume.demo"], ["demo-work"],
             7_500_000, 172_800, 3, 1, false, true, "demo-svc-linear",
             "Your Linear magic login link and workspace setup", "您的 Linear 登录验证码与团队空间初始化", .unreviewed),
            ("vercel.com", "Vercel", "Vercel", .devCloud, ["alice+dev@plume.demo"], ["demo-work"],
             6_000_000, 259_200, 4, 2, false, true, "demo-svc-vercel",
             "New login to Vercel Dashboard from San Francisco", "Vercel 控制台新设备登录通知", .close),
            ("cmbchina.com", "China Merchants Bank", "招商银行", .financeBank, ["alice@plume.demo"], ["demo-personal"],
             25_000_000, 345_600, 5, 4, true, false, "demo-svc-cmb",
             "CMB Online Banking security verification code & login alert", "招商银行一网通登录提醒与安全验证码", .keep),
        ]

        return sortRecords(seeds.map { s in
            ServiceAccountRecord(
                id: s.domain, serviceDomain: s.domain, displayName: isZh ? s.nameZh : s.nameEn,
                category: s.category, aliasesUsed: s.aliases, accountIds: s.accounts,
                firstSeenTs: max(0, nowTs - s.firstOffset), lastActivityTs: max(0, nowTs - s.lastOffset),
                emailCount: s.emails, securitySignalCount: s.security,
                hasPasswordResetSignal: s.reset, hasWelcomeSignal: s.welcome,
                latestMessageId: s.msgId, latestSubject: isZh ? s.subjectZh : s.subjectEn,
                migrationStatus: statusOverrides[s.domain] ?? s.defaultStatus, isDemoSample: true
            )
        })
    }

    private static func containsAny(_ haystack: String, _ needles: [String]) -> Bool {
        needles.contains { haystack.contains($0) }
    }
}
