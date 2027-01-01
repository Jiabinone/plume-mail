import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeIsolatedDefaults(prefix: String) -> (defaults: UserDefaults, suiteName: String) {
    let suiteName = "\(prefix).\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return (defaults, suiteName)
}

@Test func triageUndoStackPreservesLifoOrderBoundsCapacityAndIgnoresEmpty() {
    var stack = TriageUndoStack()
    #expect(stack.isEmpty)
    #expect(stack.count == 0)
    #expect(stack.peek == nil)
    #expect(stack.pop() == nil)

    // Empty item list must not pollute stack
    let emptyEntry = TriageUndoEntry(kind: .archive, items: [])
    stack.push(emptyEntry)
    #expect(stack.isEmpty)

    // Push 27 entries; capacity is 25 so oldest 2 are evicted
    for i in 1...27 {
        let snap = TriageUndoItemSnapshot(
            messageId: "msg-\(i)",
            accountId: "acct-1",
            previousFolder: "INBOX",
            wasRead: i.isMultiple(of: 2),
            wasStarred: i.isMultiple(of: 3),
            wasMuted: false
        )
        stack.push(TriageUndoEntry(kind: .archive, items: [snap]))
    }

    #expect(stack.count == TriageUndoStack.defaultMaxCapacity)
    #expect(stack.count == 25)
    #expect(stack.peek?.items.first?.messageId == "msg-27")

    let popped1 = stack.pop()
    #expect(popped1?.items.first?.messageId == "msg-27")
    let popped2 = stack.pop()
    #expect(popped2?.items.first?.messageId == "msg-26")

    while stack.count > 1 {
        _ = stack.pop()
    }
    let oldestRemaining = stack.pop()
    #expect(oldestRemaining?.items.first?.messageId == "msg-3")
    #expect(stack.isEmpty)
    #expect(stack.pop() == nil)
}

@Test func triageUndoEntryPreservesMixedPerMessageSnapshotsForBatchRestore() {
    let unreadUnstarred = TriageUndoItemSnapshot(
        messageId: "m-1",
        accountId: "acct-1",
        previousFolder: "INBOX",
        wasRead: false,
        wasStarred: false,
        wasMuted: false,
        threadId: "t-1"
    )
    let readStarred = TriageUndoItemSnapshot(
        messageId: "m-2",
        accountId: "acct-1",
        previousFolder: "Work",
        wasRead: true,
        wasStarred: true,
        wasMuted: false,
        threadId: "t-2"
    )
    let entry = TriageUndoEntry(kind: .setRead(true), items: [unreadUnstarred, readStarred])

    var stack = TriageUndoStack()
    stack.push(entry)
    let popped = stack.pop()

    #expect(popped?.kind == .setRead(true))
    #expect(popped?.items.count == 2)
    #expect(popped?.items[0].wasRead == false)
    #expect(popped?.items[1].wasRead == true)
    #expect(popped?.items[1].previousFolder == "Work")
    #expect(popped?.items[1].wasStarred == true)

    stack.push(entry)
    stack.clear()
    #expect(stack.isEmpty)
}

@Test func inboxZeroProgressStoreTracksDailyCountClampsAtZeroAndRollsOverByDay() throws {
    let (defaults, suiteName) = makeIsolatedDefaults(prefix: "plume.test.inboxzero")
    defer { defaults.removePersistentDomain(forName: suiteName) }

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let store = InboxZeroProgressStore(defaults: defaults, calendar: calendar)

    let day1 = Date(timeIntervalSince1970: 1_767_100_000) // 2025-12-30 UTC
    let day2 = day1.addingTimeInterval(24 * 3600)

    #expect(store.todayCount(for: day1) == 0)
    #expect(store.recordTriaged(count: 0, on: day1) == 0)
    #expect(store.recordTriaged(count: 3, on: day1) == 3)
    #expect(store.recordTriaged(count: 2, on: day1) == 5)
    #expect(store.todayCount(for: day1) == 5)

    // Reverting subtracts and clamps at 0
    #expect(store.revertTriaged(count: 2, on: day1) == 3)
    #expect(store.revertTriaged(count: 10, on: day1) == 0)
    #expect(store.todayCount(for: day1) == 0)

    // Rollover onto next calendar day resets count cleanly
    _ = store.recordTriaged(count: 4, on: day1)
    #expect(store.todayCount(for: day1) == 4)
    #expect(store.todayCount(for: day2) == 0)
    #expect(store.recordTriaged(count: 1, on: day2) == 1)
    #expect(store.todayCount(for: day2) == 1)
}

