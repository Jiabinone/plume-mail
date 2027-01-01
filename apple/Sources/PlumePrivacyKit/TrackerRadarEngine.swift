import Foundation
import PlumeModels

/// Pure, deterministic, zero-network attribution, exposure-grading, and export engine
/// for intercepted remote email tracking pixel hosts.
public enum TrackerRadarEngine: Sendable {
    /// Attribution rule mapping a normalized domain suffix to a known vendor network.
    public struct Rule: Sendable, Hashable {
        public let suffix: String
        public let vendorName: String
        public let category: TrackerVendorCategory
        public let risk: TrackerVendorRisk

        public init(
            suffix: String,
            vendorName: String,
            category: TrackerVendorCategory,
            risk: TrackerVendorRisk? = nil
        ) {
            self.suffix = suffix.lowercased()
            self.vendorName = vendorName
            self.category = category
            self.risk = risk ?? category.defaultRisk
        }
    }

    /// Multi-part public suffixes matching Rust `MULTIPART_PUBLIC_SUFFIXES`.
    private static let multipartPublicSuffixes: Set<String> = [
        "com.cn", "org.cn", "net.cn", "gov.cn", "edu.cn",
        "co.uk", "org.uk", "ac.uk", "co.jp", "com.au",
        "com.hk", "com.tw",
    ]

