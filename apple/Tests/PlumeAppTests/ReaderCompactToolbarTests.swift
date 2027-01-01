import AppKit
import SwiftUI
import Testing
@testable import PlumeApp
import PlumeModels
@testable import PlumeAppCore

@Suite("Compact Reader Toolbar Layout")
struct ReaderCompactToolbarTests {
    @Test(arguments: ["en", "zh-Hans"])
    @MainActor func narrowToolbarFreesARowUntilMoreActionsAreExpanded(locale: String) {
        let wide = barHeight(width: 620, moreActionsExpanded: false, locale: locale)
        let collapsed = barHeight(width: 434, moreActionsExpanded: false, locale: locale)
        let expanded = barHeight(width: 434, moreActionsExpanded: true, locale: locale)

        #expect(collapsed <= wide + 2)
        #expect(expanded > collapsed + 16)
        #expect(expanded <= collapsed + 36)
        #expect(barHeight(width: 620, moreActionsExpanded: true, locale: locale) == wide)
    }

    @Test(arguments: ["en", "zh-Hans"])
    @MainActor func expandedReadingToolUsesExistingLayoutWhenMoreActionsAreOpen(locale: String) {
        for tool in [MessageDetailView.TopBarCapsule.ai, .translation] {
            let closed = barHeight(width: 434, moreActionsExpanded: false, tool: tool, locale: locale)
            let open = barHeight(width: 434, moreActionsExpanded: true, tool: tool, locale: locale)
            #expect(closed == open)
            #expect(closed > barHeight(width: 434, moreActionsExpanded: false, locale: locale) + 16)
        }
    }

    @MainActor
    private func barHeight(
        width: CGFloat,
        moreActionsExpanded: Bool,
        tool: MessageDetailView.TopBarCapsule? = nil,
        locale: String
    ) -> CGFloat {
        let store = AppStore()
        store.launchLanguageOverride = AppLanguage.from(code: locale)
        store.showAiPanel = tool == .ai
        store.showTranslationBar = tool == .translation

        let bar = MessageDetailView(store: store).detailActionBar(
            makeDetail(),
            showingHtmlBody: true,
            effectiveForceLightPaper: true,
            autoRecommendedLightPaper: false,
            hasHiddenStructuredCards: true,
            moreActionsExpanded: .constant(moreActionsExpanded)
        )
        .environment(\.plumePalette, .dark)
        .frame(width: width, alignment: .leading)
        let hostingView = NSHostingView(rootView: bar)
        hostingView.layoutSubtreeIfNeeded()
        return hostingView.fittingSize.height
    }

    private func makeDetail() -> MessageDetail {
        let summary = MessageSummary(
            id: "reader-toolbar-fit",
            accountId: "acc-1",
            folderPath: "INBOX",
            uid: 101,
            messageIdHeader: "<reader-toolbar-fit@example.com>",
            threadId: "reader-toolbar-fit-thread",
            subject: "Quarterly Architecture Review",
            from: EmailAddress(name: "Engineering Lead", address: "lead@example.com"),
            to: [EmailAddress(name: "Team", address: "team@example.com")],
            dateTs: 1_735_276_800,
            snippet: "Please review the attached release checklist.",
            isRead: false,
            isStarred: true,
            isDraft: false,
            hasAttachments: false,
            needsReply: true
        )
        return MessageDetail(
            summary: summary,
            cc: [],
            inReplyTo: nil,
            references: [],
            textBody: "Plain fallback",
            htmlBody: "<html><body><p>Quarterly review</p></body></html>"
        )
    }
}
