import AppKit
import SwiftUI
import Testing
@testable import PlumeApp
@testable import PlumeAppCore
import PlumeModels

@Suite("Inbox Filter Layout")
struct InboxFilterLayoutTests {
    @MainActor
    private static func headerSize(width: CGFloat, localeCode: String, query: String) -> CGSize {
        let store = AppStore()
        store.launchLanguageOverride = AppLanguage.from(code: localeCode)
        store.searchText = query
        store.remoteSearch = true
        let header = MessageListView(store: store)
            .searchAndFilterHeader
            .environment(\.plumePalette, .light)
            .frame(width: width, alignment: .topLeading)
        let hostingView = NSHostingView(rootView: header)
        hostingView.layoutSubtreeIfNeeded()
        return hostingView.fittingSize
    }

    @Test @MainActor func itemCountNeverAddsAStandaloneLineInAnIdleInbox() {
        for locale in ["en", "zh-Hans"] {
            let narrow = Self.headerSize(width: 300, localeCode: locale, query: "")
            let wide = Self.headerSize(width: 700, localeCode: locale, query: "")
            #expect(narrow.height <= wide.height + 2)
        }
    }

    @Test @MainActor func searchScopeWrapsWithoutShrinkingAtMinimumWidth() {
        let narrow = Self.headerSize(width: 300, localeCode: "en", query: "GitHub")
        let wide = Self.headerSize(width: 700, localeCode: "en", query: "GitHub")
        #expect(narrow.height > wide.height + 8)
    }
}
