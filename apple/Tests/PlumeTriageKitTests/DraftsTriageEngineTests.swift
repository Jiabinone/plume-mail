import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeDraftMessage(
    id: String,
    subject: String,
    snippet: String,
    dateTs: Int64,
    to: [EmailAddress] = [EmailAddress(name: "Recipient", address: "to@example.com")]
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "work",
        folderPath: "Drafts",
        uid: 1,
        messageIdHeader: "<\(id)@studio.example.com>",
        threadId: "thread-\(id)",
        subject: subject,
        from: EmailAddress(name: "Jiabin", address: "jiabin@studio.example.com"),
        to: to,
        dateTs: dateTs,
        snippet: snippet,
        isRead: true,
        isStarred: false,
        isDraft: true,
        hasAttachments: false,
        needsReply: false
    )
}

private func fixedDraftsCalendar() -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
    return cal
}

private func makeDraftsDate(
    year: Int,
    month: Int,
    day: Int,
    hour: Int,
    minute: Int = 0,
    second: Int = 0,
    calendar: Calendar
) -> Date {
    var comps = DateComponents()
    comps.year = year
    comps.month = month
    comps.day = day
    comps.hour = hour
    comps.minute = minute
    comps.second = second
    comps.timeZone = calendar.timeZone
    return calendar.date(from: comps)!
}

