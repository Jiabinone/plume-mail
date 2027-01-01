import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Test func builtInTemplatesAreNonDestructiveValidAndLocalized() {
    let templates = MailRuleTemplate.builtInTemplates()
    #expect(templates.count == 6)

    let ids = Set(templates.map(\.id))
    #expect(ids.count == 6)

    for template in templates {
        #expect(!template.icon.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!template.conditions.isEmpty)
        #expect(!template.actions.isEmpty)

        // Ensure no destructive actions exist
        for action in template.actions {
            #expect(action.kind.rawValue != "delete")
        }

        for locale in ["en", "zh-Hans"] {
            let title = RuleTemplatesAndPortabilityL10n.string(template.titleKey, localeCode: locale)
            let subtitle = RuleTemplatesAndPortabilityL10n.string(template.subtitleKey, localeCode: locale)
            #expect(title != template.titleKey)
            #expect(subtitle != template.subtitleKey)
            #expect(!title.isEmpty)
            #expect(!subtitle.isEmpty)

            let rule = template.materializeRule(localeCode: locale, priority: 20)
            #expect(rule.id.isEmpty)
            #expect(rule.name == title)
            #expect(rule.enabled == true)
            #expect(rule.accountId == nil)
            #expect(rule.priority == 20)
            #expect(rule.hitCount == 0)
            #expect(rule.lastHitTs == nil)
            #expect(
                MailRuleHelper.clientValidationError(for: rule, localeCode: locale) == nil,
                "Template \(template.id) failed validation for \(locale)"
            )
        }
    }
}

@Test func ruleSignatureNormalizesOrderingWhitespaceCaseAndRuntimeFields() {
    let ruleA = MailRule(
        id: "rule-1",
        name: "Invoices EN",
        enabled: true,
        accountId: "acc-1",
        matchMode: .any,
        conditions: [
            RuleCondition(field: .subject, op: .contains, value: "  Invoice "),
            RuleCondition(field: .fromDomain, op: .isOp, value: " @Stripe.COM. "),
        ],
        actions: [
            RuleAction(kind: .setCategory, value: " Primary "),
            RuleAction(kind: .star),
        ],
        stopProcessing: false,
        priority: 10,
        hitCount: 42,
        lastHitTs: 1_767_200_000
    )

    let ruleB = MailRule(
        id: "rule-999",
        name: "发票规则 ZH",
        enabled: false,
        accountId: nil,
        matchMode: .any,
        conditions: [
            RuleCondition(field: .fromDomain, op: .equals, value: "stripe.com"),
            RuleCondition(field: .subject, op: .contains, value: "invoice"),
        ],
        actions: [
            RuleAction(kind: .star),
            RuleAction(kind: .setCategory, value: "primary"),
        ],
        stopProcessing: true,
        priority: 99,
        hitCount: 0,
        lastHitTs: nil
    )

    #expect(MailRuleSignature(rule: ruleA) == MailRuleSignature(rule: ruleB))

    var differentMode = ruleB
    differentMode.matchMode = .all
    #expect(MailRuleSignature(rule: ruleA) != MailRuleSignature(rule: differentMode))

    var differentAction = ruleB
    differentAction.actions = [RuleAction(kind: .archive)]
    #expect(MailRuleSignature(rule: ruleA) != MailRuleSignature(rule: differentAction))
}

