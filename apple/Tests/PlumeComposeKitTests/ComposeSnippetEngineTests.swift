import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

private func makeTemplate(
    id: String,
    title: String,
    shortcut: String,
    body: String,
    usageCount: UInt64 = 0,
    updatedAtTs: Int64 = 0
) -> ReplyTemplate {
    ReplyTemplate(
        id: id,
        title: title,
        shortcut: shortcut,
        body: body,
        usageCount: usageCount,
        createdAtTs: updatedAtTs,
        updatedAtTs: updatedAtTs
    )
}

@Test func slashDetectionMatchesValidTrailingTokensAndSignatures() {
    let bare = ComposeSnippetEngine.detectTrailingSlashQuery(in: "/")
    #expect(bare?.token == "")
    #expect(bare.map { String("/"[$0.range]) } == "/")

    let atStart = ComposeSnippetEngine.detectTrailingSlashQuery(in: "/ack")
    #expect(atStart?.token == "ack")
    #expect(atStart.map { String("/ack"[$0.range]) } == "/ack")

    let afterSpace = "Hi there /meet_2026-a"
    let spaceMatch = ComposeSnippetEngine.detectTrailingSlashQuery(in: afterSpace)
    #expect(spaceMatch?.token == "meet_2026-a")
    #expect(spaceMatch.map { String(afterSpace[$0.range]) } == "/meet_2026-a")

    let afterNewline = "Line 1\n/合作"
    let cjkMatch = ComposeSnippetEngine.detectTrailingSlashQuery(in: afterNewline)
    #expect(cjkMatch?.token == "合作")
    #expect(cjkMatch.map { String(afterNewline[$0.range]) } == "/合作")

    let sig = "\n\n-- \nJiabin Feng"
    let withSig = "Hi Alex /intro" + sig
    let sigMatch = ComposeSnippetEngine.detectTrailingSlashQuery(in: withSig, signatureBlock: sig)
    #expect(sigMatch?.token == "intro")
    #expect(sigMatch.map { String(withSig[$0.range]) } == "/intro")

    let implicitSigMatch = ComposeSnippetEngine.detectTrailingSlashQuery(in: withSig)
    #expect(implicitSigMatch?.token == "intro")
    #expect(implicitSigMatch.map { String(withSig[$0.range]) } == "/intro")

    let max24 = "/" + String(repeating: "a", count: 24)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: max24)?.token.count == 24)

    let over24 = "/" + String(repeating: "a", count: 25)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: over24) == nil)
}

@Test func slashDetectionRejectsUrlsPathsAndTerminatedTokens() {
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "plain text") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "/ack ") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "/ack\n") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "https://example.com") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "https://example.com/ack") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "Check http://localhost:8080/api") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "mailto:hello@acme.com/info") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "/Users/jiabin/docs") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "/tmp/foo") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "See /etc/hosts") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "/foo/") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "foo/bar") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "1/2") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "//comment") == nil)
    #expect(ComposeSnippetEngine.detectTrailingSlashQuery(in: "/file.txt") == nil)
}

@Test func templateMatchingFollowsDeterministicRelevanceRanking() {
    let exact = makeTemplate(id: "t-exact", title: "General Greeting", shortcut: "pro", body: "Hello there")
    let prefix = makeTemplate(id: "t-prefix", title: "Proposal Follow-up", shortcut: "proposal", body: "Following up")
    let titleHit = makeTemplate(id: "t-title", title: "Weekly Pro Sync", shortcut: "sync", body: "Agenda")
    let bodyHit = makeTemplate(id: "t-body", title: "Update", shortcut: "upd", body: "Please review the pro plan")
    let miss = makeTemplate(id: "t-miss", title: "Receipt", shortcut: "rcpt", body: "Paid in full")

    let pool = [bodyHit, miss, titleHit, prefix, exact]
    let ranked = ComposeSnippetEngine.matchTemplates(query: "PRO", templates: pool, limit: 5)
    #expect(ranked.map(\.id) == ["t-exact", "t-prefix", "t-title", "t-body"])

    let limited = ComposeSnippetEngine.matchTemplates(query: "pro", templates: pool, limit: 2)
    #expect(limited.map(\.id) == ["t-exact", "t-prefix"])

    let emptyQuery = ComposeSnippetEngine.matchTemplates(
        query: "",
        templates: [
            makeTemplate(id: "a", title: "A", shortcut: "a", body: "A", usageCount: 1),
            makeTemplate(id: "b", title: "B", shortcut: "b", body: "B", usageCount: 5),
            makeTemplate(id: "c", title: "C", shortcut: "c", body: "C", usageCount: 3),
        ],
        limit: 2
    )
    #expect(emptyQuery.map(\.id) == ["b", "c"])
}

