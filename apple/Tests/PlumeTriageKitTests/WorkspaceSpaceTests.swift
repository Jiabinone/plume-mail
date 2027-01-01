import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeRollupItem(
    accountId: String,
    displayName: String,
    email: String,
    color: AccountColor = .blue,
    inboxPath: String = "INBOX",
    unreadCount: Int
) -> AccountUnreadRollupItem {
    AccountUnreadRollupItem(
        accountId: accountId,
        displayName: displayName,
        email: email,
        color: color,
        inboxFolderPath: inboxPath,
        unreadCount: unreadCount
    )
}

private func makeFolder(
    accountId: String,
    path: String = "INBOX",
    displayName: String = "Inbox",
    specialUse: SpecialUse = .inbox,
    unreadCount: UInt64 = 0
) -> FolderInfo {
    FolderInfo(
        accountId: accountId,
        path: path,
        displayName: displayName,
        specialUse: specialUse,
        unreadCount: unreadCount,
        totalCount: unreadCount
    )
}

// MARK: - L10n Parity

@Test func workspaceSpaceL10nHasExactEnglishAndSimplifiedChineseKeyParity() {
    let enKeys = Set(WorkspaceSpaceL10n.enTable.keys)
    let zhKeys = Set(WorkspaceSpaceL10n.zhHansTable.keys)

    #expect(!enKeys.isEmpty)
    #expect(enKeys == zhKeys)

    for key in enKeys {
        let enVal = WorkspaceSpaceL10n.enTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let zhVal = WorkspaceSpaceL10n.zhHansTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        #expect(!enVal.isEmpty)
        #expect(!zhVal.isEmpty)
    }
}

// MARK: - Filtering, Unread Aggregation & Orphan Detection

@Test func workspaceSpaceEngineFiltersRollupsAndFallsBackSafely() {
    let items = [
        makeRollupItem(accountId: "acc-work", displayName: "Work", email: "work@acme.io", unreadCount: 7),
        makeRollupItem(accountId: "acc-personal", displayName: "Personal", email: "me@gmail.com", unreadCount: 3),
        makeRollupItem(accountId: "acc-ops", displayName: "Ops", email: "ops@acme.io", unreadCount: 12),
    ]

    // Nil active space ("All") returns all items and full unread sum
    #expect(WorkspaceSpaceEngine.filterRollupItems(items, for: nil) == items)
    #expect(WorkspaceSpaceEngine.unreadCount(for: nil, rollupItems: items) == 22)

    // Specific active space filters to valid members in order
    let workSpace = WorkspaceSpace(
        id: "space-work",
        name: "Work",
        iconName: "briefcase.fill",
        colorHex: "#3B5BDB",
        accountIds: ["acc-work", "acc-ops", "acc-deleted"],
        focusQuietHint: false,
        defaultSignatureHint: nil,
        isPinned: true,
        sortOrder: 0,
        createdAt: 100,
        updatedAt: 100
    )

    let filtered = WorkspaceSpaceEngine.filterRollupItems(items, for: workSpace)
    #expect(filtered.map(\.accountId) == ["acc-work", "acc-ops"])
    #expect(WorkspaceSpaceEngine.unreadCount(for: workSpace, rollupItems: items) == 19)

    // Orphan detection
    let available: Set<String> = ["acc-work", "acc-personal", "acc-ops"]
    #expect(WorkspaceSpaceEngine.validAccountIds(for: workSpace, availableAccountIds: available) == ["acc-work", "acc-ops"])
    #expect(WorkspaceSpaceEngine.orphanAccountIds(for: workSpace, availableAccountIds: available) == ["acc-deleted"])

    // Space with zero valid members safely falls back to all items
    let orphanOnlySpace = WorkspaceSpace(
        id: "space-orphan",
        name: "Legacy",
        iconName: "tray.full.fill",
        colorHex: "#0D8A7B",
        accountIds: ["acc-gone-1", "acc-gone-2"],
        focusQuietHint: true,
        defaultSignatureHint: nil,
        isPinned: true,
        sortOrder: 1,
        createdAt: 100,
        updatedAt: 100
    )
    #expect(WorkspaceSpaceEngine.filterRollupItems(items, for: orphanOnlySpace) == items)
    #expect(WorkspaceSpaceEngine.unreadCount(for: orphanOnlySpace, rollupItems: items) == 0)
}

// MARK: - Smooth Sidebar Selection Redirect on Space Switch

