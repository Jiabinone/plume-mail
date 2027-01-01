import Foundation
import Testing
@testable import PlumeModels

@Test func syncActivityReportCodableRoundTripAndSummary() throws {
    let rawJson = """
    {
      "generated_at_ts": 1773600000,
      "summary": {
        "total_count": 3,
        "success_count": 1,
        "warn_count": 1,
        "error_count": 1,
        "avg_duration_ms": 250
      },
      "entries": [
        {
          "seq": 10,
          "ts": 1773599990,
          "account_id": "gmail",
          "display_name": "Personal Gmail",
          "email": "jiabin@gmail.com",
          "protocol": "gmail_api",
          "kind": "succeeded",
          "level": "info",
          "duration_ms": 180,
          "consecutive_errors": 0,
          "message": "Fetched 2 messages"
        },
        {
          "seq": 9,
          "ts": 1773599980,
          "account_id": "work",
          "display_name": "Work Graph",
          "email": "jiabin@studio.example.com",
          "protocol": "microsoft_graph",
          "kind": "backoff",
          "level": "warn",
          "duration_ms": 320,
          "backoff_secs": 30,
          "consecutive_errors": 1,
          "message": "HTTP 429 retry"
        },
        {
          "seq": 8,
          "ts": 1773599970,
          "account_id": "icloud",
          "display_name": "iCloud",
          "email": "jiabin@icloud.com",
          "protocol": "imap_smtp",
          "kind": "error",
          "level": "error",
          "consecutive_errors": 2,
          "message": "TLS reset"
        }
      ]
    }
    """

    let report = try JSONDecoder().decode(SyncActivityReport.self, from: Data(rawJson.utf8))
    #expect(report.entries.count == 3)
    #expect(report.summary.totalCount == 3)
    #expect(report.summary.successCount == 1)
    #expect(report.summary.warnCount == 1)
    #expect(report.summary.errorCount == 1)
    #expect(report.summary.avgDurationMs == 250)
    #expect(report.entries[0].protocolBadge == "Gmail API")
    #expect(report.entries[1].protocolBadge == "Graph")
    #expect(report.entries[2].protocolBadge == "IMAP")
    #expect(report.entries[1].backoffSecs == 30)

    let computed = SyncActivitySummary.from(entries: report.entries)
    #expect(computed == report.summary)

    let reencoded = try JSONEncoder().encode(report)
    let roundtrip = try JSONDecoder().decode(SyncActivityReport.self, from: reencoded)
    #expect(roundtrip == report)

    let clearResult = try JSONDecoder().decode(
        SyncClearActivityLogResult.self,
        from: Data(#"{"cleared_count":12}"#.utf8)
    )
    #expect(clearResult.clearedCount == 12)
}

@Test func syncActivityMarkdownExportScrubsSecretsAndFormatsTable() {
    let entryWithSecrets = SyncActivityEntry(
        seq: 42,
        ts: 1_773_600_000,
        accountId: "corp",
        displayName: "Corp",
        email: "dev@corp.example.com",
        protocolName: "jmap",
        kind: .error,
        level: .error,
        durationMs: 1_520,
        backoffSecs: 15,
        consecutiveErrors: 3,
        message: "Failed Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.abc password=hunter2 imaps://u:p@mail.corp.dev:993"
    )
    let report = SyncActivityReport(
        generatedAtTs: 1_773_600_010,
        summary: .from(entries: [entryWithSecrets]),
        entries: [entryWithSecrets]
    )

    let mdEn = SyncActivityMarkdownExporter.format(report: report, localeCode: "en")
    #expect(mdEn.contains("# Plume Mail — Scrubbed Sync Activity Diagnostic Log"))
    #expect(mdEn.contains("`JMAP`"))
    #expect(mdEn.contains("`1.52 s`"))
    #expect(mdEn.contains("retry=15s"))
    #expect(mdEn.contains("errors=#3"))
    #expect(!mdEn.contains("eyJhbGciOiJIUzI1NiJ9"))
    #expect(!mdEn.contains("hunter2"))
    #expect(!mdEn.contains("u:p@mail.corp.dev"))
    #expect(mdEn.contains("[REDACTED]"))

    let mdZh = SyncActivityMarkdownExporter.format(report: report, localeCode: "zh-Hans")
    #expect(mdZh.contains("同步活动诊断日志（已脱敏）"))
    #expect(!mdZh.contains("hunter2"))
    #expect(SyncActivityFormatter.duration(nil) == "—")
    #expect(SyncActivityFormatter.duration(84) == "84 ms")
    #expect(SyncActivityFormatter.duration(2_340) == "2.34 s")
}

@Test func syncActivityL10nEnAndZhParity() {
    let enKeys = Set(SyncActivityL10n.enTable.keys)
    let zhKeys = Set(SyncActivityL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let en = SyncActivityL10n.string(key, localeCode: "en")
        let zh = SyncActivityL10n.string(key, localeCode: "zh-Hans")
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    for kind in SyncActivityKind.allCases {
        #expect(!kind.label(localeCode: "en").isEmpty)
        #expect(!kind.label(localeCode: "zh-Hans").isEmpty)
    }

    for level in SyncActivityLevel.allCases {
        #expect(!level.label(localeCode: "en").isEmpty)
        #expect(!level.label(localeCode: "zh-Hans").isEmpty)
    }
}