@Test func slashCompletionPreservesSurroundingTextAndSignature() {
    let sig = "\n\n-- \nJiabin"
    let body = "Hi team,\n/intro" + sig
    let query = ComposeSnippetEngine.detectTrailingSlashQuery(in: body, signatureBlock: sig)!
    let expanded = "Welcome to {{company}}!"

    let completed = ComposeSnippetEngine.applySlashCompletion(
        in: body,
        query: query,
        expandedText: expanded
    )
    #expect(completed == "Hi team,\nWelcome to {{company}}!" + sig)
}

@Test func customPlaceholderExtractionExcludesBuiltInsAndDeduplicates() {
    #expect(ComposeSnippetEngine.builtInVariables == ["sender_name", "subject", "date", "my_name"])

    let sample = """
    Hi {{sender_name}} ({{ SENDER_NAME }}),
    Regarding {{subject}} on {{date}}, {{my_name}} from {{ company }} would like to confirm {{project_name-1}}.
    Please send {{Company}} updates and {{项目预算}} before {{deadline}}.
    Invalid: {{}} {{has space}} {{\(String(repeating: "x", count: 41))}}.
    """
    let extracted = ComposeSnippetEngine.extractCustomPlaceholders(from: sample)
    #expect(extracted == ["company", "project_name-1", "项目预算", "deadline"])
}

@Test func placeholderSubstitutionHandlesWhitespaceCaseAndPartialValues() {
    let body = "Hello {{ company }}, your {{Project}} quote ({{ COMPANY }}) is {{amount}}. Sent on {{date}}."
    let updated = ComposeSnippetEngine.substitutePlaceholders(
        in: body,
        values: [
            "company": "Acme Corp",
            "project": "Apollo",
            "amount": "   ",
        ]
    )
    #expect(updated == "Hello Acme Corp, your Apollo quote (Acme Corp) is {{amount}}. Sent on {{date}}.")

    let remaining = ComposeSnippetEngine.unresolvedPlaceholders(in: updated)
    #expect(remaining == ["amount", "date"])

    let fullyFilled = ComposeSnippetEngine.substitutePlaceholders(
        in: updated,
        values: ["amount": "$12,000", "date": "2027-01-15"]
    )
    #expect(ComposeSnippetEngine.unresolvedPlaceholders(in: fullyFilled).isEmpty)
}

@Test func demoTemplatesProvideVariableRichSnippetsAndMergeCleanly() {
    let enDemo = ComposeSnippetEngine.demoTemplates(localeCode: "en")
    let zhDemo = ComposeSnippetEngine.demoTemplates(localeCode: "zh-Hans")
    #expect(!enDemo.isEmpty)
    #expect(enDemo.count == zhDemo.count)
    #expect(enDemo.contains { !ComposeSnippetEngine.extractCustomPlaceholders(from: $0.body).isEmpty })
    #expect(zhDemo.contains { !ComposeSnippetEngine.extractCustomPlaceholders(from: $0.body).isEmpty })

    let existing = [
        makeTemplate(id: "daemon-ack", title: "Ack", shortcut: "ack", body: "Got it"),
        makeTemplate(id: "custom-intro", title: "My Intro", shortcut: "intro", body: "Custom"),
    ]
    let merged = ComposeSnippetEngine.effectiveTemplates(
        base: existing,
        isDemoMode: true,
        localeCode: "en"
    )
    #expect(merged.filter { $0.shortcut == "intro" }.count == 1)
    #expect(merged.first(where: { $0.shortcut == "intro" })?.id == "custom-intro")
    #expect(merged.count > existing.count)

    let nonDemo = ComposeSnippetEngine.effectiveTemplates(
        base: existing,
        isDemoMode: false,
        localeCode: "en"
    )
    #expect(nonDemo == existing)
}

