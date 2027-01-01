import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeRule(
    id: String,
    name: String? = nil,
    enabled: Bool = true,
    accountId: String? = nil,
    matchMode: RuleMatchMode = .all,
    conditions: [RuleCondition],
    actions: [RuleAction],
    stopProcessing: Bool = false,
    priority: Int = 100
) -> MailRule {
    MailRule(
        id: id,
        name: name ?? id,
        enabled: enabled,
        accountId: accountId,
        matchMode: matchMode,
        conditions: conditions,
        actions: actions,
        stopProcessing: stopProcessing,
        priority: priority
    )
}

@Test func auditDetectsDuplicateEnabledRulesAndIgnoresDisabled() {
    let primary = makeRule(
        id: "r1",
        name: "Stripe Star",
        conditions: [RuleCondition(field: .fromDomain, op: .equals, value: "stripe.com")],
        actions: [RuleAction(kind: .star)],
        priority: 10
    )
    let duplicate = makeRule(
        id: "r2",
        name: "Stripe Star Copy",
        conditions: [RuleCondition(field: .fromDomain, op: .isOp, value: "@STRIPE.COM.")],
        actions: [RuleAction(kind: .star)],
        priority: 20
    )
    let disabledDup = makeRule(
        id: "r3",
        name: "Disabled Copy",
        enabled: false,
        conditions: [RuleCondition(field: .fromDomain, op: .equals, value: "stripe.com")],
        actions: [RuleAction(kind: .star)],
        priority: 30
    )
    let otherAccountRule = makeRule(
        id: "r4",
        name: "Work Account Stripe",
        accountId: "work",
        conditions: [RuleCondition(field: .fromDomain, op: .equals, value: "stripe.com")],
        actions: [RuleAction(kind: .star)],
        priority: 40
    )

    // r1 has accountId == nil, so r4 (same signature, scoped to "work") is also redundant under r1.
    let report = MailRuleAuditor.audit(rules: [primary, duplicate, disabledDup, otherAccountRule])
    #expect(report.auditedRuleCount == 3)
    #expect(report.disabledRuleCount == 1)
    #expect(report.findings.contains { $0.kind == .duplicateRule(primaryRuleId: "r1", duplicateRuleId: "r2") })
    #expect(report.findings.contains { $0.kind == .duplicateRule(primaryRuleId: "r1", duplicateRuleId: "r4") })
    #expect(!report.findings.contains { finding in
        if case .duplicateRule(_, let dupId) = finding.kind { return dupId == "r3" }
        return false
    })

    // Distinct account scopes do not duplicate each other
    var scopedFirst = primary
    scopedFirst.accountId = "gmail"
    let scopedReport = MailRuleAuditor.audit(rules: [scopedFirst, otherAccountRule])
    #expect(scopedReport.isHealthy)
}

@Test func auditDetectsStopProcessingShadowingWithoutFalsePositivesOnDisjointRules() {
    let blocker = makeRule(
        id: "blocker",
        name: "GitHub Catch-All",
        conditions: [RuleCondition(field: .fromDomain, op: .equals, value: "github.com")],
        actions: [RuleAction(kind: .markRead)],
        stopProcessing: true,
        priority: 5
    )
    let shadowedSubdomain = makeRule(
        id: "shadowed",
        name: "GitHub Security",
        conditions: [
            RuleCondition(field: .fromDomain, op: .equals, value: "alerts.github.com"),
            RuleCondition(field: .subject, op: .contains, value: "security"),
        ],
        actions: [RuleAction(kind: .star)],
        priority: 10
    )
    let unrelatedRule = makeRule(
        id: "unrelated",
        name: "Stripe Invoices",
        conditions: [RuleCondition(field: .fromDomain, op: .equals, value: "stripe.com")],
        actions: [RuleAction(kind: .star)],
        priority: 20
    )
    let disabledShadowed = makeRule(
        id: "disabled-later",
        name: "Disabled GitHub",
        enabled: false,
        conditions: [RuleCondition(field: .fromDomain, op: .equals, value: "github.com")],
        actions: [RuleAction(kind: .archive)],
        priority: 30
    )

    let report = MailRuleAuditor.audit(rules: [blocker, shadowedSubdomain, unrelatedRule, disabledShadowed])
    #expect(report.findings.count == 1)
    #expect(report.findings.first?.kind == .shadowedByStopProcessing(blockerRuleId: "blocker", shadowedRuleId: "shadowed"))
    #expect(report.findings.first?.editableRuleId == "shadowed")
}

