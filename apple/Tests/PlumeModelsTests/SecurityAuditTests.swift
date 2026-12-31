import Foundation
import Testing
@testable import PlumeModels

@Test func securityAuditReportDecodesRustSnakeCasePayload() throws {
    let rawJson = """
    {
      "grade": "C",
      "score": 65,
      "generated_at_ts": 1773600000,
      "summary": {
        "scanned_messages": 120,
        "high_risk_count": 2,
        "caution_count": 1,
        "auth_failure_count": 2,
        "punycode_count": 1,
        "blocked_domain_hits": 1,
        "suspicious_domain_hits": 0,
        "trackers_blocked": 18
      },
      "findings": [
        {
          "severity": "high",
          "category": "dmarc_fail",
          "message_id": "work:INBOX:101",
          "subject": "Urgent: Reset Password",
          "sender_addr": "security@xn--pypal-4ve.com",
          "domain": "xn--pypal-4ve.com",
          "detail": "DMARC authentication failed",
          "date_ts": 1773599900
        },
        {
          "severity": "medium",
          "category": "spf_fail",
          "message_id": "work:INBOX:102",
          "subject": "Invoice #42",
          "sender_addr": "billing@vendor.example",
          "domain": "vendor.example",
          "detail": "SPF authentication failed",
          "date_ts": 1773599800
        },
        {
          "severity": "low",
          "category": "reply_to_mismatch",
          "message_id": "work:INBOX:103",
          "subject": null,
          "sender_addr": "news@partner.org",
          "domain": null,
          "detail": "Replies route to external domain",
          "date_ts": 1773599700
        }
      ]
    }
    """

    let report = try JSONDecoder().decode(SecurityAuditReport.self, from: Data(rawJson.utf8))
    #expect(report.grade == .c)
    #expect(report.score == 65)
    #expect(report.generatedAtTs == 1_773_600_000)
    #expect(report.summary.scannedMessages == 120)
    #expect(report.summary.highRiskCount == 2)
    #expect(report.summary.authFailureCount == 2)
    #expect(report.summary.punycodeCount == 1)
    #expect(report.summary.policyHitsCount == 1)
    #expect(report.summary.trackersBlocked == 18)
    #expect(report.findings.count == 3)

    // Severity filtering & counts
    #expect(report.count(for: .high) == 1)
    #expect(report.count(for: .medium) == 1)
    #expect(report.count(for: .low) == 1)
    #expect(report.filteredFindings(severity: nil).count == 3)
    #expect(report.filteredFindings(severity: .high).map(\.category) == ["dmarc_fail"])
    #expect(report.filteredFindings(severity: .medium).map(\.category) == ["spf_fail"])
    #expect(report.filteredFindings(severity: .low).map(\.category) == ["reply_to_mismatch"])

    // Fallback remediation domain extraction when domain is nil
    #expect(report.findings[0].remediationDomain == "xn--pypal-4ve.com")
    #expect(report.findings[2].remediationDomain == "partner.org")
}

@Test func securityAuditMarkdownFormatterSupportsEnglishChineseAndEmptyState() {
    let finding = SecurityAuditFinding(
        severity: .high,
        category: "punycode_homograph",
        messageId: "work:INBOX:5",
        subject: "Verify account",
        senderAddr: "alert@xn--pypal-4ve.com",
        domain: "xn--pypal-4ve.com",
        detail: "Suspicious Punycode domain",
        dateTs: 1_773_600_000
    )
    let report = SecurityAuditReport(
        grade: .b,
        score: 85,
        generatedAtTs: 1_773_600_000,
        summary: SecurityAuditSummary(
            scannedMessages: 40,
            highRiskCount: 1,
            cautionCount: 0,
            authFailureCount: 0,
            punycodeCount: 1,
            blockedDomainHits: 0,
            suspiciousDomainHits: 0,
            trackersBlocked: 7
        ),
        findings: [finding]
    )

    let enMd = SecurityAuditReportFormatter.toMarkdown(report, localeCode: "en")
    #expect(enMd.contains("# Plume Mail Inbox Security Audit Report"))
    #expect(enMd.contains("**B** (85/100)"))
    #expect(enMd.contains("[High] Punycode / Homograph"))
    #expect(enMd.contains("`alert@xn--pypal-4ve.com`"))

    let zhMd = SecurityAuditReportFormatter.toMarkdown(report, localeCode: "zh-Hans")
    #expect(zhMd.contains("# Plume Mail 收件箱安全审计报告"))
    #expect(zhMd.contains("**B**（85/100）"))
    #expect(zhMd.contains("[高危] Punycode / 同形字仿冒"))

    let cleanReport = SecurityAuditReport(
        grade: .a,
        score: 100,
        generatedAtTs: 1_773_600_000,
        summary: .empty,
        findings: []
    )
    let cleanEn = SecurityAuditReportFormatter.toMarkdown(cleanReport, localeCode: "en")
    #expect(cleanEn.contains("No authentication failures"))
    let cleanZh = SecurityAuditReportFormatter.toMarkdown(cleanReport, localeCode: "zh-Hans")
    #expect(cleanZh.contains("未发现认证失败"))
}

@Test func securityAuditLocalizationHasExactEnZhKeyParity() {
    let enKeys = Set(SecurityAuditL10n.enTable.keys)
    let zhKeys = Set(SecurityAuditL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        #expect(!SecurityAuditL10n.enTable[key]!.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!SecurityAuditL10n.zhHansTable[key]!.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    // Category fallback returns raw category string when unknown
    #expect(SecurityAuditL10n.categoryLabel("custom_signal", localeCode: "en") == "custom_signal")
    #expect(SecurityAuditL10n.categoryLabel("dmarc_fail", localeCode: "zh-Hans") == "DMARC 认证失败")
}