@Test func composeSnippetL10nHasCompleteEnAndZhParity() {
    let enKeys = Set(ComposeSnippetL10n.enTable.keys)
    let zhKeys = Set(ComposeSnippetL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = ComposeSnippetL10n.enTable[key]!
        let zhVal = ComposeSnippetL10n.zhHansTable[key]!
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enMatches = placeholderRegex.matches(
            in: enVal,
            range: NSRange(enVal.startIndex..., in: enVal)
        ).map { String(enVal[Range($0.range, in: enVal)!]) }
        let zhMatches = placeholderRegex.matches(
            in: zhVal,
            range: NSRange(zhVal.startIndex..., in: zhVal)
        ).map { String(zhVal[Range($0.range, in: zhVal)!]) }
        #expect(enMatches == zhMatches, "Format placeholder mismatch for key: \(key)")
    }

    #expect(ComposeSnippetL10n.string("compose.vars.apply", localeCode: "en") != "compose.vars.apply")
    #expect(ComposeSnippetL10n.string("compose.vars.apply", localeCode: "zh-Hans") != ComposeSnippetL10n.string("compose.vars.apply", localeCode: "en"))
    #expect(ComposeSnippetL10n.format("compose.vars.guard_plural", localeCode: "en", Int64(2)).contains("2"))
    #expect(ComposeSnippetL10n.format("compose.vars.guard_plural", localeCode: "zh-Hans", Int64(2)).contains("2"))

    let enHint = ComposeSnippetL10n.string("compose.slash.kbd_hint", localeCode: "en")
    let zhHint = ComposeSnippetL10n.string("compose.slash.kbd_hint", localeCode: "zh-Hans")
    #expect(enHint != "compose.slash.kbd_hint")
    #expect(zhHint != "compose.slash.kbd_hint")
    #expect(enHint != zhHint)
    #expect(enHint.contains("Esc"))
    #expect(zhHint.contains("Esc"))
}

@Test func clampedSelectionIndexHandlesEmptyNegativeAndHighBounds() {
    #expect(ComposeSnippetEngine.clampedSelectionIndex(0, count: 0) == 0)
    #expect(ComposeSnippetEngine.clampedSelectionIndex(3, count: 0) == 0)
    #expect(ComposeSnippetEngine.clampedSelectionIndex(-2, count: -1) == 0)

    #expect(ComposeSnippetEngine.clampedSelectionIndex(-5, count: 4) == 0)
    #expect(ComposeSnippetEngine.clampedSelectionIndex(0, count: 4) == 0)
    #expect(ComposeSnippetEngine.clampedSelectionIndex(2, count: 4) == 2)
    #expect(ComposeSnippetEngine.clampedSelectionIndex(3, count: 4) == 3)
    #expect(ComposeSnippetEngine.clampedSelectionIndex(4, count: 4) == 3)
    #expect(ComposeSnippetEngine.clampedSelectionIndex(99, count: 4) == 3)
}

@Test func moveSelectionIndexWrapsAroundAndHandlesEdgeCounts() {
    // Empty or invalid counts always return 0
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: 0, count: 0, delta: 1) == 0)
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: 0, count: 0, delta: -1) == 0)
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: 2, count: -3, delta: 1) == 0)

    // Single item stays at 0
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: 0, count: 1, delta: 1) == 0)
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: 0, count: 1, delta: -1) == 0)

    // Multi-item wrap-around forward and backward
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: 0, count: 4, delta: 1) == 1)
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: 2, count: 4, delta: 1) == 3)
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: 3, count: 4, delta: 1) == 0)

    #expect(ComposeSnippetEngine.moveSelectionIndex(current: 3, count: 4, delta: -1) == 2)
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: 1, count: 4, delta: -1) == 0)
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: 0, count: 4, delta: -1) == 3)

    // Out-of-bounds current clamps before applying delta
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: -3, count: 4, delta: 1) == 1)
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: -3, count: 4, delta: -1) == 3)
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: 10, count: 4, delta: 1) == 0)
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: 10, count: 4, delta: -1) == 2)
    #expect(ComposeSnippetEngine.moveSelectionIndex(current: 10, count: 4, delta: 0) == 3)
}

@Test func selectedTemplateResolvesClampedOrNilWhenEmpty() {
    #expect(ComposeSnippetEngine.selectedTemplate(in: [], index: 0) == nil)
    #expect(ComposeSnippetEngine.selectedTemplate(in: [], index: -1) == nil)

    let pool = [
        makeTemplate(id: "t0", title: "First", shortcut: "first", body: "One"),
        makeTemplate(id: "t1", title: "Second", shortcut: "second", body: "Two"),
        makeTemplate(id: "t2", title: "Third", shortcut: "third", body: "Three"),
    ]
    #expect(ComposeSnippetEngine.selectedTemplate(in: pool, index: -2)?.id == "t0")
    #expect(ComposeSnippetEngine.selectedTemplate(in: pool, index: 0)?.id == "t0")
    #expect(ComposeSnippetEngine.selectedTemplate(in: pool, index: 1)?.id == "t1")
    #expect(ComposeSnippetEngine.selectedTemplate(in: pool, index: 2)?.id == "t2")
    #expect(ComposeSnippetEngine.selectedTemplate(in: pool, index: 8)?.id == "t2")
}