@Test func l10nEnAndZhKeysAndPlaceholdersAreAligned() {
    let enKeys = Set(RuleTemplatesAndPortabilityL10n.enTable.keys)
    let zhKeys = Set(RuleTemplatesAndPortabilityL10n.zhHansTable.keys)
    #expect(!enKeys.isEmpty)
    #expect(enKeys == zhKeys)
    #expect(RuleTemplatesAndPortabilityL10n.allKeys == enKeys)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:[0-9]+\\$)?(?:lld|@|d|f|s)")
    let normalizeSpec: (String) -> String = { raw in
        raw.replacingOccurrences(of: #"^[0-9]+\$"#, with: "", options: .regularExpression)
    }

    for key in enKeys {
        let enVal = RuleTemplatesAndPortabilityL10n.enTable[key]!
        let zhVal = RuleTemplatesAndPortabilityL10n.zhHansTable[key]!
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
}


@Test func encodeBundleStripsRuntimeFieldsAndAccountNoiseWithSortedPrettyJson() throws {
    let dirtyRule = MailRule(
        id: "local-rule-42",
        name: "Stripe Invoices",
        enabled: true,
        accountId: "local-account-uuid",
        matchMode: .all,
        conditions: [
            RuleCondition(field: .fromDomain, op: .equals, value: "stripe.com"),
        ],
        actions: [
            RuleAction(kind: .star),
        ],
        stopProcessing: true,
        priority: 15,
        hitCount: 128,
        lastHitTs: 1_767_200_123,
        createdAtTs: 1_767_000_000,
        updatedAtTs: 1_767_200_123
    )

    let data = try MailRulePortabilityCodec.encodeBundle(rules: [dirtyRule], nowTs: 1_767_300_000)
    let jsonText = try #require(String(data: data, encoding: .utf8) as String?)
    #expect(jsonText.contains("\n"))
    #expect(jsonText.contains("\"schema_version\" : 1"))
    #expect(jsonText.contains("\"exported_at_ts\" : 1767300000"))

    let bundle = try JSONDecoder().decode(MailRuleExportBundle.self, from: data)
    #expect(bundle.schemaVersion == 1)
    #expect(bundle.exportedAtTs == 1_767_300_000)
    #expect(bundle.rules.count == 1)
    let exported = bundle.rules[0]
    #expect(exported.name == "Stripe Invoices")
    #expect(exported.hitCount == 0)
    #expect(exported.lastHitTs == nil)
    #expect(exported.accountId == nil)
    #expect(exported.stopProcessing == true)
}

@Test func previewImportRoundTripsDeduplicatesAndFiltersInvalidEntries() throws {
    let existingRule = MailRule(
        id: "existing-1",
        name: "Existing Invoices",
        enabled: true,
        accountId: "work",
        matchMode: .all,
        conditions: [
            RuleCondition(field: .fromDomain, op: .equals, value: "stripe.com"),
        ],
        actions: [
            RuleAction(kind: .star),
        ],
        priority: 10
    )

    let payload = """
    {
      "schema_version": 1,
      "exported_at_ts": 1767300000,
      "rules": [
        {
          "id": "remote-dup",
          "name": "Duplicate With Different Name & Case",
          "enabled": false,
          "account_id": "other-mac-acc",
          "match_mode": "all",
          "conditions": [
            { "field": "from_domain", "op": "is", "value": " @STRIPE.COM " }
          ],
          "actions": [
            { "kind": "star" }
          ],
          "hit_count": 99
        },
        {
          "id": "remote-new-1",
          "name": "  GitHub CI Quiet  ",
          "enabled": true,
          "account_id": "other-mac-acc",
          "match_mode": "any",
          "conditions": [
            { "field": "from_domain", "op": "equals", "value": "github.com" },
            { "field": "subject", "op": "contains", "value": "[CI]" }
          ],
          "actions": [
            { "kind": "mark_read" },
            { "kind": "archive" }
          ],
          "priority": 25,
          "hit_count": 17,
          "last_hit_ts": 1767250000
        },
        {
          "id": "remote-intra-dup",
          "name": "GitHub CI Again",
          "match_mode": "any",
          "conditions": [
            { "field": "subject", "op": "contains", "value": "[ci]" },
            { "field": "from_domain", "op": "equals", "value": "github.com" }
          ],
          "actions": [
            { "kind": "archive" },
            { "kind": "mark_read" }
          ]
        },
        {
          "id": "bad-empty-name",
          "name": "   ",
          "match_mode": "all",
          "conditions": [{ "field": "subject", "op": "contains", "value": "test" }],
          "actions": [{ "kind": "star" }]
        },
        {
          "id": "bad-empty-conditions",
          "name": "No Conditions",
          "match_mode": "all",
          "conditions": [],
          "actions": [{ "kind": "star" }]
        },
        {
          "id": "bad-empty-actions",
          "name": "No Actions",
          "match_mode": "all",
          "conditions": [{ "field": "subject", "op": "contains", "value": "test" }],
          "actions": []
        },
        {
          "id": "bad-unknown-field",
          "name": "Corrupt Schema Entry",
          "match_mode": "all",
          "conditions": [{ "field": "nonexistent_field", "op": "equals", "value": "x" }],
          "actions": [{ "kind": "star" }]
        }
      ]
    }
    """.data(using: .utf8)!

    let preview = try MailRulePortabilityCodec.previewImport(from: payload, existingRules: [existingRule])
    #expect(preview.schemaVersion == 1)
    #expect(preview.duplicateSkippedCount == 2)
    #expect(preview.invalidSkippedCount == 4)
    #expect(preview.rulesToImport.count == 1)

    let imported = preview.rulesToImport[0]
    #expect(imported.id.isEmpty)
    #expect(imported.name == "GitHub CI Quiet")
    #expect(imported.accountId == nil)
    #expect(imported.hitCount == 0)
    #expect(imported.lastHitTs == nil)
    #expect(MailRuleHelper.clientValidationError(for: imported, localeCode: "en") == nil)
}

@Test func previewImportRejectsMalformedJsonAndUnsupportedSchemaVersion() {
    let malformed = Data("{ not valid json".utf8)
    #expect(throws: MailRulePortabilityError.invalidJson) {
        try MailRulePortabilityCodec.previewImport(from: malformed, existingRules: [])
    }

    let unsupportedVersion = """
    {
      "schema_version": 2,
      "exported_at_ts": 1767300000,
      "rules": []
    }
    """.data(using: .utf8)!
    #expect(throws: MailRulePortabilityError.unsupportedSchemaVersion(2)) {
        try MailRulePortabilityCodec.previewImport(from: unsupportedVersion, existingRules: [])
    }
}


