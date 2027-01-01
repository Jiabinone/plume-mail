import Foundation
import PlumeModels
import os

/// Pure-Swift validation, ordering, conflict analysis, and starter-kit engine
/// for multi-step Quick Action Macros.
public enum QuickActionMacroEngine: Sendable {
    public static let maxStepsPerMacro = 6
    public static let maxSavedMacros = 24

    /// Returns a deterministic safe execution order for `steps`:
    /// non-removing metadata steps (`applyLabel`, `markRead`/`markUnread`, `star`,
    /// `pin`, `muteThread`, `followUpDays`) always run before folder-moving or
    /// hiding steps (`snooze*`, `archive`, `moveToInbox`, `moveToTrash`), while
    /// preserving relative order within each phase.
    public static func executionOrder(for steps: [QuickActionStep]) -> [QuickActionStep] {
        var metadataSteps: [QuickActionStep] = []
        var hidingOrMovingSteps: [QuickActionStep] = []
        metadataSteps.reserveCapacity(steps.count)
        for step in steps {
            let normalized = QuickActionStep(id: step.id, kind: step.kind.normalized())
            if normalized.kind.isFolderMoveOrHide {
                hidingOrMovingSteps.append(normalized)
            } else {
                metadataSteps.append(normalized)
            }
        }
        return metadataSteps + hidingOrMovingSteps
    }

    /// Detects mutually exclusive step pairs inside a macro.
    public static func conflicts(in steps: [QuickActionStep]) -> [QuickActionMacroConflict] {
        let kinds = steps.map(\.kind)
        let hasRead = kinds.contains(.markRead)
        let hasUnread = kinds.contains(.markUnread)
        let hasArchive = kinds.contains(.archive)
        let hasInbox = kinds.contains(.moveToInbox)
        let hasTrash = kinds.contains(.moveToTrash)

        var found: [QuickActionMacroConflict] = []
        if hasRead && hasUnread {
            found.append(.readUnreadConflict)
        }
        if hasArchive && hasTrash {
            found.append(.archiveTrashConflict)
        }
        if hasArchive && hasInbox {
            found.append(.archiveInboxConflict)
        }
        if hasInbox && hasTrash {
            found.append(.inboxTrashConflict)
        }
        return found
    }

    /// Validates a macro draft against structural limits, empty fields, capacity,
    /// and conflicting step pairs.
    public static func validate(
        _ macro: QuickActionMacro,
        existingCount: Int? = nil,
        isNew: Bool = false
    ) -> QuickActionMacroValidationResult {
        var issues: [QuickActionMacroValidationIssue] = []

        if macro.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append(.emptyName)
        }
        if macro.steps.isEmpty {
            issues.append(.noSteps)
        } else if macro.steps.count > maxStepsPerMacro {
            issues.append(.tooManySteps(max: maxStepsPerMacro))
        }

        let hasEmptyLabel = macro.steps.contains { step in
            if case .applyLabel(let labelName) = step.kind {
                return labelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            return false
        }
        if hasEmptyLabel {
            issues.append(.emptyLabelName)
        }

        if isNew, let existingCount, existingCount >= maxSavedMacros {
            issues.append(.macroLimitReached(max: maxSavedMacros))
        }

        let detectedConflicts = conflicts(in: macro.steps)
        for conflict in detectedConflicts {
            issues.append(.conflict(conflict))
        }

        return QuickActionMacroValidationResult(
            issues: issues,
            conflicts: detectedConflicts,
            hasDestructiveStep: macro.hasDestructiveStep
        )
    }

    /// Returns a normalized copy of `macro` with trimmed name and clamped step parameters.
    public static func normalized(_ macro: QuickActionMacro) -> QuickActionMacro {
        var copy = macro
        copy.name = macro.name.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.steps = macro.steps.map { QuickActionStep(id: $0.id, kind: $0.kind.normalized()) }
        return copy
    }

