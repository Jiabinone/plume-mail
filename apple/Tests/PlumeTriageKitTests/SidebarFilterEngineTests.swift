import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Suite("Sidebar Quick Filter & Multi-Account Unread Rollup")
struct SidebarFilterEngineTests {
    private let focusFolders: [SmartFolder] = [
        .unifiedInbox, .needsReply, .followUp, .snoozed, .starred,
    ]
    private let toolFolders: [SmartFolder] = [
        .verificationCodes, .subscriptions, .attachments, .tempMail,
    ]
    private let mailboxFolders: [SmartFolder] = [
        .drafts, .scheduled, .sent, .archive, .trash,
    ]

    private func makeAccount(
        id: String,
        name: String,
        email: String,
        color: AccountColor = .blue,
        unreadCount: UInt64 = 0
    ) -> AccountInfo {
        AccountInfo(
            id: id,
            displayName: name,
            email: EmailAddress(name: name, address: email),
            color: color,
            protocolType: .imapSmtp,
            enabled: true,
            state: .connected,
            unreadCount: unreadCount
        )
    }

    private func makeFolder(
        accountId: String,
        path: String,
        displayName: String,
        specialUse: SpecialUse = .custom,
        unreadCount: UInt64 = 0,
        totalCount: UInt64 = 0
    ) -> FolderInfo {
        FolderInfo(
            accountId: accountId,
            path: path,
            displayName: displayName,
            specialUse: specialUse,
            unreadCount: unreadCount,
            totalCount: totalCount
        )
    }

    @Test("SidebarFilterL10n has 100% EN and ZH-Hans key parity and non-empty values")
    func localizationParity() {
        let enKeys = Set(SidebarFilterL10n.enTable.keys)
        let zhKeys = Set(SidebarFilterL10n.zhHansTable.keys)
        let declaredKeys = Set(SidebarFilterL10n.allKeys)

        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)
        #expect(enKeys == declaredKeys)

        for key in declaredKeys {
            let enVal = SidebarFilterL10n.enTable[key] ?? ""
            let zhVal = SidebarFilterL10n.zhHansTable[key] ?? ""
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }

