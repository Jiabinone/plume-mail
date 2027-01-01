import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Test func signatureVariableInterpolationExpandsKnownTokensAndPreservesUnknown() {
    let fixedDate = Date(timeIntervalSince1970: 1_767_225_600) // 2026-01-01 00:00:00 UTC
    let utc = TimeZone(secondsFromGMT: 0)!

    let template = "Best,\n{{name}} <{{email}}>\nDate: {{date}}\nRef: {{custom_token}}"
    let rendered = SignatureStudioEngine.renderBody(
        template,
        accountName: "Alice Zhang",
        accountEmail: "alice@studio.dev",
        date: fixedDate,
        timeZone: utc
    )

    #expect(rendered == "Best,\nAlice Zhang <alice@studio.dev>\nDate: 2026-01-01\nRef: {{custom_token}}")

    // Empty accountName falls back cleanly to accountEmail
    let emailFallback = SignatureStudioEngine.renderBody(
        "Cheers, {{name}}",
        accountName: "   ",
        accountEmail: "ops@studio.dev",
        date: fixedDate,
        timeZone: utc
    )
    #expect(emailFallback == "Cheers, ops@studio.dev")
}

@Test func signatureContextResolutionRespectsProfileNoneAndLegacyFallbackPriority() {
    let fixedDate = Date(timeIntervalSince1970: 1_767_225_600)
    let utc = TimeZone(secondsFromGMT: 0)!

    let fullProfile = SignatureProfile(
        id: "prof-full",
        title: "Executive",
        body: "Best regards,\n{{name}}\n{{email}} · {{date}}"
    )
    let compactProfile = SignatureProfile(
        id: "prof-compact",
        title: "Compact",
        body: "Best,\n{{name}}",
        isCompact: true
    )

    let state = SignatureStudioState(
        version: 1,
        profiles: [fullProfile, compactProfile],
        assignments: [
            "work": AccountSignatureAssignment(
                newMessageSignatureId: "prof-full",
                replyForwardSignatureId: "prof-compact"
            ),
            "personal": AccountSignatureAssignment(
                newMessageSignatureId: nil,
                replyForwardSignatureId: SignatureStudioEngine.noSignatureSentinel
            ),
            "dangling": AccountSignatureAssignment(
                newMessageSignatureId: "missing-profile-id",
                replyForwardSignatureId: nil
            ),
        ]
    )

    // Work account: full on newMessage, compact on reply & forward
    let workNew = SignatureStudioEngine.resolveSignature(
        accountId: "work",
        context: .newMessage,
        state: state,
        accountFallback: "Legacy Work Sig",
        accountName: "Alex Chen",
        accountEmail: "alex@work.dev",
        date: fixedDate,
        timeZone: utc
    )
    #expect(workNew == "Best regards,\nAlex Chen\nalex@work.dev · 2026-01-01")

    let workReply = SignatureStudioEngine.resolveSignature(
        accountId: "work",
        context: .reply,
        state: state,
        accountFallback: "Legacy Work Sig",
        accountName: "Alex Chen",
        accountEmail: "alex@work.dev",
        date: fixedDate,
        timeZone: utc
    )
    #expect(workReply == "Best,\nAlex Chen")

    let workForward = SignatureStudioEngine.resolveSignature(
        accountId: "work",
        context: .forward,
        state: state,
        accountFallback: "Legacy Work Sig",
        accountName: "Alex Chen",
        accountEmail: "alex@work.dev",
        date: fixedDate,
        timeZone: utc
    )
    #expect(workForward == "Best,\nAlex Chen")

    // Personal account: nil inherits legacy, __none__ suppresses legacy even when fallback exists
    let personalNew = SignatureStudioEngine.resolveSignature(
        accountId: "personal",
        context: .newMessage,
        state: state,
        accountFallback: "\nLegacy Personal Sig  \r\n\n",
        accountName: "Alex",
        accountEmail: "alex@me.dev",
        date: fixedDate,
        timeZone: utc
    )
    #expect(personalNew == "Legacy Personal Sig")

    let personalReply = SignatureStudioEngine.resolveSignature(
        accountId: "personal",
        context: .reply,
        state: state,
        accountFallback: "Legacy Personal Sig",
        accountName: "Alex",
        accountEmail: "alex@me.dev",
        date: fixedDate,
        timeZone: utc
    )
    #expect(personalReply == nil)

    // Dangling profile ID safely falls back to legacy signature
    let danglingNew = SignatureStudioEngine.resolveSignature(
        accountId: "dangling",
        context: .newMessage,
        state: state,
        accountFallback: "Fallback Sig",
        accountName: "Alex",
        accountEmail: "alex@dangling.dev",
        date: fixedDate,
        timeZone: utc
    )
    #expect(danglingNew == "Fallback Sig")
}

