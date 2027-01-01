import AppKit
import Foundation
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

package extension AppStore {
    func makeUndoSnapshot(for msg: MessageSummary) -> TriageUndoItemSnapshot {
        TriageUndoItemSnapshot(
            messageId: msg.id,
            accountId: msg.accountId,
            previousFolder: msg.folderPath,
            wasRead: msg.isRead,
            wasStarred: msg.isStarred,
            wasMuted: msg.isMuted,
            threadId: msg.threadId,
            wasNeedsReply: msg.needsReply
        )
    }

    func recordTriageUndo(kind: TriageUndoActionKind, snapshots: [TriageUndoItemSnapshot]) {
        guard !snapshots.isEmpty else { return }
        let entry = TriageUndoEntry(kind: kind, items: snapshots)
        triageUndoStack.push(entry)
        if kind.countsTowardDailyTriage {
            todayTriagedCount = inboxZeroProgressStore.recordTriaged(count: snapshots.count)
        }
        triageUndoDismissTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            activeTriageUndoEntry = entry
        }
        let entryId = entry.id
        triageUndoDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, let self else { return }
            defer { self.triageUndoDismissTask = nil }
            if self.activeTriageUndoEntry?.id == entryId {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: self.shouldReduceMotion) {
                    self.activeTriageUndoEntry = nil
                }
            }
        }
    }

    func dismissTriageUndoToast() {
        triageUndoDismissTask?.cancel()
        triageUndoDismissTask = nil
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            activeTriageUndoEntry = nil
        }
    }

    func recordCommandPaletteUse(commandId: String) {
        commandPaletteRecentsStore.recordUse(commandId: commandId)
    }

    func performTriageUndo() async {
        guard !isPerformingTriageUndo else { return }
        guard let entry = triageUndoStack.pop() else {
            showActionToast(TriageFlowL10n.string("undo.toast.nothing", localeCode: effectiveLocaleCode))
            return
        }

        triageUndoDismissTask?.cancel()
        triageUndoDismissTask = nil
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            if activeTriageUndoEntry?.id == entry.id {
                activeTriageUndoEntry = nil
            }
        }

        isPerformingTriageUndo = true
        defer { isPerformingTriageUndo = false }

        var errors: [String] = []
        var succeededCount = 0

        switch entry.kind {
        case .archive, .delete, .move:
            var folderOrder: [String] = []
            var byFolder: [String: [String]] = [:]
            for item in entry.items {
                if byFolder[item.previousFolder] == nil {
                    folderOrder.append(item.previousFolder)
                    byFolder[item.previousFolder] = []
                }
                byFolder[item.previousFolder, default: []].append(item.messageId)
            }
            var movedBackIds: Set<String> = []
            for folder in folderOrder {
                let ids = byFolder[folder] ?? []
                guard !ids.isEmpty else { continue }
                do {
                    _ = try await client.batchMoveMessages(messageIds: ids, toFolder: folder)
                    succeededCount += ids.count
                    movedBackIds.formUnion(ids)
                } catch {
                    errors.append(error.localizedDescription)
                }
            }
            let restoreNeedsReplyIds = entry.needsReplyRestorationIds(forRestoredMessageIds: movedBackIds)
            if !restoreNeedsReplyIds.isEmpty {
                do {
                    _ = try await client.batchSetFlags(messageIds: restoreNeedsReplyIds, needsReply: true)
                } catch {
                    errors.append(error.localizedDescription)
                }
            }

        case .setRead:
            let readIds = entry.items.filter(\.wasRead).map(\.messageId)
            let unreadIds = entry.items.filter { !$0.wasRead }.map(\.messageId)
            if !readIds.isEmpty {
                do {
                    _ = try await client.batchSetFlags(messageIds: readIds, read: true)
                    succeededCount += readIds.count
                } catch {
                    errors.append(error.localizedDescription)
                }
            }
            if !unreadIds.isEmpty {
                do {
                    _ = try await client.batchSetFlags(messageIds: unreadIds, read: false)
                    succeededCount += unreadIds.count
                } catch {
                    errors.append(error.localizedDescription)
                }
            }

        case .setStarred:
            let starredIds = entry.items.filter(\.wasStarred).map(\.messageId)
            let unstarredIds = entry.items.filter { !$0.wasStarred }.map(\.messageId)
            if !starredIds.isEmpty {
                do {
                    _ = try await client.batchSetFlags(messageIds: starredIds, starred: true)
                    succeededCount += starredIds.count
                } catch {
                    errors.append(error.localizedDescription)
                }
            }
            if !unstarredIds.isEmpty {
                do {
                    _ = try await client.batchSetFlags(messageIds: unstarredIds, starred: false)
                    succeededCount += unstarredIds.count
                } catch {
                    errors.append(error.localizedDescription)
                }
            }

        case .setMuted(let newMuted):
            var seenThreads: Set<String> = []
            var restoredThreads: Set<String> = []
            for item in entry.items {
                let tid = item.threadId.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !tid.isEmpty, seenThreads.insert(tid).inserted else { continue }
                do {
                    _ = try await client.setThreadMuted(threadId: tid, muted: item.wasMuted)
                    succeededCount += entry.itemCount(forThreadId: tid)
                    restoredThreads.insert(tid)
                } catch {
                    errors.append(error.localizedDescription)
                }
            }
            if newMuted {
                let restoreUnreadIds = entry.unreadRestorationIds(forRestoredThreadIds: restoredThreads)
                if !restoreUnreadIds.isEmpty {
                    do {
                        _ = try await client.batchSetFlags(messageIds: restoreUnreadIds, read: false)
                    } catch {
                        errors.append(error.localizedDescription)
                    }
                }
                let restoreNeedsReplyIds = entry.needsReplyRestorationIds(forRestoredThreadIds: restoredThreads)
                if !restoreNeedsReplyIds.isEmpty {
                    do {
                        _ = try await client.batchSetFlags(messageIds: restoreNeedsReplyIds, needsReply: true)
                    } catch {
                        errors.append(error.localizedDescription)
                    }
                }
            }
        }

        if succeededCount > 0 && entry.kind.countsTowardDailyTriage {
            let revertCount = min(entry.items.count, succeededCount)
            todayTriagedCount = inboxZeroProgressStore.revertTriaged(count: revertCount)
        }

        if succeededCount == 0 && !errors.isEmpty {
            triageUndoStack.push(entry)
            showError(errors.joined(separator: "; "))
            return
        }

        await refreshCounts()
        let preserveId: String? = switch entry.kind {
        case .archive, .delete, .move:
            entry.items.first?.messageId
        case .setRead, .setStarred, .setMuted:
            selectedMessageId ?? entry.items.first?.messageId
        }
        await loadMessages(preservingMessageId: preserveId)

        if errors.isEmpty {
            let n = Int64(entry.items.count)
            showActionToast(
                n == 1
                    ? TriageFlowL10n.string("undo.toast.restored_one", localeCode: effectiveLocaleCode)
                    : TriageFlowL10n.format("undo.toast.restored_many", localeCode: effectiveLocaleCode, n)
            )
        } else {
            showError(
                TriageFlowL10n.format(
                    "undo.toast.partial_failed",
                    localeCode: effectiveLocaleCode,
                    errors.joined(separator: "; ")
                )
            )
        }
    }

    @discardableResult
    func toggleStar(_ msg: MessageSummary) async -> Bool {
        let newStarred = !msg.isStarred
        let snapshot = makeUndoSnapshot(for: msg)
        let viewingStarred: Bool = {
            switch selection {
            case .smart(.starred):
                return true
            case .folder(let aid, let path, _):
                return folders.first(where: { $0.accountId == aid && $0.path == path })?.specialUse == .flagged
            default:
                return false
            }
        }()

        let removedIndex = messages.firstIndex(where: { $0.id == msg.id })
        let wasSelected = selectedMessageId == msg.id || selectedMessageIds.contains(msg.id)

        if viewingStarred && !newStarred {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
                messages.removeAll { $0.id == msg.id }
            }
            if wasSelected {
                if messages.isEmpty {
                    selectSingleMessage(nil)
                    selectedDetail = nil
                    threadMessages = []
                } else {
                    let nextIdx = min(removedIndex ?? 0, messages.count - 1)
                    let nextId = messages[nextIdx].id
                    selectSingleMessage(nextId)
                    Task { await loadMessageDetail(id: nextId, allowRemote: false) }
                }
            }
        } else {
            var optimistic = msg
            optimistic.isStarred = newStarred
            replaceMessage(optimistic)
        }

        do {
            let updated = try await client.setFlags(messageId: msg.id, starred: newStarred)
            if !viewingStarred || updated.isStarred {
                replaceMessage(updated)
            }
            recordTriageUndo(kind: .setStarred(newStarred), snapshots: [snapshot])
            await refreshCounts()
            return true
        } catch {
            if viewingStarred && !newStarred {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
                    if !messages.contains(where: { $0.id == msg.id }) {
                        let insertAt = min(removedIndex ?? 0, messages.count)
                        messages.insert(msg, at: insertAt)
                    }
                }
                if wasSelected {
                    selectSingleMessage(msg.id)
                    Task { await loadMessageDetail(id: msg.id, allowRemote: false) }
                }
            } else {
                replaceMessage(msg)
            }
            showError(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func toggleRead(_ msg: MessageSummary) async -> Bool {
        await setMessagesRead([msg], isRead: !msg.isRead)
    }

    func toggleNeedsReply(_ msg: MessageSummary) async {
        await setMessagesNeedsReply([msg], needsReply: !msg.needsReply)
    }

    func setMessagesNeedsReply(_ targets: [MessageSummary], needsReply: Bool) async {
        guard !targets.isEmpty else { return }
        let snapshots = targets
        let targetIds = Set(targets.map(\.id))
        let viewingNeedsReply: Bool = {
            if case .smart(.needsReply) = selection { return true }
            return false
        }()

        if viewingNeedsReply && !needsReply {
            messages.removeAll { targetIds.contains($0.id) }
            selectedMessageIds.subtract(targetIds)
            if let sel = selectedMessageId, targetIds.contains(sel) {
                let nextId = messages.first?.id
                selectSingleMessage(nextId)
                if let nextId {
                    await loadMessageDetail(id: nextId, allowRemote: false)
                } else {
                    selectedDetail = nil
                }
            }
        } else {
            for target in targets {
                var updated = target
                updated.needsReply = needsReply
                replaceMessage(updated)
            }
        }

        do {
            if snapshots.count == 1, let only = snapshots.first {
                _ = try await client.setFlags(messageId: only.id, needsReply: needsReply)
            } else {
                _ = try await client.batchSetFlags(messageIds: snapshots.map(\.id), needsReply: needsReply)
            }
        } catch {
            if viewingNeedsReply && !needsReply {
                await loadMessages(preservingMessageId: selectedMessageId)
            } else {
                for orig in snapshots {
                    replaceMessage(orig)
                }
            }
            showError(error.localizedDescription)
        }
        await refreshCounts()
    }

    @discardableResult
    func setMessagesRead(_ targets: [MessageSummary], isRead: Bool) async -> Bool {
        guard !targets.isEmpty else { return false }
        let snapshots = targets
        let undoSnapshots = targets.map(makeUndoSnapshot(for:))
        let targetIds = Set(targets.map(\.id))
        if let pendingId = pendingMarkReadMessageId, targetIds.contains(pendingId) {
            pendingMarkReadTask?.cancel()
            pendingMarkReadTask = nil
            pendingMarkReadMessageId = nil
        }
        for target in targets {
            var updated = target
            updated.isRead = isRead
            replaceMessage(updated)
        }
        if isRead {
            recentUnreadMessages.removeAll { targetIds.contains($0.id) }
        }

        let succeeded: Bool
        do {
            _ = try await client.batchSetFlags(messageIds: snapshots.map(\.id), read: isRead)
            recordTriageUndo(kind: .setRead(isRead), snapshots: undoSnapshots)
            succeeded = true
        } catch {
            for orig in snapshots {
                replaceMessage(orig)
            }
            showError(error.localizedDescription)
            succeeded = false
        }
        await refreshCounts()
        return succeeded
    }

    func toggleStar(_ targets: [MessageSummary]) async {
        guard !targets.isEmpty else { return }
        if targets.count == 1, let only = targets.first {
            await toggleStar(only)
            return
        }
        let targetStar = targets.contains { !$0.isStarred }
        let snapshots = targets
        let undoSnapshots = targets.map(makeUndoSnapshot(for:))
        for target in targets {
            var updated = target
            updated.isStarred = targetStar
            replaceMessage(updated)
        }
        do {
            _ = try await client.batchSetFlags(messageIds: snapshots.map(\.id), starred: targetStar)
            recordTriageUndo(kind: .setStarred(targetStar), snapshots: undoSnapshots)
        } catch {
            for orig in snapshots {
                replaceMessage(orig)
            }
            showError(error.localizedDescription)
        }
        await refreshCounts()
    }

    func togglePin(_ msg: MessageSummary) async {
        let targetPin = !msg.isPinned
        var optimistic = msg
        optimistic.isPinned = targetPin
        replaceMessage(optimistic)
        showActionToast(l(targetPin ? "toast.pinned" : "toast.unpinned"))
        do {
            let updated = try await client.setFlags(messageId: msg.id, pinned: targetPin)
            replaceMessage(updated)
        } catch {
            replaceMessage(msg)
            showError(error.localizedDescription)
        }
    }

    func togglePin(_ targets: [MessageSummary]) async {
        guard !targets.isEmpty else { return }
        if targets.count == 1, let only = targets.first {
            await togglePin(only)
            return
        }
        let targetPin = targets.contains { !$0.isPinned }
        let snapshots = targets
        for target in targets {
            var updated = target
            updated.isPinned = targetPin
            replaceMessage(updated)
        }
        showActionToast(l(targetPin ? "toast.pinned" : "toast.unpinned"))
        do {
            _ = try await client.batchSetFlags(messageIds: snapshots.map(\.id), pinned: targetPin)
        } catch {
            for orig in snapshots {
                replaceMessage(orig)
            }
            showError(error.localizedDescription)
        }
    }

    func toggleThreadMute(for summary: MessageSummary) async {
        await setThreadMuted(threadId: summary.threadId, muted: !summary.isMuted)
    }

    func setThreadMuted(threadId: String, muted: Bool) async {
        let trimmed = threadId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let previousAffected = messages.filter { $0.threadId == trimmed }
        let previousThreadAffected = threadMessages.filter { $0.threadId == trimmed }
        let previousSelectedSummary = selectedDetail?.summary.threadId == trimmed ? selectedDetail?.summary : nil
        let undoSourceMessages: [MessageSummary] = {
            if !previousAffected.isEmpty { return previousAffected }
            if let sel = previousSelectedSummary { return [sel] }
            if let firstThread = previousThreadAffected.first { return [firstThread] }
            return []
        }()
        let undoSnapshots = undoSourceMessages.map(makeUndoSnapshot(for:))

        func applyMutedState(to msg: inout MessageSummary) {
            guard msg.threadId == trimmed else { return }
            msg.isMuted = muted
            if muted {
                msg.isRead = true
                msg.needsReply = false
            }
        }

        for idx in messages.indices {
            applyMutedState(to: &messages[idx])
        }
        for idx in threadMessages.indices {
            applyMutedState(to: &threadMessages[idx])
        }
        if var summary = selectedDetail?.summary, summary.threadId == trimmed {
            applyMutedState(to: &summary)
            selectedDetail?.summary = summary
        }

        do {
            _ = try await client.setThreadMuted(threadId: trimmed, muted: muted)
            if undoSnapshots.isEmpty {
                showActionToast(l(muted ? "toast.thread_muted" : "toast.thread_unmuted"))
            } else {
                recordTriageUndo(kind: .setMuted(muted), snapshots: undoSnapshots)
            }
            let parsedSearch = SearchQueryParser.parse(searchText)
            let shouldPruneList =
                (muted && isUnreadFilterActive)
                || (!muted && parsedSearch.isMuted == true)
                || (muted && selection == .smart(.needsReply))
            if shouldPruneList {
                let removedSelected = selectedMessageId.map { id in
                    messages.contains { $0.id == id && $0.threadId == trimmed }
                } ?? false
                messages.removeAll { $0.threadId == trimmed }
                selectedMessageIds = selectedMessageIds.filter { id in
                    messages.contains { $0.id == id }
                }
                if removedSelected {
                    let nextId = messages.first?.id
                    suppressNextMultiSelectLoadForId = nextId
                    selectSingleMessage(nextId)
                    if let nextId {
                        await loadMessageDetail(id: nextId, allowRemote: false)
                    } else {
                        selectedDetail = nil
                    }
                }
            }
            await refreshCounts()
        } catch {
            for prev in previousAffected {
                replaceMessage(prev)
            }
            for prev in previousThreadAffected {
                if let tIdx = threadMessages.firstIndex(where: { $0.id == prev.id }) {
                    threadMessages[tIdx] = prev
                }
            }
            if let prev = previousSelectedSummary, selectedDetail?.summary.id == prev.id {
                selectedDetail?.summary = prev
            }
            showError(error.localizedDescription)
        }
    }

    func isMessageInTrash(_ msg: MessageSummary) -> Bool {
        if let folder = folders.first(where: { $0.accountId == msg.accountId && $0.path == msg.folderPath }) {
            if folder.specialUse == .trash { return true }
        }
        let lower = msg.folderPath.lowercased()
        return lower.contains("trash") || lower.contains("deleted") || lower.contains("bin")
    }

    func isMessageInArchive(_ msg: MessageSummary) -> Bool {
        if let folder = folders.first(where: { $0.accountId == msg.accountId && $0.path == msg.folderPath }) {
            if folder.specialUse == .archive || folder.specialUse == .all { return true }
        }
        let lower = msg.folderPath.lowercased()
        return lower.contains("archive") || lower.contains("all mail")
    }

    func showActionToast(_ label: String) {
        presentToast(label: label, value: "")
    }

    func optimisticallyRemove(ids: Set<String>) -> [(index: Int, message: MessageSummary)] {
        guard !ids.isEmpty else { return [] }
        var removed: [(index: Int, message: MessageSummary)] = []
        for (idx, msg) in messages.enumerated() where ids.contains(msg.id) {
            removed.append((idx, msg))
        }
        guard !removed.isEmpty else { return [] }

        let firstRemovedIdx = removed[0].index
        let affectedSelection = (selectedMessageId.map { ids.contains($0) } ?? false)
            || !selectedMessageIds.isDisjoint(with: ids)

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            messages.removeAll { ids.contains($0.id) }
            recentUnreadMessages.removeAll { ids.contains($0.id) }
            // Optimistically decrement sidebar folder & account counts so badges react in 0ms.
            for entry in removed {
                let m = entry.message
                if let idx = folders.firstIndex(where: { $0.accountId == m.accountId && $0.path == m.folderPath }) {
                    if folders[idx].totalCount > 0 {
                        folders[idx].totalCount -= 1
                    }
                    if !m.isRead && folders[idx].unreadCount > 0 {
                        folders[idx].unreadCount -= 1
                    }
                }
                if !m.isRead {
                    if let aIdx = accounts.firstIndex(where: { $0.id == m.accountId }), accounts[aIdx].unreadCount > 0 {
                        accounts[aIdx].unreadCount -= 1
                    }
                    if totalUnread > 0 {
                        totalUnread -= 1
                    }
                }
            }
            updateDockBadge(totalUnread)
        }

        if affectedSelection {
            if messages.isEmpty {
                selectSingleMessage(nil)
                selectedDetail = nil
                threadMessages = []
            } else {
                let nextIdx = min(firstRemovedIdx, messages.count - 1)
                let nextId = messages[nextIdx].id
                selectSingleMessage(nextId)
                Task { await loadMessageDetail(id: nextId, allowRemote: false) }
            }
        }
        return removed
    }

    func rollbackRemoved(_ removed: [(index: Int, message: MessageSummary)]) {
        guard !removed.isEmpty else { return }
        let sorted = removed.sorted(by: { $0.index < $1.index })
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            for entry in sorted {
                if !messages.contains(where: { $0.id == entry.message.id }) {
                    let insertAt = min(entry.index, messages.count)
                    messages.insert(entry.message, at: insertAt)
                }
            }
        }
        if selectedMessageId == nil, let first = sorted.first?.message.id {
            selectSingleMessage(first)
            Task { await loadMessageDetail(id: first, allowRemote: false) }
        }
        Task { await refreshCounts() }
    }
}
