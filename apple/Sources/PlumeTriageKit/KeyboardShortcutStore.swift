import Foundation
import PlumeModels
import Observation

/// Observable store managing the active keymap preset, custom overrides, conflict detection,
/// JSON portability, and strict `--demo` memory isolation.
@MainActor
@Observable
public final class KeyboardShortcutStore {
    public static let shared = KeyboardShortcutStore()
    public static let presetDefaultsKey = "plume.keyboardShortcuts.preset.v1"
    public static let overridesDefaultsKey = "plume.keyboardShortcuts.overrides.v1"

    private let userDefaults: UserDefaults
    public private(set) var isDemoMode: Bool
    private var hasMutatedDemoState: Bool = false
    private var hasSeededDemoShowcase: Bool = false

    public private(set) var activePreset: KeymapPreset {
        didSet {
            guard oldValue != activePreset else { return }
            if isDemoMode {
                hasMutatedDemoState = true
            } else {
                userDefaults.set(activePreset.rawValue, forKey: Self.presetDefaultsKey)
            }
        }
    }

    public private(set) var overrides: [KeyboardActionId: KeyBindingCombo] {
        didSet {
            guard oldValue != overrides else { return }
            if isDemoMode {
                hasMutatedDemoState = true
            } else {
                Self.saveOverrides(overrides, to: userDefaults)
            }
        }
    }

    public init(
        userDefaults: UserDefaults = .standard,
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo")
    ) {
        self.userDefaults = userDefaults
        self.isDemoMode = isDemoMode
        if isDemoMode {
            self.activePreset = .plumeDefault
            self.overrides = [:]
        } else {
            self.activePreset = Self.loadPreset(from: userDefaults)
            self.overrides = Self.loadOverrides(from: userDefaults)
        }
    }

    /// Switches into in-memory demo mode without reading or mutating `UserDefaults`.
    public func configureDemoModeIfNeeded(isDemo: Bool) {
        guard isDemo else { return }
        if !isDemoMode {
            isDemoMode = true
            hasMutatedDemoState = false
            hasSeededDemoShowcase = false
            activePreset = .plumeDefault
            overrides = [:]
            hasMutatedDemoState = false
        }
        seedDemoShowcaseIfNeeded()
    }

    /// Seeds realistic non-conflicting demo customizations once when running in `--demo` mode.
    public func seedDemoShowcaseIfNeeded() {
        guard isDemoMode, !hasMutatedDemoState, !hasSeededDemoShowcase, overrides.isEmpty else { return }
        hasSeededDemoShowcase = true
        overrides = [
            .snooze: KeyBindingCombo(key: "b"),
            .aiSummary: KeyBindingCombo(key: "s", modifiers: [.option]),
        ]
        hasMutatedDemoState = false
    }

    public var resolvedBindings: [KeyboardActionId: KeyBindingCombo] {
        KeyboardShortcutEngine.resolveBindings(preset: activePreset, overrides: overrides)
    }

    public var conflicts: [ShortcutConflict] {
        KeyboardShortcutEngine.detectConflicts(bindings: resolvedBindings)
    }

    public var customizedCount: Int {
        KeyboardShortcutEngine.customizedCount(current: resolvedBindings, preset: activePreset)
    }

    public func effectiveCombo(for actionId: KeyboardActionId) -> KeyBindingCombo {
        if let combo = resolvedBindings[actionId] {
            return combo
        }
        return KeyboardShortcutEngine.presetBindings(for: .plumeDefault)[actionId]
            ?? KeyBindingCombo(key: "?")
    }

    public func isCustomized(_ actionId: KeyboardActionId) -> Bool {
        guard let presetCombo = KeyboardShortcutEngine.presetBindings(for: activePreset)[actionId] else {
            return false
        }
        return effectiveCombo(for: actionId).normalizedSignature != presetCombo.normalizedSignature
    }

    public func applyPreset(_ preset: KeymapPreset) {
        activePreset = preset
        overrides = [:]
    }

    public func setBinding(_ combo: KeyBindingCombo, for actionId: KeyboardActionId) {
        let normalized = KeyBindingCombo(key: combo.key, modifiers: combo.modifiers)
        guard !normalized.key.isEmpty, normalized.key != "escape" else { return }
        let presetDefault = KeyboardShortcutEngine.presetBindings(for: activePreset)[actionId]
        var next = overrides
        if presetDefault?.normalizedSignature == normalized.normalizedSignature {
            next.removeValue(forKey: actionId)
        } else {
            next[actionId] = normalized
        }
        overrides = next
    }

    public func resetAction(_ actionId: KeyboardActionId) {
        var next = overrides
        next.removeValue(forKey: actionId)
        overrides = next
    }

    public func resetAll() {
        overrides = [:]
    }

    public func swapConflict(_ actionA: KeyboardActionId, with actionB: KeyboardActionId) {
        guard actionA != actionB else { return }
        var resolved = resolvedBindings
        KeyboardShortcutEngine.swapBindings(actionA: actionA, actionB: actionB, in: &resolved)
        let defaults = KeyboardShortcutEngine.presetBindings(for: activePreset)
        var next = overrides
        for action in [actionA, actionB] {
            if let swapped = resolved[action],
               defaults[action]?.normalizedSignature != swapped.normalizedSignature {
                next[action] = swapped
            } else {
                next.removeValue(forKey: action)
            }
        }
        overrides = next
    }

    public func exportData() throws -> Data {
        try KeyboardShortcutEngine.exportJSON(preset: activePreset, overrides: overrides)
    }

    public func importData(_ data: Data) throws {
        let imported = try KeyboardShortcutEngine.importJSON(data: data)
        activePreset = imported.preset
        overrides = imported.overrides
    }

    // MARK: - Persistence Helpers

    private static func loadPreset(from defaults: UserDefaults) -> KeymapPreset {
        guard let raw = defaults.string(forKey: presetDefaultsKey),
              let preset = KeymapPreset(rawValue: raw) else {
            return .plumeDefault
        }
        return preset
    }

    private static func loadOverrides(from defaults: UserDefaults) -> [KeyboardActionId: KeyBindingCombo] {
        guard let data = defaults.data(forKey: overridesDefaultsKey),
              let decoded = try? JSONDecoder().decode([String: KeyBindingCombo].self, from: data) else {
            return [:]
        }
        var mapped: [KeyboardActionId: KeyBindingCombo] = [:]
        for (rawKey, combo) in decoded {
            if let action = KeyboardActionId(rawValue: rawKey) {
                mapped[action] = combo
            }
        }
        return mapped
    }

    private static func saveOverrides(
        _ overrides: [KeyboardActionId: KeyBindingCombo],
        to defaults: UserDefaults
    ) {
        let rawOverrides = Dictionary(uniqueKeysWithValues: overrides.map { ($0.key.rawValue, $0.value) })
        guard let data = try? JSONEncoder().encode(rawOverrides) else { return }
        defaults.set(data, forKey: overridesDefaultsKey)
    }
}
