import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeComposeKit

private func makeTempDir(prefix: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func makeSummary(
    id: String,
    from: EmailAddress,
    to: [EmailAddress],
    dateTs: Int64
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "work",
        folderPath: "INBOX",
        uid: 1,
        threadId: "t-\(id)",
        subject: "Subject \(id)",
        from: from,
        to: to,
        dateTs: dateTs,
        snippet: "Snippet",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )
}

// MARK: - ContactAutocompleteStore Tests

@Test func contactStoreIngestsDeduplicatesAndPreservesRichestDisplayName() throws {
    let dir = try makeTempDir(prefix: "plume-contacts-dedup")
    defer { try? FileManager.default.removeItem(at: dir) }

    let storeURL = dir.appendingPathComponent("compose-contacts.json")
    let store = ContactAutocompleteStore(storageURL: storeURL)

    let messages = [
        makeSummary(
            id: "m1",
            from: EmailAddress(name: nil, address: "  Alice.Chen@Acme.DEV "),
            to: [EmailAddress(name: "Bob", address: "bob@partner.io")],
            dateTs: 1_700_000_100
        ),
        makeSummary(
            id: "m2",
            from: EmailAddress(name: "Alice Chen", address: "alice.chen@acme.dev"),
            to: [EmailAddress(name: "林知遥", address: "Zhiyao.Lin@Studio.Example.COM")],
            dateTs: 1_700_000_200
        ),
        makeSummary(
            id: "m3",
            from: EmailAddress(name: "", address: "ALICE.CHEN@ACME.DEV"),
            to: [],
            dateTs: 1_700_000_300
        ),
    ]

    store.ingestMessages(messages)

    let aliceMatches = store.search(query: "alice", excluding: [], limit: 8, now: 1_700_000_400)
    #expect(aliceMatches.count == 1)
    #expect(aliceMatches[0].email == "alice.chen@acme.dev")
    #expect(aliceMatches[0].displayName == "Alice Chen")
    #expect(aliceMatches[0].interactionCount == 3)
    #expect(aliceMatches[0].lastUsedTs == 1_700_000_300)

    // Re-ingesting the exact same message IDs must not inflate interaction counts
    store.ingestMessages(messages)
    let afterRepeat = store.search(query: "alice", excluding: [], limit: 8, now: 1_700_000_400)
    #expect(afterRepeat.first?.interactionCount == 3)
}

@Test func contactStoreSearchesAsciiPrefixDomainAndCjkAndExcludesSelected() throws {
    let dir = try makeTempDir(prefix: "plume-contacts-search")
    defer { try? FileManager.default.removeItem(at: dir) }

    let store = ContactAutocompleteStore(storageURL: dir.appendingPathComponent("compose-contacts.json"))
    store.ingestMessages([
        makeSummary(
            id: "s1",
            from: EmailAddress(name: "林知遥", address: "zhiyao.lin@studio.example.com"),
            to: [EmailAddress(name: "Alex Chen", address: "alex.chen@acme-partner.com")],
            dateTs: 1_700_000_500
        ),
        makeSummary(
            id: "s2",
            from: EmailAddress(name: "产品设计组", address: "design@studio.example.com"),
            to: [],
            dateTs: 1_700_000_600
        ),
    ])

    // Empty or whitespace query yields no suggestions
    #expect(store.search(query: "   ", excluding: [], limit: 8, now: 1_700_000_700).isEmpty)

    // CJK display name search
    let cjk = store.search(query: "知遥", excluding: [], limit: 8, now: 1_700_000_700)
    #expect(cjk.map(\.email) == ["zhiyao.lin@studio.example.com"])

    // Domain search matches multiple contacts at studio.example.com
    let domain = store.search(query: "studio.example", excluding: [], limit: 8, now: 1_700_000_700)
    #expect(Set(domain.map(\.email)) == ["zhiyao.lin@studio.example.com", "design@studio.example.com"])

    // Excluding already-added recipient chips (both raw and formatted `"Name <email>"`)
    let filtered = store.search(
        query: "studio.example",
        excluding: ["林知遥 <ZHIYAO.LIN@STUDIO.EXAMPLE.COM>"],
        limit: 8,
        now: 1_700_000_700
    )
    #expect(filtered.map(\.email) == ["design@studio.example.com"])
}

