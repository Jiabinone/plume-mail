import AppKit
import SwiftUI
import Testing
@testable import PlumeApp
import PlumeModels
@testable import PlumeAppCore

@Suite("Expanded Reader Toolbar Layout")
struct ReaderExpandedToolbarTests {
    @MainActor
    private func barSize(width: CGFloat, expanded: MessageDetailView.TopBarCapsule?, locale: String) -> CGSize {
        let store = AppStore()
        store.launchLanguageOverride = AppLanguage.from(code: locale)
        switch expanded {
        case .translation:
            store.showTranslationBar = true
        case .ai:
            store.showAiPanel = true
        case nil:
            break
        }

        let detailView = MessageDetailView(store: store)
        let detail = makeDetail()
        let bar = detailView.detailActionBar(
            detail,
            showingHtmlBody: true,
            effectiveForceLightPaper: true,
            autoRecommendedLightPaper: false,
            hasHiddenStructuredCards: true
        )
        .environment(\.plumePalette, .dark)
        .frame(width: width, alignment: .leading)
        let hostingView = NSHostingView(rootView: bar)
        hostingView.layoutSubtreeIfNeeded()
        return hostingView.fittingSize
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

    @Test func compactGroupsDoNotOverlapAndStayInBounds() {
        let sizes = [CGSize(width: 92, height: 28), CGSize(width: 290, height: 28), CGSize(width: 188, height: 28)]
        for width in [CGFloat(320), 394, 580, 880] {
            let frames = ReaderActionRows.frames(for: sizes, width: width)
            #expect(frames.count == 3)
            #expect(frames.map(\.size) == sizes)
            for (index, frame) in frames.enumerated() {
                #expect(frame.minX >= 0 && frame.maxX <= width)
                #expect(!frames.prefix(index).contains { $0.intersects(frame) })
            }
            #expect(Set(frames.map(\.minY)).count == (width < 580 ? 2 : 1))
        }
    }

    @Test @MainActor func expandedToolsGainTheirOwnRowOnlyWhenRequired() {
        for locale in ["en", "zh-Hans"] {
            for capsule in [MessageDetailView.TopBarCapsule.translation, .ai] {
                let wide = barSize(width: 1_120, expanded: capsule, locale: locale).height
                let standard = barSize(width: 620, expanded: capsule, locale: locale).height
                let narrow = barSize(width: 434, expanded: capsule, locale: locale).height
                let smallest = barSize(width: 360, expanded: capsule, locale: locale).height
                #expect(wide > 0)
                #expect(standard > wide + 16)
                #expect(narrow > standard + 16)
                #expect(smallest >= narrow)
                #expect(smallest <= wide + 70)
            }
        }
    }

    @Test @MainActor func collapsedToolbarKeepsOneRowAtStandardWidthsAndWrapsAt360() {
        for locale in ["en", "zh-Hans"] {
            let wide = barSize(width: 920, expanded: nil, locale: locale).height
            let standard = barSize(width: 620, expanded: nil, locale: locale).height
            let narrow = barSize(width: 360, expanded: nil, locale: locale).height
            #expect(standard <= wide + 2, "Collapsed 620 pt toolbar grew beyond its wide layout in \(locale)")
            #expect(narrow > wide + 16, "Collapsed 360 pt toolbar should wrap in \(locale)")
        }
    }
}
