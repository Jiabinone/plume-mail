import Foundation
import PlumeAppCore
import PlumeTriageKit

struct ReplyQueueReveal {
    private var measuredRow: (id: String, frame: CGRect)?
    private var pendingCorrection: String?

    mutating func userDidScroll() {
        pendingCorrection = nil
    }

    /// 首次 scrollTo 可能早于 AppKit 安装分组行。只核对一次，不能在用户滚开后继续追踪。
    mutating func correction(in viewport: CGRect, selectedId: String) -> String? {
        guard pendingCorrection == selectedId else { return nil }
        pendingCorrection = nil
        guard viewport.height > 0 else { return nil }
        guard let row = measuredRow, row.id == selectedId else { return selectedId }
        guard row.frame.height <= viewport.height else { return nil }
        return row.frame.minY < viewport.minY - 1 || row.frame.maxY > viewport.maxY + 1
            ? selectedId : nil
    }

    mutating func measure(_ id: String, frame: CGRect?) {
        if let frame {
            measuredRow = (id, frame)
        } else if measuredRow?.id == id {
            measuredRow = nil
        }
    }

    // 缩窗时 AppKit 会先平移视口再改变高度，按前后可见边界判断，保留手动滚动位置。
    func resizeTarget(selectedId: String?, from old: CGRect, to new: CGRect) -> String? {
        guard let row = measuredRow, row.id == selectedId,
              row.frame.height <= new.height,
              row.frame.minY >= old.minY, row.frame.maxY <= old.maxY,
              row.frame.maxY > new.maxY || row.frame.minY < new.minY else { return nil }
        return row.id
    }

    enum Scope: Equatable {
        case needsReply(NeedsReplySlaBucket, NeedsReplySlaSort)
        case urgency(SidebarSelection)
        case mailbox(SidebarSelection)

        static func ordinaryMailbox(_ selection: SidebarSelection) -> Self? {
            switch selection {
            case .smart(.unifiedInbox), .smart(.starred), .smart(.archive), .smart(.trash), .folder, .label:
                .mailbox(selection)
            default:
                nil
            }
        }
    }

    struct Snapshot: Equatable {
        let scope: Scope?
        let selectedId: String?
        let isLoading: Bool
        let containsSelection: Bool

        init(
            scope: Scope?,
            selectedMessageId: String?,
            selectedMessageIds: Set<String>,
            displayedIds: some Sequence<String>,
            isLoading: Bool,
            isRouting: Bool = false
        ) {
            self.scope = scope
            if let selectedMessageId, selectedMessageIds == [selectedMessageId] {
                selectedId = selectedMessageId
                containsSelection = displayedIds.contains(selectedMessageId)
            } else {
                selectedId = nil
                containsSelection = false
            }
            self.isLoading = isLoading || isRouting
        }
    }

    private var revealedScope: Scope?
    private var revealedId: String?

    mutating func target(for snapshot: Snapshot) -> String? {
        if revealedScope != snapshot.scope {
            revealedScope = snapshot.scope
            revealedId = nil
            pendingCorrection = nil
        }
        guard snapshot.scope != nil, !snapshot.isLoading else { return nil }
        guard let id = snapshot.selectedId else {
            revealedId = nil
            pendingCorrection = nil
            return nil
        }
        guard snapshot.containsSelection, revealedId != id else { return nil }
        revealedId = id
        if case .mailbox = snapshot.scope { pendingCorrection = id }
        return id
    }
}