    /// Computes next local calendar day at 09:00:00.
    public static func tomorrowMorningDate(
        relativeTo now: Date = Date(),
        calendar: Calendar = .current
    ) -> Date {
        let startOfToday = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday)
            ?? now.addingTimeInterval(86_400)
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    /// Four curated bilingual starter macros for out-of-the-box triage.
    public static func builtInStarterMacros(
        localeCode: String = "en",
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [QuickActionMacro] {
        [
            QuickActionMacro(
                id: "builtin.bill_filed",
                name: QuickActionMacroL10n.string("macro.builtin.bill_filed", localeCode: localeCode),
                systemImage: "archivebox.fill",
                accentToken: .success,
                steps: [
                    QuickActionStep(id: "builtin.bill_filed.1", kind: .applyLabel(labelName: "Finance")),
                    QuickActionStep(id: "builtin.bill_filed.2", kind: .markRead),
                    QuickActionStep(id: "builtin.bill_filed.3", kind: .archive),
                ],
                isBuiltIn: true,
                createdAtTs: nowTs
            ),
            QuickActionMacro(
                id: "builtin.handle_tomorrow",
                name: QuickActionMacroL10n.string("macro.builtin.handle_tomorrow", localeCode: localeCode),
                systemImage: "sunrise.fill",
                accentToken: .star,
                steps: [
                    QuickActionStep(id: "builtin.handle_tomorrow.1", kind: .star),
                    QuickActionStep(id: "builtin.handle_tomorrow.2", kind: .snoozeTomorrowMorning),
                ],
                isBuiltIn: true,
                createdAtTs: nowTs
            ),
            QuickActionMacro(
                id: "builtin.delegate_track",
                name: QuickActionMacroL10n.string("macro.builtin.delegate_track", localeCode: localeCode),
                systemImage: "clock.badge.checkmark",
                accentToken: .ai,
                steps: [
                    QuickActionStep(id: "builtin.delegate_track.1", kind: .markRead),
                    QuickActionStep(id: "builtin.delegate_track.2", kind: .star),
                    QuickActionStep(id: "builtin.delegate_track.3", kind: .followUpDays(days: 3)),
                ],
                isBuiltIn: true,
                createdAtTs: nowTs
            ),
            QuickActionMacro(
                id: "builtin.silence_noise",
                name: QuickActionMacroL10n.string("macro.builtin.silence_noise", localeCode: localeCode),
                systemImage: "bell.slash.fill",
                accentToken: .warning,
                steps: [
                    QuickActionStep(id: "builtin.silence_noise.1", kind: .muteThread),
                    QuickActionStep(id: "builtin.silence_noise.2", kind: .markRead),
                    QuickActionStep(id: "builtin.silence_noise.3", kind: .archive),
                ],
                isBuiltIn: true,
                createdAtTs: nowTs
            ),
        ]
    }
}

/// Thread-safe persistence store for quick action macros using `UserDefaults`
/// in standard mode and strict in-memory isolation during `--demo`.
public final class QuickActionMacroStore: @unchecked Sendable {
    public static let defaultsKey = "plume.triage.quick_macros.v1"

    private let defaults: UserDefaults
    public let isDemoMode: Bool
    private let localeCode: String
    private let lock: OSAllocatedUnfairLock<[QuickActionMacro]>

    public init(
        defaults: UserDefaults = .standard,
        isDemoMode: Bool = false,
        localeCode: String = "en"
    ) {
        self.defaults = defaults
        self.isDemoMode = isDemoMode
        self.localeCode = localeCode

        let initial: [QuickActionMacro]
        if isDemoMode {
            initial = QuickActionMacroEngine.builtInStarterMacros(localeCode: localeCode)
        } else if let data = defaults.data(forKey: Self.defaultsKey),
                  let decoded = try? JSONDecoder().decode([QuickActionMacro].self, from: data) {
            initial = decoded.map(QuickActionMacroEngine.normalized)
        } else {
            initial = QuickActionMacroEngine.builtInStarterMacros(localeCode: localeCode)
        }
        self.lock = OSAllocatedUnfairLock(initialState: initial)
    }

    public func allMacros() -> [QuickActionMacro] {
        lock.withLock { $0 }
    }

    @discardableResult
    public func save(_ macro: QuickActionMacro) -> QuickActionMacroValidationResult {
        let normalizedMacro = QuickActionMacroEngine.normalized(macro)
        return lock.withLock { state in
            let existingIndex = state.firstIndex(where: { $0.id == normalizedMacro.id })
            let validation = QuickActionMacroEngine.validate(
                normalizedMacro,
                existingCount: state.count,
                isNew: existingIndex == nil
            )
            guard validation.isValid else {
                return validation
            }
            if let existingIndex {
                state[existingIndex] = normalizedMacro
            } else {
                state.append(normalizedMacro)
            }
            persistLocked(state)
            return validation
        }
    }

    @discardableResult
    public func delete(id: String) -> Bool {
        lock.withLock { state in
            let before = state.count
            state.removeAll { $0.id == id }
            let changed = state.count != before
            if changed {
                persistLocked(state)
            }
            return changed
        }
    }

    @discardableResult
    public func duplicate(id: String, localeCode: String? = nil) -> QuickActionMacro? {
        let resolvedLocale = localeCode ?? self.localeCode
        return lock.withLock { state in
            guard state.count < QuickActionMacroEngine.maxSavedMacros,
                  let source = state.first(where: { $0.id == id }) else {
                return nil
            }
            let suffix = QuickActionMacroL10n.string("macro.builtin.copy_suffix", localeCode: resolvedLocale)
            let copiedSteps = source.steps.map { QuickActionStep(kind: $0.kind) }
            let copy = QuickActionMacro(
                id: UUID().uuidString,
                name: "\(source.name) (\(suffix))",
                systemImage: source.systemImage,
                accentToken: source.accentToken,
                steps: copiedSteps,
                isBuiltIn: false,
                createdAtTs: Int64(Date().timeIntervalSince1970)
            )
            state.append(copy)
            persistLocked(state)
            return copy
        }
    }

    @discardableResult
    public func resetToDefaults(localeCode: String? = nil) -> [QuickActionMacro] {
        let resolvedLocale = localeCode ?? self.localeCode
        return lock.withLock { state in
            let starters = QuickActionMacroEngine.builtInStarterMacros(localeCode: resolvedLocale)
            state = starters
            if !isDemoMode {
                defaults.removeObject(forKey: Self.defaultsKey)
            }
            return starters
        }
    }

    private func persistLocked(_ macros: [QuickActionMacro]) {
        guard !isDemoMode else { return }
        if let data = try? JSONEncoder().encode(macros) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }
}