@Test func builtInTemplatesHaveUniqueSignaturesAndRoundTripThroughPortabilityCodec() throws {
    let templates = MailRuleTemplate.builtInTemplates()
    let signatures = Set(templates.map(MailRuleSignature.init(template:)))
    #expect(signatures.count == 6)

    let materialized = templates.enumerated().map { idx, tpl in
        var rule = tpl.materializeRule(localeCode: "en", priority: Int32((idx + 1) * 10))
        rule.id = "persisted-\(idx)"
        rule.accountId = "local-acc"
        rule.hitCount = UInt64(idx + 5)
        rule.lastHitTs = 1_767_200_000
        return rule
    }

    let exportedData = try MailRulePortabilityCodec.encodeBundle(rules: materialized, nowTs: 1_767_300_500)
    let previewEmpty = try MailRulePortabilityCodec.previewImport(from: exportedData, existingRules: [])
    #expect(previewEmpty.rulesToImport.count == 6)
    #expect(previewEmpty.duplicateSkippedCount == 0)
    #expect(previewEmpty.invalidSkippedCount == 0)
    for imported in previewEmpty.rulesToImport {
        #expect(imported.id.isEmpty)
        #expect(imported.accountId == nil)
        #expect(imported.hitCount == 0)
        #expect(imported.lastHitTs == nil)
    }

    // Re-importing against the already-installed set skips all 6 as duplicates
    let previewDup = try MailRulePortabilityCodec.previewImport(from: exportedData, existingRules: materialized)
    #expect(previewDup.rulesToImport.isEmpty)
    #expect(previewDup.duplicateSkippedCount == 6)
    #expect(previewDup.invalidSkippedCount == 0)

    // Error localization check
    #expect(!MailRulePortabilityError.invalidJson.localizedMessage(localeCode: "en").isEmpty)
    #expect(!MailRulePortabilityError.invalidJson.localizedMessage(localeCode: "zh-Hans").isEmpty)
    #expect(MailRulePortabilityError.unsupportedSchemaVersion(9).localizedMessage(localeCode: "en").contains("9"))
    #expect(MailRulePortabilityError.unsupportedSchemaVersion(9).localizedMessage(localeCode: "zh-Hans").contains("9"))
}
