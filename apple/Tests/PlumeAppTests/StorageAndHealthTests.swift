import Foundation
import Testing
import PlumeModels

@Test func syncHealthReportDecodesAllStates() throws {
    let json = """
    {
      "generated_at_ts": 1767000000,
      "accounts": [
        {
          "account_id": "gmail",
          "display_name": "Personal Gmail",
          "email": "jiabin@gmail.com",
          "protocol": "imap_smtp",
          "state": "idle",
          "idle_active": true,
          "last_sync_ts": 1766999900,
          "consecutive_errors": 0,
          "backoff_secs": null,
          "next_retry_ts": null,
          "last_error": null
        },
        {
          "account_id": "icloud",
          "display_name": "iCloud",
          "email": "jiabin@icloud.com",
          "protocol": "imap_smtp",
          "state": "backoff",
          "idle_active": false,
          "last_sync_ts": 1766998000,
          "consecutive_errors": 2,
          "backoff_secs": 30,
          "next_retry_ts": 1767000030,
          "last_error": "IMAP connection reset by peer"
        }
      ]
    }
    """.data(using: .utf8)!

    let report = try JSONDecoder().decode(SyncHealthReport.self, from: json)
    #expect(report.generatedAtTs == 1_767_000_000)
    #expect(report.accounts.count == 2)
    #expect(report.accounts[0].state == .idle)
    #expect(report.accounts[0].idleActive == true)
    #expect(report.accounts[1].state == .backoff)
    #expect(report.accounts[1].consecutiveErrors == 2)
    #expect(report.accounts[1].backoffSecs == 30)
    #expect(report.accounts[1].lastError == "IMAP connection reset by peer")
}

@Test func storageBreakdownDecodesAndComputesNormalizedSegments() throws {
    let json = """
    {
      "db_bytes": 1000000,
      "wal_bytes": 50000,
      "total_disk_bytes": 3050000,
      "message_count": 120,
      "cached_body_count": 120,
      "cached_body_bytes": 600000,
      "cached_attachment_count": 4,
      "cached_attachment_bytes": 2000000,
      "ai_cache_count": 8,
      "ai_cache_bytes": 100000,
      "metadata_and_index_bytes": 350000,
      "accounts": [
        {
          "account_id": "work",
          "display_name": "Work AliMail",
          "email": "jiabin@studio.example.com",
          "message_count": 80,
          "body_bytes": 400000,
          "attachment_count": 3,
          "attachment_bytes": 1500000
        }
      ]
    }
    """.data(using: .utf8)!

    let breakdown = try JSONDecoder().decode(StorageBreakdown.self, from: json)
    #expect(breakdown.totalDiskBytes == 3_050_000)
    #expect(breakdown.accounts.count == 1)
    #expect(breakdown.accounts[0].totalBytes == 1_900_000)

    let segments = breakdown.segments
    #expect(segments.count == 4)
    let fractionSum = segments.reduce(0.0) { $0 + $1.fraction }
    #expect(abs(fractionSum - 1.0) < 0.0001)
    #expect(segments.first(where: { $0.kind == .attachments })?.bytes == 2_000_000)
    #expect(!PlumeByteFormatter.format(breakdown.totalDiskBytes).isEmpty)
}

@Test func cachePruneAndVacuumResultsDecodeCleanly() throws {
    let pruneJson = """
    {
      "pruned_attachments": 3,
      "reclaimed_attachment_bytes": 860160,
      "cleared_ai_entries": 4,
      "reclaimed_ai_bytes": 16384,
      "total_reclaimed_bytes": 876544
    }
    """.data(using: .utf8)!

    let prune = try JSONDecoder().decode(CachePruneResult.self, from: pruneJson)
    #expect(prune.prunedAttachments == 3)
    #expect(prune.clearedAiEntries == 4)
    #expect(prune.totalReclaimedBytes == 876_544)

    let vacuumJson = """
    {
      "before_bytes": 2097152,
      "after_bytes": 1572864,
      "reclaimed_bytes": 524288
    }
    """.data(using: .utf8)!

    let vacuum = try JSONDecoder().decode(VacuumResult.self, from: vacuumJson)
    #expect(vacuum.beforeBytes == 2_097_152)
    #expect(vacuum.afterBytes == 1_572_864)
    #expect(vacuum.reclaimedBytes == 524_288)
}

