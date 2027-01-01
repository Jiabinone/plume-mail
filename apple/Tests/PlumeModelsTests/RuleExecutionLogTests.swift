import Foundation
import Testing
@testable import PlumeModels

@Test func ruleExecutionLogEntryDecodesSnakeCaseJsonAndUnknownSource() throws {
    let json = """
    [
      {
        "id": "log-1",
        "rule_id": "rule-github",
        "rule_name": "GitHub Security",
        "message_id": "gmail:INBOX:101",
        "account_id": "gmail",
        "message_subject": "New SSH key added",
        "from_addr": "noreply@github.com",
        "actions_summary": "mark_read, move:Archive, category:updates",
        "trigger_source": "auto_sync",
        "executed_at_ts": 1760000100
      },
      {
        "id": "log-2",
        "rule_id": "rule-manual",
        "rule_name": "Manual Sweep",
        "message_id": "work:INBOX:202",
        "account_id": "work",
        "message_subject": "Invoice #42",
        "from_addr": "billing@stripe.com",
        "actions_summary": "star, needs_reply:true",
        "trigger_source": "manual_run",
        "executed_at_ts": 1760000000
      },
      {
        "id": "log-3",
        "rule_id": "rule-future",
        "rule_name": "Future Trigger",
        "message_id": "work:INBOX:203",
        "account_id": "work",
        "message_subject": "Hello",
        "from_addr": "sender@example.com",
        "actions_summary": "archive",
        "trigger_source": "imap_hook_v2",
        "executed_at_ts": 1759999900
      }
    ]
    """
    let entries = try JSONDecoder().decode([RuleExecutionLogEntry].self, from: Data(json.utf8))
    #expect(entries.count == 3)
    #expect(entries[0].ruleId == "rule-github")
    #expect(entries[0].triggerSource == .autoSync)
    #expect(entries[1].triggerSource == .manualRun)
    #expect(entries[2].triggerSource == .unknown)
}

@Test func ruleHitStatAndClearResultDecodeSnakeCase() throws {
    let statsJson = """
    [{"rule_id":"r1","rule_name":"VIP Star","hit_count_logged":12,"last_hit_ts":1760001000}]
    """
    let stats = try JSONDecoder().decode([RuleHitStat].self, from: Data(statsJson.utf8))
    #expect(stats.count == 1)
    #expect(stats[0].id == "r1")
    #expect(stats[0].hitCountLogged == 12)

    let clearJson = #"{"deleted_count":6}"#
    let clearResult = try JSONDecoder().decode(RuleAuditLogClearResult.self, from: Data(clearJson.utf8))
    #expect(clearResult.deletedCount == 6)
}

@Test func actionTokenLocalizationFormatsEnAndZh() {
    let summary = "mark_read, move:Archive, label:Finance, category:updates, needs_reply:false"
    let enLabels = RuleExecutionLogFormatter.localizedActionLabels(from: summary, localeCode: "en")
    #expect(enLabels == [
        "Mark Read",
        "Move → Archive",
        "Label: Finance",
        "Category: Updates",
        "Clear Needs Reply",
    ])

    let zhLabels = RuleExecutionLogFormatter.localizedActionLabels(from: summary, localeCode: "zh-Hans")
    #expect(zhLabels == [
        "标为已读",
        "移动 → Archive",
        "标签：Finance",
        "分类：动态通知",
        "清除待回复",
    ])
}

@Test func filterEntriesSupportsRuleSourceAndSearchQuery() {
    let sample = [
        RuleExecutionLogEntry(
            id: "1",
            ruleId: "r-gh",
            ruleName: "GitHub Security",
            messageId: "m1",
            accountId: "gmail",
            messageSubject: "New SSH key",
            fromAddr: "noreply@github.com",
            actionsSummary: "star",
            triggerSource: .autoSync,
            executedAtTs: 1_760_000_200
        ),
        RuleExecutionLogEntry(
            id: "2",
            ruleId: "r-stripe",
            ruleName: "Stripe Invoice",
            messageId: "m2",
            accountId: "work",
            messageSubject: "Invoice #901",
            fromAddr: "billing@stripe.com",
            actionsSummary: "mark_read, move:Archive",
            triggerSource: .manualRun,
            executedAtTs: 1_760_000_100
        ),
    ]

    #expect(RuleExecutionLogFormatter.filterEntries(sample, ruleId: "r-gh", triggerFilter: .all, searchText: "").map(\.id) == ["1"])
    #expect(RuleExecutionLogFormatter.filterEntries(sample, ruleId: nil, triggerFilter: .manualRun, searchText: "").map(\.id) == ["2"])
    #expect(RuleExecutionLogFormatter.filterEntries(sample, ruleId: nil, triggerFilter: .all, searchText: "archive").map(\.id) == ["2"])
    #expect(RuleExecutionLogFormatter.filterEntries(sample, ruleId: nil, triggerFilter: .autoSync, searchText: "stripe").isEmpty)
    #expect(RuleExecutionLogFormatter.distinctRules(from: sample).map(\.id) == ["r-gh", "r-stripe"])
}

@Test func ruleExecutionLogRelativeTimeAndClipboardSummary() {
    let entry = RuleExecutionLogEntry(
        id: "1",
        ruleId: "r1",
        ruleName: "Stripe Finance",
        messageId: "m1",
        accountId: "work",
        messageSubject: "Invoice #42",
        fromAddr: "billing@stripe.com",
        actionsSummary: "star, archive",
        triggerSource: .manualRun,
        executedAtTs: 1_760_000_000
    )

    #expect(RuleExecutionLogFormatter.relativeTimestamp(executedAtTs: 1_760_000_000, nowTs: 1_760_000_030, localeCode: "en") == "Just now")
    #expect(RuleExecutionLogFormatter.relativeTimestamp(executedAtTs: 1_760_000_000, nowTs: 1_760_000_300, localeCode: "zh-Hans") == "5 分钟前")
    #expect(RuleExecutionLogFormatter.relativeTimestamp(executedAtTs: 1_760_000_000, nowTs: 1_760_007_200, localeCode: "en") == "2h ago")

    let copied = RuleExecutionLogFormatter.clipboardSummary(for: entry, nowTs: 1_760_003_600, localeCode: "en")
    #expect(copied.contains("Stripe Finance"))
    #expect(copied.contains("Invoice #42"))
    #expect(copied.contains("billing@stripe.com"))
    #expect(copied.contains("Star · Archive"))
}

@Test func ruleExecutionLogL10nEnAndZhKeysAreSymmetric() {
    let enKeys = Set(RuleExecutionLogL10n.enTable.keys)
    let zhKeys = Set(RuleExecutionLogL10n.zhHansTable.keys)
    let missingInZh = enKeys.subtracting(zhKeys)
    let missingInEn = zhKeys.subtracting(enKeys)
    #expect(missingInZh.isEmpty, "Missing in ZH-Hans: \(missingInZh.sorted())")
    #expect(missingInEn.isEmpty, "Missing in EN: \(missingInEn.sorted())")
    #expect(!enKeys.isEmpty)
}