    /// 60+ built-in normalized tracking pixel & click-tracking domain suffix rules.
    /// Sorted longest-suffix-first so more specific subdomains match before broader suffixes.
    public static let rules: [Rule] = [
        // MARK: - ESP & Delivery Infrastructure
        Rule(suffix: "sendgrid.net", vendorName: "SendGrid", category: .espDelivery),
        Rule(suffix: "sendgrid.com", vendorName: "SendGrid", category: .espDelivery),
        Rule(suffix: "mailgun.org", vendorName: "Mailgun", category: .espDelivery),
        Rule(suffix: "mailgun.net", vendorName: "Mailgun", category: .espDelivery),
        Rule(suffix: "mailgun.com", vendorName: "Mailgun", category: .espDelivery),
        Rule(suffix: "postmarkapp.com", vendorName: "Postmark", category: .espDelivery),
        Rule(suffix: "pstmrk.it", vendorName: "Postmark", category: .espDelivery),
        Rule(suffix: "sparkpostmail.com", vendorName: "SparkPost", category: .espDelivery),
        Rule(suffix: "spmailtechno.com", vendorName: "SparkPost", category: .espDelivery),
        Rule(suffix: "amazonses.com", vendorName: "Amazon SES", category: .espDelivery),
        Rule(suffix: "awstrack.me", vendorName: "Amazon SES", category: .espDelivery),
        Rule(suffix: "brevo.com", vendorName: "Brevo", category: .espDelivery),
        Rule(suffix: "sendinblue.com", vendorName: "Brevo", category: .espDelivery),
        Rule(suffix: "sibautomation.com", vendorName: "Brevo", category: .espDelivery),
        Rule(suffix: "mailjet.com", vendorName: "Mailjet", category: .espDelivery),
        Rule(suffix: "mjt.lu", vendorName: "Mailjet", category: .espDelivery),
        Rule(suffix: "socketlabs.com", vendorName: "SocketLabs", category: .espDelivery),
        Rule(suffix: "elasticemail.com", vendorName: "ElasticEmail", category: .espDelivery),
        Rule(suffix: "smtp2go.com", vendorName: "SMTP2GO", category: .espDelivery),

        // MARK: - Marketing Automation & Newsletters
        Rule(suffix: "list-manage.com", vendorName: "Mailchimp", category: .marketingAutomation),
        Rule(suffix: "mailchimp.com", vendorName: "Mailchimp", category: .marketingAutomation),
        Rule(suffix: "mandrillapp.com", vendorName: "Mailchimp / Mandrill", category: .marketingAutomation),
        Rule(suffix: "mcusercontent.com", vendorName: "Mailchimp", category: .marketingAutomation),
        Rule(suffix: "klaviyomail.com", vendorName: "Klaviyo", category: .marketingAutomation),
        Rule(suffix: "klaviyo.com", vendorName: "Klaviyo", category: .marketingAutomation),
        Rule(suffix: "braze.com", vendorName: "Braze", category: .marketingAutomation),
        Rule(suffix: "appboy.com", vendorName: "Braze", category: .marketingAutomation),
        Rule(suffix: "hubspotemail.net", vendorName: "HubSpot", category: .marketingAutomation),
        Rule(suffix: "hubspotlinks.com", vendorName: "HubSpot", category: .marketingAutomation),
        Rule(suffix: "hubspot.net", vendorName: "HubSpot", category: .marketingAutomation),
        Rule(suffix: "hs-analytics.net", vendorName: "HubSpot", category: .marketingAutomation),
        Rule(suffix: "mktotracking.com", vendorName: "Marketo", category: .marketingAutomation),
        Rule(suffix: "mktoresp.com", vendorName: "Marketo", category: .marketingAutomation),
        Rule(suffix: "marketo.com", vendorName: "Marketo", category: .marketingAutomation),
        Rule(suffix: "pardot.com", vendorName: "Salesforce Pardot", category: .marketingAutomation),
        Rule(suffix: "exacttarget.com", vendorName: "Salesforce Marketing Cloud", category: .marketingAutomation),
        Rule(suffix: "salesforceiq.com", vendorName: "Salesforce", category: .marketingAutomation),
        Rule(suffix: "customeriomail.com", vendorName: "Customer.io", category: .marketingAutomation),
        Rule(suffix: "customer.io", vendorName: "Customer.io", category: .marketingAutomation),
        Rule(suffix: "activehosted.com", vendorName: "ActiveCampaign", category: .marketingAutomation),
        Rule(suffix: "activecampaign.com", vendorName: "ActiveCampaign", category: .marketingAutomation),
        Rule(suffix: "dripemail2.com", vendorName: "Drip", category: .marketingAutomation),
        Rule(suffix: "getdrip.com", vendorName: "Drip", category: .marketingAutomation),
        Rule(suffix: "createsend1.com", vendorName: "Campaign Monitor", category: .marketingAutomation),
        Rule(suffix: "createsend.com", vendorName: "Campaign Monitor", category: .marketingAutomation),
        Rule(suffix: "cmail19.com", vendorName: "Campaign Monitor", category: .marketingAutomation),
        Rule(suffix: "cmail20.com", vendorName: "Campaign Monitor", category: .marketingAutomation),
        Rule(suffix: "rs6.net", vendorName: "Constant Contact", category: .marketingAutomation),
        Rule(suffix: "constantcontact.com", vendorName: "Constant Contact", category: .marketingAutomation),
        Rule(suffix: "convertkit.com", vendorName: "ConvertKit", category: .marketingAutomation),
        Rule(suffix: "convertkit-mail.com", vendorName: "ConvertKit", category: .marketingAutomation),
        Rule(suffix: "convertkit-mail2.com", vendorName: "ConvertKit", category: .marketingAutomation),
        Rule(suffix: "substack.com", vendorName: "Substack", category: .marketingAutomation),
        Rule(suffix: "beehiiv.com", vendorName: "Beehiiv", category: .marketingAutomation),
        Rule(suffix: "intercom-mail.com", vendorName: "Intercom", category: .marketingAutomation),
        Rule(suffix: "intercom.io", vendorName: "Intercom", category: .marketingAutomation),
        Rule(suffix: "iterable.com", vendorName: "Iterable", category: .marketingAutomation),
        Rule(suffix: "sailthru.com", vendorName: "Sailthru", category: .marketingAutomation),
        Rule(suffix: "omnisend.com", vendorName: "Omnisend", category: .marketingAutomation),

        // MARK: - Sales Open-Tracking Spy Pixels
        Rule(suffix: "yesware.com", vendorName: "Yesware", category: .salesSpyPixel),
        Rule(suffix: "streak.com", vendorName: "Streak", category: .salesSpyPixel),
        Rule(suffix: "mailfoogae.appspot.com", vendorName: "Streak", category: .salesSpyPixel),
        Rule(suffix: "mailtrack.io", vendorName: "Mailtrack", category: .salesSpyPixel),
        Rule(suffix: "mltrk.io", vendorName: "Mailtrack", category: .salesSpyPixel),
        Rule(suffix: "mixmax.com", vendorName: "Mixmax", category: .salesSpyPixel),
        Rule(suffix: "apollo.io", vendorName: "Apollo", category: .salesSpyPixel),
        Rule(suffix: "apollomail.io", vendorName: "Apollo", category: .salesSpyPixel),
        Rule(suffix: "outreach.io", vendorName: "Outreach", category: .salesSpyPixel),
        Rule(suffix: "outrch.com", vendorName: "Outreach", category: .salesSpyPixel),
        Rule(suffix: "salesloft.com", vendorName: "Salesloft", category: .salesSpyPixel),
        Rule(suffix: "superhuman.com", vendorName: "Superhuman", category: .salesSpyPixel),
        Rule(suffix: "boomeranggmail.com", vendorName: "Boomerang", category: .salesSpyPixel),
        Rule(suffix: "bananatag.com", vendorName: "Bananatag", category: .salesSpyPixel),
        Rule(suffix: "toutapp.com", vendorName: "ToutApp", category: .salesSpyPixel),
        Rule(suffix: "polymail.io", vendorName: "Polymail", category: .salesSpyPixel),

        // MARK: - Analytics & Ad Retargeting Networks
        Rule(suffix: "mixpanel.com", vendorName: "Mixpanel", category: .analyticsAd),
        Rule(suffix: "mxpnl.com", vendorName: "Mixpanel", category: .analyticsAd),
        Rule(suffix: "amplitude.com", vendorName: "Amplitude", category: .analyticsAd),
        Rule(suffix: "segment.com", vendorName: "Segment", category: .analyticsAd),
        Rule(suffix: "segment.io", vendorName: "Segment", category: .analyticsAd),
        Rule(suffix: "litmus.com", vendorName: "Litmus", category: .analyticsAd),
        Rule(suffix: "emltrk.com", vendorName: "Litmus", category: .analyticsAd),
        Rule(suffix: "google-analytics.com", vendorName: "Google Analytics", category: .analyticsAd),
        Rule(suffix: "googletagmanager.com", vendorName: "Google Analytics", category: .analyticsAd),
        Rule(suffix: "facebook.com", vendorName: "Meta Pixel", category: .analyticsAd),
        Rule(suffix: "fbcdn.net", vendorName: "Meta Pixel", category: .analyticsAd),
        Rule(suffix: "doubleclick.net", vendorName: "DoubleClick", category: .analyticsAd),
        Rule(suffix: "googlesyndication.com", vendorName: "Google Ads", category: .analyticsAd),
        Rule(suffix: "criteo.com", vendorName: "Criteo", category: .analyticsAd),
        Rule(suffix: "criteo.net", vendorName: "Criteo", category: .analyticsAd),
        Rule(suffix: "liveintent.com", vendorName: "LiveIntent", category: .analyticsAd),
        Rule(suffix: "liadm.com", vendorName: "LiveIntent", category: .analyticsAd),
        Rule(suffix: "powerinbox.com", vendorName: "PowerInbox", category: .analyticsAd),
        Rule(suffix: "movableink.com", vendorName: "Movable Ink", category: .analyticsAd),
        Rule(suffix: "returnpath.net", vendorName: "Validity / Return Path", category: .analyticsAd),
        Rule(suffix: "adsrvr.org", vendorName: "The Trade Desk", category: .analyticsAd),
    ].sorted { lhs, rhs in
        if lhs.suffix.count != rhs.suffix.count {
            return lhs.suffix.count > rhs.suffix.count
        }
        return lhs.suffix < rhs.suffix
    }

