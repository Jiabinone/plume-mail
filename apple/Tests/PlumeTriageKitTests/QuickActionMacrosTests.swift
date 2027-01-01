import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Suite("QuickActionMacros")
struct QuickActionMacrosTests {
    @Test("Execution order puts metadata steps before folder moves and hiding steps")
    func executionOrderSafetyNormalization() {
        let rawSteps: [QuickActionStep] = [
            QuickActionStep(id: "s1", kind: .archive),
            QuickActionStep(id: "s2", kind: .markRead),
            QuickActionStep(id: "s3", kind: .snoozeTomorrowMorning),
            QuickActionStep(id: "s4", kind: .applyLabel(labelName: "  Finance  ")),
            QuickActionStep(id: "s5", kind: .star),
            QuickActionStep(id: "s6", kind: .followUpDays(days: 3)),
        ]

        let ordered = QuickActionMacroEngine.executionOrder(for: rawSteps)
        #expect(ordered.map(\.id) == ["s2", "s4", "s5", "s6", "s1", "s3"])
        #expect(ordered[1].kind == .applyLabel(labelName: "Finance"))
    }

    @Test("Execution order preserves relative order for all metadata and hiding combinations")
    func executionOrderPreservesAllMetadataFirst() {
        let rawSteps: [QuickActionStep] = [
            QuickActionStep(id: "1", kind: .moveToTrash),
            QuickActionStep(id: "2", kind: .pin),
            QuickActionStep(id: "3", kind: .snoozeHours(hours: 999)),
            QuickActionStep(id: "4", kind: .muteThread),
            QuickActionStep(id: "5", kind: .moveToInbox),
            QuickActionStep(id: "6", kind: .markUnread),
        ]

        let ordered = QuickActionMacroEngine.executionOrder(for: rawSteps)
        #expect(ordered.map(\.id) == ["2", "4", "6", "1", "3", "5"])
        #expect(ordered[4].kind == .snoozeHours(hours: 168))
    }

    @Test("Conflict detection catches incompatible step pairs")
    func conflictDetection() {
        let readUnread = QuickActionMacroEngine.conflicts(in: [
            QuickActionStep(kind: .markRead),
            QuickActionStep(kind: .star),
            QuickActionStep(kind: .markUnread),
        ])
        #expect(readUnread == [.readUnreadConflict])

        let archiveTrash = QuickActionMacroEngine.conflicts(in: [
            QuickActionStep(kind: .archive),
            QuickActionStep(kind: .moveToTrash),
        ])
        #expect(archiveTrash == [.archiveTrashConflict])

        let archiveInbox = QuickActionMacroEngine.conflicts(in: [
            QuickActionStep(kind: .archive),
            QuickActionStep(kind: .moveToInbox),
        ])
        #expect(archiveInbox == [.archiveInboxConflict])

        let inboxTrash = QuickActionMacroEngine.conflicts(in: [
            QuickActionStep(kind: .moveToInbox),
            QuickActionStep(kind: .moveToTrash),
        ])
        #expect(inboxTrash == [.inboxTrashConflict])

        let valid = QuickActionMacroEngine.conflicts(in: [
            QuickActionStep(kind: .applyLabel(labelName: "Work")),
            QuickActionStep(kind: .markRead),
            QuickActionStep(kind: .star),
            QuickActionStep(kind: .archive),
        ])
        #expect(valid.isEmpty)
    }

    @Test("Validation enforces name, step bounds, label name, macro cap, and destructive flag")
    func validationLimitsAndDestructiveDetection() {
        let emptyNameDraft = QuickActionMacro(
            name: "   ",
            steps: [QuickActionStep(kind: .markRead)]
        )
        let emptyNameResult = QuickActionMacroEngine.validate(emptyNameDraft)
        #expect(!emptyNameResult.isValid)
        #expect(emptyNameResult.issues.contains(.emptyName))
        #expect(!emptyNameResult.hasDestructiveStep)

        let zeroSteps = QuickActionMacro(name: "Empty", steps: [])
        #expect(QuickActionMacroEngine.validate(zeroSteps).issues.contains(.noSteps))

        let sevenSteps = (0..<7).map { _ in QuickActionStep(kind: .star) }
        let tooMany = QuickActionMacro(name: "Too Many", steps: sevenSteps)
        #expect(
            QuickActionMacroEngine.validate(tooMany).issues.contains(
                .tooManySteps(max: QuickActionMacroEngine.maxStepsPerMacro)
            )
        )

        let emptyLabel = QuickActionMacro(
            name: "Label",
            steps: [QuickActionStep(kind: .applyLabel(labelName: "   "))]
        )
        #expect(QuickActionMacroEngine.validate(emptyLabel).issues.contains(.emptyLabelName))

