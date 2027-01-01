import AppKit
import PlumeAppCore
import PlumeModels
import SwiftUI
import Testing
@testable import PlumeApp

@Suite("写信操作栏布局")
@MainActor
struct ComposeActionBarLayoutTests {
    @Test(arguments: ["en", "zh-Hans"])
    func narrowFooterRemainsOneRowAndShowsLocalizedOverflow(locale: String) {
        let store = AppStore()
        store.launchLanguageOverride = AppLanguage.from(code: locale)
        let editor = ComposeWindowView(store: store)
        let label = store.l("compose.more_actions")
        #expect(label == (locale == "en" ? "More actions" : "更多操作"))
        let compact = NSHostingView(rootView: editor.footerToolbar.frame(width: 556))
        let regular = NSHostingView(rootView: editor.footerToolbar.frame(width: 920))
        compact.layoutSubtreeIfNeeded()
        regular.layoutSubtreeIfNeeded()
        #expect(compact.fittingSize.height > 0)
        #expect(compact.fittingSize.height <= regular.fittingSize.height + 4)
    }
}