@Test func contactStoreRanksPinnedFirstAndRecencyWeightedFrequencyAndPersistsInPlumeHome() throws {
    let dir = try makeTempDir(prefix: "plume-contacts-rank")
    defer { try? FileManager.default.removeItem(at: dir) }

    let expectedURL = ContactAutocompleteStore.defaultStorageURL(environment: ["PLUME_HOME": dir.path])
    #expect(expectedURL.path == dir.appendingPathComponent("compose-contacts.json").path)

    let now: Int64 = 1_767_000_000
    let store = ContactAutocompleteStore(storageURL: expectedURL)

    // Old frequent contact vs recent sent contact vs pinned contact
    store.ingestMessages([
        makeSummary(
            id: "r1",
            from: EmailAddress(name: "Sam Frequent", address: "sam.f@acme.dev"),
            to: [],
            dateTs: now - 90 * 86_400
        ),
        makeSummary(
            id: "r2",
            from: EmailAddress(name: "Sam Frequent", address: "sam.f@acme.dev"),
            to: [],
            dateTs: now - 89 * 86_400
        ),
        makeSummary(
            id: "r3",
            from: EmailAddress(name: "Sam Low", address: "sam.low@acme.dev"),
            to: [],
            dateTs: now - 120 * 86_400
        ),
    ])

    // Sent recipient boosts interaction count + recency
    store.recordSentRecipients(["Sam Recent <sam.recent@acme.dev>"], now: now - 60)
    store.recordSentRecipients(["sam.recent@acme.dev"], now: now - 30)

    let beforePin = store.search(query: "sam", excluding: [], limit: 8, now: now)
    #expect(beforePin.first?.email == "sam.recent@acme.dev")

    // Pin the lowest-frequency contact and verify it ranks first
    store.togglePin(email: "sam.low@acme.dev")
    let afterPin = store.search(query: "sam", excluding: [], limit: 8, now: now)
    #expect(afterPin.first?.email == "sam.low@acme.dev")
    #expect(afterPin.first?.isPinned == true)

    // Reload from JSON storage in PLUME_HOME and confirm pinned & sent state persisted
    let reloaded = ContactAutocompleteStore(storageURL: expectedURL)
    let persistedMatches = reloaded.search(query: "sam", excluding: [], limit: 8, now: now)
    #expect(persistedMatches.first?.email == "sam.low@acme.dev")
    #expect(persistedMatches.first?.isPinned == true)
    #expect(persistedMatches.contains(where: { $0.email == "sam.recent@acme.dev" && $0.interactionCount == 2 }))
}