@Test func commandPaletteRecentsStoreDeduplicatesMovesToFrontAndCapsAtMax() {
    let (defaults, suiteName) = makeIsolatedDefaults(prefix: "plume.test.palette.recents")
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = CommandPaletteRecentsStore(defaults: defaults, maxCapacity: 10)
    #expect(store.recentCommandIds().isEmpty)
    #expect(store.recencyRank(for: "compose") == nil)

    // Ignores whitespace-only IDs
    store.recordUse(commandId: "   ")
    #expect(store.recentCommandIds().isEmpty)

    for i in 1...12 {
        store.recordUse(commandId: "cmd-\(i)")
    }

    let ids = store.recentCommandIds()
    #expect(ids.count == 10)
    #expect(ids.first == "cmd-12")
    #expect(ids.last == "cmd-3")
    #expect(store.recencyRank(for: "cmd-12") == 0)
    #expect(store.recencyRank(for: "cmd-11") == 1)
    #expect(store.recencyRank(for: "cmd-1") == nil)

    // Re-using an existing command moves it to front without duplicating
    store.recordUse(commandId: "cmd-5")
    let reordered = store.recentCommandIds()
    #expect(reordered.count == 10)
    #expect(reordered.first == "cmd-5")
    #expect(reordered.filter { $0 == "cmd-5" }.count == 1)
    #expect(store.recencyRank(for: "cmd-5") == 0)
    #expect(store.recencyRank(for: "cmd-12") == 1)

    store.clear()
    #expect(store.recentCommandIds().isEmpty)
}

@Test func triageFlowL10nHasCompleteEnZhKeyAndFormatSpecifierParity() throws {
    let enKeys = Set(TriageFlowL10n.enTable.keys)
    let zhKeys = Set(TriageFlowL10n.zhHansTable.keys)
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
        let en = TriageFlowL10n.string(key, localeCode: "en")
        let zh = TriageFlowL10n.string(key, localeCode: "zh-Hans")
        #expect(en != key && !en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Missing EN for \(key)")
        #expect(zh != key && !zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Missing ZH for \(key)")
        #expect(specifiers(in: en) == specifiers(in: zh), "Format specifier mismatch for \(key)")
    }

    #expect(TriageFlowL10n.format("undo.action.archived_many", localeCode: "en", Int64(4)).contains("4"))
    #expect(TriageFlowL10n.format("undo.action.archived_many", localeCode: "zh-Hans", Int64(4)).contains("4"))
    #expect(TriageFlowL10n.format("inbox_zero.triaged_today_many", localeCode: "en", Int64(7)).contains("7"))
    #expect(TriageFlowL10n.format("inbox_zero.triaged_today_many", localeCode: "zh-CN", Int64(7)).contains("7"))
}

@Test func commandPaletteRankingBoostsRecentsOnEmptyQueryAndBreaksSearchTies() {
    let candidates = [
        CommandPaletteRankCandidate(id: "compose", title: "Compose", subtitle: "New email", keywords: "write"),
        CommandPaletteRankCandidate(id: "sync", title: "Sync Accounts", subtitle: "Refresh", keywords: "reload"),
        CommandPaletteRankCandidate(id: "settings-ai", title: "AI Settings", subtitle: "Models", keywords: "settings ai"),
        CommandPaletteRankCandidate(id: "settings-accounts", title: "Accounts Settings", subtitle: "IMAP", keywords: "settings accounts"),
    ]

    let (defaults, suiteName) = makeIsolatedDefaults(prefix: "plume.test.palette.rank")
    defer { defaults.removePersistentDomain(forName: suiteName) }
    let recents = CommandPaletteRecentsStore(defaults: defaults)
    recents.recordUse(commandId: "settings-ai")
    recents.recordUse(commandId: "sync")

    // Empty query: MRU items come first in MRU order ("sync", then "settings-ai"), followed by remaining in original order
    let emptyRanked = CommandPaletteRanking.rankedIndices(
        candidates: candidates,
        query: "",
        recents: recents
    )
    #expect(emptyRanked.map { candidates[$0].id } == ["sync", "settings-ai", "compose", "settings-accounts"])

    // Non-empty query tie ("settings"): "settings-ai" was used more recently than "settings-accounts"
    let settingsRanked = CommandPaletteRanking.rankedIndices(
        candidates: candidates,
        query: "settings",
        recents: recents
    )
    #expect(settingsRanked.map { candidates[$0].id } == ["settings-ai", "settings-accounts"])

    // Non-empty query where prefix match beats substring match even if substring was recent
    let prefixRanked = CommandPaletteRanking.rankedIndices(
        candidates: candidates,
        query: "compose",
        recents: recents
    )
    #expect(prefixRanked.map { candidates[$0].id } == ["compose"])
}