@Test func diagnosticsLocalizationKeysHaveCompleteEnAndZhParity() {
    let requiredKeys = [
        "diagnostics.sync_health.title",
        "diagnostics.sync_health.refresh",
        "diagnostics.sync_health.empty",
        "diagnostics.loading",
        "diagnostics.error.load_failed",
        "diagnostics.sync_health.state.healthy",
        "diagnostics.sync_health.state.idle",
        "diagnostics.sync_health.state.syncing",
        "diagnostics.sync_health.state.backoff",
        "diagnostics.sync_health.state.error",
        "diagnostics.sync_health.state.disabled",
        "diagnostics.sync_health.retry",
        "diagnostics.sync_health.sync_now",
        "diagnostics.sync_health.last_sync",
        "diagnostics.sync_health.never_synced",
        "diagnostics.sync_health.error_meta",
        "diagnostics.sync_health.error_count",
        "diagnostics.storage.title",
        "diagnostics.storage.total_on_disk",
        "diagnostics.storage.segment.bodies",
        "diagnostics.storage.segment.attachments",
        "diagnostics.storage.segment.ai_cache",
        "diagnostics.storage.segment.metadata",
        "diagnostics.storage.per_account",
        "diagnostics.storage.message_count.one",
        "diagnostics.storage.message_count.other",
        "diagnostics.storage.attachment_count.one",
        "diagnostics.storage.attachment_count.other",
        "diagnostics.storage.action.prune_30d",
        "diagnostics.storage.action.clear_ai",
        "diagnostics.storage.action.vacuum",
        "diagnostics.storage.feedback.pruned",
        "diagnostics.storage.feedback.nothing_to_prune",
        "diagnostics.storage.feedback.ai_cleared",
        "diagnostics.storage.feedback.ai_empty",
        "diagnostics.storage.feedback.vacuumed",
        "diagnostics.storage.feedback.vacuum_compact",
        "diagnostics.storage.note",
    ]

    for key in requiredKeys {
        let en = L10n.string(key, localeCode: "en")
        let zh = L10n.string(key, localeCode: "zh-Hans")
        #expect(en != key, "Missing English localization for \(key)")
        #expect(zh != key, "Missing Simplified Chinese localization for \(key)")
        #expect(!en.isEmpty)
        #expect(!zh.isEmpty)
    }
}

@Test func byteFormatterRespectsExplicitAppLocale() {
    let enSmall = PlumeByteFormatter.format(584, localeCode: "en")
    #expect(enSmall == "584 bytes")
    #expect(!enSmall.contains("字节"))

    let zhSmall = PlumeByteFormatter.format(584, localeCode: "zh-Hans")
    #expect(zhSmall.contains("584"))
    #expect(zhSmall.contains("字节"))

    let enOne = PlumeByteFormatter.format(1, localeCode: "en")
    #expect(enOne == "1 byte")
}

@Test func storageAccountMetaPluralizesCorrectlyInEnglishAndChinese() {
    #expect(
        PlumeStorageFormatter.accountMeta(messageCount: 1, attachmentCount: 1, localeCode: "en")
            == "1 message · 1 cached attachment"
    )
    #expect(
        PlumeStorageFormatter.accountMeta(messageCount: 1, attachmentCount: 2, localeCode: "en")
            == "1 message · 2 cached attachments"
    )
    #expect(
        PlumeStorageFormatter.accountMeta(messageCount: 3, attachmentCount: 1, localeCode: "en")
            == "3 messages · 1 cached attachment"
    )
    #expect(
        PlumeStorageFormatter.accountMeta(messageCount: 0, attachmentCount: 0, localeCode: "en")
            == "0 messages · 0 cached attachments"
    )
    #expect(
        PlumeStorageFormatter.accountMeta(messageCount: 1, attachmentCount: 1, localeCode: "zh-Hans")
            == "1 封邮件 · 1 个缓存附件"
    )
}

