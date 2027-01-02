import PlumeAppCore
import PlumeModels
import SwiftUI

extension MessageDetailView {
    var visibleReaderTool: TopBarCapsule? {
        if expandedTopCapsule == .ai { return .ai }
        if store.showTranslationBar { return .translation }
        return store.showAiPanel && expandedTopCapsule == nil ? .ai : nil
    }

    func expandedReaderTool(_ tool: TopBarCapsule, detail: MessageDetail) -> ExpandedReaderToolView {
        ExpandedReaderToolView(
            tool: tool,
            detail: detail,
            store: store,
            expandedTopCapsule: $expandedTopCapsule,
            showDraftReplyPopover: $showDraftReplyPopover,
            draftReplyInstruction: $draftReplyInstruction
        )
    }
}

struct ExpandedReaderToolView: View {
    let tool: MessageDetailView.TopBarCapsule
    let detail: MessageDetail
    @Bindable var store: AppStore
    @Binding var expandedTopCapsule: MessageDetailView.TopBarCapsule?
    @Binding var showDraftReplyPopover: Bool
    @Binding var draftReplyInstruction: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch tool {
            case .ai:
                InlineAiCapsuleView(
                    store: store,
                    detail: detail,
                    expandedTopCapsule: $expandedTopCapsule,
                    showDraftReplyPopover: $showDraftReplyPopover,
                    draftReplyInstruction: $draftReplyInstruction
                )
            case .translation:
                InlineTranslationCapsuleView(
                    store: store,
                    detail: detail,
                    expandedTopCapsule: $expandedTopCapsule
                )
            }
        }
        .transition(PlumeMotion.scaleRevealTransition(anchor: .trailing, reduceMotion: reduceMotion))
    }
}

/// 仅调整三组工具的位置。窗口缩放时保持每组按钮及弹窗锚点的身份不变。
struct ReaderActionRows: Layout {
    private static let gap = PlumeMetrics.space1

    static func frames(for sizes: [CGSize], width: CGFloat) -> [CGRect] {
        guard sizes.count == 3 else { return [] }
        let (reply, triage, tools) = (sizes[0], sizes[1], sizes[2])
        let line = max(reply.height, triage.height, tools.height)
        var frames = sizes.map { CGRect(origin: .zero, size: $0) }
        frames[2].origin.x = max(0, width - tools.width)
        if reply.width + triage.width + tools.width + gap * 2 <= width {
            frames[1].origin.x = reply.width + gap
        } else {
            // 回复与阅读操作分列两端，整理操作独占下一行。
            frames[1].origin.y = line + gap
            if reply.width + gap + tools.width > width {
                frames[2].origin = CGPoint(x: 0, y: 2 * (line + gap))
            }
        }
        return frames
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let ideal = sizes.reduce(CGFloat.zero) { $0 + $1.width } + Self.gap * 2
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ideal
        let frames = Self.frames(for: sizes, width: width)
        return CGSize(width: width, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = Self.frames(for: subviews.map { $0.sizeThatFits(.unspecified) }, width: bounds.width)
        for (subview, frame) in zip(subviews, frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(frame.size)
            )
        }
    }
}