@Test func demoSessionsIsolateContactAndDraftRecoveryStorageOutsideApplicationSupport() throws {
    let fakePid: Int32 = 424_242
    let demoDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("plume-demo-\(fakePid)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: demoDir) }

    // 1. isDemoMode == true without PLUME_HOME -> isolated temp dir, NOT Application Support
    let contactDemoURL = ContactAutocompleteStore.defaultStorageURL(
        environment: [:],
        isDemoMode: true,
        commandLineArguments: ["PlumeApp"],
        pid: fakePid
    )
    let recoveryDemoURL = LocalDraftRecoveryStore.defaultStorageURL(
        environment: [:],
        isDemoMode: true,
        commandLineArguments: ["PlumeApp"],
        pid: fakePid
    )
    #expect(contactDemoURL.path == demoDir.appendingPathComponent("compose-contacts.json").path)
    #expect(recoveryDemoURL.path == demoDir.appendingPathComponent("compose-draft-recovery.json").path)
    #expect(!contactDemoURL.path.contains("Application Support"))
    #expect(!recoveryDemoURL.path.contains("Application Support"))

    // 2. --demo CLI flag without PLUME_HOME -> also isolated temp dir
    let contactFlagURL = ContactAutocompleteStore.defaultStorageURL(
        environment: [:],
        isDemoMode: false,
        commandLineArguments: ["PlumeApp", "--demo"],
        pid: fakePid
    )
    let recoveryFlagURL = LocalDraftRecoveryStore.defaultStorageURL(
        environment: [:],
        isDemoMode: false,
        commandLineArguments: ["PlumeApp", "--demo"],
        pid: fakePid
    )
    #expect(contactFlagURL.path == contactDemoURL.path)
    #expect(recoveryFlagURL.path == recoveryDemoURL.path)

    // 3. Non-demo without PLUME_HOME -> production Application Support/PlumeMail
    let prodContactURL = ContactAutocompleteStore.defaultStorageURL(
        environment: [:],
        isDemoMode: false,
        commandLineArguments: ["PlumeApp"],
        pid: fakePid
    )
    let prodRecoveryURL = LocalDraftRecoveryStore.defaultStorageURL(
        environment: [:],
        isDemoMode: false,
        commandLineArguments: ["PlumeApp"],
        pid: fakePid
    )
    #expect(prodContactURL.path.contains("PlumeMail/compose-contacts.json"))
    #expect(prodRecoveryURL.path.contains("PlumeMail/compose-draft-recovery.json"))

    // 4. Persisting in demo stores writes only inside the per-PID temp dir
    let demoContacts = ContactAutocompleteStore(storageURL: contactDemoURL)
    demoContacts.recordSentRecipients(["Demo Contact <demo@example.com>"], now: 1_767_000_000)
    #expect(FileManager.default.fileExists(atPath: contactDemoURL.path))

    let demoRecovery = LocalDraftRecoveryStore(storageURL: recoveryDemoURL)
    _ = demoRecovery.saveSnapshot(LocalDraftSnapshot(
        sessionKey: "demo-sess",
        accountId: "demo",
        to: "demo@example.com",
        cc: "",
        bcc: "",
        subject: "Demo",
        body: "Isolated draft body",
        updatedAtTs: 1_767_000_000
    ))
    #expect(FileManager.default.fileExists(atPath: recoveryDemoURL.path))
}

// MARK: - LocalDraftRecoveryStore Tests

@Test func draftRecoveryStorePersistsInPlumeHomeSuppressesEmptyAndClearsCleanly() throws {
    let dir = try makeTempDir(prefix: "plume-draft-recovery")
    defer { try? FileManager.default.removeItem(at: dir) }

    let expectedURL = LocalDraftRecoveryStore.defaultStorageURL(environment: ["PLUME_HOME": dir.path])
    #expect(expectedURL.path == dir.appendingPathComponent("compose-draft-recovery.json").path)

    let store = LocalDraftRecoveryStore(storageURL: expectedURL)

    // Empty / signature-only drafts must be suppressed
    let emptyDraft = LocalDraftSnapshot(
        sessionKey: "sess-empty",
        accountId: "work",
        to: "   ",
        cc: "",
        bcc: "",
        subject: "\n",
        body: "\n\n-- \nSent from Plume",
        updatedAtTs: 1_767_000_100
    )
    #expect(store.saveSnapshot(emptyDraft, ignoringSignature: "-- \nSent from Plume") == false)
    #expect(store.loadSnapshot(sessionKey: "sess-empty") == nil)
    #expect(store.latestRecoverableSnapshot() == nil)

    // Meaningful draft persists across store reloads
    let validDraft = LocalDraftSnapshot(
        sessionKey: "sess-1",
        accountId: "work",
        to: "alex.chen@acme-partner.com",
        cc: "",
        bcc: "",
        subject: "Q4 Architecture Review",
        body: "Hi Alex,\n\nSharing the updated milestones before tomorrow's sync.",
        updatedAtTs: 1_767_000_200,
        remoteDraftId: "draft-42",
        remoteDraftUpdatedAtTs: 1_767_000_150
    )
    #expect(store.saveSnapshot(validDraft) == true)

    let reloaded = LocalDraftRecoveryStore(storageURL: expectedURL)
    let loaded = try #require(reloaded.loadSnapshot(sessionKey: "sess-1"))
    #expect(loaded == validDraft)
    #expect(reloaded.latestRecoverableSnapshot()?.sessionKey == "sess-1")
    #expect(loaded.characterCount == validDraft.body.count)

    // Clearing snapshot removes it from disk
    reloaded.clearSnapshot(sessionKey: "sess-1")
    let afterClear = LocalDraftRecoveryStore(storageURL: expectedURL)
    #expect(afterClear.loadSnapshot(sessionKey: "sess-1") == nil)
    #expect(afterClear.latestRecoverableSnapshot() == nil)
}

@Test func draftRecoveryStoreDetectsRecoverableVsRemoteNewerConflict() throws {
    let dir = try makeTempDir(prefix: "plume-draft-conflict")
    defer { try? FileManager.default.removeItem(at: dir) }

    let store = LocalDraftRecoveryStore(storageURL: dir.appendingPathComponent("compose-draft-recovery.json"))
    let snapshot = LocalDraftSnapshot(
        sessionKey: "sess-conflict",
        accountId: "work",
        to: "zhiyao.lin@studio.example.com",
        cc: "",
        bcc: "",
        subject: "Design Critique",
        body: "Local offline edits that did not reach daemon yet.",
        updatedAtTs: 1_767_001_000,
        remoteDraftId: "draft-99",
        remoteDraftUpdatedAtTs: 1_767_000_900
    )
    #expect(store.saveSnapshot(snapshot) == true)

    // Remote older or equal -> recoverable without conflict
    let okStatus = store.evaluateRecovery(
        for: "sess-conflict",
        remoteDraftId: "draft-99",
        remoteUpdatedAtTs: 1_767_000_950
    )
    #expect(okStatus == .recoverable(snapshot))

    // Remote strictly newer than local snapshot -> remoteNewerConflict
    let conflictStatus = store.evaluateRecovery(
        for: nil,
        remoteDraftId: "draft-99",
        remoteUpdatedAtTs: 1_767_001_200
    )
    #expect(conflictStatus == .remoteNewerConflict(snapshot: snapshot, remoteUpdatedAtTs: 1_767_001_200))
}

// MARK: - ComposeProductivityL10n Tests

@Test func composeProductivityL10nHasCompleteEnZhKeyAndFormatParity() throws {
    let enKeys = Set(ComposeProductivityL10n.enTable.keys)
    let zhKeys = Set(ComposeProductivityL10n.zhHansTable.keys)
    #expect(!enKeys.isEmpty)
    #expect(enKeys == zhKeys)

    let regex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:ll)?[@dfu]")

    func specifiers(in template: String) -> [String] {
        let range = NSRange(template.startIndex..., in: template)
        return regex.matches(in: template, range: range).compactMap { match in
            Range(match.range, in: template).map { String(template[$0]) }
        }
    }

    for key in enKeys.sorted() {
        let en = ComposeProductivityL10n.string(key, localeCode: "en")
        let zh = ComposeProductivityL10n.string(key, localeCode: "zh-Hans")
        #expect(en != key && !en.isEmpty, "Missing EN translation for \(key)")
        #expect(zh != key && !zh.isEmpty, "Missing ZH translation for \(key)")
        #expect(specifiers(in: en) == specifiers(in: zh), "Format specifier mismatch for \(key)")
    }

    let enChars = ComposeProductivityL10n.format("compose.recovery.meta", localeCode: "en", "2m ago", Int64(128))
    let zhChars = ComposeProductivityL10n.format("compose.recovery.meta", localeCode: "zh-Hans", "2 分钟前", Int64(128))
    #expect(enChars.contains("128"))
    #expect(zhChars.contains("128"))
}

