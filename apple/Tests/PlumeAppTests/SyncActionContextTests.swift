import PlumeModels
import PlumePrivacyUI
import Testing

struct SyncActionContextTests {
    @Test
    func accountsWithTheSameNameAreDistinguishable() {
        let first = SyncActionContext.Account(name: "Work", email: "one@example.com", localeCode: "en")
        let second = SyncActionContext.Account(name: "Work", email: "two@example.com", localeCode: "en")

        #expect(first.syncLabel(state: .idle, isBusy: false) == "Sync Now, Work (one@example.com)")
        #expect(second.syncLabel(state: .idle, isBusy: false) == "Sync Now, Work (two@example.com)")
        #expect(second.syncLabel(state: .backoff, isBusy: false) == "Retry, Work (two@example.com)")
    }

    @Test
    func syncingAccountUsesItsBusyLabelAndSpeaksItsAddressOnce() {
        let account = SyncActionContext.Account(name: " Mail@example.com ", email: "mail@example.com", localeCode: "zh-Hans")

        #expect(account.fullName == "Mail@example.com")
        #expect(account.syncLabel(state: .error, isBusy: true) == "同步中，Mail@example.com")
    }

    @Test
    func queueButtonsNameTheAccountOperationAndFullSubject() {
        let subject = String(repeating: "A long project update. ", count: 18) + "Final details"
        let item = mutation(subject: subject, accountName: "Work")
        let context = SyncActionContext.QueuedMutation(
            item: item,
            accountEmail: "work@example.com",
            localeCode: "en"
        )

        #expect(context.subject == subject)
        #expect(context.retryLabel(isBusy: false) == "Retry Now, Move to Archive, Work (work@example.com), \(subject)")
        #expect(context.discardLabel == "Discard, Move to Archive, Work (work@example.com), \(subject)")
    }

    @Test(arguments: ["", " \n\t "])
    func missingQueueFieldsUseLocalizedFallbacks(subject: String) {
        let context = SyncActionContext.QueuedMutation(
            item: mutation(subject: subject, accountName: nil),
            accountEmail: nil,
            localeCode: "zh-Hans"
        )

        #expect(context.account.fullName == "未知账户")
        #expect(context.subject == "（无主题）")
        #expect(context.retryLabel(isBusy: true) == "重试中，移动到 Archive，未知账户，（无主题）")
        #expect(context.discardLabel == "丢弃，移动到 Archive，未知账户，（无主题）")
    }

    private func mutation(subject: String, accountName: String?) -> OfflineMutationItem {
        OfflineMutationItem(
            id: "mutation-secret",
            accountId: "internal-account",
            accountDisplayName: accountName,
            messageId: "private-message-id",
            folderPath: "internal-folder",
            uid: 42,
            subject: subject,
            kind: .moveMessage,
            payload: .moveMessage(toFolder: "Archive"),
            status: .failed,
            attempts: 1,
            maxAttempts: 8,
            nextRetryTs: nil,
            lastError: "Private server response",
            createdAtTs: 0,
            updatedAtTs: 0
        )
    }
}
