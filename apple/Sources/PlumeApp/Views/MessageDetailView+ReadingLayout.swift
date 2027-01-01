import PlumeAppCore
import SwiftUI

/// 可用高度已扣除工具栏、安全提示和快捷回复。短邮件把剩余空间全部让给正文。
struct ReaderBodyLayoutMetrics {
    let topContentViewportHeight: CGFloat
    let readerBodyHeight: CGFloat

    init(availableHeight: CGFloat, topContentHeight: CGFloat?) {
        let available = max(0, availableHeight)
        // 小窗口至少能读几行，大窗口则允许完整展示更多会话信息。
        let reserved = min(240, max(112, available * 0.36))
        let upperLimit = max(0, available - reserved)
        topContentViewportHeight = min(upperLimit, max(0, topContentHeight ?? upperLimit))
        readerBodyHeight = available - topContentViewportHeight
    }
}

/// 正文可能是自己管理滚动位置的 WKWebView，只有信头和辅助卡片共用上方滚动区。
struct ReaderBodyFirstLayout<Header: View, Message: View>: View {
    @Environment(\.plumePalette) private var palette
    @State private var headerHeight: CGFloat?
    @ViewBuilder let header: Header
    @ViewBuilder let message: Message

    var body: some View {
        GeometryReader { geometry in
            let layout = ReaderBodyLayoutMetrics(
                availableHeight: geometry.size.height,
                topContentHeight: headerHeight
            )
            VStack(spacing: 0) {
                ScrollView {
                    header
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                            headerHeight = height
                        }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: layout.topContentViewportHeight, alignment: .top)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(palette.borderSubtle).frame(height: 1).allowsHitTesting(false)
                }

                message
                    .frame(maxWidth: .infinity)
                    .frame(height: layout.readerBodyHeight, alignment: .top)
            }
        }
    }
}
