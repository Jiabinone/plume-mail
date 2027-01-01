import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

// MARK: - Catalog Mapping & Uniqueness

@Test func goToChordCatalogHasUniqueKeysAndResolvesAllThirteenBindings() {
    let bindings = GoToChordCatalog.allBindings
    #expect(bindings.count == 13)

    let normalizedKeys = bindings.map { GoToChordCatalog.normalizeKey($0.key) }
    #expect(Set(normalizedKeys).count == bindings.count)

    let targets = bindings.map(\.target)
    #expect(Set(targets).count == bindings.count)

    let expectedMappings: [(String, GoToChordTarget)] = [
        ("i", .smartFolder(.unifiedInbox)),
        ("r", .smartFolder(.needsReply)),
        ("f", .smartFolder(.followUp)),
        ("z", .smartFolder(.snoozed)),
        ("o", .smartFolder(.verificationCodes)),
        ("s", .smartFolder(.starred)),
        ("c", .smartFolder(.scheduled)),
        ("d", .smartFolder(.drafts)),
        ("t", .smartFolder(.sent)),
        ("a", .smartFolder(.attachments)),
        ("u", .smartFolder(.subscriptions)),
        ("m", .smartFolder(.tempMail)),
        (",", .openSettings),
    ]

    for (key, expectedTarget) in expectedMappings {
        #expect(GoToChordCatalog.resolve(secondKey: key) == expectedTarget)
        #expect(GoToChordCatalog.resolve(secondKey: "  \(key.uppercased())\n") == expectedTarget)
    }

    #expect(GoToChordCatalog.resolve(secondKey: "") == nil)
    #expect(GoToChordCatalog.resolve(secondKey: "   ") == nil)
    #expect(GoToChordCatalog.resolve(secondKey: "g") == nil)
    #expect(GoToChordCatalog.resolve(secondKey: "x") == nil)
}

// MARK: - Pure State Machine Transitions

@Test func goToChordStateMachineTransitionsDeterministically() {
    var machine = GoToChordStateMachine()
    #expect(!machine.isArmed)

    // Unarmed non-g keys are ignored
    #expect(machine.handleKey("i") == .ignored)
    #expect(!machine.isArmed)
    #expect(machine.handleKey("\u{1b}") == .ignored)
    #expect(!machine.isArmed)
    #expect(machine.handleKey(" ") == .ignored)
    #expect(!machine.isArmed)

    // Pressing 'g' arms and pressing 'i' navigates to unified inbox then disarms
    #expect(machine.handleKey("g") == .armed)
    #expect(machine.isArmed)
    #expect(machine.handleKey("i") == .navigate(.smartFolder(.unifiedInbox)))
    #expect(!machine.isArmed)

    // Case-insensitive arming and comma to open settings
    #expect(machine.handleKey(" G ") == .armed)
    #expect(machine.isArmed)
    #expect(machine.handleKey(",") == .navigate(.openSettings))
    #expect(!machine.isArmed)

    // Esc cancels armed state cleanly
    #expect(machine.handleKey("g") == .armed)
    #expect(machine.isArmed)
    #expect(machine.handleKey("\u{1b}") == .cancelled)
    #expect(!machine.isArmed)

    // Named Esc token cancels armed state cleanly
    #expect(machine.handleKey("g") == .armed)
    #expect(machine.handleKey("Esc") == .cancelled)
    #expect(!machine.isArmed)

    // Unknown second key cancels armed state cleanly
    #expect(machine.handleKey("g") == .armed)
    #expect(machine.handleKey("x") == .cancelled)
    #expect(!machine.isArmed)

    // Pressing 'g' a second time while armed cancels instead of keeping armed
    #expect(machine.handleKey("g") == .armed)
    #expect(machine.handleKey("g") == .cancelled)
    #expect(!machine.isArmed)

    // Explicit cancel() disarms
    #expect(machine.handleKey("g") == .armed)
    machine.cancel()
    #expect(!machine.isArmed)
}

// MARK: - ShortcutsCatalog & L10n Parity

@Test func shortcutsCatalogIncludesGoToChordsInNavigationGroup() throws {
    let enGroups = ShortcutsCatalog.groups(localeCode: "en", otpShortcutDisplay: "⌥⌃V")
    let zhGroups = ShortcutsCatalog.groups(localeCode: "zh-Hans", otpShortcutDisplay: "⌥⌃V")

    let enNav = try #require(enGroups.first { $0.id == "navigation" })
    let zhNav = try #require(zhGroups.first { $0.id == "navigation" })

    let enEntry = try #require(enNav.entries.first { $0.id == "shortcuts.item.goto_chords" })
    let zhEntry = try #require(zhNav.entries.first { $0.id == "shortcuts.item.goto_chords" })

    #expect(enEntry.keys == ["G", "…"])
    #expect(zhEntry.keys == ["G", "…"])
    #expect(enEntry.title == GoToChordL10n.string("shortcuts.item.goto_chords", localeCode: "en"))
    #expect(zhEntry.title == GoToChordL10n.string("shortcuts.item.goto_chords", localeCode: "zh-Hans"))
    #expect(enEntry.title != zhEntry.title)
}

@Test func goToChordL10nHasExactEnAndZhKeyParityAndCoversAllBindings() {
    let enKeys = Set(GoToChordL10n.enTable.keys)
    let zhKeys = Set(GoToChordL10n.zhHansTable.keys)
    #expect(!enKeys.isEmpty)
    #expect(enKeys == zhKeys)

    for key in enKeys {
        let en = GoToChordL10n.enTable[key]!
        let zh = GoToChordL10n.zhHansTable[key]!
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(GoToChordL10n.string(key, localeCode: "en") == en)
        #expect(GoToChordL10n.string(key, localeCode: "zh-Hans") == zh)
    }

    for binding in GoToChordCatalog.allBindings {
        #expect(enKeys.contains(binding.l10nKey))
        #expect(!binding.sfSymbol.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!binding.keycap.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}