@Test @MainActor func signatureStudioStoreCrudPersistenceAndDemoIsolation() throws {
    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("plume-sig-studio-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }

    let fileURL = tempDir.appendingPathComponent("signature-studio.json")
    let persistence = SignatureStudioPersistence(fileURL: fileURL)

    // Production store persists CRUD and clears dangling assignments on delete
    let store = SignatureStudioStore(persistence: persistence, isDemoMode: false)
    let templates = SignatureStudioEngine.starterTemplates(localeCode: "en")
    #expect(templates.count == 4)

    let added = store.addFromTemplate(templates[0], nowTs: 1_767_000_000)
    let custom = store.addProfile(title: "Board", body: "Regards,\n{{name}}", isCompact: false, nowTs: 1_767_000_100)
    store.updateProfile(id: custom.id, title: "Board Updated", body: "Sincerely,\n{{name}}", isCompact: true, nowTs: 1_767_000_200)

    store.setAssignment(accountId: "acct-1", context: .newMessage, signatureId: custom.id)
    store.setAssignment(accountId: "acct-1", context: .reply, signatureId: added.id)
    #expect(FileManager.default.fileExists(atPath: fileURL.path))

    // Reload from disk verifies JSON round-trip
    let reloaded = SignatureStudioStore(persistence: persistence, isDemoMode: false)
    #expect(reloaded.state.profiles.count == 2)
    #expect(reloaded.state.profiles.first(where: { $0.id == custom.id })?.title == "Board Updated")
    #expect(reloaded.assignment(for: "acct-1").newMessageSignatureId == custom.id)
    #expect(reloaded.assignment(for: "acct-1").replyForwardSignatureId == added.id)

    // Deleting a profile clears only matching assignment slots and preserves others
    reloaded.deleteProfile(id: custom.id)
    #expect(reloaded.state.profiles.count == 1)
    #expect(reloaded.assignment(for: "acct-1").newMessageSignatureId == nil)
    #expect(reloaded.assignment(for: "acct-1").replyForwardSignatureId == added.id)

    // Deleting the remaining assigned profile prunes the empty assignment entry
    reloaded.deleteProfile(id: added.id)
    #expect(reloaded.state.assignments["acct-1"] == nil)

    // Demo store must never touch disk
    let demoURL = tempDir.appendingPathComponent("should-not-exist.json")
    let demoAccounts = [
        AccountInfo(
            id: "work",
            displayName: "Work",
            email: EmailAddress(name: "Lin Zhiyao", address: "zhiyao@studio.example.com"),
            color: .blue,
            protocolType: .imapSmtp,
            enabled: true,
            state: .connected,
            unreadCount: 2
        ),
        AccountInfo(
            id: "personal",
            displayName: "Personal",
            email: EmailAddress(name: "Zhiyao", address: "zhiyao@me.example.com"),
            color: .teal,
            protocolType: .gmailApi,
            enabled: true,
            state: .connected,
            unreadCount: 0
        ),
    ]
    let demoStore = SignatureStudioStore(
        persistence: SignatureStudioPersistence(fileURL: demoURL),
        isDemoMode: true,
        demoAccounts: demoAccounts,
        localeCode: "en"
    )
    #expect(!demoStore.state.profiles.isEmpty)
    #expect(demoStore.assignment(for: "work").newMessageSignatureId != demoStore.assignment(for: "work").replyForwardSignatureId)
    #expect(demoStore.assignment(for: "personal").replyForwardSignatureId == SignatureStudioEngine.noSignatureSentinel)

    _ = demoStore.addProfile(title: "Temp Demo Sig", body: "Hi")
    #expect(!FileManager.default.fileExists(atPath: demoURL.path))
}

@Test func signatureStudioDemoStateProducesDistinctNewVsReplyDefaults() {
    let accounts = [
        AccountInfo(
            id: "a1",
            displayName: "Studio",
            email: EmailAddress(name: "Maya", address: "maya@studio.io"),
            color: .indigo,
            protocolType: .imapSmtp,
            enabled: true,
            state: .connected,
            unreadCount: 1
        ),
        AccountInfo(
            id: "a2",
            displayName: "Personal",
            email: EmailAddress(name: "Maya", address: "maya@gmail.com"),
            color: .green,
            protocolType: .gmailApi,
            enabled: true,
            state: .connected,
            unreadCount: 0
        ),
    ]

    let state = SignatureStudioEngine.demoState(accounts: accounts, localeCode: "zh-Hans")
    #expect(state.profiles.count == 4)

    let a1New = SignatureStudioEngine.resolveSignature(
        accountId: "a1",
        context: .newMessage,
        state: state,
        accountFallback: nil,
        accountName: "Maya",
        accountEmail: "maya@studio.io"
    )
    let a1Reply = SignatureStudioEngine.resolveSignature(
        accountId: "a1",
        context: .reply,
        state: state,
        accountFallback: nil,
        accountName: "Maya",
        accountEmail: "maya@studio.io"
    )
    #expect(a1New != nil)
    #expect(a1Reply != nil)
    #expect(a1New != a1Reply)

    let a2Reply = SignatureStudioEngine.resolveSignature(
        accountId: "a2",
        context: .reply,
        state: state,
        accountFallback: "Legacy",
        accountName: "Maya",
        accountEmail: "maya@gmail.com"
    )
    #expect(a2Reply == nil)

    // Verify ComposeSignatureHelper cleanly swaps between New/Reply/None resolved signatures
    let initialNewBody = ComposeSignatureHelper.applyInitialSignature(body: "Hello team,", signature: a1New)
    let swappedToA2Reply = ComposeSignatureHelper.swapSignature(in: initialNewBody, from: a1New, to: a2Reply)
    #expect(swappedToA2Reply == "Hello team,")
    let swappedToA1Reply = ComposeSignatureHelper.swapSignature(in: initialNewBody, from: a1New, to: a1Reply)
    #expect(swappedToA1Reply.contains("-- \n\(a1Reply ?? "")"))
}

@Test func signatureStudioL10nEnAndZhHansParity() {
    let enKeys = Set(SignatureStudioL10n.enTable.keys)
    let zhKeys = Set(SignatureStudioL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(SignatureStudioL10n.allKeys == enKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let en = SignatureStudioL10n.string(key, localeCode: "en")
        let zh = SignatureStudioL10n.string(key, localeCode: "zh-Hans")
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(en != key)
        #expect(zh != key)
        #expect(formatPlaceholders(en) == formatPlaceholders(zh))
    }
}

private func formatPlaceholders(_ text: String) -> [String] {
    let pattern = #"%(\d+\$)?(lld|@)"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
    let range = NSRange(text.startIndex..<text.endIndex, in: text)
    return regex.matches(in: text, range: range).compactMap { match in
        Range(match.range, in: text).map { String(text[$0]) }
    }.sorted()
}
