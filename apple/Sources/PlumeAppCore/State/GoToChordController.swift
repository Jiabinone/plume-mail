import AppKit
import Foundation
import Observation
import PlumeModels
import PlumeTriageKit

package enum GoToChordAction: Equatable, Sendable {
    case armed
    case navigate(GoToChordTarget)
    case cancelled(consumeEvent: Bool)
    case ignored
}

@MainActor
@Observable
package final class GoToChordController {
    package private(set) var isArmed: Bool = false

    private var stateMachine = GoToChordStateMachine()
    private(set) var timeoutTask: Task<Void, Never>?
    private let timeoutDuration: Duration

    package init(timeoutDuration: Duration = .milliseconds(1800)) {
        self.timeoutDuration = timeoutDuration
    }

    package func handleKeyDown(
        characters: String,
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags
    ) -> GoToChordAction {
        let primaryModifiers = modifiers.intersection([.command, .control, .option])
        if !primaryModifiers.isEmpty {
            if isArmed {
                cancel()
            }
            return .ignored
        }

        if !isArmed {
            let anyDisallowed = modifiers.intersection([.command, .control, .option, .shift])
            guard anyDisallowed.isEmpty else {
                return .ignored
            }
            guard stateMachine.handleKey(characters) == .armed else {
                return .ignored
            }
            isArmed = true
            scheduleTimeout()
            return .armed
        }

        timeoutTask?.cancel()
        timeoutTask = nil

        if keyCode == 53 {
            stateMachine.cancel()
            isArmed = false
            return .cancelled(consumeEvent: true)
        }

        let resolution = stateMachine.handleKey(characters)
        isArmed = stateMachine.isArmed
        switch resolution {
        case .navigate(let target):
            return .navigate(target)
        case .cancelled, .ignored, .armed:
            return .cancelled(consumeEvent: false)
        }
    }

    package func cancel() {
        timeoutTask?.cancel()
        timeoutTask = nil
        stateMachine.cancel()
        isArmed = false
    }

    private func scheduleTimeout() {
        timeoutTask?.cancel()
        let duration = timeoutDuration
        timeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.cancel()
        }
    }
}
