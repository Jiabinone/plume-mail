import Foundation
import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import Testing
@testable import PlumeApp

@MainActor
struct OtpFilterContextTests {
    private let now = Date(timeIntervalSince1970: 2_000_000)

    @Test func recentCodeIsOfferedOnlyInAllAndRecent() {
        let messages = [message("recent", age: 60), message("older", age: 7200)]

        #expect(OtpFilterContext.hero(in: messages, filter: .all, now: now)?.message.id == "recent")
        #expect(OtpFilterContext.hero(in: messages, filter: .active, now: now)?.code == "482910")
        #expect(OtpFilterContext.hero(in: messages, filter: .expired, now: now) == nil)
    }

    @Test func switchingToOlderClearsHiddenDetailWithoutSelectingAnotherMail() {
        let recent = message("recent", age: 60)
        let older = message("older", age: 7200)
        let store = makeStore([recent, older])
        select(recent, in: store)

        apply(.expired, to: store)
        expectSelection([], in: store)
        #expect(store.messages == [recent, older])

        apply(.all, to: store)
        expectSelection([], in: store)
    }

    @Test func switchingToOlderPreservesTheSelectedOlderMail() {
        let older = message("older", age: 7200)
        let store = makeStore([message("recent", age: 60), older])
        select(older, in: store)

        apply(.expired, to: store)
        apply(.expired, to: store)
        apply(.all, to: store)

        #expect(store.selectedMessageIds == ["older"])
        #expect(store.selectedMessageId == "older")
        #expect(store.selectedDetail?.summary == older)
        #expect(store.threadMessages == [older])
    }

    @Test func multiSelectionRetainsTwoVisibleRowsWithoutOpeningADetail() {
        let store = makeStore([
            message("recent", age: 60),
            message("older-a", age: 7200),
            message("older-b", age: 7300),
        ])
        store.selectedMessageIds = ["recent", "older-a", "older-b"]

        apply(.expired, to: store)
        expectSelection(["older-a", "older-b"], in: store)
        apply(.all, to: store)
        expectSelection(["older-a", "older-b"], in: store)
    }

    @Test func multiSelectionWithOnlyOneVisibleRowIsCleared() {
        let store = makeStore([message("recent", age: 60), message("older", age: 7200)])
        store.selectedMessageIds = ["recent", "older"]

        apply(.expired, to: store)
        expectSelection([], in: store)
    }

    @Test func emptyFilterClearsDetailAndDoesNotRestoreItOnReturn() {
        let recent = message("recent", age: 60)
        let store = makeStore([recent])
        select(recent, in: store)

        apply(.expired, to: store)
        apply(.all, to: store)

        expectSelection([], in: store)
    }

    @Test func switchingFiltersClearsAnOutOfListThreadDetail() {
        let sibling = message("thread-sibling", age: 7200)
        let store = makeStore([message("older", age: 7200)])
        select(sibling, in: store)
        store.selectedMessageIds = []

        apply(.expired, to: store)

        expectSelection([], in: store)
    }

    private func apply(_ filter: OtpVaultFilter, to store: AppStore) {
        OtpFilterContext.reconcileSelection(in: store, filter: filter, sort: .activeFirst, now: now)
    }

    private func makeStore(_ messages: [MessageSummary]) -> AppStore {
        let store = AppStore()
        store.selection = .smart(.verificationCodes)
        store.messages = messages
        return store
    }

    private func select(_ message: MessageSummary, in store: AppStore) {
        store.selectSingleMessage(message.id)
        store.selectedDetail = MessageDetail(summary: message, cc: [], textBody: "")
        store.threadMessages = [message]
    }

    private func expectSelection(
        _ ids: Set<String>,
        in store: AppStore,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(store.selectedMessageIds == ids, sourceLocation: sourceLocation)
        #expect(store.selectedMessageId == nil, sourceLocation: sourceLocation)
        #expect(store.selectedDetail == nil, sourceLocation: sourceLocation)
        #expect(store.threadMessages.isEmpty, sourceLocation: sourceLocation)
    }

    private func message(_ id: String, age: Int64) -> MessageSummary {
        MessageSummary(
            id: id,
            accountId: "test",
            folderPath: "INBOX",
            uid: 1,
            threadId: "thread",
            subject: "Verification code",
            from: EmailAddress(name: "GitHub", address: "noreply@github.com"),
            to: [],
            dateTs: Int64(now.timeIntervalSince1970) - age,
            snippet: "",
            isRead: false,
            isStarred: false,
            isDraft: false,
            hasAttachments: false,
            needsReply: false,
            otpCode: "482910"
        )
    }
}
