import PlumeTriageKit
import Testing

struct ShortcutChordGuideTests {
    @Test(arguments: ["en", "zh-Hans"])
    func showsInboxExampleAndEveryDestination(localeCode: String) throws {
        let guide = ShortcutsCatalog.goToChordGuide(localeCode: localeCode, resolvedBindings: [:])

        let example = try #require(guide.example)
        #expect(example.title == (localeCode == "en" ? "Inbox" : "收件箱"))
        #expect(example.keys == ["G", "I"])
        #expect(guide.destinations.map(\.keys) == [
            ["G", "I"], ["G", "R"], ["G", "F"], ["G", "Z"], ["G", "O"],
            ["G", "S"], ["G", "C"], ["G", "D"], ["G", "T"], ["G", "A"],
            ["G", "U"], ["G", "M"], ["G", ","],
        ])

        let settings = try #require(guide.destinations.last)
        #expect(settings.title == (localeCode == "en" ? "Settings" : "设置"))
    }

    @Test func bareGMatchesMainWindowShortcutPriority() {
        let guide = ShortcutsCatalog.goToChordGuide(localeCode: "en", resolvedBindings: [
            .compose: KeyBindingCombo(key: "G"),
            .snooze: KeyBindingCombo(key: "g"),
            .print: KeyBindingCombo(key: "g"),
            .quickSend: KeyBindingCombo(key: "g"),
            .archive: KeyBindingCombo(key: "g", modifiers: [.shift]),
        ])

        #expect(guide.blockingActions == [.compose, .snooze])
        #expect(guide.example == nil)
        #expect(guide.destinations.last?.keys == ["G", ","])
    }

    @Test func excludedActionsAndModifiedGLeaveTheChordAvailable() {
        let guide = ShortcutsCatalog.goToChordGuide(localeCode: "en", resolvedBindings: [
            .print: KeyBindingCombo(key: "g"),
            .quickSend: KeyBindingCombo(key: "g"),
            .archive: KeyBindingCombo(key: "g", modifiers: [.command]),
            .snooze: KeyBindingCombo(key: "g", modifiers: [.shift]),
            .nextMessage: KeyBindingCombo(key: "i"),
        ])

        #expect(guide.blockingActions.isEmpty)
        #expect(guide.example?.keys == ["G", "I"])
    }

    @Test func aSingleCustomCommandCanBlockThePrefix() {
        let guide = ShortcutsCatalog.goToChordGuide(localeCode: "zh-Hans", resolvedBindings: [
            .cheatSheet: KeyBindingCombo(key: "g"),
        ])

        #expect(guide.blockingActions == [.cheatSheet])
        #expect(guide.example == nil)
    }
}
