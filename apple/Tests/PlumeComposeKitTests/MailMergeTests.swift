import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Test("Parses RFC 4180 CSV with UTF-8 BOM, quoted commas, escaped quotes, and multiline cells")
func parsesRfc4180CsvWithEdgeCases() {
    let csv = "\u{FEFF}email,name,company,note\r\n"
        + "\"alice@acme.com\",\"Doe, Alice\",\"Acme \"\"Labs\"\"\",\"Line 1\nLine 2\"\r\n"
        + "bob@beta.io,Bob,Beta Inc,Simple note\r\n"

    let result = MailMergeEngine.parseTable(rawText: csv)
    #expect(result.delimiter == ",")
    #expect(result.headers == ["email", "name", "company", "note"])
    #expect(result.emailColumn == "email")
    #expect(result.recipients.count == 2)
    #expect(result.duplicateCount == 0)
    #expect(result.invalidRows.isEmpty)

    let alice = result.recipients[0]
    #expect(alice.email == "alice@acme.com")
    #expect(alice.displayName == "Doe, Alice")
    #expect(alice.fields["company"] == "Acme \"Labs\"")
    #expect(alice.fields["note"] == "Line 1\nLine 2")

    let bob = result.recipients[1]
    #expect(bob.email == "bob@beta.io")
    #expect(bob.displayName == "Bob")
}

@Test("Auto-detects TSV delimiter and Chinese headers")
func parsesTsvWithChineseHeaders() {
    let tsv = "姓名\t邮箱\t公司\n张伟\twei@star.cn\t星辰科技\n李娜\tna@moon.cn\t明月工作室"
    let result = MailMergeEngine.parseTable(rawText: tsv)

    #expect(result.delimiter == "\t")
    #expect(result.emailColumn == "邮箱")
    #expect(result.recipients.count == 2)
    #expect(result.recipients[0].email == "wei@star.cn")
    #expect(result.recipients[0].displayName == "张伟")
    #expect(result.recipients[1].fields["公司"] == "明月工作室")
}

@Test("Deduplicates case-insensitively, reports invalid rows, and enforces maxRecipients cap")
func deduplicatesValidatesAndCapsRecipients() {
    let csv = """
    to,first_name,last_name
    Jane <Jane@Acme.com>,Jane,Doe
    jane@acme.com,Jane,Duplicate
    not-an-email,Bad,Row
    ,Empty,Row
    second@acme.com,Second,User
    third@acme.com,Third,User
    """

    let result = MailMergeEngine.parseTable(rawText: csv, maxRecipients: 2)
    #expect(result.emailColumn == "to")
    #expect(result.recipients.count == 2)
    #expect(result.recipients[0].email == "jane@acme.com")
    #expect(result.recipients[0].displayName == "Jane Doe")
    #expect(result.recipients[1].email == "second@acme.com")
    #expect(result.duplicateCount == 1)
    #expect(result.cappedCount == 1)
    #expect(result.invalidRows.count == 2)
    #expect(result.invalidRows[0].reason == .invalidEmail)
    #expect(result.invalidRows[1].reason == .emptyEmail)
}

@Test("Renders {{var}} and {{var|fallback}} case-insensitively and flags missing variables")
func rendersTemplatesWithFallbackAndMissingDetection() {
    let csv = """
    email,Name,Company
    alex@acme.com,Alex,Acme
    sam@beta.io,Sam,
    """
    let parsed = MailMergeEngine.parseTable(rawText: csv)
    let now: Int64 = 1_760_000_000

    let batch = MailMergeEngine.renderBatch(
        batchId: "launch-01",
        subjectTemplate: "Update for {{name}} ({{role|Partner}})",
        bodyTemplate: "Hi {{NAME}},\n\nCongrats on {{company}}! Also CC {{team}}.",
        recipients: parsed.recipients,
        pacing: .stagger15s,
        now: now
    )

    #expect(batch.count == 2)

    let first = batch[0]
    #expect(first.subject == "Update for Alex (Partner)")
    #expect(first.textBody == "Hi Alex,\n\nCongrats on Acme! Also CC {{team}}.")
    #expect(first.missingVariables == ["team"])
    #expect(first.scheduledSendAtTs == now + 15)

    let second = batch[1]
    #expect(second.subject == "Update for Sam (Partner)")
    #expect(second.textBody == "Hi Sam,\n\nCongrats on {{company}}! Also CC {{team}}.")
    #expect(second.missingVariables == ["company", "team"])
    #expect(second.scheduledSendAtTs == now + 30)
}

