import AppKit
import SwiftUI
import Testing
@testable import PlumeApp

@Suite("规则设置展示")
struct RulesSettingsPresentationTests {
    @Test @MainActor func longConditionsGiveTheActionADedicatedLine() {
        let preview = RuleConditionPreview(
            condition: "Sender domain equals example.org and subject contains notification",
            action: "Mark as read and archive"
        )
        let narrow = NSHostingView(rootView: preview.frame(width: 302))
        let wide = NSHostingView(rootView: preview.frame(width: 780))
        #expect(wide.fittingSize.height > 0)
        #expect(narrow.fittingSize.height >= wide.fittingSize.height * 2)
    }


    @Test func aSavedRuleIsVisibleBeforeTheRefreshFinishes() {
        let presentation = RulesSettingsPresentation()
        #expect(presentation.savedRules(hasRules: true) == .available)
        #expect(!presentation.showsTemplates(hasRules: true))
    }

    @Test func templatesOpenAutomaticallyOnceAnEmptyListHasLoaded() {
        var presentation = RulesSettingsPresentation()
        #expect(presentation.savedRules(hasRules: false) == .loading)
        #expect(!presentation.showsTemplates(hasRules: false))

        presentation.didFinishInitialRefresh()
        #expect(presentation.savedRules(hasRules: false) == .empty)
        #expect(presentation.showsTemplates(hasRules: false))
        #expect(!presentation.showsTemplates(hasRules: true))
    }

    @Test func openingTemplatesWhileLoadingSurvivesTheArrivalOfSavedRules() {
        var presentation = RulesSettingsPresentation()
        presentation.setTemplatesExpanded(true)
        presentation.didFinishInitialRefresh()

        #expect(presentation.savedRules(hasRules: true) == .available)
        #expect(presentation.showsTemplates(hasRules: true))
    }

    @Test func closingTemplatesWhileLoadingSurvivesAnEmptyResult() {
        var presentation = RulesSettingsPresentation()
        presentation.setTemplatesExpanded(true)
        presentation.setTemplatesExpanded(false)
        presentation.didFinishInitialRefresh()

        #expect(presentation.savedRules(hasRules: false) == .empty)
        #expect(!presentation.showsTemplates(hasRules: false))
    }
}
