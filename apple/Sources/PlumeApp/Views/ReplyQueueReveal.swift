import Foundation
import PlumeAppCore
import PlumeTriageKit

struct ReplyQueueReveal {
    private var measuredRow: (id: String, frame: CGRect)?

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
            isLoading: Bool
        ) {
            self.scope = scope
            if let selectedMessageId, selectedMessageIds == [selectedMessageId] {
                selectedId = selectedMessageId
                containsSelection = displayedIds.contains(selectedMessageId)
            } else {
                selectedId = nil
                containsSelection = false
            }
            self.isLoading = isLoading
        }
    }

    private var revealedScope: Scope?
    private var revealedId: String?

    mutating func target(for snapshot: Snapshot) -> String? {
        if revealedScope != snapshot.scope {
            revealedScope = snapshot.scope
            revealedId = nil
        }
        guard snapshot.scope != nil, !snapshot.isLoading else { return nil }
        guard let id = snapshot.selectedId else {
            revealedId = nil
            return nil
        }
        guard snapshot.containsSelection, revealedId != id else { return nil }
        revealedId = id
        return id
    }
}