@Test func workspaceSpaceEngineResolvesPreferredSelectionWhenSwitchingSpaces() {
    let items = [
        makeRollupItem(accountId: "acc-work", displayName: "Work", email: "work@acme.io", inboxPath: "INBOX", unreadCount: 4),
        makeRollupItem(accountId: "acc-personal", displayName: "Personal", email: "me@gmail.com", inboxPath: "Inbox", unreadCount: 2),
    ]
    let folders = [
        makeFolder(accountId: "acc-work", path: "INBOX", displayName: "INBOX", specialUse: .inbox),
        makeFolder(accountId: "acc-personal", path: "Inbox", displayName: "Inbox", specialUse: .inbox),
    ]
    let personalSpace = WorkspaceSpace(
        id: "space-personal",
        name: "Personal",
        iconName: "person.fill",
        colorHex: "#0D8A7B",
        accountIds: ["acc-personal"],
        focusQuietHint: true,
        defaultSignatureHint: nil,
        isPinned: true,
        sortOrder: 0,
        createdAt: 100,
        updatedAt: 100
    )

    // Current folder belongs to acc-work, which is outside personalSpace -> redirects to acc-personal inbox
    let redirected = WorkspaceSpaceEngine.preferredTargetAfterSpaceSwitch(
        currentAccountId: "acc-work",
        activeSpace: personalSpace,
        rollupItems: items,
        folders: folders,
        localeCode: "en"
    )
    #expect(redirected == .accountInbox(accountId: "acc-personal", path: "Inbox", displayName: "Inbox"))

    // Current folder already belongs to acc-personal -> no forced redirect
    let kept = WorkspaceSpaceEngine.preferredTargetAfterSpaceSwitch(
        currentAccountId: "acc-personal",
        activeSpace: personalSpace,
        rollupItems: items,
        folders: folders,
        localeCode: "en"
    )
    #expect(kept == nil)

    // Non-folder selection (nil currentAccountId) stays untouched
    let smartKept = WorkspaceSpaceEngine.preferredTargetAfterSpaceSwitch(
        currentAccountId: nil,
        activeSpace: personalSpace,
        rollupItems: items,
        folders: folders,
        localeCode: "en"
    )
    #expect(smartKept == nil)

    // If no folder metadata exists for target account, falls back to unifiedInbox
    let fallbackSmart = WorkspaceSpaceEngine.preferredTargetAfterSpaceSwitch(
        currentAccountId: "acc-work",
        activeSpace: personalSpace,
        rollupItems: items,
        folders: [],
        localeCode: "en"
    )
    #expect(fallbackSmart == .unifiedInbox)
}

// MARK: - Demo Seeding Branches (0 / 1 / 2 / 3+ Accounts)

@Test func seedDemoSpacesAdaptsGracefullyForZeroOneTwoAndThreePlusAccounts() {
    #expect(WorkspaceSpaceEngine.seedDemoSpaces(accountIds: [], localeCode: "en").isEmpty)

    let oneAccount = WorkspaceSpaceEngine.seedDemoSpaces(accountIds: ["a1"], localeCode: "en", nowTs: 500)
    #expect(oneAccount.count == 1)
    #expect(oneAccount[0].accountIds == ["a1"])

    let twoAccounts = WorkspaceSpaceEngine.seedDemoSpaces(accountIds: ["a1", "a2"], localeCode: "zh-Hans", nowTs: 500)
    #expect(twoAccounts.count == 2)
    #expect(twoAccounts[0].accountIds == ["a1"])
    #expect(twoAccounts[1].accountIds == ["a2"])
    #expect(twoAccounts.allSatisfy { !$0.accountIds.isEmpty })

    let fourAccounts = WorkspaceSpaceEngine.seedDemoSpaces(accountIds: ["a1", "a2", "a3", "a4"], localeCode: "en", nowTs: 500)
    #expect(fourAccounts.count == 3)
    #expect(fourAccounts[0].accountIds == ["a1"])
    #expect(fourAccounts[1].accountIds == ["a2"])
    #expect(fourAccounts[2].accountIds == ["a3", "a4"])
    #expect(fourAccounts.map(\.sortOrder) == [0, 1, 2])
}

// MARK: - JSON Export / Import Roundtrip & Malformed Input Rejection