        let destructive = QuickActionMacro(
            name: "Purge",
            steps: [
                QuickActionStep(kind: .markRead),
                QuickActionStep(kind: .moveToTrash),
            ]
        )
        let destructiveResult = QuickActionMacroEngine.validate(
            destructive,
            existingCount: QuickActionMacroEngine.maxSavedMacros,
            isNew: true
        )
        #expect(destructiveResult.hasDestructiveStep)
        #expect(destructiveResult.issues.contains(.macroLimitReached(max: QuickActionMacroEngine.maxSavedMacros)))
    }

    @Test("Parameter clamping bounds snooze hours and follow-up days")
    func parameterClamping() {
        #expect(QuickActionStepKind.snoozeHours(hours: 0).normalized() == .snoozeHours(hours: 1))
        #expect(QuickActionStepKind.snoozeHours(hours: 500).normalized() == .snoozeHours(hours: 168))
        #expect(QuickActionStepKind.followUpDays(days: -2).normalized() == .followUpDays(days: 1))
        #expect(QuickActionStepKind.followUpDays(days: 90).normalized() == .followUpDays(days: 30))
    }

    @Test("Tomorrow morning date resolves to next local calendar day at 09:00")
    func tomorrowMorningCalculation() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Shanghai"))

        let evening = try #require(
            calendar.date(from: DateComponents(year: 2027, month: 1, day: 31, hour: 23, minute: 45))
        )
        let wake = QuickActionMacroEngine.tomorrowMorningDate(relativeTo: evening, calendar: calendar)
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: wake)

        #expect(comps.year == 2027)
        #expect(comps.month == 2)
        #expect(comps.day == 1)
        #expect(comps.hour == 9)
        #expect(comps.minute == 0)
        #expect(comps.second == 0)
    }

    @Test("Store persists CRUD round-trip and isolates demo mode in memory")
    func storePersistenceAndDemoIsolation() throws {
        let suiteName = "plume.tests.quick_macros.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let liveStore = QuickActionMacroStore(defaults: defaults, isDemoMode: false, localeCode: "en")
        #expect(liveStore.allMacros().count == 4)

        let custom = QuickActionMacro(
            id: "custom.receipt",
            name: "  Receipt Filed  ",
            systemImage: "doc.text.fill",
            accentToken: .primary,
            steps: [
                QuickActionStep(kind: .applyLabel(labelName: "Receipts")),
                QuickActionStep(kind: .markRead),
                QuickActionStep(kind: .archive),
            ]
        )
        let saveResult = liveStore.save(custom)
        #expect(saveResult.isValid)

        let reloaded = QuickActionMacroStore(defaults: defaults, isDemoMode: false, localeCode: "en")
        #expect(reloaded.allMacros().count == 5)
        let loadedCustom = try #require(reloaded.allMacros().first(where: { $0.id == "custom.receipt" }))
        #expect(loadedCustom.name == "Receipt Filed")

        let duplicated = try #require(reloaded.duplicate(id: "custom.receipt", localeCode: "en"))
        #expect(duplicated.name == "Receipt Filed (Copy)")
        #expect(reloaded.allMacros().count == 6)

        // Demo mode mutations must never touch UserDefaults
        let demoStore = QuickActionMacroStore(defaults: defaults, isDemoMode: true, localeCode: "zh-Hans")
        #expect(demoStore.allMacros().count == 4)
        #expect(demoStore.allMacros().first?.name == "账单归档")
        let demoCustom = QuickActionMacro(
            id: "demo.only",
            name: "Demo Only",
            steps: [QuickActionStep(kind: .star)]
        )
        #expect(demoStore.save(demoCustom).isValid)
        #expect(demoStore.allMacros().count == 5)
        #expect(demoStore.delete(id: "builtin.silence_noise"))
        #expect(demoStore.allMacros().count == 4)

        // Live store remains untouched by demo store
        let afterDemoLive = QuickActionMacroStore(defaults: defaults, isDemoMode: false, localeCode: "en")
        #expect(afterDemoLive.allMacros().count == 6)
        #expect(!afterDemoLive.allMacros().contains(where: { $0.id == "demo.only" }))

        // Reset restores 4 starter macros and clears custom defaults key
        let reset = afterDemoLive.resetToDefaults(localeCode: "en")
        #expect(reset.count == 4)
        #expect(defaults.data(forKey: QuickActionMacroStore.defaultsKey) == nil)
    }

    @Test("QuickActionMacroL10n has 100% EN and ZH-Hans key and placeholder parity")
    func localizationParity() {
        let enKeys = Set(QuickActionMacroL10n.enTable.keys)
        let zhKeys = Set(QuickActionMacroL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        for key in enKeys {
            let enVal = QuickActionMacroL10n.enTable[key] ?? ""
            let zhVal = QuickActionMacroL10n.zhHansTable[key] ?? ""
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(placeholders(in: enVal) == placeholders(in: zhVal))
        }
    }

    private func placeholders(in template: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "%(?:lld|@|d|f)") else {
            return []
        }
        let range = NSRange(template.startIndex..<template.endIndex, in: template)
        return regex.matches(in: template, range: range).compactMap { match in
            Range(match.range, in: template).map { String(template[$0]) }
        }
    }
}