@Test func contactStoreIngestsDetailCcAndFormatsRecipientAndDraftPreview() throws {
    let dir = try makeTempDir(prefix: "plume-contacts-cc")
    defer { try? FileManager.default.removeItem(at: dir) }

    let contactStore = ContactAutocompleteStore(storageURL: dir.appendingPathComponent("compose-contacts.json"))
    let summary = makeSummary(
        id: "m-cc",
        from: EmailAddress(name: "Sender One", address: "sender@acme.dev"),
        to: [],
        dateTs: 1_767_000_000
    )
    let detail = MessageDetail(
        summary: summary,
        cc: [EmailAddress(name: "CC Partner", address: "cc.partner@acme.dev")],
        inReplyTo: nil,
        references: [],
        textBody: "Body",
        htmlBody: nil,
        sanitizedHtml: nil,
        blockedRemoteCount: 0,
        remoteAllowed: false,
        senderTrusted: true,
        attachments: [],
        security: MessageSecurityReport(),
        calendarInvites: []
    )

    contactStore.ingestMessageDetails([detail])
    let ccMatches = contactStore.search(query: "cc.partner", excluding: [], limit: 5, now: 1_767_000_100)
    #expect(ccMatches.count == 1)
    #expect(ccMatches[0].formattedRecipient == "CC Partner <cc.partner@acme.dev>")

    let longSnapshot = LocalDraftSnapshot(
        sessionKey: "s-long",
        accountId: "work",
        to: "a@b.com",
        cc: "",
        bcc: "",
        subject: "Subject",
        body: String(repeating: "Word ", count: 40),
        updatedAtTs: 1_767_000_000
    )
    let preview = longSnapshot.previewText(maxLength: 40)
    #expect(preview.count == 40)
    #expect(preview.hasSuffix("…"))
}

