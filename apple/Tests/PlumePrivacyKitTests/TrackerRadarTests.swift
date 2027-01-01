import Foundation
import Testing
@testable import PlumeModels
@testable import PlumePrivacyKit

@Suite("Tracker Surveillance Radar Tests")
struct TrackerRadarTests {
    @Test func ruleLibraryHasAtLeast45NormalizedRulesAndAttributesRepresentatives() {
        #expect(TrackerRadarEngine.rules.count >= 45)
        for rule in TrackerRadarEngine.rules {
            #expect(rule.suffix == rule.suffix.lowercased())
            #expect(!rule.suffix.isEmpty)
            #expect(!rule.vendorName.isEmpty)
        }

        let cases: [(host: String, vendor: String, category: TrackerVendorCategory, risk: TrackerVendorRisk)] = [
            ("u1234.ct.sendgrid.net", "SendGrid", .espDelivery, .low),
            ("SENDGRID.NET.", "SendGrid", .espDelivery, .low),
            ("mg.mailgun.org", "Mailgun", .espDelivery, .low),
            ("click.pstmrk.it", "Postmark", .espDelivery, .low),
            ("r.awstrack.me", "Amazon SES", .espDelivery, .low),
            ("track.brevo.com", "Brevo", .espDelivery, .low),
            ("us14.list-manage.com", "Mailchimp", .marketingAutomation, .medium),
            ("mandrillapp.com", "Mailchimp / Mandrill", .marketingAutomation, .medium),
            ("trk.klaviyomail.com", "Klaviyo", .marketingAutomation, .medium),
            ("open.hubspotemail.net", "HubSpot", .marketingAutomation, .medium),
            ("click.braze.com", "Braze", .marketingAutomation, .medium),
            ("go.pardot.com", "Salesforce Pardot", .marketingAutomation, .medium),
            ("e.customeriomail.com", "Customer.io", .marketingAutomation, .medium),
            ("click.convertkit-mail2.com", "ConvertKit", .marketingAutomation, .medium),
            ("email.substack.com", "Substack", .marketingAutomation, .medium),
            ("mail.beehiiv.com", "Beehiiv", .marketingAutomation, .medium),
            ("via.intercom-mail.com", "Intercom", .marketingAutomation, .medium),
            ("t.yesware.com", "Yesware", .salesSpyPixel, .high),
            ("mailfoogae.appspot.com", "Streak", .salesSpyPixel, .high),
            ("pixel.mailtrack.io", "Mailtrack", .salesSpyPixel, .high),
            ("app.mixmax.com", "Mixmax", .salesSpyPixel, .high),
            ("track.apollo.io", "Apollo", .salesSpyPixel, .high),
            ("t.outreach.io", "Outreach", .salesSpyPixel, .high),
            ("px.salesloft.com", "Salesloft", .salesSpyPixel, .high),
            ("r.superhuman.com", "Superhuman", .salesSpyPixel, .high),
            ("api.mixpanel.com", "Mixpanel", .analyticsAd, .high),
            ("cdn.segment.io", "Segment", .analyticsAd, .high),
            ("px.emltrk.com", "Litmus", .analyticsAd, .high),
            ("www.google-analytics.com", "Google Analytics", .analyticsAd, .high),
            ("ad.doubleclick.net", "DoubleClick", .analyticsAd, .high),
            ("dis.criteo.com", "Criteo", .analyticsAd, .high),
            ("li.liveintent.com", "LiveIntent", .analyticsAd, .high),
            ("rs.powerinbox.com", "PowerInbox", .analyticsAd, .high),
        ]

        for item in cases {
            let attr = TrackerRadarEngine.attribute(host: item.host)
            #expect(attr.vendorName == item.vendor, "Host \(item.host) expected \(item.vendor), got \(attr.vendorName)")
            #expect(attr.category == item.category)
            #expect(attr.risk == item.risk)
        }
    }

    @Test func antiSpoofingSubdomainBoundaryRejectsLookalikes() {
        let spoofedHosts = [
            "evil-sendgrid.net",
            "notmailchimp.com",
            "sendgrid.net.evil.com",
            "fake-hubspotemail.net",
            "mailtrack.io.attacker.org",
            "myyesware.com",
            "xklaviyomail.com",
            "bad list-manage.com",
            "https://sendgrid.net",
            "",
            "   ",
        ]

        for spoof in spoofedHosts {
            let attr = TrackerRadarEngine.attribute(host: spoof)
            #expect(attr.category == .unknown, "Spoofed host '\(spoof)' must not match a known vendor")
            #expect(attr.matchedSuffix == nil)
        }
    }