@Test func inboxZeroEligibilityRequiresUnifiedInboxEmptyWithoutSearchOrUnreadFilter() {
    #expect(InboxZeroEligibility.shouldShowInboxZero(
        isUnifiedInbox: true,
        searchText: "   ",
        unreadOnly: false,
        isLoading: false,
        messageCount: 0
    ))
    #expect(!InboxZeroEligibility.shouldShowInboxZero(
        isUnifiedInbox: false,
        searchText: "",
        unreadOnly: false,
        isLoading: false,
        messageCount: 0
    ))
    #expect(!InboxZeroEligibility.shouldShowInboxZero(
        isUnifiedInbox: true,
        searchText: "invoice",
        unreadOnly: false,
        isLoading: false,
        messageCount: 0
    ))
    #expect(!InboxZeroEligibility.shouldShowInboxZero(
        isUnifiedInbox: true,
        searchText: "",
        unreadOnly: true,
        isLoading: false,
        messageCount: 0
    ))
    #expect(!InboxZeroEligibility.shouldShowInboxZero(
        isUnifiedInbox: true,
        searchText: "",
        unreadOnly: false,
        isLoading: true,
        messageCount: 0
    ))
    #expect(!InboxZeroEligibility.shouldShowInboxZero(
        isUnifiedInbox: true,
        searchText: "",
        unreadOnly: false,
        isLoading: false,
        messageCount: 3
    ))
}

@Test func triageUndoEntryLocalizedSummaryCoversSingleBatchAndBilingualModes() {
    let snap1 = TriageUndoItemSnapshot(
        messageId: "m1",
        accountId: "a1",
        previousFolder: "INBOX",
        wasRead: false,
        wasStarred: false,
        wasMuted: false
    )
    let snap2 = TriageUndoItemSnapshot(
        messageId: "m2",
        accountId: "a1",
        previousFolder: "INBOX",
        wasRead: true,
        wasStarred: true,
        wasMuted: false
    )

    let singleArchive = TriageUndoEntry(kind: .archive, items: [snap1])
    #expect(!singleArchive.localizedSummary(localeCode: "en").isEmpty)
    #expect(!singleArchive.localizedSummary(localeCode: "zh-Hans").isEmpty)

    let batchArchive = TriageUndoEntry(kind: .archive, items: [snap1, snap2])
    #expect(batchArchive.localizedSummary(localeCode: "en").contains("2"))
    #expect(batchArchive.localizedSummary(localeCode: "zh-Hans").contains("2"))

    let batchRead = TriageUndoEntry(kind: .setRead(true), items: [snap1, snap2])
    #expect(batchRead.localizedSummary(localeCode: "en").contains("2"))
    #expect(batchRead.localizedSummary(localeCode: "zh-Hans").contains("2"))

    let customMove = TriageUndoEntry(kind: .move(toFolder: "Receipts"), items: [snap1])
    #expect(customMove.localizedSummary(localeCode: "en").contains("Receipts"))
    #expect(customMove.localizedSummary(localeCode: "zh-Hans").contains("Receipts"))

    let mute = TriageUndoEntry(kind: .setMuted(true), items: [snap1])
    #expect(!mute.localizedSummary(localeCode: "en").isEmpty)
    #expect(!mute.localizedSummary(localeCode: "zh-Hans").isEmpty)
}