    /// Normalizes a hostname for matching and display.
    public static func normalizeHost(_ rawHost: String) -> String {
        rawHost
            .trimmingCharacters(in: CharacterSet(charactersIn: ". ").union(.whitespacesAndNewlines))
            .lowercased()
    }

    /// Attributes a tracker hostname to a vendor network using strict subdomain boundary matching
    /// (`host == suffix || host.hasSuffix("." + suffix)`), preventing spoofing such as `evil-sendgrid.net`.
    public static func attribute(host rawHost: String) -> TrackerVendorAttribution {
        let host = normalizeHost(rawHost)
        guard !host.isEmpty,
              host.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              !host.contains("/"),
              !host.contains(":") else {
            return TrackerVendorAttribution(
                vendorName: "Unknown",
                matchedSuffix: nil,
                category: .unknown,
                risk: TrackerVendorCategory.unknown.defaultRisk
            )
        }

        for rule in rules where matchesSuffixBoundary(host: host, suffix: rule.suffix) {
            return TrackerVendorAttribution(
                vendorName: rule.vendorName,
                matchedSuffix: rule.suffix,
                category: rule.category,
                risk: rule.risk
            )
        }

        return TrackerVendorAttribution(
            vendorName: "Unknown",
            matchedSuffix: nil,
            category: .unknown,
            risk: TrackerVendorCategory.unknown.defaultRisk
        )
    }

