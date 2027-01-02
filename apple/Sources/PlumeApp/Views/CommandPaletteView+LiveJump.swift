import Foundation
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

@MainActor
private enum CommandPaletteDemoMruSession {
    static var recentIds: [String] = []
}

extension CommandPaletteView {
    var parsedQuery: CommandPaletteParsedQuery {
        CommandPaletteParsedQuery.parse(query)
    }

    var isPaletteDemoMode: Bool {
        store.isDemoMode || store.launchDemoMode
    }

    // MARK: - MRU Recent Commands (5-item ring, demo-isolated)

    func loadRecentCommandIds() {
        if isPaletteDemoMode {
            recentCommandIds = CommandPaletteDemoMruSession.recentIds
        } else {
            recentCommandIds = CommandPaletteMruStore().load(isDemoMode: false)
        }
    }

    func recordCommandExecution(_ item: PaletteItem) {
        store.recordCommandPaletteUse(commandId: item.id)
        guard item.group == .selection || item.group == .action || item.group == .recent else {
            return
        }
        let mruStore = CommandPaletteMruStore()
        let updated = mruStore.record(item.id, existing: recentCommandIds)
        recentCommandIds = updated
        if isPaletteDemoMode {
            CommandPaletteDemoMruSession.recentIds = updated
        } else {
            mruStore.save(updated, isDemoMode: false)
        }
    }

    func buildRecentCommandItems(
        from commandPool: [PaletteItem]
    ) -> [PaletteItem] {
        guard !recentCommandIds.isEmpty else { return [] }
        var byId: [String: PaletteItem] = [:]
        byId.reserveCapacity(commandPool.count)
        for item in commandPool {
            byId[item.id] = item
        }
        var recents: [PaletteItem] = []
        recents.reserveCapacity(min(CommandPaletteMruStore.defaultMaxCount, recentCommandIds.count))
        for id in recentCommandIds {
            guard let matched = byId[id] else { continue }
            recents.append(
                PaletteItem(
                    id: matched.id,
                    group: .recent,
                    title: matched.title,
                    subtitle: matched.subtitle,
                    searchKeywords: matched.searchKeywords,
                    icon: matched.icon,
                    iconTintColorName: matched.iconTintColorName,
                    trailingMeta: matched.trailingMeta,
                    isUnreadIndicator: matched.isUnreadIndicator,
                    shortcut: matched.shortcut,
                    action: matched.action
                )
            )
            if recents.count >= CommandPaletteMruStore.defaultMaxCount {
                break
            }
        }
        return recents
    }

    // MARK: - Dynamic Labels & Saved Smart Views

    func buildLabelAndSavedViewItems(localeCode: String) -> [PaletteItem] {
        var items: [PaletteItem] = []
        items.reserveCapacity(store.labels.count + store.savedSearches.count)

        for label in store.labels {
            let subtitle: String = if label.messageCount > 0 {
                CommandPaletteJumpL10n.format(
                    "palette.label.subtitle_count",
                    localeCode: localeCode,
                    Int64(label.messageCount)
                )
            } else {
                CommandPaletteJumpL10n.string("palette.label.subtitle", localeCode: localeCode)
            }
            items.append(
                PaletteItem(
                    id: "label-\(label.id)",
                    group: .labelOrView,
                    title: label.name,
                    subtitle: subtitle,
                    searchKeywords: "label tag \(label.name) \(label.color) 标签 分类",
                    icon: "tag.fill",
                    iconTintColorName: label.color,
                    shortcut: nil
                ) {
                    let target = SidebarSelection.label(label.id)
                    let wasSavedView = store.activeSavedSearchId != nil
                    store.activeSavedSearchId = nil
                    if wasSavedView && store.selection == target {
                        store.clearSearch(reload: true)
                    } else {
                        store.selectSidebar(target)
                    }
                }
            )
        }

        for saved in store.savedSearches {
            items.append(
                PaletteItem(
                    id: "saved-view-\(saved.id)",
                    group: .labelOrView,
                    title: saved.name,
                    subtitle: store.lf("palette.saved_view.subtitle", saved.query),
                    searchKeywords: "saved view search \(saved.name) \(saved.query) 视图 搜索 保存",
                    icon: saved.icon,
                    iconTintColorName: saved.color,
                    shortcut: nil
                ) {
                    store.applySavedSearch(saved)
                }
            )
        }

        return items
    }

