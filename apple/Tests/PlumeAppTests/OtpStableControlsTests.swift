import AppKit
import PlumeModels
import PlumeTriageKit
import SwiftUI
import Testing
@testable import PlumeApp

@MainActor
struct OtpStableControlsTests {
    @Test(arguments: [190, 290])
    func switchingGroupsKeepsControlsAtTheSameHeight(width: Int) throws {
        let messages = [message("recent", age: 60), message("older", age: 7_200)]
        let host = NSHostingView(rootView: viewport(messages, filter: .all, width: width))
        let window = hostInWindow(host, width: width)
        defer { window.contentView = nil }

        let all = try controlTops(in: host, window: window)
        let allHeight = barHeight(messages, filter: .all, width: width)
        if width == 190 {
            #expect(all.count == 2)
        }

        let filterSequence: [OtpVaultFilter] = [.expired, .active, .all]
        for filter in filterSequence {
            host.rootView = viewport(messages, filter: filter, width: width)
            let selected = try controlTops(in: host, window: window)
            #expect(selected.count == all.count)
            for (current, initial) in zip(selected, all) {
                #expect(abs(current - initial) <= 1)
            }
            let selectedHeight = barHeight(messages, filter: filter, width: width)
            if filter == .expired {
                #expect(allHeight - selectedHeight > 40)
                #expect(selectedHeight < 85)
            } else {
                #expect(abs(allHeight - selectedHeight) <= 1)
            }
        }
    }

    @Test(arguments: [190, 290])
    func emptyRecentGroupShowsAnExplanationOnlyInAllAndRecent(width: Int) {
        let messages = [message("older", age: 7_200)]
        let older = barHeight(messages, filter: .expired, width: width)

        let filtersWithExplanation: [OtpVaultFilter] = [.all, .active]
        for filter in filtersWithExplanation {
            let height = barHeight(messages, filter: filter, width: width)
            #expect(height - older > 20)
        }
    }

    private func bar(_ messages: [MessageSummary], filter: OtpVaultFilter, width: Int) -> some View {
        OtpVaultCommandBarView(
            messages: messages,
            filter: .constant(filter),
            sort: .constant(.activeFirst),
            isDemoMode: true,
            localeCode: "en",
            onCopyHero: { _, _ in
                Issue.record("Unexpected copy")
                return false
            },
            onCleanExpired: { _ in Issue.record("Unexpected archive") }
        )
        .frame(width: CGFloat(width))
    }

    private func viewport(_ messages: [MessageSummary], filter: OtpVaultFilter, width: Int) -> some View {
        bar(messages, filter: filter, width: width)
            .frame(height: 180, alignment: .top)
    }

    private func barHeight(_ messages: [MessageSummary], filter: OtpVaultFilter, width: Int) -> CGFloat {
        NSHostingView(rootView: bar(messages, filter: filter, width: width)).fittingSize.height
    }

    private func hostInWindow(_ host: NSView, width: Int) -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: CGFloat(width), height: 180),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        return window
    }

    private func controlTops(in host: NSView, window: NSWindow) throws -> [CGFloat] {
        host.needsLayout = true
        window.layoutIfNeeded()
        host.layoutSubtreeIfNeeded()

        // 两种宽度都能观测分组横向滚动区，窄栏还会把管理操作放在横向滚动区。
        let tops = scrollViews(in: host).map { scroll in
            let frame = host.convert(scroll.bounds, from: scroll)
            return host.isFlipped ? frame.minY : host.bounds.maxY - frame.maxY
        }.sorted()
        try #require(!tops.isEmpty)
        return tops
    }

    private func scrollViews(in view: NSView) -> [NSScrollView] {
        view.subviews.flatMap { child in
            if let scroll = child as? NSScrollView { return [scroll] }
            return scrollViews(in: child)
        }
    }

    private func message(_ id: String, age: Int64) -> MessageSummary {
        MessageSummary(
            id: id,
            accountId: "test",
            folderPath: "INBOX",
            uid: 1,
            threadId: id,
            subject: "Verification code",
            from: EmailAddress(name: "GitHub", address: "noreply@github.com"),
            to: [],
            dateTs: Int64(Date.now.timeIntervalSince1970) - age,
            snippet: "",
            isRead: false,
            isStarred: false,
            isDraft: false,
            hasAttachments: false,
            needsReply: false,
            otpCode: "482910"
        )
    }
}