    /// Strict subdomain boundary match: exact host or `<subdomain>.<suffix>`.
    public static func matchesSuffixBoundary(host: String, suffix: String) -> Bool {
        let cleanHost = normalizeHost(host)
        let cleanSuffix = normalizeHost(suffix)
        guard !cleanHost.isEmpty, !cleanSuffix.isEmpty else { return false }
        return cleanHost == cleanSuffix || cleanHost.hasSuffix("." + cleanSuffix)
    }

    /// Returns ordered policy lookup candidates from most-specific to least-specific,
    /// mirroring Rust `domain_lookup_candidates` and stopping before TLDs and multi-part public suffixes.
    public static func domainLookupCandidates(for host: String) -> [String] {
        let clean = normalizeHost(host)
        let labels = clean.split(separator: ".", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { !$0.isEmpty }
        guard labels.count >= 2 else { return [] }

        let lastTwo = "\(labels[labels.count - 2]).\(labels[labels.count - 1])"
        let minLabels = multipartPublicSuffixes.contains(lastTwo) ? 3 : 2
        guard labels.count >= minLabels else { return [] }

        return (0...(labels.count - minLabels)).map { start in
            labels[start...].joined(separator: ".")
        }
    }

    /// Resolves the highest-precedence local `DomainTrustPolicy` for a host (exact domain > parent domain).
    public static func resolvePolicy(
        for host: String,
        policiesByDomain: [String: DomainTrustPolicy]
    ) -> DomainTrustPolicy? {
        for candidate in domainLookupCandidates(for: host) {
            if let policy = policiesByDomain[candidate] {
                return policy
            }
        }
        return nil
    }

    /// Builds a complete `TrackerRadarReport` from `PrivacyShieldStats` and `DomainTrustPolicy` records.
    public static func buildReport(
        stats: PrivacyShieldStats,
        policies: [DomainTrustPolicy],
        isDemoSample: Bool = false
    ) -> TrackerRadarReport {
        // Deduplicate/merge hosts after normalization so counts never double-count or collide.
        var mergedStats: [String: (blocked: Int, messages: Int)] = [:]
        for item in stats.topTrackerHosts {
            let normalized = normalizeHost(item.host)
            guard !normalized.isEmpty else { continue }
            let blocked = max(0, item.blockedCount)
            let messages = max(0, item.messageCount)
            if let existing = mergedStats[normalized] {
                mergedStats[normalized] = (existing.blocked + blocked, existing.messages + messages)
            } else {
                mergedStats[normalized] = (blocked, messages)
            }
        }

        let totalHostBlocked = mergedStats.values.reduce(0) { $0 + $1.blocked }
        let effectiveTotalBlocked = max(max(0, stats.totalTrackersBlocked), totalHostBlocked)
        let shareDenominator = max(1, effectiveTotalBlocked)

        var policiesByDomain: [String: DomainTrustPolicy] = [:]
        for policy in policies {
            let key = normalizeHost(policy.domain)
            guard !key.isEmpty else { continue }
            if let existing = policiesByDomain[key] {
                if policy.updatedAtTs >= existing.updatedAtTs {
                    policiesByDomain[key] = policy
                }
            } else {
                policiesByDomain[key] = policy
            }
        }

        var hosts: [AttributedTrackerHost] = []
        hosts.reserveCapacity(mergedStats.count)

        for (host, counts) in mergedStats {
            let attribution = attribute(host: host)
            let matchedPolicy = resolvePolicy(for: host, policiesByDomain: policiesByDomain)
            let ratio = min(1.0, max(0.0, Double(counts.blocked) / Double(shareDenominator)))
            hosts.append(
                AttributedTrackerHost(
                    host: host,
                    vendorName: attribution.vendorName,
                    category: attribution.category,
                    risk: attribution.risk,
                    blockedCount: counts.blocked,
                    messageCount: counts.messages,
                    shareRatio: ratio,
                    currentPolicyLevel: matchedPolicy?.level,
                    matchedPolicyDomain: matchedPolicy?.domain
                )
            )
        }

        hosts.sort { lhs, rhs in
            if lhs.blockedCount != rhs.blockedCount {
                return lhs.blockedCount > rhs.blockedCount
            }
            if lhs.risk != rhs.risk {
                return lhs.risk > rhs.risk
            }
            return lhs.host < rhs.host
        }

        // Group hosts into vendor rollups without inflating totals.
        struct VendorKey: Hashable {
            let category: TrackerVendorCategory
            let vendorName: String
        }
        struct VendorAccumulator {
            var risk: TrackerVendorRisk
            var blockedCount: Int = 0
            var hostCount: Int = 0
            var messageCount: Int = 0
            var shareRatio: Double = 0.0
        }

        var vendorMap: [VendorKey: VendorAccumulator] = [:]
        var categoryCounts: [TrackerVendorCategory: Int] = [:]

        for host in hosts {
            categoryCounts[host.category, default: 0] += host.blockedCount
            let key = VendorKey(category: host.category, vendorName: host.vendorName)
            var acc = vendorMap[key] ?? VendorAccumulator(risk: host.risk)
            acc.risk = max(acc.risk, host.risk)
            acc.blockedCount += host.blockedCount
            acc.hostCount += 1
            acc.messageCount += host.messageCount
            acc.shareRatio = min(1.0, acc.shareRatio + host.shareRatio)
            vendorMap[key] = acc
        }

        let vendorRollups = vendorMap.map { key, acc in
            TrackerVendorRollup(
                vendorName: key.vendorName,
                category: key.category,
                risk: acc.risk,
                blockedCount: acc.blockedCount,
                hostCount: acc.hostCount,
                messageCount: acc.messageCount,
                shareRatio: acc.shareRatio
            )
        }.sorted { lhs, rhs in
            if lhs.blockedCount != rhs.blockedCount {
                return lhs.blockedCount > rhs.blockedCount
            }
            if lhs.risk != rhs.risk {
                return lhs.risk > rhs.risk
            }
            return lhs.vendorName < rhs.vendorName
        }

        let scanned = max(0, stats.messagesScanned)
        let withTrackers = max(0, stats.messagesWithTrackers)
        let exposureRate: Double = if scanned > 0 {
            min(1.0, max(0.0, Double(withTrackers) / Double(scanned)))
        } else if withTrackers > 0 {
            1.0
        } else {
            0.0
        }

        let salesSpyHits = categoryCounts[.salesSpyPixel] ?? 0
        let analyticsAdHits = categoryCounts[.analyticsAd] ?? 0
        let grade = computeGrade(
            exposureRate: exposureRate,
            salesSpyHits: salesSpyHits,
            analyticsAdHits: analyticsAdHits,
            totalTrackersBlocked: effectiveTotalBlocked
        )

        return TrackerRadarReport(
            totalTrackersBlocked: effectiveTotalBlocked,
            messagesScanned: scanned,
            messagesWithTrackers: withTrackers,
            exposureRate: exposureRate,
            uniqueNetworks: vendorRollups.count,
            grade: grade,
            hosts: hosts,
            vendorRollups: vendorRollups,
            categoryCounts: categoryCounts,
            isDemoSample: isDemoSample
        )
    }

    /// Deterministically computes an A–F privacy surveillance exposure grade from
    /// tracked message ratio, high-risk spy-pixel & ad-retargeting weight, and total blocked hits.
    public static func computeGrade(
        exposureRate: Double,
        salesSpyHits: Int,
        analyticsAdHits: Int,
        totalTrackersBlocked: Int
    ) -> TrackerExposureGrade {
        let clampedExposure = exposureRate.isFinite ? min(1.0, max(0.0, exposureRate)) : 0.0
        let spyHits = max(0, salesSpyHits)
        let adHits = max(0, analyticsAdHits)
        let blocked = max(0, totalTrackersBlocked)

        if blocked == 0 && clampedExposure == 0.0 && spyHits == 0 && adHits == 0 {
            return .a
        }

        let exposurePenalty = clampedExposure * 45.0
        let spyPenalty = min(30.0, Double(spyHits) * 2.5)
        let adPenalty = min(15.0, Double(adHits) * 1.0)
        let volumePenalty = min(15.0, Double(blocked) * 0.15)
        let healthScore = max(0, 100 - Int((exposurePenalty + spyPenalty + adPenalty + volumePenalty).rounded()))

        switch healthScore {
        case 85...100: return .a
        case 70..<85: return .b
        case 50..<70: return .c
        case 30..<50: return .d
        default: return .f
        }
    }

    /// Filters attributed tracker hosts by optional category and keyword query.
    public static func filterHosts(
        _ hosts: [AttributedTrackerHost],
        category: TrackerVendorCategory?,
        query: String
    ) -> [AttributedTrackerHost] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return hosts.filter { item in
            if let category, item.category != category {
                return false
            }
            guard !needle.isEmpty else { return true }
            let haystack = [
                item.host,
                item.vendorName,
                item.category.rawValue,
                item.category.localizedTitle(localeCode: "en"),
                item.category.localizedTitle(localeCode: "zh-Hans"),
                item.displayVendorName(localeCode: "zh-Hans"),
                item.displayVendorName(localeCode: "en"),
            ]
            return haystack.contains { $0.localizedCaseInsensitiveContains(needle) }
        }
    }

