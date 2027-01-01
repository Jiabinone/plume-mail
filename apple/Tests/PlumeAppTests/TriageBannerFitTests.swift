import AppKit
import PlumeAppCore
import PlumeModels
import SwiftUI
import Testing
@testable import PlumeApp

@MainActor
struct TriageBannerFitTests {
    @Test(arguments: ["en", "zh-Hans"], [ColorScheme.light, .dark])
    func promotesClassificationToItsOwnLineWhenNeeded(locale: String, scheme: ColorScheme) {
        let store = AppStore()
        store.launchLanguageOverride = AppLanguage.from(code: locale)

        let banner = MessageDetailView(store: store).triageBanner(promotion)
            .environment(\.plumePalette, scheme == .light ? .light : .dark)
            .environment(\.colorScheme, scheme)
        let wide = height(of: banner, at: 760)
        let narrow = height(of: banner, at: locale == "en" ? 434 : 275)
        let veryNarrow = height(of: banner, at: 170)

        #expect(wide > 20 && wide < 50)
        #expect(narrow > wide + 12)
        #expect(veryNarrow > narrow + 10)
    }

    private var promotion: MessageDetail {
        let summary = MessageSummary(
            id: "promo-104",
            accountId: "demo",
            folderPath: "INBOX",
            uid: 104,
            threadId: "demo-promotion",
            subject: "Annual promotion",
            from: EmailAddress(name: "Demo Promotions", address: "promotions@example.invalid"),
            to: [],
            dateTs: 0,
            snippet: "",
            isRead: true,
            isStarred: false,
            isDraft: false,
            hasAttachments: false,
            needsReply: false,
            category: .promotions,
            categorySource: "rule",
            unsubscribeUrl: "https://example.invalid/preferences"
        )
        return MessageDetail(summary: summary, cc: [], textBody: "")
    }

    private func height(of banner: some View, at width: CGFloat) -> CGFloat {
        let host = NSHostingView(rootView: banner.frame(width: width))
        host.layoutSubtreeIfNeeded()
        return host.fittingSize.height
    }
}