@Test func auditDetectsConflictingActionsAndIgnoresDisjointBuiltInTemplates() {
    let ruleA = makeRule(
        id: "a",
        name: "Stripe Primary",
        conditions: [RuleCondition(field: .fromDomain, op: .equals, value: "stripe.com")],
        actions: [
            RuleAction(kind: .setCategory, value: "primary"),
            RuleAction(kind: .archive),
            RuleAction(kind: .markNeedsReply, value: "true"),
        ],
        priority: 10
    )
    let ruleB = makeRule(
        id: "b",
        name: "Stripe Finance Folder",
        conditions: [RuleCondition(field: .fromDomain, op: .equals, value: "stripe.com")],
        actions: [
            RuleAction(kind: .setCategory, value: "updates"),
            RuleAction(kind: .moveToFolder, value: "Finance"),
            RuleAction(kind: .markNeedsReply, value: "false"),
        ],
        priority: 20
    )
    let selfConflict = makeRule(
        id: "c",
        name: "Trash And Star",
        conditions: [RuleCondition(field: .subject, op: .contains, value: "Promo")],
        actions: [
            RuleAction(kind: .star),
            RuleAction(kind: .moveToFolder, value: "Trash"),
        ],
        priority: 30
    )

    let report = MailRuleAuditor.audit(rules: [ruleA, ruleB, selfConflict])
    #expect(report.findings.contains {
        $0.kind == .conflictingActions(firstRuleId: "a", secondRuleId: "b", conflictDetailKey: "folder")
    })
    #expect(report.findings.contains {
        $0.kind == .conflictingActions(firstRuleId: "a", secondRuleId: "b", conflictDetailKey: "category")
    })
    #expect(report.findings.contains {
        $0.kind == .conflictingActions(firstRuleId: "a", secondRuleId: "b", conflictDetailKey: "needs_reply")
    })
    #expect(report.findings.contains {
        $0.kind == .conflictingActions(firstRuleId: "c", secondRuleId: "c", conflictDetailKey: "trash_vs_keep")
    })
    #expect(report.errorCount >= 4)

    // Built-in templates installed together should produce 0 false-positive findings.
    let templates = MailRuleTemplate.builtInTemplates().enumerated().map { idx, tpl -> MailRule in
        var r = tpl.materializeRule(localeCode: "en", priority: Int32((idx + 1) * 10))
        r.id = "tpl-\(tpl.id)"
        return r
    }
    let templatesReport = MailRuleAuditor.audit(rules: templates)
    #expect(templatesReport.isHealthy)
}

@Test func auditDetectsEmptyAndNoopEnabledRules() {
    let emptyConds = makeRule(
        id: "empty-conds",
        name: "No Conditions",
        conditions: [],
        actions: [RuleAction(kind: .star)]
    )
    let emptyActs = makeRule(
        id: "empty-acts",
        name: "No Actions",
        conditions: [RuleCondition(field: .subject, op: .contains, value: "test")],
        actions: []
    )
    let blankValue = makeRule(
        id: "blank-val",
        name: "Blank Subject",
        conditions: [RuleCondition(field: .subject, op: .contains, value: "   ")],
        actions: [RuleAction(kind: .archive)]
    )
    let impossibleAll = makeRule(
        id: "impossible",
        name: "Impossible Bool",
        matchMode: .all,
        conditions: [
            RuleCondition(field: .hasAttachment, op: .isOp, value: "true"),
            RuleCondition(field: .hasAttachment, op: .isOp, value: "false"),
        ],
        actions: [RuleAction(kind: .star)]
    )
    let disabledNoop = makeRule(
        id: "disabled-noop",
        name: "Disabled Empty",
        enabled: false,
        conditions: [],
        actions: []
    )

    let report = MailRuleAuditor.audit(rules: [emptyConds, emptyActs, blankValue, impossibleAll, disabledNoop])
    #expect(report.auditedRuleCount == 4)
    #expect(report.disabledRuleCount == 1)
    #expect(report.findings.contains { $0.kind == .emptyOrNoopRule(ruleId: "empty-conds") && $0.severity == .error })
    #expect(report.findings.contains { $0.kind == .emptyOrNoopRule(ruleId: "empty-acts") && $0.severity == .error })
    #expect(report.findings.contains { $0.kind == .emptyOrNoopRule(ruleId: "blank-val") && $0.severity == .warning })
    #expect(report.findings.contains { $0.kind == .emptyOrNoopRule(ruleId: "impossible") && $0.severity == .warning })
    #expect(!report.findings.contains { $0.kind == .emptyOrNoopRule(ruleId: "disabled-noop") })
}