        #expect(SidebarFilterL10n.string("sidebar_filter.empty.clear_action", localeCode: "en") == "Clear Filter")
        #expect(SidebarFilterL10n.string("sidebar_filter.empty.clear_action", localeCode: "zh-Hans") == "清空筛选")
        #expect(
            SidebarFilterL10n.format("sidebar_filter.rollup.tooltip_unread", localeCode: "en", "Work", "work@co.io", 4)
                == "Work (work@co.io) · 4 unread — Open Inbox"
        )
        #expect(
            SidebarFilterL10n.format("sidebar_filter.rollup.tooltip_unread", localeCode: "zh-Hans", "Work", "work@co.io", 4)
                == "Work（work@co.io）· 4 封未读 — 打开收件箱"
        )
    }

    @Test("Empty or whitespace query passes all sidebar items through unmodified")
    func emptyQueryPassthrough() {
        let work = makeAccount(id: "acc-work", name: "Work", email: "alex@acme.dev")
        let folders = [
            makeFolder(accountId: "acc-work", path: "INBOX", displayName: "Inbox", specialUse: .inbox, unreadCount: 3),
            makeFolder(accountId: "acc-work", path: "[Gmail]", displayName: "[Gmail]", specialUse: .custom),
            makeFolder(accountId: "acc-work", path: "[Gmail]/Receipts", displayName: "[Gmail]/Receipts", specialUse: .custom, unreadCount: 1),
        ]
        let saved = [SavedSearch(id: "sv-1", name: "VIP Unread", query: "is:vip is:unread")]
        let labels = [MailLabel(id: "lbl-1", name: "Finance", color: "green")]

        let result = SidebarFilterEngine.filter(
            query: "   \n\t ",
            focusFolders: focusFolders,
            toolFolders: toolFolders,
            mailboxFolders: mailboxFolders,
            savedSearches: saved,
            labels: labels,
            accounts: [work],
            folders: folders
        )

        #expect(!result.isFiltering)
        #expect(!result.isEmpty)
        #expect(result.focusFolders == focusFolders)
        #expect(result.toolFolders == toolFolders)
        #expect(result.mailboxFolders == mailboxFolders)
        #expect(result.savedSearches == saved)
        #expect(result.labels == labels)
        #expect(result.accountMatches.count == 1)
        // [Gmail] container folder is filtered out
        #expect(result.accountMatches.first?.matchedFolders.map(\.path) == ["INBOX", "[Gmail]/Receipts"])
    }

    @Test("Smart folders match both English and Simplified Chinese titles as well as rawValue")
    func bilingualSmartFolderMatching() {
        let enResult = SidebarFilterEngine.filter(
            query: "snooze",
            focusFolders: focusFolders,
            toolFolders: toolFolders,
            mailboxFolders: mailboxFolders,
            savedSearches: [],
            labels: [],
            accounts: [],
            folders: []
        )
        #expect(enResult.isFiltering)
        #expect(enResult.focusFolders == [.snoozed])
        #expect(enResult.toolFolders.isEmpty)
        #expect(enResult.mailboxFolders.isEmpty)

        let zhResult = SidebarFilterEngine.filter(
            query: "稍后",
            focusFolders: focusFolders,
            toolFolders: toolFolders,
            mailboxFolders: mailboxFolders,
            savedSearches: [],
            labels: [],
            accounts: [],
            folders: []
        )
        #expect(zhResult.focusFolders == [.snoozed])

        let otpResult = SidebarFilterEngine.filter(
            query: "验证码",
            focusFolders: focusFolders,
            toolFolders: toolFolders,
            mailboxFolders: mailboxFolders,
            savedSearches: [],
            labels: [],
            accounts: [],
            folders: []
        )
        #expect(otpResult.toolFolders == [.verificationCodes])
    }

    @Test("Saved views match name and query string, and custom labels match name")
    func savedViewsAndLabelsMatching() {
        let saved = [
            SavedSearch(id: "sv-1", name: "Urgent VIP", query: "is:vip is:unread"),
            SavedSearch(id: "sv-2", name: "Tax Docs", query: "has:attachment from:irs"),
        ]
        let labels = [
            MailLabel(id: "lbl-1", name: "GitHub Alerts", color: "indigo"),
            MailLabel(id: "lbl-2", name: "Receipts", color: "teal"),
        ]

        // Match saved search by query operator
        let queryMatch = SidebarFilterEngine.filter(
            query: "from:irs",
            focusFolders: focusFolders,
            toolFolders: toolFolders,
            mailboxFolders: mailboxFolders,
            savedSearches: saved,
            labels: labels,
            accounts: [],
            folders: []
        )
        #expect(queryMatch.savedSearches.map(\.id) == ["sv-2"])
        #expect(queryMatch.labels.isEmpty)

        // Match custom label by name
        let labelMatch = SidebarFilterEngine.filter(
            query: "github",
            focusFolders: focusFolders,
            toolFolders: toolFolders,
            mailboxFolders: mailboxFolders,
            savedSearches: saved,
            labels: labels,
            accounts: [],
            folders: []
        )
        #expect(labelMatch.labels.map(\.id) == ["lbl-1"])
        #expect(labelMatch.savedSearches.isEmpty)
    }

    @Test("Account header match includes all folders, while nested folder match auto-expands only matching folders")
    func accountAndFolderMatchingAndDiacritics() {
        let work = makeAccount(id: "acc-work", name: "Work Studio", email: "alex@acme.dev")
        let personal = makeAccount(id: "acc-personal", name: "Personal Gmail", email: "alex.personal@gmail.com")
        let folders = [
            makeFolder(accountId: "acc-work", path: "INBOX", displayName: "Inbox", specialUse: .inbox),
            makeFolder(accountId: "acc-work", path: "Projects/Café", displayName: "Café", specialUse: .custom),
            makeFolder(accountId: "acc-personal", path: "INBOX", displayName: "Inbox", specialUse: .inbox),
            makeFolder(accountId: "acc-personal", path: "[Gmail]/GitHub", displayName: "[Gmail]/GitHub", specialUse: .custom),
            makeFolder(accountId: "acc-personal", path: "[Gmail]/Trash", displayName: "Trash", specialUse: .trash),
        ]

        // Header match on Work includes all of Work's folders
        let headerMatch = SidebarFilterEngine.filter(
            query: "acme.dev",
            focusFolders: [],
            toolFolders: [],
            mailboxFolders: [],
            savedSearches: [],
            labels: [],
            accounts: [work, personal],
            folders: folders
        )
        #expect(headerMatch.accountMatches.count == 1)
        #expect(headerMatch.accountMatches[0].account.id == "acc-work")
        #expect(headerMatch.accountMatches[0].matchedAccountHeader == true)
        #expect(headerMatch.accountMatches[0].matchedFolders.count == 2)
        #expect(headerMatch.accountMatches[0].shouldAutoExpand == true)

        // Nested folder match on GitHub reveals only Personal + [Gmail]/GitHub
        let folderMatch = SidebarFilterEngine.filter(
            query: "github",
            focusFolders: [],
            toolFolders: [],
            mailboxFolders: [],
            savedSearches: [],
            labels: [],
            accounts: [work, personal],
            folders: folders
        )
        #expect(folderMatch.accountMatches.count == 1)
        #expect(folderMatch.accountMatches[0].account.id == "acc-personal")
        #expect(folderMatch.accountMatches[0].matchedAccountHeader == false)
        #expect(folderMatch.accountMatches[0].matchedFolders.map(\.path) == ["[Gmail]/GitHub"])
        #expect(folderMatch.accountMatches[0].shouldAutoExpand == true)

        // Diacritic-insensitive match: "cafe" finds "Café"
        let diacriticMatch = SidebarFilterEngine.filter(
            query: "cafe",
            focusFolders: [],
            toolFolders: [],
            mailboxFolders: [],
            savedSearches: [],
            labels: [],
            accounts: [work, personal],
            folders: folders
        )
        #expect(diacriticMatch.accountMatches.count == 1)
        #expect(diacriticMatch.accountMatches[0].matchedFolders.map(\.path) == ["Projects/Café"])
        #expect(diacriticMatch.totalMatchCount == 1)

        // Non-matching query returns empty state
        let emptyMatch = SidebarFilterEngine.filter(
            query: "nonexistent-xyz-123",
            focusFolders: focusFolders,
            toolFolders: toolFolders,
            mailboxFolders: mailboxFolders,
            savedSearches: [],
            labels: [],
            accounts: [work, personal],
            folders: folders
        )
        #expect(emptyMatch.isFiltering)
        #expect(emptyMatch.isEmpty)
        #expect(emptyMatch.totalMatchCount == 0)
    }

    @Test("Account unread rollup prefers specialUse inbox, falls back to INBOX path then sum, and preserves account order")
    func accountUnreadRollupComputation() {
        let work = makeAccount(id: "acc-1", name: "Work", email: "work@co.io", color: .indigo, unreadCount: 99)
        let gmail = makeAccount(id: "acc-2", name: "Gmail", email: "me@gmail.com", color: .blue, unreadCount: 12)
        let archiveOnly = makeAccount(id: "acc-3", name: "Archive", email: "old@fastmail.com", color: .teal, unreadCount: 5)
        let emptyAcct = makeAccount(id: "acc-4", name: "Empty", email: "empty@icloud.com", color: .green, unreadCount: 2)

        let foldersByAccount: [String: [FolderInfo]] = [
            "acc-1": [
                makeFolder(accountId: "acc-1", path: "Sent", displayName: "Sent", specialUse: .sent, unreadCount: 0),
                makeFolder(accountId: "acc-1", path: "INBOX", displayName: "Inbox", specialUse: .inbox, unreadCount: 4),
                makeFolder(accountId: "acc-1", path: "Alerts", displayName: "Alerts", specialUse: .custom, unreadCount: 7),
            ],
            "acc-2": [
                // No specialUse == .inbox, but path is "inbox" case-insensitively
                makeFolder(accountId: "acc-2", path: "inbox", displayName: "Inbox", specialUse: .custom, unreadCount: 2),
                makeFolder(accountId: "acc-2", path: "Updates", displayName: "Updates", specialUse: .custom, unreadCount: 10),
            ],
            "acc-3": [
                // No inbox at all: fall back to first folder path and sum of unread counts
                makeFolder(accountId: "acc-3", path: "Newsletters", displayName: "Newsletters", specialUse: .custom, unreadCount: 3),
                makeFolder(accountId: "acc-3", path: "Receipts", displayName: "Receipts", specialUse: .custom, unreadCount: 2),
            ],
        ]

        let rollup = SidebarFilterEngine.buildAccountRollup(
            accounts: [work, gmail, archiveOnly, emptyAcct],
            foldersByAccount: foldersByAccount
        )

        #expect(rollup.count == 4)
        #expect(rollup.map(\.accountId) == ["acc-1", "acc-2", "acc-3", "acc-4"])

        #expect(rollup[0].inboxFolderPath == "INBOX")
        #expect(rollup[0].unreadCount == 4)
        #expect(rollup[0].color == .indigo)

        #expect(rollup[1].inboxFolderPath == "inbox")
        #expect(rollup[1].unreadCount == 2)

        #expect(rollup[2].inboxFolderPath == "Newsletters")
        #expect(rollup[2].unreadCount == 5)

        #expect(rollup[3].inboxFolderPath == nil)
        #expect(rollup[3].unreadCount == 0)
    }
}