@Test func multiMessageMutedThreadUndoRevertsExactTriagedCount() {
    let (defaults, suiteName) = makeIsolatedDefaults(prefix: "plume.test.muteundo")
    defer { defaults.removePersistentDomain(forName: suiteName) }

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let progress = InboxZeroProgressStore(defaults: defaults, calendar: calendar)
    let now = Date(timeIntervalSince1970: 1_767_100_000)

    // 4 messages in thread-A, 2 messages in thread-B
    let items = [
        TriageUndoItemSnapshot(messageId: "m1", accountId: "a1", previousFolder: "INBOX", wasRead: false, wasStarred: false, wasMuted: false, threadId: "thread-A"),
        TriageUndoItemSnapshot(messageId: "m2", accountId: "a1", previousFolder: "INBOX", wasRead: false, wasStarred: false, wasMuted: false, threadId: " thread-A "),
        TriageUndoItemSnapshot(messageId: "m3", accountId: "a1", previousFolder: "INBOX", wasRead: true, wasStarred: false, wasMuted: false, threadId: "thread-A"),
        TriageUndoItemSnapshot(messageId: "m4", accountId: "a1", previousFolder: "INBOX", wasRead: false, wasStarred: false, wasMuted: false, threadId: "thread-A"),
        TriageUndoItemSnapshot(messageId: "m5", accountId: "a1", previousFolder: "INBOX", wasRead: false, wasStarred: false, wasMuted: false, threadId: "thread-B"),
        TriageUndoItemSnapshot(messageId: "m6", accountId: "a1", previousFolder: "INBOX", wasRead: true, wasStarred: false, wasMuted: false, threadId: "thread-B"),
    ]
    let entry = TriageUndoEntry(kind: .setMuted(true), items: items)

    #expect(entry.kind.countsTowardDailyTriage == true)
    #expect(entry.itemCount(forThreadId: "thread-A") == 4)
    #expect(entry.itemCount(forThreadId: "thread-B") == 2)
    #expect(entry.itemCount(forThreadId: "   ") == 0)

    // User mutes both threads -> records 6 triaged messages
    #expect(progress.recordTriaged(count: items.count, on: now) == 6)

    // Undo succeeds for thread-A only (4 messages): count must drop from 6 to 2 (not 5!)
    let partialRevert = entry.itemCount(forThreadId: "thread-A")
    #expect(progress.revertTriaged(count: partialRevert, on: now) == 2)

    // Undo succeeds for thread-B (2 messages): count must drop from 2 to 0
    let remainingRevert = entry.itemCount(forThreadId: "thread-B")
    #expect(progress.revertTriaged(count: remainingRevert, on: now) == 0)
}

@Test func mutedThreadUndoFlagRestorationScopesStrictlyToRestoredThreads() {
    let items = [
        TriageUndoItemSnapshot(
            messageId: "m-a1",
            accountId: "a1",
            previousFolder: "INBOX",
            wasRead: false,
            wasStarred: false,
            wasMuted: false,
            threadId: "thread-A",
            wasNeedsReply: true
        ),
        TriageUndoItemSnapshot(
            messageId: "m-a2",
            accountId: "a1",
            previousFolder: "INBOX",
            wasRead: true,
            wasStarred: false,
            wasMuted: false,
            threadId: " thread-A ",
            wasNeedsReply: true
        ),
        TriageUndoItemSnapshot(
            messageId: "m-b1",
            accountId: "a1",
            previousFolder: "INBOX",
            wasRead: false,
            wasStarred: false,
            wasMuted: false,
            threadId: "thread-B",
            wasNeedsReply: true
        ),
        TriageUndoItemSnapshot(
            messageId: "m-empty",
            accountId: "a1",
            previousFolder: "INBOX",
            wasRead: false,
            wasStarred: false,
            wasMuted: false,
            threadId: "   ",
            wasNeedsReply: true
        ),
    ]
    let entry = TriageUndoEntry(kind: .setMuted(true), items: items)

    // Full restore (both threads succeeded): excludes empty threadId item
    #expect(entry.unreadRestorationIds(forRestoredThreadIds: ["thread-A", "thread-B"]) == ["m-a1", "m-b1"])
    #expect(entry.needsReplyRestorationIds(forRestoredThreadIds: ["thread-A", "thread-B"]) == ["m-a1", "m-a2", "m-b1"])

    // Partial restore (only thread-A succeeded, thread-B failed): thread-B flags must NOT be mutated
    #expect(entry.unreadRestorationIds(forRestoredThreadIds: ["thread-A"]) == ["m-a1"])
    #expect(entry.needsReplyRestorationIds(forRestoredThreadIds: ["thread-A"]) == ["m-a1", "m-a2"])

    // Failed restore (no threads succeeded): no flags should be restored
    #expect(entry.unreadRestorationIds(forRestoredThreadIds: []).isEmpty)
    #expect(entry.needsReplyRestorationIds(forRestoredThreadIds: []).isEmpty)
}