@Test func simulateRespectsOrderingMatchModesStopProcessingAndAggregatesOutcome() {
    let disabledRule = makeRule(
        id: "disabled",
        name: "Disabled Rule",
        enabled: false,
        conditions: [RuleCondition(field: .fromDomain, op: .equals, value: "github.com")],
        actions: [RuleAction(kind: .archive)],
        priority: 1
    )
    let nonMatchingBoundaryRule = makeRule(
        id: "boundary",
        name: "Fake Suffix",
        conditions: [RuleCondition(field: .fromDomain, op: .equals, value: "hub.com")],
        actions: [RuleAction(kind: .moveToFolder, value: "Spam")],
        priority: 5
    )
    let tagPrimaryRule = makeRule(
        id: "tag",
        name: "Tag Invoices",
        matchMode: .any,
        conditions: [
            RuleCondition(field: .subject, op: .contains, value: "Security"),
            RuleCondition(field: .hasAttachment, op: .isOp, value: "true"),
        ],
        actions: [
            RuleAction(kind: .star),
            RuleAction(kind: .setCategory, value: "updates"),
        ],
        stopProcessing: false,
        priority: 10
    )
    let stopRule = makeRule(
        id: "stop",
        name: "Alert Stop",
        matchMode: .all,
        conditions: [
            RuleCondition(field: .fromDomain, op: .equals, value: "github.com"),
            RuleCondition(field: .category, op: .isOp, value: "updates"),
        ],
        actions: [
            RuleAction(kind: .markRead),
            RuleAction(kind: .markNeedsReply, value: "true"),
            RuleAction(kind: .moveToFolder, value: "Security"),
        ],
        stopProcessing: true,
        priority: 20
    )
    let skippedRule = makeRule(
        id: "after-stop",
        name: "After Stop",
        conditions: [RuleCondition(field: .fromDomain, op: .equals, value: "github.com")],
        actions: [RuleAction(kind: .archive)],
        priority: 30
    )

    let sample = MailRuleSimulationSample(
        fromAddress: "noreply@alerts.github.com",
        fromName: "GitHub Security",
        subject: "Critical Security Alert",
        snippet: "Review your token permissions.",
        hasAttachment: false,
        accountId: "work",
        isVip: false,
        category: .primary
    )

    // Pass out-of-priority order to verify priority sorting
    let outcome = MailRuleAuditor.simulate(
        rules: [skippedRule, stopRule, tagPrimaryRule, nonMatchingBoundaryRule, disabledRule],
        sample: sample,
        localeCode: "en"
    )

    #expect(outcome.steps.count == 5)
    #expect(outcome.steps[0].ruleId == "disabled")
    #expect(outcome.steps[0].outcome == .disabled)
    #expect(outcome.steps[1].ruleId == "boundary")
    #expect(outcome.steps[1].outcome == .notMatched)
    #expect(outcome.steps[2].ruleId == "tag")
    #expect(outcome.steps[2].outcome == .matched)
    #expect(outcome.steps[3].ruleId == "stop")
    #expect(outcome.steps[3].outcome == .matched)
    #expect(outcome.steps[3].stoppedProcessing == true)
    #expect(outcome.steps[4].ruleId == "after-stop")
    #expect(outcome.steps[4].outcome == .skippedAfterStop)

    #expect(outcome.matchedCount == 2)
    #expect(outcome.star == true)
    #expect(outcome.markRead == true)
    #expect(outcome.finalCategory == "updates")
    #expect(outcome.finalFolder == "Security")
    #expect(outcome.markNeedsReply == true)
    #expect(outcome.archive == false)
    #expect(outcome.delete == false)
    #expect(outcome.stoppedByRuleName == "Alert Stop")
}