@Test func draftsTriageL10nEnAndZhParity() {
    let enKeys = Set(DraftsTriageL10n.enTable.keys)
    let zhKeys = Set(DraftsTriageL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = DraftsTriageL10n.enTable[key]!
        let zhVal = DraftsTriageL10n.zhHansTable[key]!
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
        #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
    }

    for filter in DraftsTriageFilter.allCases {
        #expect(!filter.localizedTitle(localeCode: "en").isEmpty)
        #expect(!filter.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
    for sort in DraftsTriageSort.allCases {
        #expect(!sort.localizedTitle(localeCode: "en").isEmpty)
        #expect(!sort.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
    for state in DraftReadinessState.allCases {
        #expect(!state.localizedTitle(localeCode: "en").isEmpty)
        #expect(!state.localizedTitle(localeCode: "zh-Hans").isEmpty)
        #expect(!state.sfSymbol.isEmpty)
    }
}

@Test func classifyDraftReadinessAndStaleThresholdBoundaries() {
    let cal = fixedDraftsCalendar()
    let now = makeDraftsDate(year: 2026, month: 12, day: 31, hour: 12, minute: 0, calendar: cal)
    let nowTs = Int64(now.timeIntervalSince1970)
    let sevenDays: Int64 = 7 * 86_400

    // Just under 7 days (6d 23h 59m 59s) with valid subject and snippet -> .ready
    let justUnderStale = makeDraftMessage(
        id: "ready-6d",
        subject: "Q1 Roadmap Follow-up",
        snippet: "Sharing the updated milestone dates.",
        dateTs: nowTs - (sevenDays - 1)
    )
    #expect(DraftsTriageEngine.classify(justUnderStale, now: now) == .ready)

    // Exactly 7 days (604_800s) -> .stale (highest cleanup priority, even if valid)
    let exactStale = makeDraftMessage(
        id: "stale-7d",
        subject: "Q1 Roadmap Follow-up",
        snippet: "Sharing the updated milestone dates.",
        dateTs: nowTs - sevenDays
    )
    #expect(DraftsTriageEngine.classify(exactStale, now: now) == .stale)

    // Older than 7 days AND missing subject -> .stale wins over .needsAttention
    let staleAndIncomplete = makeDraftMessage(
        id: "stale-incomplete",
        subject: "",
        snippet: "",
        dateTs: nowTs - (10 * 86_400)
    )
    #expect(DraftsTriageEngine.classify(staleAndIncomplete, now: now) == .stale)

    // Missing / placeholder subjects -> .needsAttention
    for placeholderSubject in ["", "   \n ", "(No Subject)", "(no subject)", "（无主题）"] {
        let missingSubj = makeDraftMessage(
            id: "missing-subj",
            subject: placeholderSubject,
            snippet: "Draft body exists",
            dateTs: nowTs - 3600
        )
        #expect(DraftsTriageEngine.classify(missingSubj, now: now) == .needsAttention)
        #expect(DraftsTriageEngine.isMissingSubject(placeholderSubject) == true)
    }

    // Empty / whitespace snippet -> .needsAttention
    let emptySnippet = makeDraftMessage(
        id: "empty-body",
        subject: "Budget Review",
        snippet: "   \t ",
        dateTs: nowTs - 3600
    )
    #expect(DraftsTriageEngine.classify(emptySnippet, now: now) == .needsAttention)
    #expect(DraftsTriageEngine.isMissingSubject("Budget Review") == false)

    // Future timestamp (clock skew) -> not stale
    let futureDraft = makeDraftMessage(
        id: "future",
        subject: "Synced from another device",
        snippet: "Draft content",
        dateTs: nowTs + 300
    )
    #expect(DraftsTriageEngine.classify(futureDraft, now: now) == .ready)
}

@Test func summarizeCountsStaleIdsAndPreferredSelection() {
    let cal = fixedDraftsCalendar()
    let now = makeDraftsDate(year: 2026, month: 12, day: 31, hour: 12, minute: 0, calendar: cal)
    let nowTs = Int64(now.timeIntervalSince1970)

    let readyOld = makeDraftMessage(
        id: "d-ready-old",
        subject: "Release Notes",
        snippet: "Highlights for v0.1",
        dateTs: nowTs - 7_200
    )
    let readyNew = makeDraftMessage(
        id: "d-ready-new",
        subject: "Partner Proposal",
        snippet: "Updated pricing attached",
        dateTs: nowTs - 1_800
    )
    let needsInfo = makeDraftMessage(
        id: "d-needs",
        subject: "(No Subject)",
        snippet: "Need to attach slides before sending",
        dateTs: nowTs - 900
    )
    let stale1 = makeDraftMessage(
        id: "d-stale-1",
        subject: "Old Vendor Quote",
        snippet: "Checking in on quote",
        dateTs: nowTs - 10 * 86_400
    )
    let stale2 = makeDraftMessage(
        id: "d-stale-2",
        subject: "Archived Idea",
        snippet: "Notes from last month",
        dateTs: nowTs - 19 * 86_400
    )

    let drafts = [needsInfo, stale1, readyOld, stale2, readyNew]
    let summary = DraftsTriageEngine.summarize(drafts, now: now)

    #expect(summary.totalCount == 5)
    #expect(summary.readyCount == 2)
    #expect(summary.needsAttentionCount == 1)
    #expect(summary.staleCount == 2)
    #expect(summary.count(for: .all) == 5)
    #expect(summary.count(for: .ready) == 2)
    #expect(summary.count(for: .needsAttention) == 1)
    #expect(summary.count(for: .stale) == 2)
    #expect(Set(summary.staleDraftIds) == Set(["d-stale-1", "d-stale-2"]))

    // Preferred initial selection picks newest ready draft first
    #expect(DraftsTriageEngine.preferredInitialSelection(in: drafts, now: now)?.id == "d-ready-new")

    // Falls back to needsAttention when no ready drafts exist, then stale
    #expect(DraftsTriageEngine.preferredInitialSelection(in: [stale1, needsInfo], now: now)?.id == "d-needs")
    #expect(DraftsTriageEngine.preferredInitialSelection(in: [stale2, stale1], now: now)?.id == "d-stale-1")
    #expect(DraftsTriageEngine.preferredInitialSelection(in: [], now: now) == nil)
}

@Test func filterAndSortDeterministicOrdering() {
    let cal = fixedDraftsCalendar()
    let now = makeDraftsDate(year: 2026, month: 12, day: 31, hour: 12, minute: 0, calendar: cal)
    let nowTs = Int64(now.timeIntervalSince1970)

    let readyOlder = makeDraftMessage(
        id: "r-old",
        subject: "Ready Older",
        snippet: "Content A",
        dateTs: nowTs - 2 * 86_400
    )
    let readyNewer = makeDraftMessage(
        id: "r-new",
        subject: "Ready Newer",
        snippet: "Content B",
        dateTs: nowTs - 3_600
    )
    let needsInfoNewest = makeDraftMessage(
        id: "n-newest",
        subject: "",
        snippet: "Missing subject",
        dateTs: nowTs - 600
    )
    let staleOldest = makeDraftMessage(
        id: "s-oldest",
        subject: "Stale Draft",
        snippet: "Old content",
        dateTs: nowTs - 12 * 86_400
    )
    // Deterministic tie-breaker when dateTs matches
    let readyTieB = makeDraftMessage(
        id: "r-tie-b",
        subject: "Tie B",
        snippet: "Body B",
        dateTs: nowTs - 3_600
    )

    let input = [staleOldest, readyOlder, readyTieB, needsInfoNewest, readyNewer]

    // Filter tests
    #expect(
        DraftsTriageEngine.filterAndSort(input, filter: .ready, sort: .newestEdited, now: now).map(\.id)
            == ["r-new", "r-tie-b", "r-old"]
    )
    #expect(
        DraftsTriageEngine.filterAndSort(input, filter: .needsAttention, sort: .newestEdited, now: now).map(\.id)
            == ["n-newest"]
    )
    #expect(
        DraftsTriageEngine.filterAndSort(input, filter: .stale, sort: .newestEdited, now: now).map(\.id)
            == ["s-oldest"]
    )

    // Sort: .newestEdited
    #expect(
        DraftsTriageEngine.filterAndSort(input, filter: .all, sort: .newestEdited, now: now).map(\.id)
            == ["n-newest", "r-new", "r-tie-b", "r-old", "s-oldest"]
    )

    // Sort: .oldestFirst
    #expect(
        DraftsTriageEngine.filterAndSort(input, filter: .all, sort: .oldestFirst, now: now).map(\.id)
            == ["s-oldest", "r-old", "r-new", "r-tie-b", "n-newest"]
    )

    // Sort: .readyFirst (ready -> needsAttention -> stale, tie-broken by newest dateTs then id)
    #expect(
        DraftsTriageEngine.filterAndSort(input, filter: .all, sort: .readyFirst, now: now).map(\.id)
            == ["r-new", "r-tie-b", "r-old", "n-newest", "s-oldest"]
    )
}