@Test func jsonExportImportRoundtripDeduplicatesAndRejectsMalformedPayloads() throws {
    let spaces = [
        WorkspaceSpace(
            id: "s-b",
            name: "Personal",
            iconName: "person.fill",
            colorHex: "#0d8a7b",
            accountIds: ["a2", "a2", " "],
            focusQuietHint: true,
            defaultSignatureHint: "Cheers",
            isPinned: true,
            sortOrder: 1,
            createdAt: 200,
            updatedAt: 200
        ),
        WorkspaceSpace(
            id: "s-a",
            name: "Work",
            iconName: "briefcase.fill",
            colorHex: "not-hex",
            accountIds: ["a1"],
            focusQuietHint: false,
            defaultSignatureHint: nil,
            isPinned: true,
            sortOrder: 0,
            createdAt: 100,
            updatedAt: 100
        ),
    ]

    let data = try WorkspaceSpaceEngine.exportJSON(spaces: spaces, exportedAt: 999)
    let imported = try WorkspaceSpaceEngine.importJSON(data: data)

    #expect(imported.count == 2)
    // Sorted deterministically by sortOrder
    #expect(imported[0].id == "s-a")
    #expect(imported[0].colorHex == WorkspaceSpaceEngine.defaultColorHex)
    #expect(imported[1].id == "s-b")
    #expect(imported[1].colorHex == "#0D8A7B")
    #expect(imported[1].accountIds == ["a2"])

    // Duplicate ID deduplication in JSON
    let dupJSON = """
    {
      "version": 1,
      "exportedAt": 100,
      "spaces": [
        {
          "id": "dup-1",
          "name": "First",
          "iconName": "briefcase.fill",
          "colorHex": "#3B5BDB",
          "accountIds": ["a1"],
          "focusQuietHint": false,
          "defaultSignatureHint": null,
          "isPinned": true,
          "sortOrder": 0,
          "createdAt": 1,
          "updatedAt": 1
        },
        {
          "id": "dup-1",
          "name": "Second",
          "iconName": "person.fill",
          "colorHex": "#0D8A7B",
          "accountIds": ["a2"],
          "focusQuietHint": true,
          "defaultSignatureHint": null,
          "isPinned": true,
          "sortOrder": 1,
          "createdAt": 2,
          "updatedAt": 2
        }
      ]
    }
    """.data(using: .utf8)!
    let deduped = try WorkspaceSpaceEngine.importJSON(data: dupJSON)
    #expect(deduped.count == 1)
    #expect(deduped[0].name == "First")

    // Invalid JSON
    #expect(throws: WorkspaceSpaceImportError.invalidJSON) {
        _ = try WorkspaceSpaceEngine.importJSON(data: Data("{broken".utf8))
    }

    // Unsupported version
    let badVersion = """
    {"version": 99, "exportedAt": 1, "spaces": []}
    """.data(using: .utf8)!
    #expect(throws: WorkspaceSpaceImportError.unsupportedVersion(99)) {
        _ = try WorkspaceSpaceEngine.importJSON(data: badVersion)
    }

    // Empty spaces
    let emptySpaces = """
    {"version": 1, "exportedAt": 1, "spaces": []}
    """.data(using: .utf8)!
    #expect(throws: WorkspaceSpaceImportError.emptySpaces) {
        _ = try WorkspaceSpaceEngine.importJSON(data: emptySpaces)
    }

    // Empty space name rejected
    let blankName = """
    {
      "version": 1,
      "exportedAt": 1,
      "spaces": [
        {
          "id": "s1",
          "name": "   ",
          "iconName": "briefcase.fill",
          "colorHex": "#3B5BDB",
          "accountIds": [],
          "focusQuietHint": false,
          "defaultSignatureHint": null,
          "isPinned": true,
          "sortOrder": 0,
          "createdAt": 1,
          "updatedAt": 1
        }
      ]
    }
    """.data(using: .utf8)!
    #expect(throws: WorkspaceSpaceImportError.self) {
        _ = try WorkspaceSpaceEngine.importJSON(data: blankName)
    }
}

// MARK: - Store CRUD, Reordering, Persistence & Demo Isolation

@MainActor
@Test func workspaceSpaceStoreCRUDReorderAndPersistence() throws {
    let suiteName = "plume.test.workspaceSpaces.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = WorkspaceSpaceStore(defaults: defaults, isDemoMode: false)
    #expect(store.spaces.isEmpty)
    #expect(store.activeSpaceId == nil)

    let work = store.createSpace(
        name: "Work",
        iconName: "briefcase.fill",
        colorHex: "#3B5BDB",
        accountIds: ["a1"],
        focusQuietHint: false,
        defaultSignatureHint: "Best, Alex",
        isPinned: true,
        nowTs: 100
    )
    let personal = store.createFromPreset(
        .personal,
        accountIds: ["a2"],
        localeCode: "en",
        nowTs: 200
    )
    #expect(store.spaces.count == 2)
    #expect(store.spaces.map(\.id) == [work.id, personal.id])

    // Select & update
    store.selectSpace(personal.id)
    #expect(store.activeSpace?.id == personal.id)
    store.updateSpace(id: personal.id, name: "Home & Life", focusQuietHint: true, nowTs: 250)
    #expect(store.activeSpace?.name == "Home & Life")
    #expect(store.activeSpace?.focusQuietHint == true)

    // Reorder
    store.moveSpace(from: 1, to: 0)
    #expect(store.spaces.map(\.id) == [personal.id, work.id])
    #expect(store.spaces.map(\.sortOrder) == [0, 1])

    // Reload from same UserDefaults verifies persistence
    let reloaded = WorkspaceSpaceStore(defaults: defaults, isDemoMode: false)
    #expect(reloaded.spaces.count == 2)
    #expect(reloaded.spaces.map(\.id) == [personal.id, work.id])
    #expect(reloaded.activeSpaceId == personal.id)

    // Delete active space clears activeSpaceId
    reloaded.deleteSpace(id: personal.id)
    #expect(reloaded.spaces.map(\.id) == [work.id])
    #expect(reloaded.activeSpaceId == nil)
}