@Test func simulationSampleHydratesFromMessageDetailAndDemoPresetsWork() {
    let summary = MessageSummary(
        id: "msg-1",
        accountId: "gmail",
        folderPath: "INBOX",
        uid: 42,
        threadId: "t-1",
        subject: "Monthly Invoice #99",
        from: EmailAddress(name: "Stripe", address: "billing@stripe.com"),
        to: [EmailAddress(name: "User", address: "me@gmail.com")],
        dateTs: 1_767_200_000,
        snippet: "Short snippet",
        isRead: false,
        isStarred: false,
        isDraft: false,
        hasAttachments: true,
        needsReply: false,
        category: .updates,
        unsubscribeUrl: "https://stripe.com/unsub",
        isVip: true
    )
    let detail = MessageDetail(
        summary: summary,
        cc: [],
        textBody: "Full invoice body text"
    )
    let hydrated = MailRuleSimulationSample.from(detail: detail)
    #expect(hydrated.fromAddress == "billing@stripe.com")
    #expect(hydrated.fromName == "Stripe")
    #expect(hydrated.subject == "Monthly Invoice #99")
    #expect(hydrated.snippet == "Full invoice body text")
    #expect(hydrated.hasAttachment == true)
    #expect(hydrated.accountId == "gmail")
    #expect(hydrated.isVip == true)
    #expect(hydrated.category == .updates)
    #expect(hydrated.hasUnsubscribe == true)

    for locale in ["en", "zh-Hans"] {
        let presets = MailRuleAuditor.demoPresets(localeCode: locale)
        #expect(presets.count == 3)
        for preset in presets {
            #expect(!preset.title.isEmpty)
            #expect(!preset.sample.fromAddress.isEmpty)
            #expect(!preset.sample.subject.isEmpty)
        }
    }
}

@Test func auditorL10nEnAndZhKeysAndPlaceholdersAreAligned() {
    let enKeys = Set(MailRuleAuditorL10n.enTable.keys)
    let zhKeys = Set(MailRuleAuditorL10n.zhHansTable.keys)
    #expect(!enKeys.isEmpty)
    #expect(enKeys == zhKeys)
    #expect(MailRuleAuditorL10n.allKeys == enKeys)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:[0-9]+\\$)?(?:lld|@|d|f|s)")
    let normalizeSpec: (String) -> String = { raw in
        raw.replacingOccurrences(of: #"^[0-9]+\$"#, with: "", options: .regularExpression)
    }

    for key in enKeys {
        let enVal = MailRuleAuditorL10n.enTable[key]!
        let zhVal = MailRuleAuditorL10n.zhHansTable[key]!
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enMatches = placeholderRegex.matches(
            in: enVal,
            range: NSRange(enVal.startIndex..., in: enVal)
        ).map { normalizeSpec(String(enVal[Range($0.range, in: enVal)!]).replacingOccurrences(of: "%", with: "")) }.sorted()
        let zhMatches = placeholderRegex.matches(
            in: zhVal,
            range: NSRange(zhVal.startIndex..., in: zhVal)
        ).map { normalizeSpec(String(zhVal[Range($0.range, in: zhVal)!]).replacingOccurrences(of: "%", with: "")) }.sorted()
        #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
    }

    let finding = MailRuleAuditFinding(
        id: "dup:1:2",
        severity: .warning,
        kind: .duplicateRule(primaryRuleId: "1", duplicateRuleId: "2"),
        editableRuleId: "2",
        primaryRuleName: "Rule A",
        secondaryRuleName: "Rule B"
    )
    for locale in ["en", "zh-Hans"] {
        #expect(!finding.localizedTitle(localeCode: locale).isEmpty)
        #expect(finding.localizedExplanation(localeCode: locale).contains("Rule A"))
        #expect(finding.localizedExplanation(localeCode: locale).contains("Rule B"))
    }
}
