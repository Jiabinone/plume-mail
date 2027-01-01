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
        var rowBands: [ClosedRange<CGFloat>] = []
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
            let offset = max(0, rowBounds.upperBound - usableHeight)
            // 向下定位时让顶部落在行间，避免账号、空间或文件夹被搜索框切掉半行。
            if let clipped = layout.rowBands.first(where: { $0.lowerBound < offset && offset < $0.upperBound }) {
                return min(clipped.upperBound, rowBounds.lowerBound)
            }
            return offset
        }
        return nil
    }
}

private enum SidebarScrollCoordinateSpace {
    static let content = "sidebarScrollContent"
}

private struct SidebarRowMeasurements: Equatable, Sendable {
    var selected: SidebarSelectionReveal.Row?
    var bands: [ClosedRange<CGFloat>] = []
}

private struct SidebarRowsPreference: PreferenceKey {
    static let defaultValue = SidebarRowMeasurements()

    static func reduce(value: inout SidebarRowMeasurements, nextValue: () -> SidebarRowMeasurements) {
        let next = nextValue()
        value.bands.append(contentsOf: next.bands)
        if let selected = next.selected { value.selected = selected }
    }
}

extension View {
    func sidebarRevealRow(_ selection: SidebarSelection? = nil, isSelected: Bool = false) -> some View {
        background {
            GeometryReader { proxy in
                let frame = proxy.frame(in: .named(SidebarScrollCoordinateSpace.content))
                let bounds = frame.minY...frame.maxY
                let selected = isSelected ? selection : nil
                Color.clear.preference(
                    key: SidebarRowsPreference.self,
                    value: SidebarRowMeasurements(
                        selected: selected.map { SidebarSelectionReveal.Row(selection: $0, verticalBounds: bounds) },
                        bands: [bounds]
                    )
                )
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
    @State private var rows = SidebarRowMeasurements()
    @State private var viewport = SidebarSelectionReveal.Viewport(offset: 0, height: 0)

    var body: some View {
        let layout = SidebarSelectionReveal.Layout(
            selection: selection,
            filterQuery: filterQuery,
            selectedRow: rows.selected,
            viewport: viewport,
            rowBands: rows.bands
        )
        ScrollView(.vertical) {
            content.coordinateSpace(name: SidebarScrollCoordinateSpace.content)
        }
        .scrollPosition($position)
        .onPreferenceChange(SidebarRowsPreference.self) { rows = $0 }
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
