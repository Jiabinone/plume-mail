import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Test func sieveL10nEnAndZhKeysAndPlaceholdersAreAligned() {
    let enKeys = Set(SieveRulesL10n.enTable.keys)
    let zhKeys = Set(SieveRulesL10n.zhHansTable.keys)
    #expect(!enKeys.isEmpty)
    #expect(enKeys == zhKeys)
    #expect(SieveRulesL10n.allKeys == enKeys)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:[0-9]+\\$)?(?:lld|@|d|f|s)")
    let normalizeSpec: (String) -> String = { raw in
        raw.replacingOccurrences(of: #"^[0-9]+\$"#, with: "", options: .regularExpression)
    }

    for key in enKeys {
        let enVal = SieveRulesL10n.enTable[key]!
        let zhVal = SieveRulesL10n.zhHansTable[key]!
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

@Test func sieveCompilerCalculatesMinimalRequireList() {
    let stopOnlyRule = MailRule(
        name: "Stop Noise",
        matchMode: .all,
        conditions: [RuleCondition(field: .subject, op: .contains, value: "URGENT")],
        actions: [],
        stopProcessing: true
    )
    let stopResult = SieveRulesEngine.compile([stopOnlyRule], localeCode: "en")
    #expect(stopResult.requiredCapabilities.isEmpty)
    #expect(!stopResult.script.contains("require "))
    #expect(stopResult.exportedRuleCount == 1)

    let flagOnlyRule = MailRule(
        name: "Star VIP",
        matchMode: .all,
        conditions: [RuleCondition(field: .from, op: .equals, value: "vip@acme.com")],
        actions: [RuleAction(kind: .star)],
        stopProcessing: false
    )
    let flagResult = SieveRulesEngine.compile([flagOnlyRule], localeCode: "en")
    #expect(flagResult.requiredCapabilities == ["imap4flags"])
    #expect(flagResult.script.contains("require [\"imap4flags\"];"))

    let bothRule = MailRule(
        name: "Archive Receipts",
        matchMode: .any,
        conditions: [
            RuleCondition(field: .subject, op: .contains, value: "Receipt"),
            RuleCondition(field: .hasUnsubscribe, op: .isOp, value: "true"),
        ],
        actions: [
            RuleAction(kind: .markRead),
            RuleAction(kind: .archive),
        ],
        stopProcessing: true
    )
    let bothResult = SieveRulesEngine.compile([bothRule], localeCode: "en")
    #expect(bothResult.requiredCapabilities == ["fileinto", "imap4flags"])
    #expect(bothResult.script.contains("require [\"fileinto\", \"imap4flags\"];"))
    #expect(bothResult.script.contains("anyof ("))
    #expect(bothResult.script.contains("exists \"List-Unsubscribe\""))
    #expect(bothResult.script.contains("addflag \"\\\\Seen\";"))
    #expect(bothResult.script.contains("fileinto \"Archive\";"))
    #expect(bothResult.script.contains("stop;"))
}

@Test func sieveCompilerEscapesStringsGlobsAndPreventsControlCharInjection() {
    let maliciousRule = MailRule(
        name: "Alert\n}\ndiscard;\n#",
        matchMode: .all,
        conditions: [
            RuleCondition(field: .subject, op: .contains, value: "A \"quoted\" \\path\r\ndiscard;"),
            RuleCondition(field: .subject, op: .endsWith, value: "v1.0*final?\\"),
            RuleCondition(field: .fromDomain, op: .notContains, value: "spam.invalid"),
        ],
        actions: [
            RuleAction(kind: .moveToFolder, value: "Team/\"Alpha\"\\Beta"),
        ],
        stopProcessing: false
    )

    let compiled = SieveRulesEngine.compile([maliciousRule], localeCode: "en")
    #expect(compiled.exportedRuleCount == 1)
    #expect(!compiled.script.contains("\ndiscard;"))
    #expect(compiled.script.contains("# Alert } discard; #"))
    #expect(compiled.script.contains("header :contains \"Subject\" \"A \\\"quoted\\\" \\\\pathdiscard;\""))
    #expect(compiled.script.contains("header :matches \"Subject\" \"*v1.0\\\\*final\\\\?\\\\\\\\\""))
    #expect(compiled.script.contains("not address :domain :contains \"From\" \"spam.invalid\""))
    #expect(compiled.script.contains("fileinto \"Team/\\\"Alpha\\\"\\\\Beta\";"))
}

@Test func sieveCompilerEmitsLossyWarningsAndSkipsLocalOnlyRules() {
    let hybridRule = MailRule(
        name: "Hybrid Promo",
        matchMode: .all,
        conditions: [
            RuleCondition(field: .fromDomain, op: .equals, value: "shop.example"),
            RuleCondition(field: .category, op: .isOp, value: MailCategory.promotions.rawValue),
            RuleCondition(field: .hasAttachment, op: .isOp, value: "true"),
            RuleCondition(field: .body, op: .contains, value: "coupon"),
        ],
        actions: [
            RuleAction(kind: .markRead),
            RuleAction(kind: .setCategory, value: MailCategory.promotions.rawValue),
            RuleAction(kind: .markNeedsReply, value: "true"),
        ]
    )

    let localOnlyRule = MailRule(
        name: "Local Category Only",
        matchMode: .all,
        conditions: [
            RuleCondition(field: .category, op: .isOp, value: MailCategory.newsletters.rawValue),
        ],
        actions: [
            RuleAction(kind: .setCategory, value: MailCategory.updates.rawValue),
        ]
    )

    let compiled = SieveRulesEngine.compile([hybridRule, localOnlyRule], localeCode: "en")
    #expect(compiled.exportedRuleCount == 1)
    #expect(compiled.skippedRuleCount == 1)
    #expect(compiled.requiredCapabilities == ["imap4flags"])
    #expect(compiled.warnings.contains { $0.message.contains("category") })
    #expect(compiled.warnings.contains { $0.message.contains("body") })
    #expect(compiled.warnings.contains { $0.message.contains("multipart/mixed") })
    #expect(compiled.warnings.contains { $0.message.contains("setCategory") })
    #expect(compiled.warnings.contains { $0.message.contains("markNeedsReply") })
    #expect(compiled.script.contains("# Skipped: Local Category Only"))
}

@Test func sieveRoundTripCompileAndParsePreservesExactFidelity() {
    let originalRules = [
        MailRule(
            name: "GitHub Security",
            matchMode: .all,
            conditions: [
                RuleCondition(field: .fromDomain, op: .equals, value: "github.com"),
                RuleCondition(field: .subject, op: .contains, value: "[Security]"),
                RuleCondition(field: .subject, op: .endsWith, value: "alert?"),
            ],
            actions: [
                RuleAction(kind: .star),
                RuleAction(kind: .moveToFolder, value: "Security/Alerts"),
            ],
            stopProcessing: true
        ),
        MailRule(
            name: "Clean Newsletters",
            matchMode: .any,
            conditions: [
                RuleCondition(field: .hasUnsubscribe, op: .isOp, value: "true"),
                RuleCondition(field: .from, op: .notContains, value: "ceo@"),
            ],
            actions: [
                RuleAction(kind: .markRead),
                RuleAction(kind: .archive),
            ],
            stopProcessing: false
        ),
    ]

    let compiled = SieveRulesEngine.compile(originalRules, localeCode: "en")
    #expect(compiled.exportedRuleCount == 2)
    #expect(compiled.warnings.isEmpty)

    let parsed = SieveRulesParser.parse(compiled.script, existingRules: [], localeCode: "en")
    #expect(parsed.declaredCapabilities == ["fileinto", "imap4flags"])
    #expect(parsed.candidates.count == 2)
    #expect(parsed.exactCount == 2)
    #expect(parsed.partialCount == 0)
    #expect(parsed.skippedCount == 0)

    for (idx, original) in originalRules.enumerated() {
        let candidate = parsed.candidates[idx]
        #expect(candidate.fidelity == .exact)
        #expect(candidate.sourceTitle == original.name)
        let rule = candidate.rule!
        #expect(rule.stopProcessing == original.stopProcessing)
        #expect(MailRuleSignature(rule: rule) == MailRuleSignature(rule: original))
        #expect(MailRuleHelper.clientValidationError(for: rule, localeCode: "en") == nil)
    }
}

@Test func sieveParserHandlesSampleScriptCommentsDuplicatesAndUnsafeActions() {
    let sampleEn = SieveRulesEngine.sampleImportScript(localeCode: "en")
    let samplePreview = SieveRulesParser.parse(sampleEn, existingRules: [], localeCode: "en")
    #expect(samplePreview.declaredCapabilities == ["fileinto", "imap4flags", "vacation"])
    #expect(samplePreview.candidates.count == 4)
    #expect(samplePreview.exactCount >= 2)
    #expect(samplePreview.skippedCount == 1)

    let vacationCandidate = samplePreview.candidates.last!
    #expect(vacationCandidate.fidelity == .skipped)
    #expect(vacationCandidate.rule == nil)

    // Duplicate detection against existing rule
    let existingGitHub = MailRule(
        name: "Existing GitHub",
        matchMode: .any,
        conditions: [
            RuleCondition(field: .fromDomain, op: .equals, value: "github.com"),
            RuleCondition(field: .fromDomain, op: .equals, value: "gitlab.com"),
        ],
        actions: [
            RuleAction(kind: .markRead),
            RuleAction(kind: .archive),
        ]
    )

    let dupPreview = SieveRulesParser.parse(sampleEn, existingRules: [existingGitHub], localeCode: "en")
    #expect(dupPreview.duplicateCount == 1)
    let matchedDup = dupPreview.candidates.first { $0.isDuplicate }
    #expect(matchedDup != nil)

    // Destructive / unsupported actions & tests script
    let unsafeScript = """
    require ["fileinto", "reject", "envelope"];

    /* Block dangerous actions safely */
    if allof (
      size :over 5M,
      not address :is "From" "ceo@acme.com",
      address :is "From" "boss@acme.com"
    ) {
      addflag "\\\\Flagged";
      redirect "external@attacker.invalid";
      discard;
    } elsif header :is "X-Custom" "1" {
      reject "No thanks";
    } else {
      keep;
    }
    """

    let unsafePreview = SieveRulesParser.parse(unsafeScript, existingRules: [], localeCode: "en")
    #expect(unsafePreview.candidates.count == 2)
    let first = unsafePreview.candidates[0]
    #expect(first.fidelity == .partial)
    #expect(first.sourceTitle == "Block dangerous actions safely")
    #expect(first.rule?.conditions == [RuleCondition(field: .from, op: .equals, value: "boss@acme.com")])
    #expect(first.rule?.actions == [RuleAction(kind: .star)])
    #expect(first.diagnostics.contains { $0.severity == .warning })

    let second = unsafePreview.candidates[1]
    #expect(second.fidelity == .skipped)
    #expect(second.rule == nil)

    let sampleZh = SieveRulesEngine.sampleImportScript(localeCode: "zh-Hans")
    let sampleZhPreview = SieveRulesParser.parse(sampleZh, existingRules: [], localeCode: "zh-Hans")
    #expect(sampleZhPreview.candidates.count == 4)
    #expect(sampleZhPreview.skippedCount == 1)
}

@Test func sieveParserEnforcesBoundsAndHandlesMalformedInputGracefully() {
    let unterminated = """
    if header :contains "Subject" "unclosed {
      fileinto "Archive";
    }
    """
    let unterminatedPreview = SieveRulesParser.parse(unterminated, localeCode: "en")
    #expect(unterminatedPreview.diagnostics.contains { $0.severity == .warning || $0.severity == .error })

    let deepNesting = String(repeating: "allof (", count: 24)
        + "exists \"List-Unsubscribe\""
        + String(repeating: ")", count: 24)
    let deepScript = "if \(deepNesting) { fileinto \"Archive\"; }"
    let deepPreview = SieveRulesParser.parse(deepScript, localeCode: "en")
    #expect(deepPreview.diagnostics.contains { $0.severity == .error }
        || deepPreview.candidates.first?.diagnostics.contains { $0.severity == .error || $0.severity == .warning } == true)

    let hugeScript = String(repeating: "# comment\n", count: 60_000)
    let hugePreview = SieveRulesParser.parse(hugeScript, localeCode: "en")
    #expect(hugePreview.diagnostics.contains { $0.severity == .error })
    #expect(hugePreview.candidates.isEmpty)
}
