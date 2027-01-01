import Foundation
import PlumeAppCore
import PlumeTriageKit

struct ReplyQueueReveal {
    struct CorrectionRequest {
        fileprivate let id: String
        fileprivate let revision: UInt64
    }

    private var measuredRow: (id: String, frame: CGRect, source: UUID?)?
    private var pendingCorrection: String?
    private var currentSnapshot: Snapshot?
    private(set) var revision: UInt64 = 0

    mutating func userDidScroll() {
        pendingCorrection = nil
        revision &+= 1
    }

    mutating func listDidDisappear() {
        measuredRow = nil
        revision &+= 1
    }

    func correctionRequest(for snapshot: Snapshot) -> CorrectionRequest? {
        guard currentSnapshot == snapshot, snapshot.containsSelection, !snapshot.isLoading,
              let id = pendingCorrection else { return nil }
        return CorrectionRequest(id: id, revision: revision)
    }

    mutating func correction(in viewport: CGRect, request: CorrectionRequest) -> String? {
        guard request.revision == revision else { return nil }
        return correction(in: viewport, selectedId: request.id)
    }

    /// 首次 scrollTo 可能早于 AppKit 安装分组行。只核对一次，不能在用户滚开后继续追踪。
    mutating func correction(in viewport: CGRect, selectedId: String) -> String? {
        guard pendingCorrection == selectedId, currentSnapshot?.isLoading == false,
              currentSnapshot?.containsSelection == true else { return nil }
        pendingCorrection = nil
        guard hasUsableDimensions(viewport) else { return nil }
        guard let row = measuredRow, row.id == selectedId else { return selectedId }
        guard hasUsableDimensions(row.frame), row.frame.height <= viewport.height else { return nil }
        return row.frame.minY < viewport.minY - 1 || row.frame.maxY > viewport.maxY + 1
            ? selectedId : nil
    }

    mutating func measure(_ id: String, frame: CGRect?, source: UUID? = nil) {
        if let frame {
            measuredRow = (id, frame, source)
        } else if measuredRow?.id == id, measuredRow?.source == source {
            measuredRow = nil
        }
    }

    // 缩窗时 AppKit 会先平移视口再改变高度，按前后可见边界判断，保留手动滚动位置。
    func resizeTarget(selectedId: String?, from old: CGRect, to new: CGRect) -> String? {
        guard hasUsableDimensions(old), hasUsableDimensions(new),
              let row = measuredRow, row.id == selectedId,
              hasUsableDimensions(row.frame), row.frame.height <= new.height,
              row.frame.minY >= old.minY, row.frame.maxY <= old.maxY,
              row.frame.maxY > new.maxY || row.frame.minY < new.minY else { return nil }
        return row.id
    }

    private func hasUsableDimensions(_ frame: CGRect) -> Bool {
        frame.width > 0 && frame.height > 0
            && frame.minY.isFinite && frame.maxY.isFinite && frame.width.isFinite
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

    private var revealedId: String?

    mutating func observe(_ snapshot: Snapshot) {
        guard currentSnapshot != snapshot else { return }
        // 刷新和筛选只使旧回调失效。换信、换列表或多选才丢弃上一次定位。
        if currentSnapshot?.scope != snapshot.scope || currentSnapshot?.selectedId != snapshot.selectedId {
            revealedId = nil
            pendingCorrection = nil
        }
        currentSnapshot = snapshot
        revision &+= 1
    }

    mutating func target(for snapshot: Snapshot) -> String? {
        observe(snapshot)
        guard snapshot.scope != nil, !snapshot.isLoading, snapshot.containsSelection,
              let id = snapshot.selectedId, revealedId != id else { return nil }
        revealedId = id
        if case .mailbox = snapshot.scope { pendingCorrection = id }
        return id
    }
}