@Test("Generates deterministic idempotency keys and supports immediate undo vs staggered pacing")
func deterministicIdempotencyAndPacing() {
    let csv = "email,name\na@example.com,Alice\nb@example.com,Bob"
    let recipients = MailMergeEngine.parseTable(rawText: csv).recipients
    let now: Int64 = 1_760_000_100

    let runA = MailMergeEngine.renderBatch(
        batchId: "batch-alpha",
        subjectTemplate: "Hi {{name}}",
        bodyTemplate: "Hello",
        recipients: recipients,
        pacing: .immediateUndo,
        now: now
    )
    let runB = MailMergeEngine.renderBatch(
        batchId: "batch-alpha",
        subjectTemplate: "Hi {{name}}",
        bodyTemplate: "Hello",
        recipients: recipients,
        pacing: .immediateUndo,
        now: now
    )
    let runOtherBatch = MailMergeEngine.renderBatch(
        batchId: "batch-beta",
        subjectTemplate: "Hi {{name}}",
        bodyTemplate: "Hello",
        recipients: recipients,
        pacing: .stagger5s,
        now: now
    )

    #expect(runA[0].idempotencyKey == runB[0].idempotencyKey)
    #expect(runA[1].idempotencyKey == runB[1].idempotencyKey)
    #expect(runA[0].idempotencyKey != runA[1].idempotencyKey)
    #expect(runA[0].idempotencyKey != runOtherBatch[0].idempotencyKey)
    #expect(runA[0].scheduledSendAtTs == nil)
    #expect(runOtherBatch[0].scheduledSendAtTs == now + 5)
    #expect(runOtherBatch[1].scheduledSendAtTs == now + 10)
}

@Test("Merges ContactSuggestions into CSV without duplicating existing emails")
func mergesContactsWithoutDuplicates() {
    let contacts = [
        ContactSuggestion(email: "alex@acme.com", displayName: "Alex Chen"),
        ContactSuggestion(email: "maya@northstar.vc", displayName: "Maya Lin"),
    ]
    let initialCsv = MailMergeEngine.csvFromContacts([contacts[0]])
    let mergedCsv = MailMergeEngine.mergeContacts(contacts, intoRawCsv: initialCsv)
    let parsed = MailMergeEngine.parseTable(rawText: mergedCsv)

    #expect(parsed.recipients.count == 2)
    #expect(parsed.recipients[0].fields["first_name"] == "Alex")
    #expect(parsed.recipients[1].email == "maya@northstar.vc")
}

@Test("Demo sample CSV parses cleanly for both EN and ZH-Hans locales")
func demoSampleCsvParsesCleanly() {
    for locale in ["en", "zh-Hans"] {
        let csv = MailMergeEngine.demoSampleCsv(localeCode: locale)
        let parsed = MailMergeEngine.parseTable(rawText: csv)
        #expect(parsed.isValid)
        #expect(parsed.recipients.count == 4)
        #expect(parsed.invalidRows.isEmpty)

        let tpl = MailMergeEngine.demoSampleTemplate(localeCode: locale)
        let rendered = MailMergeEngine.renderBatch(
            batchId: "demo",
            subjectTemplate: tpl.subject,
            bodyTemplate: tpl.body,
            recipients: parsed.recipients,
            pacing: .stagger5s,
            now: 1_760_000_000
        )
        #expect(rendered.count == 4)
        #expect(rendered.allSatisfy { $0.missingVariables.isEmpty })
    }
}