@Test func storageBreakdownBarWidthsNeverExceedUsableWidthForSkewedDistributions() {
    let skewed = StorageBreakdown(
        dbBytes: 100_000_003,
        walBytes: 0,
        totalDiskBytes: 100_000_003,
        messageCount: 10,
        cachedBodyCount: 10,
        cachedBodyBytes: 100_000_000,
        cachedAttachmentCount: 1,
        cachedAttachmentBytes: 1,
        aiCacheCount: 1,
        aiCacheBytes: 1,
        metadataAndIndexBytes: 1,
        accounts: []
    )

    // Standard width: 3 tiny segments hit 4pt floor, dominant segment shrinks so total == usableWidth
    let gap = 2.0
    let totalWidth = 200.0
    let widths = skewed.barWidths(totalWidth: totalWidth, minWidth: 4, gap: gap)
    #expect(widths.count == 4)
    let usableWidth = totalWidth - Double(widths.count - 1) * gap
    let sum = widths.reduce(0.0) { $0 + $1.width }
    #expect(sum <= usableWidth + 0.0001)
    #expect(abs(sum - usableWidth) < 0.0001)
    for seg in widths where seg.kind != .bodies {
        #expect(abs(seg.width - 4.0) < 0.0001)
    }
    let bodiesWidth = widths.first(where: { $0.kind == .bodies })!.width
    #expect(abs(bodiesWidth - (usableWidth - 12.0)) < 0.0001)

    // Very narrow container where 4 * minWidth > usableWidth still never clips
    let narrowTotal = 16.0
    let narrowWidths = skewed.barWidths(totalWidth: narrowTotal, minWidth: 4, gap: gap)
    let narrowUsable = narrowTotal - Double(narrowWidths.count - 1) * gap
    let narrowSum = narrowWidths.reduce(0.0) { $0 + $1.width }
    #expect(narrowSum <= narrowUsable + 0.0001)
}

@Test func diagnosticsStateResolverDistinguishesLoadingErrorAndEmptyWithoutSpinning() {
    // Loading with no data -> .loading
    #expect(
        DiagnosticsStateResolver.resolveSyncHealth(report: nil, isLoading: true, error: nil)
            == .loading
    )
    #expect(
        DiagnosticsStateResolver.resolveStorage(breakdown: nil, isLoading: true, error: nil)
            == .loading
    )

    // Load finished with RPC error and nil data -> .error (must NOT spin or misreport empty)
    #expect(
        DiagnosticsStateResolver.resolveSyncHealth(report: nil, isLoading: false, error: "RPC timeout")
            == .error("RPC timeout")
    )
    #expect(
        DiagnosticsStateResolver.resolveStorage(breakdown: nil, isLoading: false, error: "RPC timeout")
            == .error("RPC timeout")
    )

    // Load finished with nil data and no explicit error -> .error(nil) (never infinite spinner)
    #expect(
        DiagnosticsStateResolver.resolveSyncHealth(report: nil, isLoading: false, error: nil)
            == .error(nil)
    )
    #expect(
        DiagnosticsStateResolver.resolveStorage(breakdown: nil, isLoading: false, error: nil)
            == .error(nil)
    )

    // Valid empty report -> .empty
    let emptyReport = SyncHealthReport(generatedAtTs: 1_767_000_000, accounts: [])
    #expect(
        DiagnosticsStateResolver.resolveSyncHealth(report: emptyReport, isLoading: false, error: nil)
            == .empty
    )

    // Valid populated report & storage -> .loaded
    let account = AccountSyncHealth(
        accountId: "gmail",
        displayName: "Gmail",
        email: "user@gmail.com",
        protocolName: "imap_smtp",
        state: .idle,
        idleActive: true,
        lastSyncTs: 1_767_000_000,
        consecutiveErrors: 0,
        backoffSecs: nil,
        nextRetryTs: nil,
        lastError: nil
    )
    let populatedReport = SyncHealthReport(generatedAtTs: 1_767_000_000, accounts: [account])
    #expect(
        DiagnosticsStateResolver.resolveSyncHealth(report: populatedReport, isLoading: false, error: nil)
            == .loaded
    )

    let breakdown = StorageBreakdown(
        dbBytes: 1024,
        walBytes: 0,
        totalDiskBytes: 1024,
        messageCount: 1,
        cachedBodyCount: 1,
        cachedBodyBytes: 512,
        cachedAttachmentCount: 0,
        cachedAttachmentBytes: 0,
        aiCacheCount: 0,
        aiCacheBytes: 0,
        metadataAndIndexBytes: 512,
        accounts: []
    )
    #expect(
        DiagnosticsStateResolver.resolveStorage(breakdown: breakdown, isLoading: false, error: nil)
            == .loaded
    )
}
