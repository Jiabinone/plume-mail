import AppKit
import SwiftUI
import Testing
@testable import PlumeApp
import PlumeModels
import PlumeTriageKit

@Suite("Follow-Up Radar fit")
struct FollowUpRadarFitTests {
    private static func message() -> MessageSummary {
        MessageSummary(
            id: "follow-up-fit", accountId: "test", folderPath: "INBOX", uid: 1,
            threadId: "thread-fit", subject: "Contract review",
            from: EmailAddress(name: "Avery", address: "avery@example.com"),
            to: [], dateTs: 1_800_000_000, snippet: "", isRead: true,
            isStarred: false, isDraft: false, hasAttachments: false, needsReply: false,
            followUpAtTs: 1_893_456_000
        )
    }

    @MainActor
    private static func size(width: CGFloat, locale: String) -> CGSize {
        let bar = FollowUpRadarBarView(
            summary: FollowUpRadarSummary(total: 8, overdue: 2, dueToday: 3, upcoming: 3),
            filter: .constant(.upcoming), sort: .constant(.mostUrgent),
            selectedMessage: message(), localeCode: locale,
            onNudge: { _, _ in }, onExtendDays: { _, _ in }, onDone: { _ in }
        )
        .environment(\.plumePalette, .light)
        .frame(width: width, alignment: .topLeading)
        let host = NSHostingView(rootView: bar)
        host.layoutSubtreeIfNeeded()
        return host.fittingSize
    }

    @Test @MainActor
    func selectedDeadlineAndActionsFitInNarrowEnglishAndChineseColumns() {
        for locale in ["en", "zh-Hans"] {
            let narrow = Self.size(width: 300, locale: locale)
            let wide = Self.size(width: 700, locale: locale)
            #expect(narrow.width <= 301)
            #expect(narrow.height > 0)
            #expect(wide.width <= 701)
            #expect(wide.height > 0)
            #expect(narrow.height > wide.height)
        }
    }

    @Test func compactLayoutIncludesEveryFilterAndBothDirectPostponements() {
        #expect(FollowUpRadarPresentation.extensionDays == [2, 7])
        #expect(FollowUpRadarPresentation.filterRows.flatMap { $0 } == FollowUpRadarFilter.allCases)
        #expect(FollowUpRadarPresentation.filterRows.allSatisfy { $0.count == 2 })
    }

    @Test
    func deadlineLabelUsesRequestedLocaleAndKeepsTime() {
        for locale in ["en", "zh-Hans"] {
            let first = FollowUpRadarPresentation.deadlineLabel(timestamp: 1_893_456_000, localeCode: locale)
            let later = FollowUpRadarPresentation.deadlineLabel(timestamp: 1_893_456_060, localeCode: locale)
            #expect(first != later)
            #expect(!first.isEmpty)
        }
    }
}
