import PlumeAppCore
import PlumeModels
import SwiftUI

/// 可用高度已扣除工具栏、安全提示和快捷回复。短邮件把剩余空间全部让给正文。
struct ReaderBodyLayoutMetrics {
    let topContentViewportHeight: CGFloat
    let readerBodyHeight: CGFloat
    let navigationHeight: CGFloat
    var headerScrollHeight: CGFloat { topContentViewportHeight - navigationHeight }

    init(
        availableHeight: CGFloat,
        topContentHeight: CGFloat?,
        rowBounds: [ClosedRange<CGFloat>] = [],
        targetOffset: CGFloat = 0
    ) {
        let available = max(0, availableHeight)
        // 快捷回复展开后的中等高度下，优先保留一段可读正文，避免多塞一张卡片把文字挤回去。
        // 信头仍有 208 点时，正文可保留约六行和上下留白。极矮窗口继续让两边一起滚动。
        let paragraph = min(168, available - 208)
        let reserved = min(240, max(112, paragraph, available * 0.36))
        let upperLimit = max(0, available - reserved)
        let content = max(0, topContentHeight ?? upperLimit)
        navigationHeight = content > upperLimit + 1 && upperLimit >= 112 ? 24 : 0
        let cut = min(upperLimit, content) - navigationHeight
        // 主动定位到助手结果时，仍在完整的行与行之间收边。手动滚动不触发重新计算。
        let origin = min(max(0, targetOffset), max(0, content - cut))
        let edge = origin + cut
        let boundary = rowBounds.lazy
            .filter { $0.lowerBound - origin >= 72 && $0.lowerBound < edge && $0.upperBound > edge }
            // 两行以内的隐私提示和附件卡片按完整行切分，不能让按钮只露出上半截。
            .filter { $0.upperBound - $0.lowerBound <= 112 || edge - $0.lowerBound <= 44 }
            .map { $0.lowerBound - origin }
            .max()
        topContentViewportHeight = (boundary ?? cut) + navigationHeight
        readerBodyHeight = available - topContentViewportHeight
    }
}

struct ReaderThreadReveal {
    enum Destination: Equatable {
        case timeline
        case restore(CGFloat)
    }

    private(set) var isExpanded = false
    private var offsetBeforeExpansion: CGFloat = 0
    private var needsScroll = false

    mutating func setExpanded(_ expanded: Bool, currentOffset: CGFloat) {
        guard expanded != isExpanded else { return }
        if expanded { offsetBeforeExpansion = currentOffset }
        isExpanded = expanded
        needsScroll = true
    }

    func destination(measuredExpansion: Bool?) -> Destination? {
        guard needsScroll, measuredExpansion == isExpanded else { return nil }
        return isExpanded ? .timeline : .restore(offsetBeforeExpansion)
    }

    mutating func didScroll() {
        needsScroll = false
    }
}

private enum ReaderHeaderSpace: Hashable { case content }

private struct ReaderHeaderMeasurement: Equatable {
    let height: CGFloat
    let expanded: Bool
}

private struct ReaderHeaderScrollGeometry: Equatable {
    let offset: CGFloat
    let atEnd: Bool
}

private struct ReaderHeaderRowBounds: PreferenceKey {
    struct Value: Equatable, Sendable {
        var rows: [ClosedRange<CGFloat>] = []
        var resultStart: CGFloat?
        var timelineStart: CGFloat?
    }
    static let defaultValue = Value()

    static func reduce(value: inout Value, nextValue: () -> Value) {
        let next = nextValue()
        value.rows.append(contentsOf: next.rows)
        if let start = next.resultStart { value.resultStart = start }
        if let start = next.timelineStart { value.timelineStart = start }
    }
}

extension View {
    /// 只测量相对于整个信头的位置，用户滚动时分隔线不跟着移动。
    func readerHeaderRow(isResult: Bool = false, isTimeline: Bool = false) -> some View {
        background {
            GeometryReader { geometry in
                let frame = geometry.frame(in: .named(ReaderHeaderSpace.content))
                Color.clear.preference(
                    key: ReaderHeaderRowBounds.self,
                    value: .init(
                        rows: [frame.minY...frame.maxY],
                        resultStart: isResult ? frame.minY : nil,
                        timelineStart: isTimeline ? frame.minY : nil
                    )
                )
            }
        }
    }
}

/// 正文可能是自己管理滚动位置的 WKWebView，只有信头和辅助卡片共用上方滚动区。
struct ReaderBodyFirstLayout<Header: View, Message: View>: View {
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var headerMeasurement: ReaderHeaderMeasurement?
    @State private var rowBounds = ReaderHeaderRowBounds.Value()
    @State private var anchoredAtResult = false
    @State private var atEnd = false
    @State private var previousResultPresentation: ReaderResultPresentation?
    @State private var threadReveal = ReaderThreadReveal()
    @State private var headerScrollPosition = ScrollPosition()
    @State private var headerScrollOffset: CGFloat = 0

