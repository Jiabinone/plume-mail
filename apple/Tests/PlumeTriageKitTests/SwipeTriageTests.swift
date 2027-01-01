import Foundation
import os
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Suite(.serialized)
struct SwipeTriageTests {
    @Test func configurationDefaultsCodableAndResolvedActions() throws {
        let defaults = SwipeTriageConfiguration.default
        #expect(defaults.leadingPrimary == .toggleRead)
        #expect(defaults.leadingSecondary == .none)
        #expect(defaults.trailingPrimary == .archive)
        #expect(defaults.trailingSecondary == .delete)
        #expect(defaults.allowsFullSwipe == true)

        #expect(defaults.resolvedActions(for: .leading) == [.toggleRead])
        #expect(defaults.resolvedActions(for: .trailing) == [.archive, .delete])
        #expect(defaults.hasAnyAction(for: .leading) == true)
        #expect(defaults.hasAnyAction(for: .trailing) == true)

        // Deduplicates when primary == secondary and strips .none
        let duplicateConfig = SwipeTriageConfiguration(
            leadingPrimary: .togglePin,
            leadingSecondary: .togglePin,
            trailingPrimary: .none,
            trailingSecondary: .snooze,
            allowsFullSwipe: false
        )
        #expect(duplicateConfig.resolvedActions(for: .leading) == [.togglePin])
        #expect(duplicateConfig.resolvedActions(for: .trailing) == [.snooze])

        // All .none disables an edge
        let disabledEdge = SwipeTriageConfiguration(
            leadingPrimary: .none,
            leadingSecondary: .none,
            trailingPrimary: .toggleStar,
            trailingSecondary: .none,
            allowsFullSwipe: false
        )
        #expect(disabledEdge.resolvedActions(for: .leading).isEmpty)
        #expect(disabledEdge.hasAnyAction(for: .leading) == false)
        #expect(disabledEdge.resolvedActions(for: .trailing) == [.toggleStar])

        // Codable round-trip
        let data = try JSONEncoder().encode(duplicateConfig)
        let decoded = try JSONDecoder().decode(SwipeTriageConfiguration.self, from: data)
        #expect(decoded == duplicateConfig)

        // Partial JSON falls back to default values
        let partialJson = Data("{\"allowsFullSwipe\":false}".utf8)
        let partial = try JSONDecoder().decode(SwipeTriageConfiguration.self, from: partialJson)
        #expect(partial.leadingPrimary == .toggleRead)
        #expect(partial.leadingSecondary == .none)
        #expect(partial.trailingPrimary == .archive)
        #expect(partial.trailingSecondary == .delete)
        #expect(partial.allowsFullSwipe == false)
    }

    @Test func actionMetadataCoversAllNineCases() {
        let all = SwipeTriageAction.allCases
        #expect(all.count == 9)
        #expect(Set(all.map(\.id)).count == 9)

        for action in all {
            #expect(!action.systemImage.isEmpty)
            #expect(action.isDestructive == (action == .delete))
            #expect(action.isActionable == (action != .none))
        }

        #expect(SwipeTriageAction.delete.tone == .danger)
        #expect(SwipeTriageAction.archive.tone == .ai)
        #expect(SwipeTriageAction.toggleStar.tone == .star)
        #expect(SwipeTriageAction.toggleRead.tone == .primary)
        #expect(SwipeTriageAction.none.tone == .neutral)
    }

    @Test func preferencesPersistInNormalModeAndIsolateDemoMode() throws {
        let suiteName = "plume.tests.swipeTriage.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            SwipeTriagePreferences.resetToDefault(defaults: defaults, isDemoMode: true, postNotification: false)
        }

        // Clean initial load returns default
        #expect(SwipeTriagePreferences.load(from: defaults, isDemoMode: false) == .default)

        // Save in normal mode writes JSON to defaultsKey and posts notification
        let custom = SwipeTriageConfiguration(
            leadingPrimary: .togglePin,
            leadingSecondary: .toggleStar,
            trailingPrimary: .snooze,
            trailingSecondary: .toggleNeedsReply,
            allowsFullSwipe: false
        )

        let notificationCount = OSAllocatedUnfairLock<Int>(initialState: 0)
        let observer = NotificationCenter.default.addObserver(
            forName: .plumeSwipeTriageConfigDidChange,
            object: nil,
            queue: nil
        ) { _ in
            notificationCount.withLock { $0 += 1 }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        SwipeTriagePreferences.save(custom, to: defaults, isDemoMode: false)
        #expect(notificationCount.withLock { $0 } == 1)
        #expect(defaults.data(forKey: SwipeTriagePreferences.defaultsKey) != nil)
        #expect(SwipeTriagePreferences.load(from: defaults, isDemoMode: false) == custom)

        // Demo mode never reads from or writes to UserDefaults
        let demoDefault = SwipeTriagePreferences.load(from: defaults, isDemoMode: true)
        #expect(demoDefault == .default)

        let demoEdited = SwipeTriageConfiguration(
            leadingPrimary: .muteThread,
            leadingSecondary: .none,
            trailingPrimary: .delete,
            trailingSecondary: .none,
            allowsFullSwipe: false
        )
        SwipeTriagePreferences.save(demoEdited, to: defaults, isDemoMode: true)
        #expect(notificationCount.withLock { $0 } == 2)
        // Demo in-memory state updated while normal UserDefaults stays untouched
        #expect(SwipeTriagePreferences.load(from: defaults, isDemoMode: true) == demoEdited)
        #expect(SwipeTriagePreferences.load(from: defaults, isDemoMode: false) == custom)

        // Reset in normal mode clears back to default
        SwipeTriagePreferences.resetToDefault(defaults: defaults, isDemoMode: false)
        #expect(notificationCount.withLock { $0 } == 3)
        #expect(SwipeTriagePreferences.load(from: defaults, isDemoMode: false) == .default)
        #expect(SwipeTriagePreferences.load(from: defaults, isDemoMode: true) == demoEdited)
    }

    @Test func l10nHasCompleteEnZhParityAndActionTitles() throws {
        let en = SwipeTriageL10n.en
        let zh = SwipeTriageL10n.zhHans

        #expect(!en.isEmpty)
        #expect(Set(en.keys) == Set(zh.keys))

        let placeholderRegex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|d|@|f)")
        for key in en.keys.sorted() {
            let enVal = en[key] ?? ""
            let zhVal = zh[key] ?? ""
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty en value for \(key)")
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty zh-Hans value for \(key)")

            let enMatches = placeholderRegex.numberOfMatches(in: enVal, range: NSRange(enVal.startIndex..., in: enVal))
            let zhMatches = placeholderRegex.numberOfMatches(in: zhVal, range: NSRange(zhVal.startIndex..., in: zhVal))
            #expect(enMatches == zhMatches, "Placeholder count mismatch for \(key)")
        }

        for action in SwipeTriageAction.allCases {
            let enTitle = action.localizedTitle(localeCode: "en")
            let zhTitle = action.localizedTitle(localeCode: "zh-CN")
            #expect(!enTitle.isEmpty)
            #expect(!zhTitle.isEmpty)
            #expect(enTitle != zhTitle)
        }
    }
}