@Test func contactFormattedRecipientEscapesDelimitersAndRoundTripsThroughParser() {
    let commaContact = ContactSuggestion(email: "jane@acme.com", displayName: "Doe, Jane")
    let semicolonContact = ContactSuggestion(email: "ops@acme.com", displayName: "Ops; EMEA <Team>\r\n")
    let quotedContact = ContactSuggestion(email: "bob@acme.com", displayName: "Bob \"B\" Smith")

    #expect(commaContact.formattedRecipient == "\"Doe, Jane\" <jane@acme.com>")
    #expect(semicolonContact.formattedRecipient == "\"Ops; EMEA Team\" <ops@acme.com>")
    #expect(quotedContact.formattedRecipient == "\"Bob \\\"B\\\" Smith\" <bob@acme.com>")

    let combined = [
        commaContact.formattedRecipient,
        semicolonContact.formattedRecipient,
        quotedContact.formattedRecipient,
        "plain@acme.com",
    ].joined(separator: ", ")

    let parsed = AccountOnboardingHelper.parseRecipientAddresses(combined)
    #expect(parsed.count == 4)
    #expect(parsed[0] == EmailAddress(name: "Doe, Jane", address: "jane@acme.com"))
    #expect(parsed[1] == EmailAddress(name: "Ops; EMEA Team", address: "ops@acme.com"))
    #expect(parsed[2] == EmailAddress(name: "Bob \"B\" Smith", address: "bob@acme.com"))
    #expect(parsed[3] == EmailAddress(name: nil, address: "plain@acme.com"))

    #expect(AccountOnboardingHelper.hasUnquotedRecipientDelimiter("\"Doe, Jane\" <jane@acme.com>") == false)
    #expect(AccountOnboardingHelper.hasUnquotedRecipientDelimiter("\"Doe, Jane\" <jane@acme.com>, ") == true)
}

@Test func contactStoreSearchesWithUnicodeDiacriticFolding() throws {
    let dir = try makeTempDir(prefix: "plume-contacts-diacritics")
    defer { try? FileManager.default.removeItem(at: dir) }

    let store = ContactAutocompleteStore(storageURL: dir.appendingPathComponent("compose-contacts.json"))
    store.ingestMessages([
        makeSummary(
            id: "d1",
            from: EmailAddress(name: "José García", address: "jose.garcia@acme.dev"),
            to: [EmailAddress(name: "Lukas Müller", address: "lukas.mueller@berlin.de")],
            dateTs: 1_767_000_500
        ),
    ])

    let joseByAscii = store.search(query: "jose", excluding: [], limit: 8, now: 1_767_000_600)
    #expect(joseByAscii.map(\.email) == ["jose.garcia@acme.dev"])

    let joseByAccented = store.search(query: "José", excluding: [], limit: 8, now: 1_767_000_600)
    #expect(joseByAccented.map(\.email) == ["jose.garcia@acme.dev"])

    let mullerByAscii = store.search(query: "muller", excluding: [], limit: 8, now: 1_767_000_600)
    #expect(mullerByAscii.map(\.email) == ["lukas.mueller@berlin.de"])

    let garciaByAscii = store.search(query: "garcia", excluding: [], limit: 8, now: 1_767_000_600)
    #expect(garciaByAscii.map(\.email) == ["jose.garcia@acme.dev"])
}

@Test func localDraftSnapshotPreviewTextEnforcesMaxLengthZeroAndOneBounds() {
    let snapshot = LocalDraftSnapshot(
        sessionKey: "s-bounds",
        accountId: "work",
        to: "a@b.com",
        cc: "",
        bcc: "",
        subject: "Quarterly Review",
        body: "Detailed notes for the meeting.",
        updatedAtTs: 1_767_000_000
    )

    #expect(snapshot.previewText(maxLength: -5) == "")
    #expect(snapshot.previewText(maxLength: 0) == "")
    let len1 = snapshot.previewText(maxLength: 1)
    #expect(len1.count == 1)
    #expect(len1 == "Q")

    let len2 = snapshot.previewText(maxLength: 2)
    #expect(len2.count == 2)
    #expect(len2 == "Q…")
}