    @Test func exposureGradeBoundariesCoverAThroughF() {
        #expect(
            TrackerRadarEngine.computeGrade(
                exposureRate: 0.0,
                salesSpyHits: 0,
                analyticsAdHits: 0,
                totalTrackersBlocked: 0
            ) == .a
        )
        #expect(
            TrackerRadarEngine.computeGrade(
                exposureRate: 0.08,
                salesSpyHits: 0,
                analyticsAdHits: 0,
                totalTrackersBlocked: 10
            ) == .a
        )
        #expect(
            TrackerRadarEngine.computeGrade(
                exposureRate: 0.30,
                salesSpyHits: 0,
                analyticsAdHits: 0,
                totalTrackersBlocked: 35
            ) == .b
        )
        #expect(
            TrackerRadarEngine.computeGrade(
                exposureRate: 0.45,
                salesSpyHits: 3,
                analyticsAdHits: 5,
                totalTrackersBlocked: 50
            ) == .c
        )
        #expect(
            TrackerRadarEngine.computeGrade(
                exposureRate: 0.55,
                salesSpyHits: 8,
                analyticsAdHits: 10,
                totalTrackersBlocked: 75
            ) == .d
        )
        #expect(
            TrackerRadarEngine.computeGrade(
                exposureRate: 0.90,
                salesSpyHits: 15,
                analyticsAdHits: 20,
                totalTrackersBlocked: 120
            ) == .f
        )
        #expect(
            TrackerRadarEngine.computeGrade(
                exposureRate: .nan,
                salesSpyHits: 0,
                analyticsAdHits: 0,
                totalTrackersBlocked: 0
            ) == .a
        )
    }

    @Test func vendorRollupsNeverInflateTotalsAndMergeDuplicateCasing() {
        let stats = PrivacyShieldStats(
            totalTrackersBlocked: 60,
            messagesScanned: 100,
            messagesWithTrackers: 40,
            topTrackerHosts: [
                TrackerHostStat(host: "u1.ct.sendgrid.net", blockedCount: 15, messageCount: 8),
                TrackerHostStat(host: "U1.CT.SENDGRID.NET.", blockedCount: 5, messageCount: 2),
                TrackerHostStat(host: "u2.ct.sendgrid.net", blockedCount: 10, messageCount: 6),
                TrackerHostStat(host: "t.yesware.com", blockedCount: 12, messageCount: 7),
                TrackerHostStat(host: "custom.unknown-trk.io", blockedCount: 8, messageCount: 4),
            ],
            trustedPolicyCount: 0,
            suspiciousPolicyCount: 0,
            blockedPolicyCount: 0
        )

        let report = TrackerRadarEngine.buildReport(stats: stats, policies: [])
        #expect(report.hosts.count == 4)
        let hostSum = report.hosts.reduce(0) { $0 + $1.blockedCount }
        let rollupSum = report.vendorRollups.reduce(0) { $0 + $1.blockedCount }
        let categorySum = report.categoryCounts.values.reduce(0, +)

        #expect(hostSum == 50)
        #expect(rollupSum == hostSum)
        #expect(categorySum == hostSum)
        #expect(report.uniqueNetworks == 3)

        let sendGridRollup = report.vendorRollups.first { $0.vendorName == "SendGrid" }
        #expect(sendGridRollup?.hostCount == 2)
        #expect(sendGridRollup?.blockedCount == 30)
        #expect(sendGridRollup?.messageCount == 16)
        #expect(abs((sendGridRollup?.shareRatio ?? 0.0) - 0.5) < 0.0001)
    }

    @Test func policyBackfillRespectsExactSubdomainPrecedenceAndPublicSuffixes() {
        let stats = PrivacyShieldStats(
            totalTrackersBlocked: 30,
            messagesScanned: 50,
            messagesWithTrackers: 15,
            topTrackerHosts: [
                TrackerHostStat(host: "u1.ct.sendgrid.net", blockedCount: 12, messageCount: 5),
                TrackerHostStat(host: "u2.ct.sendgrid.net", blockedCount: 8, messageCount: 4),
                TrackerHostStat(host: "trk.partner.co.uk", blockedCount: 10, messageCount: 6),
            ]
        )
        let policies = [
            DomainTrustPolicy(domain: "sendgrid.net", level: .suspicious),
            DomainTrustPolicy(domain: "u1.ct.sendgrid.net", level: .trusted),
            DomainTrustPolicy(domain: "co.uk", level: .blocked),
        ]

        let report = TrackerRadarEngine.buildReport(stats: stats, policies: policies)
        let u1 = report.hosts.first { $0.host == "u1.ct.sendgrid.net" }
        let u2 = report.hosts.first { $0.host == "u2.ct.sendgrid.net" }
        let uk = report.hosts.first { $0.host == "trk.partner.co.uk" }

        #expect(u1?.currentPolicyLevel == .trusted)
        #expect(u1?.matchedPolicyDomain == "u1.ct.sendgrid.net")
        #expect(u2?.currentPolicyLevel == .suspicious)
        #expect(u2?.matchedPolicyDomain == "sendgrid.net")
        #expect(uk?.currentPolicyLevel == nil)
        #expect(uk?.matchedPolicyDomain == nil)

        #expect(TrackerRadarEngine.domainLookupCandidates(for: "co.uk").isEmpty)
        #expect(TrackerRadarEngine.domainLookupCandidates(for: "trk.partner.co.uk") == ["trk.partner.co.uk", "partner.co.uk"])
    }

    @Test func filteringMatchesVendorHostAndLocalizedCategory() {
        let report = TrackerRadarEngine.buildReport(stats: TrackerRadarEngine.demoShowcaseStats(), policies: [])

        let spyHosts = TrackerRadarEngine.filterHosts(report.hosts, category: .salesSpyPixel, query: "")
        #expect(spyHosts.count == 2)
        #expect(spyHosts.allSatisfy { $0.category == .salesSpyPixel })

        let zhQueryHosts = TrackerRadarEngine.filterHosts(report.hosts, category: nil, query: "销售偷窥")
        #expect(zhQueryHosts.count == 2)

        let klaviyoVendors = TrackerRadarEngine.filterVendors(report.vendorRollups, category: nil, query: "klaviyo")
        #expect(klaviyoVendors.count == 1)
        #expect(klaviyoVendors.first?.vendorName == "Klaviyo")
    }

    @Test func exportCSVAndMarkdownEscapeSpecialCharactersSafely() {
        let stats = PrivacyShieldStats(
            totalTrackersBlocked: 25,
            messagesScanned: 40,
            messagesWithTrackers: 12,
            topTrackerHosts: [
                TrackerHostStat(host: "=cmd|host.sendgrid.net", blockedCount: 15, messageCount: 8),
                TrackerHostStat(host: "t.yesware.com", blockedCount: 10, messageCount: 4),
            ]
        )
        let policies = [
            DomainTrustPolicy(domain: "t.yesware.com", level: .blocked),
        ]
        let report = TrackerRadarEngine.buildReport(stats: stats, policies: policies)

        let csv = TrackerRadarEngine.exportCSV(report: report, includeUTF8BOM: true)
        #expect(csv.hasPrefix("\u{FEFF}Host,Vendor,Category,Risk,BlockedCount,MessageCount,SharePercent,Policy\r\n"))
        #expect(csv.contains("'=cmd|host.sendgrid.net"))
        #expect(csv.contains("t.yesware.com,Yesware,sales_spy_pixel,high,10,4,40.00,blocked\r\n"))

        let mdEn = TrackerRadarEngine.exportMarkdown(report: report, localeCode: "en")
        #expect(mdEn.contains("# Plume Mail Tracker Surveillance Radar Report"))
        #expect(mdEn.contains("`=cmd\\|host.sendgrid.net`"))
        #expect(mdEn.contains("Blocked"))

        let mdZh = TrackerRadarEngine.exportMarkdown(report: report, localeCode: "zh-Hans")
        #expect(mdZh.contains("# Plume Mail 追踪像素网络归因审计报告"))
        #expect(mdZh.contains("已屏蔽"))
    }

    @Test func localizationTablesHaveCompleteKeyParityInEnglishAndChinese() {
        let enKeys = Set(TrackerRadarL10n.enTable.keys)
        let zhKeys = Set(TrackerRadarL10n.zhHansTable.keys)

        #expect(enKeys == zhKeys)
        #expect(Set(TrackerRadarL10n.allKeys) == enKeys)
        #expect(!enKeys.isEmpty)

        for key in enKeys {
            let enVal = TrackerRadarL10n.string(key, localeCode: "en").trimmingCharacters(in: .whitespacesAndNewlines)
            let zhVal = TrackerRadarL10n.string(key, localeCode: "zh-Hans").trimmingCharacters(in: .whitespacesAndNewlines)
            #expect(!enVal.isEmpty, "EN translation missing for \(key)")
            #expect(!zhVal.isEmpty, "ZH translation missing for \(key)")
            #expect(enVal != key)
            #expect(zhVal != key)
        }
    }

    @Test func demoShowcaseStatsProvidesRealisticMultiCategoryCoverage() {
        let demo = TrackerRadarEngine.demoShowcaseStats()
        let report = TrackerRadarEngine.buildReport(stats: demo, policies: [], isDemoSample: true)

        #expect(report.isDemoSample)
        #expect(report.totalTrackersBlocked == 120)
        #expect(report.hosts.count == 8)
        #expect(Set(report.hosts.map(\.category)).count == TrackerVendorCategory.allCases.count)
        #expect(report.uniqueNetworks >= 7)
    }
}
