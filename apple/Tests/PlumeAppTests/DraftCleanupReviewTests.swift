import Foundation
import PlumeModels
import PlumeTriageKit
import Testing
@testable import PlumeApp

struct DraftCleanupReviewTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func reviewExplainsTheNumberOfOldDraftsInBothLanguages() {
        let first = draft("a", age: 604_800)
        let second = draft("b", age: 900_000)
        #expect(review([first]).scopeDescription(localeCode: "en") == "1 draft last edited at least 7 days ago")
        #expect(review([first, second]).scopeDescription(localeCode: "en") == "2 drafts last edited at least 7 days ago")
        #expect(review([first, second]).scopeDescription(localeCode: "zh-Hans") == "2 封草稿已至少 7 天未编辑")
    }

    @Test func previewIncludesHiddenDraftsAtTheSevenDayBoundary() {
        let boundary = draft("boundary", age: 604_800)
        let older = draft("older", age: 900_000)
        let fresh = draft("fresh", age: 604_799)
        var nonDraft = draft("non-draft", age: 900_000)
        nonDraft.isDraft = false
        nonDraft.folderPath = "Inbox"

        let preview = review([fresh, older, boundary, nonDraft], filter: .ready)

        #expect(preview.targets.map(\.id) == ["boundary", "older"])
        #expect(preview.hiddenCount == 2)
        #expect(preview.confirmedTargets(in: review([boundary, fresh, older], filter: .ready)) == [boundary, older])
        #expect(review([fresh, nonDraft]).targets.isEmpty)
    }

    @Test func previewKeepsDraftFolderFallbackAndExcludesTrashedDrafts() {
        var unflaggedDraft = draft("unflagged", age: 900_000)
        unflaggedDraft.isDraft = false
        var trashedDraft = draft("trashed", age: 900_000)
        trashedDraft.folderPath = "已删除邮件"

        #expect(review([unflaggedDraft, trashedDraft]).targets == [unflaggedDraft])
    }

    @Test func changedTargetsRequireAnotherPreview() {
        let draftA = draft("a", age: 900_000)
        let draftB = draft("b", age: 604_800)
        let preview = review([draftA, draftB])

        var refreshed = draftB
        refreshed.dateTs = 1_800_000_000
        var edited = draftB
        edited.subject = "Edited subject"

        #expect(preview.confirmedTargets(in: review([draftA, refreshed])) == nil)
        #expect(preview.confirmedTargets(in: review([draftA, edited])) == nil)
        #expect(preview.confirmedTargets(in: review([draftA, draftB, draft("new", age: 900_000)])) == nil)
        #expect(preview.confirmedTargets(in: review([draftA, draftB], filter: .stale)) == nil)
        #expect(preview.confirmedTargets(in: review([])) == nil)
        #expect(preview.confirmedTargets(in: nil) == nil)
        #expect(preview.confirmedTargets(in: DraftCleanupReview(
            messages: [draftA, draftB], filter: .all, searchText: "another query", now: now
        )) == nil)
        #expect(review([]).confirmedTargets(in: review([])) == nil)
    }

    private func review(
        _ messages: [MessageSummary],
        filter: DraftsTriageFilter = .all
    ) -> DraftCleanupReview {
        DraftCleanupReview(messages: messages, filter: filter, now: now)
    }

    private func draft(_ id: String, age: Int64) -> MessageSummary {
        MessageSummary(
            id: id,
            accountId: "account",
            folderPath: "Drafts",
            uid: 1,
            threadId: id,
            subject: "Draft \(id)",
            from: EmailAddress(address: "sender@example.com"),
            to: [EmailAddress(address: "recipient@example.com")],
            dateTs: Int64(now.timeIntervalSince1970) - age,
            snippet: "Draft text",
            isRead: true,
            isStarred: false,
            isDraft: true,
            hasAttachments: false,
            needsReply: false
        )
    }
}