    // MARK: - Live Message Jump (0ms Local + Debounced FTS5)

    func buildLiveMessageItems(term: String, localeCode: String) -> [PaletteItem] {
        let localMatches = CommandPaletteMessageMatcher.matchLocal(
            store.messages,
            term: term,
            limit: CommandPaletteMessageMatcher.defaultLimit
        )
        let merged = CommandPaletteMessageMatcher.merge(
            local: localMatches,
            remote: liveSearchResults,
            limit: CommandPaletteMessageMatcher.defaultLimit
        )

        return merged.map { msg in
            let title = msg.subject.isEmpty ? store.l("common.no_subject") : msg.subject
            let trimmedSnippet = msg.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
            let subtitle = trimmedSnippet.isEmpty
                ? msg.from.displayLabel
                : "\(msg.from.displayLabel) · \(trimmedSnippet)"
            let iconName = msg.isStarred
                ? "star.fill"
                : (msg.hasAttachments ? "paperclip" : "envelope")
            let tintName: String? = msg.isStarred ? "amber" : nil
            let timeText = relativeTimeString(for: msg.date, localeCode: localeCode)

            return PaletteItem(
                id: "msg-\(msg.id)",
                group: .message,
                title: title,
                subtitle: subtitle,
                searchKeywords: "\(title) \(msg.from.displayLabel) \(msg.from.address) \(trimmedSnippet)",
                icon: iconName,
                iconTintColorName: tintName,
                trailingMeta: timeText,
                isUnreadIndicator: !msg.isRead,
                shortcut: nil
            ) {
                Task { await store.openMessageById(msg.id) }
            }
        }
    }

    func scheduleLiveMessageSearch(for rawQuery: String) {
        liveSearchTask?.cancel()
        liveSearchTask = nil

        let parsed = CommandPaletteParsedQuery.parse(rawQuery)
        let supportsMessages = parsed.scope == .all || parsed.scope == .messages
        guard supportsMessages,
              parsed.term.count >= CommandPaletteMessageMatcher.minimumQueryLength else {
            liveSearchResults = []
            isSearchingMessages = false
            return
        }

        let searchTerm = parsed.term
        liveSearchResults = []
        isSearchingMessages = true

        liveSearchTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .milliseconds(160))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }

            do {
                let remote = try await store.client.searchMessages(
                    query: searchTerm,
                    accountId: nil,
                    remote: false,
                    limit: CommandPaletteMessageMatcher.defaultLimit
                )
                guard !Task.isCancelled else { return }
                let latest = CommandPaletteParsedQuery.parse(query)
                guard latest.term == searchTerm,
                      latest.scope == .all || latest.scope == .messages else {
                    return
                }
                liveSearchResults = remote
                isSearchingMessages = false
            } catch {
                guard !Task.isCancelled else { return }
                isSearchingMessages = false
            }
        }
    }

    func cancelLiveMessageSearch() {
        liveSearchTask?.cancel()
        liveSearchTask = nil
        isSearchingMessages = false
    }

    func emptyStateMessage(for parsed: CommandPaletteParsedQuery, localeCode: String) -> String {
        switch parsed.scope {
        case .commands:
            return CommandPaletteJumpL10n.string("palette.empty.commands", localeCode: localeCode)
        case .labelsAndViews:
            return CommandPaletteJumpL10n.string("palette.empty.labels_views", localeCode: localeCode)
        case .messages:
            if parsed.term.count < CommandPaletteMessageMatcher.minimumQueryLength {
                return CommandPaletteJumpL10n.string("palette.empty.messages_short", localeCode: localeCode)
            }
            return CommandPaletteJumpL10n.string("palette.empty.messages", localeCode: localeCode)
        case .aiTranslate:
            return CommandPaletteJumpL10n.string("palette.empty.ai_translate", localeCode: localeCode)
        case .all:
            return store.l("palette.empty")
        }
    }
}