    /// Filters vendor rollups by optional category and keyword query.
    public static func filterVendors(
        _ vendors: [TrackerVendorRollup],
        category: TrackerVendorCategory?,
        query: String
    ) -> [TrackerVendorRollup] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return vendors.filter { item in
            if let category, item.category != category {
                return false
            }
            guard !needle.isEmpty else { return true }
            let haystack = [
                item.vendorName,
                item.category.rawValue,
                item.category.localizedTitle(localeCode: "en"),
                item.category.localizedTitle(localeCode: "zh-Hans"),
                item.displayVendorName(localeCode: "zh-Hans"),
                item.displayVendorName(localeCode: "en"),
            ]
            return haystack.contains { $0.localizedCaseInsensitiveContains(needle) }
        }
    }

    /// Exports a localized Markdown audit report for the given `TrackerRadarReport`.
    public static func exportMarkdown(
        report: TrackerRadarReport,
        localeCode: String = "en"
    ) -> String {
        let l = { (key: String) in TrackerRadarL10n.string(key, localeCode: localeCode) }
        var lines: [String] = [
            "# \(l("tracker_radar.md.title"))",
            "",
            "## \(l("tracker_radar.md.summary_heading"))",
            "",
            "- \(l("tracker_radar.kpi.grade")): **\(report.grade.rawValue)** — \(report.grade.localizedTitle(localeCode: localeCode))",
            "- \(l("tracker_radar.kpi.blocked")): \(report.totalTrackersBlocked)",
            "- \(l("tracker_radar.kpi.exposure")): \(report.exposurePercentText) (\(report.messagesWithTrackers) / \(report.messagesScanned))",
            "- \(l("tracker_radar.kpi.networks")): \(report.uniqueNetworks)",
            "",
        ]

        guard !report.hosts.isEmpty else {
            lines.append(l("tracker_radar.md.no_hosts"))
            return lines.joined(separator: "\n")
        }

        if !report.vendorRollups.isEmpty {
            lines.append("## \(l("tracker_radar.md.vendors_heading"))")
            lines.append("")
            for vendor in report.vendorRollups {
                let name = escapeMarkdown(vendor.displayVendorName(localeCode: localeCode))
                let cat = escapeMarkdown(vendor.category.localizedTitle(localeCode: localeCode))
                let risk = escapeMarkdown(vendor.risk.localizedTitle(localeCode: localeCode))
                lines.append("- **\(name)** (\(cat) · \(risk)): \(vendor.blockedCount) (\(vendor.sharePercentText))")
            }
            lines.append("")
        }

        lines.append("## \(l("tracker_radar.md.hosts_heading"))")
        lines.append("")
        let hHost = l("tracker_radar.md.col.host")
        let hVendor = l("tracker_radar.md.col.vendor")
        let hCat = l("tracker_radar.md.col.category")
        let hRisk = l("tracker_radar.md.col.risk")
        let hBlocked = l("tracker_radar.md.col.blocked")
        let hMsgs = l("tracker_radar.md.col.messages")
        let hShare = l("tracker_radar.md.col.share")
        let hPolicy = l("tracker_radar.md.col.policy")

        lines.append("| \(hHost) | \(hVendor) | \(hCat) | \(hRisk) | \(hBlocked) | \(hMsgs) | \(hShare) | \(hPolicy) |")
        lines.append("| --- | --- | --- | --- | ---: | ---: | ---: | --- |")

        let noPolicy = l("tracker_radar.md.policy_none")
        for item in report.hosts {
            let policyLabel = item.currentPolicyLevel?.localizedTitle(localeCode: localeCode) ?? noPolicy
            lines.append(
                "| `\(escapeMarkdown(item.host))` | \(escapeMarkdown(item.displayVendorName(localeCode: localeCode))) | \(escapeMarkdown(item.category.localizedTitle(localeCode: localeCode))) | \(escapeMarkdown(item.risk.localizedTitle(localeCode: localeCode))) | \(item.blockedCount) | \(item.messageCount) | \(item.sharePercentText) | \(escapeMarkdown(policyLabel)) |"
            )
        }

        return lines.joined(separator: "\n")
    }

    /// Exports an RFC 4180 compliant CSV report with optional UTF-8 BOM and spreadsheet formula neutralization.
    public static func exportCSV(
        report: TrackerRadarReport,
        includeUTF8BOM: Bool = true
    ) -> String {
        var lines: [String] = [
            "Host,Vendor,Category,Risk,BlockedCount,MessageCount,SharePercent,Policy"
        ]

        for item in report.hosts {
            let sharePct = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), item.shareRatio * 100.0)
            let policyRaw = item.currentPolicyLevel?.rawValue ?? "none"
            lines.append([
                csvCell(item.host, neutralizeFormula: true),
                csvCell(item.vendorName, neutralizeFormula: true),
                csvCell(item.category.rawValue, neutralizeFormula: true),
                csvCell(item.risk.rawValue, neutralizeFormula: true),
                csvCell(String(item.blockedCount), neutralizeFormula: false),
                csvCell(String(item.messageCount), neutralizeFormula: false),
                csvCell(sharePct, neutralizeFormula: false),
                csvCell(policyRaw, neutralizeFormula: true),
            ].joined(separator: ","))
        }

        let body = lines.joined(separator: "\r\n") + "\r\n"
        return includeUTF8BOM ? "\u{FEFF}" + body : body
    }

    /// Realistic multi-vendor tracker telemetry for `--demo` sessions when the backend
    /// has not accumulated live tracking-pixel interceptions yet.
    public static func demoShowcaseStats() -> PrivacyShieldStats {
        let hosts: [TrackerHostStat] = [
            TrackerHostStat(host: "u48291.ct.sendgrid.net", blockedCount: 34, messageCount: 19),
            TrackerHostStat(host: "open.mktg.hubspotemail.net", blockedCount: 22, messageCount: 14),
            TrackerHostStat(host: "trk.klaviyomail.com", blockedCount: 18, messageCount: 11),
            TrackerHostStat(host: "us14.list-manage.com", blockedCount: 15, messageCount: 9),
            TrackerHostStat(host: "t.yesware.com", blockedCount: 11, messageCount: 7),
            TrackerHostStat(host: "li.liveintent.com", blockedCount: 9, messageCount: 6),
            TrackerHostStat(host: "pixel.mailtrack.io", blockedCount: 6, messageCount: 4),
            TrackerHostStat(host: "trk.promo-partner.example", blockedCount: 5, messageCount: 3),
        ]
        return PrivacyShieldStats(
            totalTrackersBlocked: hosts.reduce(0) { $0 + $1.blockedCount },
            messagesScanned: 186,
            messagesWithTrackers: 58,
            topTrackerHosts: hosts,
            trustedPolicyCount: 1,
            suspiciousPolicyCount: 1,
            blockedPolicyCount: 1
        )
    }

    private static func csvCell(_ raw: String, neutralizeFormula: Bool) -> String {
        var text = raw
        if neutralizeFormula,
           let first = text.first,
           first == "=" || first == "+" || first == "-" || first == "@" || first == "\t" || first == "\r" ||
           (text.drop(while: { $0 == " " }).first.map { $0 == "=" || $0 == "+" || $0 == "-" || $0 == "@" } ?? false) {
            text = "'" + text
        }
        if text.contains(",") || text.contains("\"") || text.contains("\n") || text.contains("\r") {
            return "\"\(text.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return text
    }

    private static func escapeMarkdown(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "|", with: "\\|")
    }
}
