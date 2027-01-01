import PlumeAppCore
import PlumeModels
import SwiftUI

/// 可用高度已扣除工具栏、安全提示和快捷回复。短邮件把剩余空间全部让给正文。
struct ReaderBodyLayoutMetrics {
    let topContentViewportHeight: CGFloat
    let readerBodyHeight: CGFloat
    let navigationHeight: CGFloat
    var headerScrollHeight: CGFloat { topContentViewportHeight - navigationHeight }

    init(availableHeight: CGFloat, topContentHeight: CGFloat?, rowBounds: [ClosedRange<CGFloat>] = []) {
        let available = max(0, availableHeight)
        let reserved = min(240, max(112, available * 0.36))
        let upperLimit = max(0, available - reserved)
        let content = max(0, topContentHeight ?? upperLimit)
        navigationHeight = content > upperLimit + 1 && upperLimit >= 112 ? 24 : 0
        let cut = min(upperLimit, content) - navigationHeight
        // 首屏在紧凑卡片之间收边。长面板保留可滚动的正文，避免一次让出过多空间。
        let boundary = rowBounds.lazy
            .filter { $0.lowerBound >= 72 && $0.lowerBound < cut && $0.upperBound > cut && cut - $0.lowerBound <= 44 }
            .map(\.lowerBound)
            .max()
        topContentViewportHeight = (boundary ?? cut) + navigationHeight
        readerBodyHeight = available - topContentViewportHeight
    }
}

private enum ReaderHeaderSpace: Hashable { case content }

private struct ReaderHeaderRowBounds: PreferenceKey {
    static let defaultValue: [ClosedRange<CGFloat>] = []

    static func reduce(value: inout [ClosedRange<CGFloat>], nextValue: () -> [ClosedRange<CGFloat>]) {
        value.append(contentsOf: nextValue())
    }
}

extension View {
    /// 只测量相对于整个信头的位置，用户滚动时分隔线不跟着移动。
    func readerHeaderRow() -> some View {
        background {
            GeometryReader { geometry in
                let frame = geometry.frame(in: .named(ReaderHeaderSpace.content))
                Color.clear.preference(key: ReaderHeaderRowBounds.self, value: [frame.minY...frame.maxY])
            }
        }
    }
}

/// 正文可能是自己管理滚动位置的 WKWebView，只有信头和辅助卡片共用上方滚动区。
struct ReaderBodyFirstLayout<Header: View, Message: View>: View {
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var headerHeight: CGFloat?
    @State private var rowBounds: [ClosedRange<CGFloat>] = []
    @State private var atEnd = false
    @State private var previousResultPresentation: ReaderResultPresentation?

    let localeCode: String
    let resultPresentation: ReaderResultPresentation
    @ViewBuilder let header: Header
    @ViewBuilder let message: Message

    var body: some View {
        GeometryReader { geometry in
            let layout = ReaderBodyLayoutMetrics(
                availableHeight: geometry.size.height, topContentHeight: headerHeight, rowBounds: rowBounds
            )
            ScrollViewReader { proxy in
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: 0) {
                            Color.clear.frame(height: 0).id(ReaderResultPresentation.Destination.top)
                            header
                            Color.clear.frame(height: 0).id(ReaderResultPresentation.Destination.bottom)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .coordinateSpace(name: ReaderHeaderSpace.content)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                    }
                    .onPreferenceChange(ReaderHeaderRowBounds.self) { rowBounds = $0 }
                    .scrollBounceBehavior(.basedOnSize)
                    .onScrollGeometryChange(for: Bool.self) { geometry in
                        geometry.visibleRect.maxY >= geometry.contentSize.height - 1
                    } action: { _, reachedEnd in
                        atEnd = reachedEnd
                    }
                    .frame(height: layout.headerScrollHeight, alignment: .top)
                    .onChange(of: resultPresentation, initial: true) { _, current in
                        let destination = current.scrollDestination(after: previousResultPresentation)
                        previousResultPresentation = current
                        guard let destination else { return }
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            proxy.scrollTo(destination, anchor: .top)
                        }
                    }

                    if layout.navigationHeight > 0 {
                        Button {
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
}
