import PlumeAttachmentsKit
import PlumeModels
import Testing
@testable import PlumeApp

struct AttachmentSearchScopeTests {
    @Test func searchCopyDescribesTheSelectedScopeInBothLanguages() {
        let metadata = AttachmentSearchScope(includeIndexedContent: false, localeCode: "en")
        let content = AttachmentSearchScope(includeIndexedContent: true, localeCode: "en")
        #expect(metadata.prompt == "File, sender, subject")
        #expect(metadata.help == "Search by filename, sender, or subject")
        #expect(content.prompt == "Details + indexed text")
        #expect(content.help == "Search by filename, sender, subject, or indexed attachment text")

        let zhMetadata = AttachmentSearchScope(includeIndexedContent: false, localeCode: "zh-Hans")
        let zhContent = AttachmentSearchScope(includeIndexedContent: true, localeCode: "zh-Hans")
        #expect(zhMetadata.prompt == "文件名、发件人、主题")
        #expect(zhContent.prompt == "资料及已索引正文")
        #expect(zhContent.help == "按文件名、发件人、主题或已索引的附件正文搜索")
        #expect(AttachmentContentIndexL10n.searchToggleValue(isOn: true, localeCode: "en") == "On")
        #expect(AttachmentContentIndexL10n.searchToggleValue(isOn: false, localeCode: "en") == "Off")
        #expect(AttachmentContentIndexL10n.searchToggleValue(isOn: true, localeCode: "zh-Hans") == "已开启")
        #expect(AttachmentContentIndexL10n.searchToggleValue(isOn: false, localeCode: "zh-Hans") == "已关闭")
    }

    @Test func accountLabelsDistinguishDuplicateAndBlankNames() {
        let personal = account(id: "a", name: "  Inbox ", email: "me@example.com")
        let work = account(id: "b", name: "inbox", email: "work@example.com")
        let unnamed = account(id: "c", name: " \t ", email: "blank@example.com")
        let unique = account(id: "d", name: "Team", email: "team@example.com")
        let accounts = [personal, work, unnamed, unique]

        let labels = accounts.map { AttachmentSearchScope.AccountLabel(account: $0, accounts: accounts) }
        #expect(labels.map(\.compact) == ["me@example.com", "work@example.com", "blank@example.com", "Team"])
        #expect(labels.map(\.full) == [
            "Inbox · me@example.com", "inbox · work@example.com", "blank@example.com", "Team · team@example.com",
        ])
    }

    @Test func indexingActionAndProgressReflectWhetherTheBatchIsRunning() {
        let idle = AttachmentContentIndexL10n.BatchAction(isIndexing: false, done: 4, total: 4, localeCode: "en")
        #expect(idle.title == "Index Contents")
        #expect(idle.progress == nil)
        #expect(idle.help == "Extract and index text locally from supported attachments")

        let active = AttachmentContentIndexL10n.BatchAction(isIndexing: true, done: 2, total: 4, localeCode: "en")
        #expect(active.title == "Cancel Indexing")
        #expect(active.progress == "Indexing 2 / 4…")
        #expect(active.help == "Cancel Indexing · Indexing 2 / 4…")

        let zhIdle = AttachmentContentIndexL10n.BatchAction(isIndexing: false, done: 0, total: 4, localeCode: "zh-Hans")
        #expect(zhIdle.title == "索引正文")
        let zhActive = AttachmentContentIndexL10n.BatchAction(isIndexing: true, done: 0, total: 4, localeCode: "zh-Hans")
        #expect(zhActive.title == "取消索引")
        #expect(zhActive.progress == "正在索引 0 / 4…")
    }

    private func account(id: String, name: String, email: String) -> AccountInfo {
        AccountInfo(
            id: id, displayName: name, email: EmailAddress(address: email),
            color: .blue, protocolType: .imapSmtp, enabled: true, state: .idle, unreadCount: 0
        )
    }
}
