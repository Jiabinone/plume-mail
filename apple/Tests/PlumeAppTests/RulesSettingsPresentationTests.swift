import Testing
@testable import PlumeApp

@Suite("规则设置展示")
struct RulesSettingsPresentationTests {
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
