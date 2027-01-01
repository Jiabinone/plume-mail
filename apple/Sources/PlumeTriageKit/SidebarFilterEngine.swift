import Foundation
import PlumeModels

/// Per-account match result produced by `SidebarFilterEngine.filter(...)`.
public struct SidebarAccountMatch: Sendable, Equatable, Identifiable {
    public var id: String { account.id }
    public var account: AccountInfo
    public var matchedFolders: [FolderInfo]
    public var matchedAccountHeader: Bool

    public init(
        account: AccountInfo,
        matchedFolders: [FolderInfo],
        matchedAccountHeader: Bool
    ) {
        self.account = account
        self.matchedFolders = matchedFolders
        self.matchedAccountHeader = matchedAccountHeader
    }

    /// Auto-expands the account while a filter is active whenever matching folders exist.
    public var shouldAutoExpand: Bool {
        !matchedFolders.isEmpty
    }
}

/// Complete deterministic filter snapshot across all sidebar sections.
public struct SidebarFilterResult: Sendable, Equatable {
    public var focusFolders: [SmartFolder]
    public var toolFolders: [SmartFolder]
    public var mailboxFolders: [SmartFolder]
    public var savedSearches: [SavedSearch]
    public var labels: [MailLabel]
    public var accountMatches: [SidebarAccountMatch]
    public var isFiltering: Bool
    public var totalMatchCount: Int
    public var isEmpty: Bool

    public init(
        focusFolders: [SmartFolder],
        toolFolders: [SmartFolder],
        mailboxFolders: [SmartFolder],
        savedSearches: [SavedSearch],
        labels: [MailLabel],
        accountMatches: [SidebarAccountMatch],
        isFiltering: Bool,
        totalMatchCount: Int,
        isEmpty: Bool
    ) {
        self.focusFolders = focusFolders
        self.toolFolders = toolFolders
        self.mailboxFolders = mailboxFolders
        self.savedSearches = savedSearches
        self.labels = labels
        self.accountMatches = accountMatches
        self.isFiltering = isFiltering
        self.totalMatchCount = totalMatchCount
        self.isEmpty = isEmpty
    }
}

/// Compact per-account unread rollup entry for the multi-account strip at the top of the sidebar.
public struct AccountUnreadRollupItem: Sendable, Equatable, Identifiable {
    public var id: String { accountId }
    public var accountId: String
    public var displayName: String
    public var email: String
    public var color: AccountColor
    public var inboxFolderPath: String?
    public var unreadCount: Int

    public init(
        accountId: String,
        displayName: String,
        email: String,
        color: AccountColor,
        inboxFolderPath: String?,
        unreadCount: Int
    ) {
        self.accountId = accountId
        self.displayName = displayName
        self.email = email
        self.color = color
        self.inboxFolderPath = inboxFolderPath
        self.unreadCount = max(0, unreadCount)
    }
}