    let localeCode: String
    let resultPresentation: ReaderResultPresentation
    @ViewBuilder let header: (Binding<Bool>) -> Header
    @ViewBuilder let message: Message

    var body: some View {
        GeometryReader { geometry in
            let layout = ReaderBodyLayoutMetrics(
                availableHeight: geometry.size.height, topContentHeight: headerMeasurement?.height,
                rowBounds: rowBounds.rows, targetOffset: targetOffset
            )
            let expanded = threadReveal.isExpanded
            let pendingDestination = threadReveal.destination(measuredExpansion: headerMeasurement?.expanded)
            ScrollViewReader { proxy in
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: 0) {
                            Color.clear.frame(height: 0).id(ReaderResultPresentation.Destination.top)
                            header(timelineExpanded)
                            Color.clear.frame(height: 0).id(ReaderResultPresentation.Destination.bottom)
                        }
                        .frame(width: geometry.size.width, alignment: .leading)
                        .coordinateSpace(name: ReaderHeaderSpace.content)
                        // 冷启动时多个子行的偏好可能合并为一次更新。用外层实测布局确认展开状态。
                        .onGeometryChange(for: ReaderHeaderMeasurement.self) {
                            ReaderHeaderMeasurement(height: $0.size.height, expanded: expanded)
                        } action: { headerMeasurement = $0 }
                    }
                    .onPreferenceChange(ReaderHeaderRowBounds.self) { rowBounds = $0 }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollPosition($headerScrollPosition)
                    .onScrollGeometryChange(for: ReaderHeaderScrollGeometry.self) { geometry in
                        ReaderHeaderScrollGeometry(
                            offset: max(0, geometry.contentOffset.y + geometry.contentInsets.top),
                            atEnd: geometry.visibleRect.maxY >= geometry.contentSize.height - 1
                        )
                    } action: { _, current in
                        headerScrollOffset = current.offset
                        if atEnd != current.atEnd { atEnd = current.atEnd }
                    }
                    .onScrollPhaseChange { _, phase in
                        if phase == .interacting { threadReveal.didScroll() }
                    }
                    .frame(height: layout.headerScrollHeight, alignment: .top)
                    .task(id: pendingDestination) {
                        guard let destination = pendingDestination else { return }
                        // 时间线的行标识需要等本次布局结束后才能用于定位。
                        await Task.yield()
                        guard !Task.isCancelled,
                              threadReveal.destination(measuredExpansion: headerMeasurement?.expanded) == destination
                        else { return }
                        threadReveal.didScroll()
                        PlumeMotion.perform(reduceMotion ? PlumeMotion.keyboard : PlumeMotion.snappy) {
                            switch destination {
                            case .timeline:
                                proxy.scrollTo(ReaderResultPresentation.Destination.timeline, anchor: .top)
                            case .restore(let offset):
                                headerScrollPosition.scrollTo(y: offset)
                            }
                        }
                    }
                    .onChange(of: resultPresentation, initial: true) { _, current in
                        let destination = current.scrollDestination(after: previousResultPresentation)
                        previousResultPresentation = current
                        guard let destination else { return }
                        anchoredAtResult = destination == .result
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            proxy.scrollTo(destination, anchor: .top)
                        }
                    }

                    if layout.navigationHeight > 0 {
                        Button {
                            threadReveal.didScroll()
                            if atEnd { anchoredAtResult = false }
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                proxy.scrollTo(
                                    atEnd ? ReaderResultPresentation.Destination.top : .bottom,
                                    anchor: atEnd ? .top : .bottom
                                )
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Text(L10n.string(atEnd ? "detail.header.top" : "detail.header.more", localeCode: localeCode))
                                    .plumeFont(PlumeTypography.caption)
                                Image(systemName: atEnd ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 9, weight: .semibold))
                            }
                            .foregroundStyle(palette.inkSecondary)
                            .frame(maxWidth: .infinity, minHeight: layout.navigationHeight)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    message
                        .frame(maxWidth: .infinity)
                        .frame(height: layout.readerBodyHeight, alignment: .top)
                        .overlay(alignment: .top) {
                            Rectangle().fill(palette.borderSubtle).frame(height: 1).allowsHitTesting(false)
                        }
                }
            }
        }
    }

    private var timelineExpanded: Binding<Bool> {
        Binding(
            get: { threadReveal.isExpanded },
            set: { expanded in
                if expanded != threadReveal.isExpanded { anchoredAtResult = false }
                threadReveal.setExpanded(expanded, currentOffset: headerScrollOffset)
            }
        )
    }

    private var targetOffset: CGFloat {
        if anchoredAtResult { return rowBounds.resultStart ?? 0 }
        if threadReveal.isExpanded { return rowBounds.timelineStart ?? 0 }
        return 0
    }
}