@Test func triageUndoNeedsReplyRestorationIntentForArchiveDeleteAndMoveSnapshots() {
    let items = [
        TriageUndoItemSnapshot(
            messageId: "m-reply-1",
            accountId: "a1",
            previousFolder: "INBOX",
            wasRead: true,
            wasStarred: false,
            wasMuted: false,
            threadId: "t-1",
            wasNeedsReply: true
        ),
        TriageUndoItemSnapshot(
            messageId: "m-normal",
            accountId: "a1",
            previousFolder: "INBOX",
            wasRead: true,
            wasStarred: false,
            wasMuted: false,
            threadId: "t-2",
            wasNeedsReply: false
        ),
        TriageUndoItemSnapshot(
            messageId: "m-reply-2",
            accountId: "a1",
            previousFolder: "VIP",
            wasRead: false,
            wasStarred: true,
            wasMuted: false,
            threadId: "t-3",
            wasNeedsReply: true
        ),
    ]

    for kind in [TriageUndoActionKind.archive, .delete, .move(toFolder: "Projects")] {
        let entry = TriageUndoEntry(kind: kind, items: items)

        // Full move-back restore: only items with wasNeedsReply == true are restored in original order
        let allMovedBack = Set(items.map(\.messageId))
        #expect(entry.needsReplyRestorationIds(forRestoredMessageIds: allMovedBack) == ["m-reply-1", "m-reply-2"])

        // Partial move-back restore (e.g. VIP folder failed): only successfully moved-back items get needsReply restored
        let partialMovedBack: Set<String> = ["m-reply-1", "m-normal"]
        #expect(entry.needsReplyRestorationIds(forRestoredMessageIds: partialMovedBack) == ["m-reply-1"])

        // Zero items moved back: no needsReply flags should be restored
        #expect(entry.needsReplyRestorationIds(forRestoredMessageIds: []).isEmpty)
    }
}

@Test func triageUndoStackRemoveAccountPrunesEntriesCleanly() {
    var stack = TriageUndoStack()
    let a1 = TriageUndoItemSnapshot(messageId: "m1", accountId: "acct-1", previousFolder: "INBOX", wasRead: false, wasStarred: false, wasMuted: false)
    let a2 = TriageUndoItemSnapshot(messageId: "m2", accountId: "acct-2", previousFolder: "INBOX", wasRead: false, wasStarred: false, wasMuted: false)

    stack.push(TriageUndoEntry(kind: .archive, items: [a1]))
    stack.push(TriageUndoEntry(kind: .archive, items: [a1, a2]))
    #expect(stack.count == 2)

    stack.removeAccount("acct-1")
    #expect(stack.count == 1)
    #expect(stack.peek?.items.map(\.accountId) == ["acct-2"])

    stack.removeAccount("acct-2")
    #expect(stack.isEmpty)
}

@Test func progressAndRecentsStoresAreThreadSafeUnderConcurrentUpdates() async {
    let (defaults, suiteName) = makeIsolatedDefaults(prefix: "plume.test.concurrent")
    defer { defaults.removePersistentDomain(forName: suiteName) }

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let progress = InboxZeroProgressStore(defaults: defaults, calendar: calendar)
    let recents = CommandPaletteRecentsStore(defaults: defaults, maxCapacity: 10)
    let now = Date(timeIntervalSince1970: 1_767_200_000)

    await withTaskGroup(of: Void.self) { group in
        for i in 0..<40 {
            group.addTask {
                progress.recordTriaged(count: 1, on: now)
                recents.recordUse(commandId: "cmd-\(i % 12)")
            }
        }
    }

    #expect(progress.todayCount(for: now) == 40)
    #expect(recents.recentCommandIds().count <= 10)
}

@Test func storageBreakdownCountsClampHugeUInt64WithoutOverflow() {
    let formatted = PlumeStorageFormatter.accountMeta(
        messageCount: UInt64.max,
        attachmentCount: UInt64.max,
        localeCode: "en"
    )
    #expect(!formatted.isEmpty)
}