/// Pure, deterministic sidebar filtering and multi-account unread rollup engine.
public enum SidebarFilterEngine: Sendable {
    public static func normalizeQuery(_ raw: String) -> String {
        fold(raw.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    public static func fold(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }

    public static func cleanedFolderDisplayName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["[Gmail]/", "[gmail]/", "[Google Mail]/", "[google mail]/"] {
            if trimmed.hasPrefix(prefix) {
                let rest = String(trimmed.dropFirst(prefix.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !rest.isEmpty { return rest }
            }
        }
        return trimmed
    }

    public static func folderSortOrder(_ use: SpecialUse) -> Int {
        switch use {
        case .inbox: 0
        case .flagged: 1
        case .drafts: 2
        case .sent: 3
        case .archive: 4
        case .junk: 5
        case .trash: 6
        case .all: 7
        case .custom: 8
        }
    }

    public static func sortedAccountFolders(
        for accountId: String,
        from folders: [FolderInfo]
    ) -> [FolderInfo] {
        folders
            .filter { folder in
                guard folder.accountId == accountId else { return false }
                let lowerPath = folder.path.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if folder.specialUse == .custom && (lowerPath == "[gmail]" || lowerPath == "[google mail]") {
                    return false
                }
                return true
            }
            .sorted { lhs, rhs in
                let lo = folderSortOrder(lhs.specialUse)
                let ro = folderSortOrder(rhs.specialUse)
                if lo != ro { return lo < ro }
                return cleanedFolderDisplayName(lhs.displayName)
                    .localizedCaseInsensitiveCompare(cleanedFolderDisplayName(rhs.displayName)) == .orderedAscending
            }
    }

    public static func filter(
        query: String,
        focusFolders: [SmartFolder],
        toolFolders: [SmartFolder],
        mailboxFolders: [SmartFolder],
        savedSearches: [SavedSearch],
        labels: [MailLabel],
        accounts: [AccountInfo],
        folders: [FolderInfo]
    ) -> SidebarFilterResult {
        let normalizedQuery = normalizeQuery(query)
        let isFiltering = !normalizedQuery.isEmpty

        guard isFiltering else {
            let accountMatches = accounts.map { acct in
                SidebarAccountMatch(
                    account: acct,
                    matchedFolders: sortedAccountFolders(for: acct.id, from: folders),
                    matchedAccountHeader: true
                )
            }
            let total = computeTotalCount(
                focusCount: focusFolders.count,
                toolCount: toolFolders.count,
                mailboxCount: mailboxFolders.count,
                savedSearchCount: savedSearches.count,
                labelCount: labels.count,
                accountMatches: accountMatches
            )
            let isEmpty = focusFolders.isEmpty
                && toolFolders.isEmpty
                && mailboxFolders.isEmpty
                && savedSearches.isEmpty
                && labels.isEmpty
                && accountMatches.isEmpty
            return SidebarFilterResult(
                focusFolders: focusFolders,
                toolFolders: toolFolders,
                mailboxFolders: mailboxFolders,
                savedSearches: savedSearches,
                labels: labels,
                accountMatches: accountMatches,
                isFiltering: false,
                totalMatchCount: total,
                isEmpty: isEmpty
            )
        }

        let matchedFocus = focusFolders.filter { matchesSmartFolder($0, normalizedQuery: normalizedQuery) }
        let matchedTools = toolFolders.filter { matchesSmartFolder($0, normalizedQuery: normalizedQuery) }
        let matchedMailboxes = mailboxFolders.filter { matchesSmartFolder($0, normalizedQuery: normalizedQuery) }
        let matchedSaved = savedSearches.filter { matchesSavedSearch($0, normalizedQuery: normalizedQuery) }
        let matchedLabels = labels.filter { matchesLabel($0, normalizedQuery: normalizedQuery) }

        let matchedAccounts: [SidebarAccountMatch] = accounts.compactMap { acct in
            let accountFolders = sortedAccountFolders(for: acct.id, from: folders)
            let headerMatches = matchesAccountHeader(acct, normalizedQuery: normalizedQuery)
            if headerMatches {
                return SidebarAccountMatch(
                    account: acct,
                    matchedFolders: accountFolders,
                    matchedAccountHeader: true
                )
            }
            let filteredFolders = accountFolders.filter {
                matchesFolder($0, normalizedQuery: normalizedQuery)
            }
            guard !filteredFolders.isEmpty else { return nil }
            return SidebarAccountMatch(
                account: acct,
                matchedFolders: filteredFolders,
                matchedAccountHeader: false
            )
        }

        let total = computeTotalCount(
            focusCount: matchedFocus.count,
            toolCount: matchedTools.count,
            mailboxCount: matchedMailboxes.count,
            savedSearchCount: matchedSaved.count,
            labelCount: matchedLabels.count,
            accountMatches: matchedAccounts
        )
        let isEmpty = matchedFocus.isEmpty
            && matchedTools.isEmpty
            && matchedMailboxes.isEmpty
            && matchedSaved.isEmpty
            && matchedLabels.isEmpty
            && matchedAccounts.isEmpty

        return SidebarFilterResult(
            focusFolders: matchedFocus,
            toolFolders: matchedTools,
            mailboxFolders: matchedMailboxes,
            savedSearches: matchedSaved,
            labels: matchedLabels,
            accountMatches: matchedAccounts,
            isFiltering: true,
            totalMatchCount: total,
            isEmpty: isEmpty
        )
    }

    public static func buildAccountRollup(
        accounts: [AccountInfo],
        foldersByAccount: [String: [FolderInfo]]
    ) -> [AccountUnreadRollupItem] {
        accounts.map { acct in
            let acctFolders = foldersByAccount[acct.id] ?? []
            let inboxFolder = acctFolders.first(where: { $0.specialUse == .inbox })
                ?? acctFolders.first(where: {
                    $0.path.trimmingCharacters(in: .whitespacesAndNewlines)
                        .caseInsensitiveCompare("INBOX") == .orderedSame
                })

            if let inbox = inboxFolder {
                return AccountUnreadRollupItem(
                    accountId: acct.id,
                    displayName: acct.displayName,
                    email: acct.email.address,
                    color: acct.color,
                    inboxFolderPath: inbox.path,
                    unreadCount: max(0, Int(clamping: inbox.unreadCount))
                )
            }

            let fallbackSum = acctFolders.reduce(0) { partial, folder in
                partial + max(0, Int(clamping: folder.unreadCount))
            }
            return AccountUnreadRollupItem(
                accountId: acct.id,
                displayName: acct.displayName,
                email: acct.email.address,
                color: acct.color,
                inboxFolderPath: acctFolders.first?.path,
                unreadCount: max(0, fallbackSum)
            )
        }
    }

    public static func buildAccountRollup(
        accounts: [AccountInfo],
        folders: [FolderInfo]
    ) -> [AccountUnreadRollupItem] {
        let grouped = Dictionary(grouping: folders, by: \.accountId)
        return buildAccountRollup(accounts: accounts, foldersByAccount: grouped)
    }

    // MARK: - Private Matching Helpers

    private static func computeTotalCount(
        focusCount: Int,
        toolCount: Int,
        mailboxCount: Int,
        savedSearchCount: Int,
        labelCount: Int,
        accountMatches: [SidebarAccountMatch]
    ) -> Int {
        let accountItemCount = accountMatches.reduce(0) { partial, match in
            partial + (match.matchedAccountHeader ? 1 : 0) + match.matchedFolders.count
        }
        return focusCount
            + toolCount
            + mailboxCount
            + savedSearchCount
            + labelCount
            + accountItemCount
    }

    private static func matchesAny(_ candidates: [String], normalizedQuery: String) -> Bool {
        candidates.contains { candidate in
            let folded = fold(candidate)
            return !folded.isEmpty && folded.contains(normalizedQuery)
        }
    }

    private static func matchesSmartFolder(_ folder: SmartFolder, normalizedQuery: String) -> Bool {
        matchesAny(
            [
                folder.localizedTitle(localeCode: "en"),
                folder.localizedTitle(localeCode: "zh-Hans"),
                folder.rawValue,
                folder.rawValue.replacingOccurrences(of: "_", with: " "),
            ],
            normalizedQuery: normalizedQuery
        )
    }

    private static func matchesSavedSearch(_ saved: SavedSearch, normalizedQuery: String) -> Bool {
        matchesAny([saved.name, saved.query], normalizedQuery: normalizedQuery)
    }

    private static func matchesLabel(_ label: MailLabel, normalizedQuery: String) -> Bool {
        matchesAny([label.name], normalizedQuery: normalizedQuery)
    }

    private static func matchesAccountHeader(_ account: AccountInfo, normalizedQuery: String) -> Bool {
        matchesAny([account.displayName, account.email.address], normalizedQuery: normalizedQuery)
    }

    private static func matchesFolder(_ folder: FolderInfo, normalizedQuery: String) -> Bool {
        var candidates: [String] = [
            folder.displayName,
            cleanedFolderDisplayName(folder.displayName),
            folder.path,
        ]
        if let enTitle = folder.specialUse.localizedTitle(localeCode: "en") {
            candidates.append(enTitle)
        }
        if let zhTitle = folder.specialUse.localizedTitle(localeCode: "zh-Hans") {
            candidates.append(zhTitle)
        }
        return matchesAny(candidates, normalizedQuery: normalizedQuery)
    }
}