@Test func untouchedInitialSignatureDraftIsNonMeaningfulAndNotPersisted() throws {
    let dir = try makeTempDir(prefix: "plume-draft-rfc3676-sig")
    defer { try? FileManager.default.removeItem(at: dir) }

    let store = LocalDraftRecoveryStore(storageURL: dir.appendingPathComponent("compose-draft-recovery.json"))
    let accountSignature = "Best regards,\nAlice Chen\nPlume Engineering"

    // Untouched draft initialized with ComposeSignatureHelper.applyInitialSignature(body: "", signature:)
    let initializedBody = ComposeSignatureHelper.applyInitialSignature(body: "", signature: accountSignature)
    #expect(initializedBody == "\n\n-- \nBest regards,\nAlice Chen\nPlume Engineering")

    let untouchedDraft = LocalDraftSnapshot(
        sessionKey: "sess-sig-only",
        accountId: "work",
        to: "",
        cc: "",
        bcc: "",
        subject: "",
        body: initializedBody,
        updatedAtTs: 1_767_002_000
    )
    #expect(untouchedDraft.hasMeaningfulContent(ignoringSignature: accountSignature) == false)
    #expect(store.saveSnapshot(untouchedDraft, ignoringSignature: accountSignature) == false)
    #expect(store.loadSnapshot(sessionKey: "sess-sig-only") == nil)
    #expect(store.latestRecoverableSnapshot() == nil)

    // Bare signature without RFC 3676 delimiter is also treated as non-meaningful
    let bareSigDraft = LocalDraftSnapshot(
        sessionKey: "sess-bare-sig",
        accountId: "work",
        to: "",
        cc: "",
        bcc: "",
        subject: "",
        body: "  Best regards,\r\nAlice Chen\r\nPlume Engineering\r\n",
        updatedAtTs: 1_767_002_010
    )
    #expect(bareSigDraft.hasMeaningfulContent(ignoringSignature: accountSignature) == false)
    #expect(store.saveSnapshot(bareSigDraft, ignoringSignature: accountSignature) == false)

    // Adding actual user text above the signature makes the draft meaningful and persistable
    let editedBody = ComposeSignatureHelper.applyInitialSignature(body: "Hi team,", signature: accountSignature)
    let editedDraft = LocalDraftSnapshot(
        sessionKey: "sess-sig-edited",
        accountId: "work",
        to: "",
        cc: "",
        bcc: "",
        subject: "",
        body: editedBody,
        updatedAtTs: 1_767_002_020
    )
    #expect(editedDraft.hasMeaningfulContent(ignoringSignature: accountSignature) == true)
    #expect(store.saveSnapshot(editedDraft, ignoringSignature: accountSignature) == true)
    #expect(store.loadSnapshot(sessionKey: "sess-sig-edited") == editedDraft)
}

@Test func endsWithUnquotedRecipientDelimiterRespectsQuotesEscapesAndAngles() {
    // Unfinished quoted display name ending in comma must NOT be treated as a trailing delimiter
    let unfinishedQuoted = "alice@acme.com, \"Doe,"
    #expect(AccountOnboardingHelper.hasUnquotedRecipientDelimiter(unfinishedQuoted) == true)
    #expect(AccountOnboardingHelper.endsWithUnquotedRecipientDelimiter(unfinishedQuoted) == false)
    #expect(AccountOnboardingHelper.splitRecipientList(unfinishedQuoted) == ["alice@acme.com", "\"Doe,"])

    // Completed quoted display name + angle-bracketed address ending in delimiter
    let completedComma = "\"Doe, Jane\" <jane@acme.com>,"
    #expect(AccountOnboardingHelper.endsWithUnquotedRecipientDelimiter(completedComma) == true)
    #expect(AccountOnboardingHelper.endsWithUnquotedRecipientDelimiter("\"Doe, Jane\" <jane@acme.com>;") == true)
    #expect(AccountOnboardingHelper.endsWithUnquotedRecipientDelimiter("\"Doe, Jane\" <jane@acme.com>, ") == true)
    #expect(AccountOnboardingHelper.endsWithUnquotedRecipientDelimiter("\"Doe, Jane\" <jane@acme.com>") == false)

    // Escaped quotes inside quoted name and unclosed angle brackets
    #expect(AccountOnboardingHelper.endsWithUnquotedRecipientDelimiter("\"Doe\\\",") == false)
    #expect(AccountOnboardingHelper.endsWithUnquotedRecipientDelimiter("\"Doe\\\\\" <doe@acme.com>,") == true)
    #expect(AccountOnboardingHelper.endsWithUnquotedRecipientDelimiter("\"Doe, Jane\" <jane@acme.com,") == false)
    #expect(AccountOnboardingHelper.endsWithUnquotedRecipientDelimiter("") == false)
}