@Test("MailMergeL10n has 100% EN and ZH-Hans key and format-specifier parity")
func mailMergeL10nParity() {
    let enKeys = Set(MailMergeL10n.enTable.keys)
    let zhKeys = Set(MailMergeL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let specifierRegex = try! NSRegularExpression(pattern: "%(?:lld|d|@|f)")
    for key in enKeys.sorted() {
        let en = MailMergeL10n.enTable[key]!
        let zh = MailMergeL10n.zhHansTable[key]!
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enSpecs = specifierRegex.matches(in: en, range: NSRange(en.startIndex..., in: en))
            .map { (en as NSString).substring(with: $0.range) }
        let zhSpecs = specifierRegex.matches(in: zh, range: NSRange(zh.startIndex..., in: zh))
            .map { (zh as NSString).substring(with: $0.range) }
        #expect(enSpecs == zhSpecs)
    }

    let requiredDiagnosticsAndPreviewKeys = [
        "merge.preview.mode_source",
        "merge.preview.mode_rendered",
        "merge.preview.mode_toggle_help",
        "merge.skipped.click_hint",
        "merge.skipped.duplicates_title_fmt",
        "merge.skipped.invalid_title_fmt",
        "merge.skipped.row_fmt",
        "merge.skipped.first_seen_fmt",
        "merge.skipped.reason_empty",
        "merge.skipped.reason_invalid",
        "merge.skipped.empty_value",
        "merge.skipped.more_fmt",
    ]
    for key in requiredDiagnosticsAndPreviewKeys {
        #expect(MailMergeL10n.enTable[key] != nil)
        #expect(MailMergeL10n.zhHansTable[key] != nil)
    }
}

@Test("Records exact duplicate row numbers, normalized emails, and first-seen rows across mixed CSV")
func recordsDuplicateRowsAndInvalidRowNumbersInMixedCsv() {
    let csv = """
    email,name
    Alice <alice@acme.com>,Alice
    bad-email,Bad
    ALICE@ACME.COM,Alice Upper
    ,Empty
    bob@beta.io,Bob
    alice@acme.com,Alice Triple
    BOB@BETA.IO,Bob Dup
    carol@gamma.org,Carol
    """

    let result = MailMergeEngine.parseTable(rawText: csv, maxRecipients: 2)
    #expect(result.recipients.map(\.email) == ["alice@acme.com", "bob@beta.io"])
    #expect(result.cappedCount == 1)

    #expect(result.invalidRows == [
        MailMergeInvalidRow(rowNumber: 2, rawValue: "bad-email", reason: .invalidEmail),
        MailMergeInvalidRow(rowNumber: 4, rawValue: "", reason: .emptyEmail),
    ])

    #expect(result.duplicateCount == 3)
    #expect(result.duplicateRows.count == result.duplicateCount)
    #expect(result.duplicateRows == [
        MailMergeDuplicateRow(rowNumber: 3, email: "alice@acme.com", firstSeenRowNumber: 1),
        MailMergeDuplicateRow(rowNumber: 6, email: "alice@acme.com", firstSeenRowNumber: 1),
        MailMergeDuplicateRow(rowNumber: 7, email: "bob@beta.io", firstSeenRowNumber: 5),
    ])
}

@Test("MailMergeParseResult initializer stays backward compatible when omitting duplicateRows")
func parseResultInitDefaultsDuplicateRowsToEmpty() {
    let legacy = MailMergeParseResult(
        delimiter: ",",
        headers: ["email"],
        emailColumn: "email",
        recipients: [],
        duplicateCount: 0,
        cappedCount: 0,
        invalidRows: []
    )
    #expect(legacy.duplicateRows.isEmpty)
}
