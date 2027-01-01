import AppKit
import Foundation
import Testing
import PlumeModels
@testable import PlumeAppCore
import PlumeTriageKit
@testable import PlumeApp

@Suite("GoToChordController Tests")
struct GoToChordControllerTests {
    @Test @MainActor func armedChordNavigatesValidSecondKeysAndDisarms() {
        let controller = GoToChordController(timeoutDuration: .milliseconds(500))

        let expectedRoutes: [(String, GoToChordTarget)] = [
            ("i", .smartFolder(.unifiedInbox)),
            ("s", .smartFolder(.starred)),
            ("t", .smartFolder(.sent)),
            ("d", .smartFolder(.drafts)),
            ("a", .smartFolder(.attachments)),
            (",", .openSettings),
        ]

        for (secondKey, expectedTarget) in expectedRoutes {
            let armAction = controller.handleKeyDown(characters: "g", keyCode: 5, modifiers: [])
            #expect(armAction == .armed)
            #expect(controller.isArmed == true)

            let navAction = controller.handleKeyDown(characters: secondKey, keyCode: 0, modifiers: [])
            #expect(navAction == .navigate(expectedTarget))
            #expect(controller.isArmed == false)
        }
    }

    @Test @MainActor func timeoutDisarmsAutomaticallyAndCancelPreventsStaleDisarm() async throws {
        let expiring = GoToChordController(timeoutDuration: .milliseconds(80))
        #expect(expiring.handleKeyDown(characters: "g", keyCode: 5, modifiers: []) == .armed)
        #expect(expiring.isArmed)
        let timer = try #require(expiring.timeoutTask)
        await timer.value
        #expect(!expiring.isArmed)
        #expect(expiring.timeoutTask == nil)

        // 直接等旧任务结束，避免并发运行时把主线程排队时间算进两次按键的间隔。
        let controller = GoToChordController(timeoutDuration: .seconds(60))
        defer { controller.cancel() }
        #expect(controller.handleKeyDown(characters: "g", keyCode: 5, modifiers: []) == .armed)
        let beforeNavigation = try #require(controller.timeoutTask)
        #expect(controller.handleKeyDown(characters: "i", keyCode: 34, modifiers: []) == .navigate(.smartFolder(.unifiedInbox)))
        #expect(controller.isArmed == false)
        try #require(beforeNavigation.isCancelled)
        #expect(controller.handleKeyDown(characters: "g", keyCode: 5, modifiers: []) == .armed)
        await beforeNavigation.value
        #expect(controller.isArmed == true)

        let beforeEscape = try #require(controller.timeoutTask)
        #expect(controller.handleKeyDown(characters: "\u{1b}", keyCode: 53, modifiers: []) == .cancelled(consumeEvent: true))
        #expect(controller.isArmed == false)
        try #require(beforeEscape.isCancelled)
        #expect(controller.handleKeyDown(characters: "g", keyCode: 5, modifiers: []) == .armed)
        await beforeEscape.value
        #expect(controller.isArmed == true)
        let last = try #require(controller.timeoutTask)
        #expect(!last.isCancelled)
    }

    @Test @MainActor func modifierKeysAreIgnoredUnarmedAndCancelWhenArmed() {
        let controller = GoToChordController(timeoutDuration: .milliseconds(500))

        // Unarmed: any primary modifier or shift must ignore `g`
        let disallowedUnarmed: [NSEvent.ModifierFlags] = [.command, .control, .option, .shift]
        for mods in disallowedUnarmed {
            let action = controller.handleKeyDown(characters: "g", keyCode: 5, modifiers: mods)
            #expect(action == .ignored)
            #expect(controller.isArmed == false)
        }

        // Armed: primary modifiers (e.g. Cmd+K, Ctrl+G, Opt+I) immediately cancel and pass event through
        for primaryMod in [NSEvent.ModifierFlags.command, .control, .option] {
            #expect(controller.handleKeyDown(characters: "g", keyCode: 5, modifiers: []) == .armed)
            #expect(controller.isArmed == true)

            let action = controller.handleKeyDown(characters: "k", keyCode: 40, modifiers: primaryMod)
            #expect(action == .ignored)
            #expect(controller.isArmed == false)
        }
    }

    @Test @MainActor func escapeConsumesEventAndUnknownKeyPassesThroughWhenCancelled() {
        let controller = GoToChordController(timeoutDuration: .milliseconds(500))

        // Esc (keyCode 53) while armed consumes event
        #expect(controller.handleKeyDown(characters: "g", keyCode: 5, modifiers: []) == .armed)
        #expect(controller.handleKeyDown(characters: "\u{1b}", keyCode: 53, modifiers: []) == .cancelled(consumeEvent: true))
        #expect(controller.isArmed == false)

        // Esc detected by keyCode 53 even if characters string is empty
        #expect(controller.handleKeyDown(characters: "g", keyCode: 5, modifiers: []) == .armed)
        #expect(controller.handleKeyDown(characters: "", keyCode: 53, modifiers: []) == .cancelled(consumeEvent: true))
        #expect(controller.isArmed == false)

        // Unknown second key cancels without consuming event
        #expect(controller.handleKeyDown(characters: "g", keyCode: 5, modifiers: []) == .armed)
        #expect(controller.handleKeyDown(characters: "x", keyCode: 7, modifiers: []) == .cancelled(consumeEvent: false))
        #expect(controller.isArmed == false)
    }
}
