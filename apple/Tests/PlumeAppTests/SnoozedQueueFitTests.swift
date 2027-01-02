import AppKit
import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI
import Testing
@testable import PlumeApp

@Suite("稍后处理队列栏布局")
struct SnoozedQueueFitTests {
    @Test @MainActor func narrowAndWideHostingLayoutsFitInEnglishAndChinese() {
        for locale in ["en", "zh-Hans"] {
            let narrow = Self.hostedSize(width: 300, locale: locale)
            let wide = Self.hostedSize(width: 700, locale: locale)

            #expect(narrow.width <= 300)
            #expect(narrow.height > wide.height)
            #expect(wide.width <= 700)
        }
    }

    @Test @MainActor func selectedActionsGainRoomAtNarrowWidthWithLongCountdown() {
        for locale in ["en", "zh-Hans"] {
            let idle = Self.hostedSize(width: 300, locale: locale)
            let selected = Self.hostedSize(width: 300, locale: locale, selected: true)
            #expect(selected.width <= 300)
            #expect(selected.height > idle.height)
        }
    }

    @Test func emptyBucketsStillRenderEveryTimeFilterInStableRows() {
        let rows = SnoozedQueueBarPresentation.filterRows(for: SnoozedQueueFilter.allCases)
        #expect(rows.count == 2)
        #expect(rows.flatMap { $0 } == SnoozedQueueFilter.allCases)
        #expect(rows.map(\.count) == [3, 2])
    }

    @MainActor
    private static func hostedSize(width: CGFloat, locale: String, selected: Bool = false) -> CGSize {
        let counts = SnoozedQueueCounts(total: 99_999, wakingToday: 99_999, tomorrow: 99_999, thisWeek: 99_999, later: 99_999)
        let selectedMessage = selected ? MessageSummary(
            id: "snoozed-layout",
            accountId: "demo",
            folderPath: "INBOX",
            uid: 1,
            threadId: "snoozed-layout",
            subject: "Layout fixture",
            from: EmailAddress(address: "demo@example.com"),
            to: [],
            dateTs: 1_798_624_800,
            snippet: "Layout fixture",
            isRead: true,
            isStarred: false,
            isDraft: false,
            hasAttachments: false,
            needsReply: false,
            snoozeUntilTs: Int64(Date().timeIntervalSince1970) + 900_000 * 86_400
        ) : nil
        let store = AppStore()
        let bar = SnoozedQueueBarView(
            store: store,
            snoozedMessages: selectedMessage.map { [$0] } ?? [],
            counts: counts,
            filter: .constant(.all),
            sort: .constant(.soonestWake),
            selectedMessage: selectedMessage,
            localeCode: locale,
            onWakeNow: { _ in },
            onPushDays: { _, _ in },
            onReschedule: { _ in },
            onOpenComposeDraft: { _, _, _, _, _ in }
        )
        .environment(\.plumePalette, .light)
        .frame(width: width, alignment: .topLeading)
        let host = NSHostingView(rootView: bar)
        host.layoutSubtreeIfNeeded()
        return host.fittingSize
    }
}
