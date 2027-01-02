import Foundation
import Observation
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

@MainActor
@Observable
package final class SubscriptionFeedController {
    package init() {}
    private static let storeRegistry = NSMapTable<AppStore, SubscriptionFeedController>.weakToStrongObjects()

    package static func shared(for store: AppStore) -> SubscriptionFeedController {
        if let existing = storeRegistry.object(forKey: store) {
            return existing
        }
        let created = SubscriptionFeedController()
        storeRegistry.setObject(created, forKey: store)
        return created
    }

    package var mode: SubscriptionHubMode = .manage
    package var items: [SubscriptionFeedItem] = []
    package var progress: SubscriptionFeedProgress = SubscriptionFeedProgress(totalCount: 0, readCount: 0)
    package var senderOptions: [SubscriptionFeedSenderOption] = []
    package var isLoading: Bool = false
    package var isMarkingAllRead: Bool = false
    package var unreadOnly: Bool = false
    package var selectedSenderFilter: String? = nil
    package var sort: SubscriptionFeedSort = .newest
    package var expandedItemIds: Set<String> = []
    package var expandedBodyById: [String: String] = [:]
    package var expandedHtmlById: [String: String] = [:]
    package var bodyModeById: [String: SubscriptionFeedBodyMode] = [:]
    package var loadingBodyIds: Set<String> = []
    package var aiShowBriefIds: Set<String> = []
    package var aiShowBilingualIds: Set<String> = []
    package var aiTargetLanguageById: [String: TranslationTargetLanguage] = [:]
    package var aiDisplayModeById: [String: NewsletterBilingualDisplayMode] = [:]
    package var aiBriefByKey: [String: NewsletterAiBrief] = [:]
    package var aiBilingualByKey: [String: NewsletterBilingualIssue] = [:]

    package func bodyMode(for id: String) -> SubscriptionFeedBodyMode {
        bodyModeById[id] ?? .cleanText
    }

    package func setBodyMode(_ mode: SubscriptionFeedBodyMode, for id: String) {
        bodyModeById[id] = mode
    }

    package func aiCacheKey(itemId: String, targetLanguage: TranslationTargetLanguage) -> String {
        "\(itemId)|\(targetLanguage.rawValue)"
    }

    package func aiBrief(for itemId: String, targetLanguage: TranslationTargetLanguage) -> NewsletterAiBrief? {
        aiBriefByKey[aiCacheKey(itemId: itemId, targetLanguage: targetLanguage)]
    }

    package func setAiBrief(_ brief: NewsletterAiBrief?, for itemId: String, targetLanguage: TranslationTargetLanguage) {
        let key = aiCacheKey(itemId: itemId, targetLanguage: targetLanguage)
        if let brief {
            aiBriefByKey[key] = brief
        } else {
            aiBriefByKey.removeValue(forKey: key)
        }
    }

    package func aiBilingual(for itemId: String, targetLanguage: TranslationTargetLanguage) -> NewsletterBilingualIssue? {
        aiBilingualByKey[aiCacheKey(itemId: itemId, targetLanguage: targetLanguage)]
    }

    package func setAiBilingual(_ issue: NewsletterBilingualIssue?, for itemId: String, targetLanguage: TranslationTargetLanguage) {
        let key = aiCacheKey(itemId: itemId, targetLanguage: targetLanguage)
        if let issue {
            aiBilingualByKey[key] = issue
        } else {
            aiBilingualByKey.removeValue(forKey: key)
        }
    }

    package func aiTargetLanguage(for itemId: String, defaultLanguage: TranslationTargetLanguage) -> TranslationTargetLanguage {
        aiTargetLanguageById[itemId] ?? defaultLanguage
    }

    package func aiDisplayMode(for itemId: String) -> NewsletterBilingualDisplayMode {
        aiDisplayModeById[itemId] ?? .bilingual
    }

    private var rawMessages: [MessageSummary] = []
    private var loadGeneration: Int = 0

    package func setMode(_ newMode: SubscriptionHubMode, store: AppStore) {
        guard mode != newMode else { return }
        mode = newMode
        if newMode == .feed {
            Task { await loadFeed(store: store) }
        }
    }

    package func setUnreadOnly(_ value: Bool, subscriptions: [SubscriptionSenderSummary]) {
        unreadOnly = value
        recompute(subscriptions: subscriptions)
    }

    package func setSenderFilter(_ senderAddr: String?, subscriptions: [SubscriptionSenderSummary]) {
        let normalized = senderAddr.map(SubscriptionFeedEngine.normalizeAddress)
        selectedSenderFilter = (normalized?.isEmpty == false) ? normalized : nil
        recompute(subscriptions: subscriptions)
    }

    package func setSort(_ newSort: SubscriptionFeedSort, subscriptions: [SubscriptionSenderSummary]) {
        sort = newSort
        recompute(subscriptions: subscriptions)
    }

    package func syncSubscriptions(_ subscriptions: [SubscriptionSenderSummary]) {
        if let activeFilter = selectedSenderFilter,
           let matched = subscriptions.first(where: {
               SubscriptionFeedEngine.normalizeAddress($0.senderAddr) == activeFilter
           }),
           matched.isUnsubscribed {
            selectedSenderFilter = nil
        }
        recompute(subscriptions: subscriptions)
    }

    package func loadFeed(store: AppStore) async {
        loadGeneration &+= 1
        let gen = loadGeneration
        isLoading = true
        defer {
            if gen == loadGeneration {
                isLoading = false
            }
        }

        if store.subscriptions.isEmpty {
            await store.loadSubscriptions()
            guard gen == loadGeneration else { return }
        }

        let fetchedNewsletters: [MessageSummary]
        do {
            fetchedNewsletters = try await store.client.searchMessages(
                query: "category:newsletters",
                limit: 60
            )
        } catch {
            fetchedNewsletters = []
        }

        guard gen == loadGeneration else { return }

        var combined = fetchedNewsletters
        var seenIds = Set(combined.map(\.id))

        for sub in store.subscriptions where !sub.isUnsubscribed && !sub.latestMessageId.isEmpty {
            guard seenIds.insert(sub.latestMessageId).inserted else { continue }
            combined.append(
                MessageSummary(
                    id: sub.latestMessageId,
                    accountId: sub.accountId,
                    folderPath: "INBOX",
                    uid: 0,
                    threadId: "sub-\(sub.latestMessageId)",
                    subject: sub.latestSubject,
                    from: EmailAddress(name: sub.senderName, address: sub.senderAddr),
                    to: [],
                    dateTs: sub.latestDateTs,
                    snippet: sub.latestSubject,
                    isRead: sub.unreadCount == 0,
                    isStarred: false,
                    isDraft: false,
                    hasAttachments: false,
                    needsReply: false,
                    category: sub.category,
                    unsubscribeUrl: sub.unsubscribeUrl,
                    unsubscribeMailto: sub.unsubscribeMailto,
                    unsubscribeOneClick: sub.unsubscribeOneClick
                )
            )
        }

        rawMessages = combined
        recompute(subscriptions: store.subscriptions)
    }

    package func toggleExpand(item: SubscriptionFeedItem, store: AppStore) async {
        if expandedItemIds.contains(item.id) {
            expandedItemIds.remove(item.id)
            return
        }

        expandedItemIds.insert(item.id)
        guard expandedBodyById[item.id] == nil, !loadingBodyIds.contains(item.id) else {
            return
        }

        loadingBodyIds.insert(item.id)
        defer { loadingBodyIds.remove(item.id) }

        do {
            let detail = try await store.client.readMessage(id: item.id, allowRemote: false)
            if let richHtml = SubscriptionFeedEngine.resolvedRichHtml(
                sanitizedHtml: detail.sanitizedHtml,
                rawHtml: detail.htmlBody
            ) {
                expandedHtmlById[item.id] = richHtml
            } else {
                expandedHtmlById.removeValue(forKey: item.id)
            }
            let rawPlain = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleaned: String
            if !rawPlain.isEmpty {
                cleaned = SubscriptionFeedEngine.cleanBodyText(rawPlain)
            } else if let html = detail.sanitizedHtml ?? detail.htmlBody,
                      !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                cleaned = SubscriptionFeedEngine.plainTextFromHtml(html)
            } else {
                cleaned = item.excerpt
            }
            expandedBodyById[item.id] = cleaned.isEmpty ? item.excerpt : cleaned
            recompute(subscriptions: store.subscriptions)
        } catch {
            expandedBodyById[item.id] = item.excerpt
        }
    }

    package func markRead(item: SubscriptionFeedItem, isRead: Bool, store: AppStore) async {
        guard item.isRead != isRead else { return }
        let previousMessages = rawMessages
        updateLocalFlag(ids: [item.id], isRead: isRead)
        recompute(subscriptions: store.subscriptions)

        let ok = await store.setMessagesRead([item.sourceSummary], isRead: isRead)
        if ok {
            let key = isRead ? "subs_feed.toast.marked_read" : "subs_feed.toast.marked_unread"
            store.showActionToast(SubscriptionFeedL10n.string(key, localeCode: store.effectiveLocaleCode))
            Task { await store.loadSubscriptions() }
        } else {
            rawMessages = previousMessages
            recompute(subscriptions: store.subscriptions)
        }
    }

    package func markAllVisibleRead(store: AppStore) async {
        let unreadTargets = items.filter { !$0.isRead }
        guard !unreadTargets.isEmpty, !isMarkingAllRead else { return }

        isMarkingAllRead = true
        defer { isMarkingAllRead = false }

        let previousMessages = rawMessages
        let targetIds = Set(unreadTargets.map(\.id))
        updateLocalFlag(ids: targetIds, isRead: true)
        recompute(subscriptions: store.subscriptions)

        let ok = await store.setMessagesRead(unreadTargets.map(\.sourceSummary), isRead: true)
        if ok {
            store.showActionToast(
                SubscriptionFeedL10n.formatted(
                    "subs_feed.toast.marked_all_read",
                    localeCode: store.effectiveLocaleCode,
                    Int64(unreadTargets.count)
                )
            )
            Task { await store.loadSubscriptions() }
        } else {
            rawMessages = previousMessages
            recompute(subscriptions: store.subscriptions)
        }
    }

    package func toggleStar(item: SubscriptionFeedItem, store: AppStore) async {
        let previousMessages = rawMessages
        let nextStarred = !item.isStarred
        updateLocalFlag(ids: [item.id], isStarred: nextStarred)
        recompute(subscriptions: store.subscriptions)

        let ok = await store.toggleStar(item.sourceSummary)
        if !ok {
            rawMessages = previousMessages
            recompute(subscriptions: store.subscriptions)
        }
    }

    package func openInReader(item: SubscriptionFeedItem, store: AppStore) async {
        await store.openMessageById(item.id)
    }

    package func unsubscribe(item: SubscriptionFeedItem, store: AppStore) async {
        await store.unsubscribeSender(
            senderAddr: item.senderAddr,
            messageId: item.id,
            archiveExisting: false
        )
        recompute(subscriptions: store.subscriptions)
    }

    private func updateLocalFlag(ids: Set<String>, isRead: Bool? = nil, isStarred: Bool? = nil) {
        for idx in rawMessages.indices where ids.contains(rawMessages[idx].id) {
            if let isRead {
                rawMessages[idx].isRead = isRead
            }
            if let isStarred {
                rawMessages[idx].isStarred = isStarred
            }
        }
    }

    private func recompute(subscriptions: [SubscriptionSenderSummary]) {
        let allActiveItems = SubscriptionFeedEngine.buildFeed(
            messages: rawMessages,
            subscriptions: subscriptions,
            unreadOnly: false,
            senderFilter: nil,
            sort: sort,
            bodyTextById: expandedBodyById
        )
        senderOptions = SubscriptionFeedEngine.senderOptions(from: allActiveItems)

        let scopeItems = SubscriptionFeedEngine.buildFeed(
            messages: rawMessages,
            subscriptions: subscriptions,
            unreadOnly: false,
            senderFilter: selectedSenderFilter,
            sort: sort,
            bodyTextById: expandedBodyById
        )
        progress = SubscriptionFeedEngine.progress(for: scopeItems)

        items = SubscriptionFeedEngine.buildFeed(
            messages: rawMessages,
            subscriptions: subscriptions,
            unreadOnly: unreadOnly,
            senderFilter: selectedSenderFilter,
            sort: sort,
            bodyTextById: expandedBodyById
        )
    }
}
