import PlumeAppCore
import SwiftUI

struct SidebarSelectionReveal {
    static let bottomFadeHeight: CGFloat = 12

    struct Row: Equatable, Sendable {
        let selection: SidebarSelection
        let verticalBounds: ClosedRange<CGFloat>
    }

    struct Viewport: Equatable {
        let offset: CGFloat
        let height: CGFloat
    }

    struct Layout: Equatable {
        let selection: SidebarSelection?
        let filterQuery: String
        let selectedRow: Row?
        let viewport: Viewport
    }

    private var previousLayout: Layout?
    private var followsSelection = true
    private var hasMeasuredSelection = false

    mutating func userDidScroll() {
        followsSelection = false
    }

    mutating func update(_ layout: Layout) -> CGFloat? {
        let previous = previousLayout
        previousLayout = layout
        if previous?.selection != layout.selection {
            followsSelection = true
            hasMeasuredSelection = false
        } else if hasMeasuredSelection && previous?.filterQuery != layout.filterQuery {
            followsSelection = false
        }

        guard followsSelection, let selection = layout.selection else { return nil }
        guard let row = layout.selectedRow, row.selection == selection else {
            // 已定位的行消失时保留手动折叠或筛选结果。尚未加载的目标可以等待布局。
            if hasMeasuredSelection { followsSelection = false }
            return nil
        }

        let rowBounds = row.verticalBounds
        let usableHeight = layout.viewport.height - Self.bottomFadeHeight
        guard usableHeight >= rowBounds.upperBound - rowBounds.lowerBound else { return nil }

        // 滚动偏移本身不会触发定位。只有目标、行布局或可见高度改变时重新计算。
        let heightChanged = previous?.viewport.height != layout.viewport.height
        guard !hasMeasuredSelection || row != previous?.selectedRow || heightChanged else { return nil }
        hasMeasuredSelection = true

        if rowBounds.lowerBound < layout.viewport.offset {
            return max(0, rowBounds.lowerBound)
        }
        if rowBounds.upperBound > layout.viewport.offset + usableHeight {
            return max(0, rowBounds.upperBound - usableHeight)
        }
        return nil
    }
}

private enum SidebarScrollCoordinateSpace {
    static let content = "sidebarScrollContent"
}

private struct SidebarSelectedRowPreference: PreferenceKey {
    static let defaultValue: SidebarSelectionReveal.Row? = nil

    static func reduce(value: inout SidebarSelectionReveal.Row?, nextValue: () -> SidebarSelectionReveal.Row?) {
        if let next = nextValue() { value = next }
    }
}

extension View {
    @ViewBuilder
    func sidebarRevealRow(_ selection: SidebarSelection, isSelected: Bool) -> some View {
        background {
            if isSelected {
                GeometryReader { proxy in
                    let frame = proxy.frame(in: .named(SidebarScrollCoordinateSpace.content))
                    Color.clear.preference(
                        key: SidebarSelectedRowPreference.self,
                        value: SidebarSelectionReveal.Row(
                            selection: selection,
                            verticalBounds: frame.minY...frame.maxY
                        )
                    )
                }
            }
        }
    }
}

struct SidebarSelectionScrollView<Content: View>: View {
    let selection: SidebarSelection?
    let filterQuery: String
    @ViewBuilder let content: Content

    @State private var position = ScrollPosition()
    @State private var reveal = SidebarSelectionReveal()
    @State private var selectedRow: SidebarSelectionReveal.Row?
    @State private var viewport = SidebarSelectionReveal.Viewport(offset: 0, height: 0)

    var body: some View {
        let layout = SidebarSelectionReveal.Layout(
            selection: selection,
            filterQuery: filterQuery,
            selectedRow: selectedRow,
            viewport: viewport
        )
        ScrollView(.vertical) {
            content.coordinateSpace(name: SidebarScrollCoordinateSpace.content)
        }
        .scrollPosition($position)
        .onPreferenceChange(SidebarSelectedRowPreference.self) { selectedRow = $0 }
        .onScrollGeometryChange(for: SidebarSelectionReveal.Viewport.self) { geometry in
            SidebarSelectionReveal.Viewport(
                offset: max(0, geometry.contentOffset.y + geometry.contentInsets.top),
                height: geometry.containerSize.height
            )
        } action: { _, geometry in
            viewport = geometry
        }
        .onScrollPhaseChange { _, phase in
            if phase == .interacting || phase == .decelerating {
                reveal.userDidScroll()
            }
        }
        .onChange(of: position.isPositionedByUser) { _, isPositionedByUser in
            if isPositionedByUser { reveal.userDidScroll() }
        }
        .onChange(of: layout, initial: true) { _, current in
            guard let offset = reveal.update(current) else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                position.scrollTo(y: offset)
            }
        }
    }
}