@MainActor
@Test func workspaceSpaceStoreDemoModeIsStrictlyInMemoryIsolated() {
    let suiteName = "plume.test.workspaceSpaces.demo.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    defer { defaults.removePersistentDomain(forName: suiteName) }

    // Pre-populate live defaults with sentinel data
    let liveStore = WorkspaceSpaceStore(defaults: defaults, isDemoMode: false)
    let liveSpace = liveStore.createSpace(
        name: "Live Space",
        iconName: "star.fill",
        colorHex: "#D6336C",
        accountIds: ["live-1"]
    )
    liveStore.selectSpace(liveSpace.id)

    // Demo store sharing the same defaults object MUST NOT read or mutate defaults
    let demoStore = WorkspaceSpaceStore(defaults: defaults, isDemoMode: true)
    #expect(demoStore.spaces.isEmpty)

    demoStore.syncDemoSession(isDemo: true, accountIds: ["d1", "d2", "d3"], localeCode: "en")
    #expect(demoStore.spaces.count == 3)

    let customDemo = demoStore.createSpace(
        name: "Demo Custom",
        iconName: "sparkles",
        colorHex: "#5C4CE6",
        accountIds: ["d1"]
    )
    demoStore.selectSpace(customDemo.id)

    // Live defaults must still contain only the original Live Space
    let verifyLive = WorkspaceSpaceStore(defaults: defaults, isDemoMode: false)
    #expect(verifyLive.spaces.map(\.name) == ["Live Space"])
    #expect(verifyLive.activeSpaceId == liveSpace.id)

    // Reset demo restores seeded demo spaces
    demoStore.resetToDefaults(accountIds: ["d1", "d2"], localeCode: "zh-Hans")
    #expect(demoStore.spaces.count == 2)
    #expect(demoStore.activeSpaceId == nil)
}

@MainActor
@Test func workspaceSpaceStoreOrphanPruningMoveHelpersAndImportMerge() throws {
    let suiteName = "plume.test.workspaceSpaces.ops.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = WorkspaceSpaceStore(defaults: defaults, isDemoMode: false)
    let first = store.createSpace(
        name: "Alpha",
        iconName: "briefcase.fill",
        colorHex: "#3B5BDB",
        accountIds: ["acc-1", "acc-stale"]
    )
    let second = store.createSpace(
        name: "Beta",
        iconName: "person.fill",
        colorHex: "#0D8A7B",
        accountIds: ["acc-2"]
    )

    // Move helpers
    store.moveSpaceUp(id: second.id)
    #expect(store.spaces.map(\.id) == [second.id, first.id])
    store.moveSpaceDown(id: second.id)
    #expect(store.spaces.map(\.id) == [first.id, second.id])

    // Prune orphaned account IDs
    let prunedCount = store.pruneOrphanAccounts(validAccountIds: ["acc-1", "acc-2"])
    #expect(prunedCount == 1)
    #expect(store.spaces.first(where: { $0.id == first.id })?.accountIds == ["acc-1"])

    // Import merge updates matching ID and appends new ID
    let external = [
        WorkspaceSpace(id: first.id, name: "Alpha Updated", iconName: "sparkles", colorHex: "#5C4CE6", accountIds: ["acc-1"]),
        WorkspaceSpace(id: "gamma-id", name: "Gamma", iconName: "bolt.fill", colorHex: "#D48A06", accountIds: ["acc-2"]),
    ]
    let payload = try WorkspaceSpaceEngine.exportJSON(spaces: external, exportedAt: 1_234)
    let importedCount = try store.importJSON(payload, replaceExisting: false)
    #expect(importedCount == 2)
    #expect(store.spaces.count == 3)
    #expect(store.spaces.first(where: { $0.id == first.id })?.name == "Alpha Updated")
    #expect(store.spaces.contains(where: { $0.id == "gamma-id" }))
}
