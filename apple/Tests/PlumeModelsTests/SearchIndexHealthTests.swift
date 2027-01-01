import Foundation
import Testing
@testable import PlumeModels

@Test func searchIndexHealthReportDecodesSnakeCaseWithDbstatUnavailable() throws {
    let rawJson = """
    {
      "status": "drift",
      "tokenizer": "trigram",
      "message_count": 20,
      "body_cached_count": 18,
      "fts_row_count": 19,
      "orphan_fts_count": 1,
      "missing_fts_count": 2,
      "drift_count": 3,
      "coverage_pct": 90.0,
      "fts_total_bytes": 0,
      "dbstat_available": false,
      "integrity_ok": null,
      "integrity_detail": null,
      "accounts": [
        {
          "account_id": "work",
          "display_name": "Work",
          "message_count": 15,
          "body_cached_count": 14,
          "indexed_count": 13,
          "missing_count": 2,
          "coverage_pct": 86.7
        },
        {
          "account_id": "personal",
          "display_name": "Personal",
          "message_count": 5,
          "body_cached_count": 4,
          "indexed_count": 5,
          "missing_count": 0,
          "coverage_pct": 100.0
        }
      ],
      "shadow_tables": [
        {
          "table_name": "messages_fts_data",
          "estimated_bytes": 0,
          "size_available": false
        },
        {
          "table_name": "messages_fts_idx",
          "estimated_bytes": 0,
          "size_available": false
        }
      ],
      "checked_at_ts": 1773600000
    }
    """

    let report = try JSONDecoder().decode(SearchIndexHealthReport.self, from: Data(rawJson.utf8))
    #expect(report.status == .drift)
    #expect(report.tokenizer == "trigram")
    #expect(report.messageCount == 20)
    #expect(report.bodyCachedCount == 18)
    #expect(report.ftsRowCount == 19)
    #expect(report.orphanFtsCount == 1)
    #expect(report.missingFtsCount == 2)
    #expect(report.driftCount == 3)
    #expect(report.coveragePct == 90.0)
    #expect(!report.dbstatAvailable)
    #expect(report.integrityOk == nil)
    #expect(report.needsAttention)
    #expect(report.accounts.count == 2)
    #expect(report.accounts[0].hasMissing)
    #expect(!report.accounts[1].hasMissing)
    #expect(report.shadowTables.allSatisfy { !$0.sizeAvailable })
    #expect(report.formattedTotalBytes(localeCode: "en") == "Unavailable")
    #expect(report.formattedTotalBytes(localeCode: "zh-Hans") == "不可用")
}

@Test func searchIndexMaintenanceResultDecodesAndComputesResolvedDrift() throws {
    let before = SearchIndexHealthReport(
        status: .drift,
        tokenizer: "trigram",
        messageCount: 10,
        bodyCachedCount: 10,
        ftsRowCount: 9,
        orphanFtsCount: 1,
        missingFtsCount: 2,
        driftCount: 3,
        coveragePct: 80.0,
        ftsTotalBytes: 65_536,
        dbstatAvailable: true,
        integrityOk: nil,
        integrityDetail: nil,
        accounts: [],
        shadowTables: [],
        checkedAtTs: 1_773_600_000
    )
    let after = SearchIndexHealthReport(
        status: .healthy,
        tokenizer: "trigram",
        messageCount: 10,
        bodyCachedCount: 10,
        ftsRowCount: 10,
        orphanFtsCount: 0,
        missingFtsCount: 0,
        driftCount: 0,
        coveragePct: 100.0,
        ftsTotalBytes: 65_536,
        dbstatAvailable: true,
        integrityOk: true,
        integrityDetail: nil,
        accounts: [],
        shadowTables: [],
        checkedAtTs: 1_773_600_001
    )
    let result = SearchIndexMaintenanceResult(
        action: .rebuild,
        succeeded: true,
        durationMs: 42,
        message: "rebuilt 10 indexed row(s)",
        before: before,
        after: after
    )

    let encoded = try JSONEncoder().encode(result)
    let json = String(decoding: encoded, as: UTF8.self)
    #expect(json.contains("\"action\":\"rebuild\""))
    #expect(json.contains("\"duration_ms\":42"))

    let decoded = try JSONDecoder().decode(SearchIndexMaintenanceResult.self, from: encoded)
    #expect(decoded == result)
    #expect(decoded.resolvedDriftCount == 3)
    #expect(!decoded.after.needsAttention)
}

@Test func searchIndexStatusDerivationAndMarkdownReportExport() {
    #expect(SearchIndexHealthReport.deriveStatus(driftCount: 0, integrityOk: nil) == .healthy)
    #expect(SearchIndexHealthReport.deriveStatus(driftCount: 0, integrityOk: true) == .healthy)
    #expect(SearchIndexHealthReport.deriveStatus(driftCount: 2, integrityOk: true) == .drift)
    #expect(SearchIndexHealthReport.deriveStatus(driftCount: 0, integrityOk: false) == .corrupt)
    #expect(SearchIndexHealthReport.deriveStatus(driftCount: 4, integrityOk: false) == .corrupt)

    let sample = SearchIndexHealthReport.demoSample(nowTs: 1_773_600_000)
    let md = sample.exportMarkdownReport(localeCode: "en")
    #expect(md.contains("# Plume Mail — FTS5 Search Index Health Report"))
    #expect(md.contains("`trigram`"))
    #expect(md.contains("PASS"))
    #expect(md.contains("messages_fts_data"))
    #expect(md.contains("Work (`demo-work`)"))
    #expect(md.contains("100%"))

    #expect(SearchIndexHealthReport.formattedCoveragePct(86.66) == "86.7%")
    #expect(SearchIndexHealthReport.formattedCoveragePct(100.0) == "100%")
    #expect(SearchIndexHealthReport.formattedCoveragePct(-5.0) == "0%")
}

@Test func searchIndexHealthL10nEnAndZhParity() {
    let enKeys = Set(SearchIndexHealthL10n.enTable.keys)
    let zhKeys = Set(SearchIndexHealthL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let en = SearchIndexHealthL10n.string(key, localeCode: "en")
        let zh = SearchIndexHealthL10n.string(key, localeCode: "zh-Hans")
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    for action in SearchIndexAction.allCases {
        #expect(!action.label(localeCode: "en").isEmpty)
        #expect(!action.label(localeCode: "zh-Hans").isEmpty)
    }

    for status in [SearchIndexStatus.healthy, .drift, .corrupt] {
        #expect(!status.label(localeCode: "en").isEmpty)
        #expect(!status.label(localeCode: "zh-Hans").isEmpty)
        #expect(!status.summary(localeCode: "en").isEmpty)
        #expect(!status.summary(localeCode: "zh-Hans").isEmpty)
    }
}
