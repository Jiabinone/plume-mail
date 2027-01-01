import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Test func triageSprintActionBarPartitionsPrimaryAndSecondaryActionsCleanly() {
    let en = TriageSprintActionBarModel.descriptors(isStarred: false, canUndo: true, localeCode: "en")
    #expect(en.primary.count == 6)
    #expect(en.secondary.count == 2)

    #expect(en.primary.map(\.kind) == [.archive, .markRead, .snooze, .toggleStar, .reply, .delete])
    #expect(en.primary.map(\.keycap) == ["E", "U", "H", "S", "R", "D"])
    #expect(en.primary.allSatisfy { $0.tier == .primaryTriage && $0.isEnabled })
    #expect(en.primary.first?.isProminent == true)
    #expect(en.primary.dropFirst().allSatisfy { !$0.isProminent })
    #expect(en.primary.last?.isDestructive == true)
    #expect(en.primary.dropLast().allSatisfy { !$0.isDestructive })

    #expect(en.secondary.map(\.kind) == [.skip, .undo])
    #expect(en.secondary.map(\.keycap) == ["Space", "Z"])
    #expect(en.secondary.allSatisfy { $0.tier == .deckControls && !$0.isProminent && !$0.isDestructive })
    #expect(en.secondary.allSatisfy { $0.isEnabled })

    let zh = TriageSprintActionBarModel.descriptors(isStarred: false, canUndo: false, localeCode: "zh-Hans")
    #expect(zh.primary.map(\.label) == ["归档", "标为已读", "稍后提醒", "星标", "回复", "删除"])
    #expect(zh.secondary.map(\.label) == ["跳过", "撤销"])
}

@Test func triageSprintActionBarTogglesStarLabelAndUndoAvailability() {
    let unstarredCannotUndo = TriageSprintActionBarModel.descriptors(isStarred: false, canUndo: false, localeCode: "en")
    let starDesc = unstarredCannotUndo.primary.first { $0.kind == .toggleStar }
    let undoDisabledDesc = unstarredCannotUndo.secondary.first { $0.kind == .undo }
    #expect(starDesc?.label == "Star")
    #expect(starDesc?.icon == "star")
    #expect(undoDisabledDesc?.isEnabled == false)

    let starredCanUndo = TriageSprintActionBarModel.descriptors(isStarred: true, canUndo: true, localeCode: "zh-Hans")
    let unstarDesc = starredCanUndo.primary.first { $0.kind == .toggleStar }
    let undoEnabledDesc = starredCanUndo.secondary.first { $0.kind == .undo }
    #expect(unstarDesc?.label == "取消星标")
    #expect(unstarDesc?.icon == "star.fill")
    #expect(undoEnabledDesc?.isEnabled == true)
}

@Test func triageSprintActionBarEnforcesSingleLineKeycapInvariants() {
    let pair = TriageSprintActionBarModel.descriptors(isStarred: false, canUndo: true, localeCode: "en")
    let allKeycaps = (pair.primary + pair.secondary).map(\.keycap) + ["Esc", "ESC", "Tab", "Return", "⌃⌘L", "⌥⌘R"]
    for keycap in allKeycaps {
        #expect(TriageSprintActionBarModel.isSingleLineKeycap(keycap), "Expected single-line keycap for '\(keycap)'")
    }

    #expect(!TriageSprintActionBarModel.isSingleLineKeycap(""))
    #expect(!TriageSprintActionBarModel.isSingleLineKeycap("   "))
    #expect(!TriageSprintActionBarModel.isSingleLineKeycap("Space\n"))
    #expect(!TriageSprintActionBarModel.isSingleLineKeycap("Sp\nac\ne"))
    #expect(!TriageSprintActionBarModel.isSingleLineKeycap(" Space "))
}

@Test func triageSprintL10nIncludesSymmetricEscExitAndDeckGroupLabels() {
    #expect(Set(TriageSprintL10n.enTable.keys) == Set(TriageSprintL10n.zhHansTable.keys))
    #expect(TriageSprintL10n.string("sprint.hint.esc_exit", localeCode: "en") == "Exit sprint")
    #expect(TriageSprintL10n.string("sprint.hint.esc_exit", localeCode: "zh-Hans") == "退出冲刺")
    #expect(TriageSprintL10n.string("sprint.action.deck_group_label", localeCode: "en") == "Deck controls")
    #expect(TriageSprintL10n.string("sprint.action.deck_group_label", localeCode: "zh-Hans") == "卡片控制")
}

@Test func launchOptionsParsesOpenTriageSprintFromCliAndEnvironment() {
    let defaults = PlumeLaunchOptions.parse(arguments: ["PlumeApp"], environment: [:])
    #expect(defaults.openTriageSprint == false)

    let fromCli = PlumeLaunchOptions.parse(arguments: ["PlumeApp", "--open-triage-sprint"], environment: [:])
    #expect(fromCli.openTriageSprint == true)

    let fromEnvTrue = PlumeLaunchOptions.parse(arguments: ["PlumeApp"], environment: ["PLUME_OPEN_TRIAGE_SPRINT": "1"])
    #expect(fromEnvTrue.openTriageSprint == true)

    let fromEnvYes = PlumeLaunchOptions.parse(arguments: ["PlumeApp"], environment: ["PLUME_OPEN_TRIAGE_SPRINT": "yes"])
    #expect(fromEnvYes.openTriageSprint == true)

    let fromEnvFalse = PlumeLaunchOptions.parse(arguments: ["PlumeApp"], environment: ["PLUME_OPEN_TRIAGE_SPRINT": "0"])
    #expect(fromEnvFalse.openTriageSprint == false)
}

@Test func triageSprintSnoozeActionAndPresetsSupportSharedPopoverShortcuts() {
    for locale in ["en", "zh-Hans"] {
        let model = TriageSprintActionBarModel.descriptors(isStarred: false, canUndo: false, localeCode: locale)
        let snooze = model.primary.first { $0.kind == .snooze }
        #expect(snooze != nil)
        #expect(snooze?.keycap == "H")
        #expect(snooze?.isEnabled == true)
        #expect(snooze?.tier == .primaryTriage)

        let presets = TriageSprintSnoozePreset.allCases
        #expect(!presets.isEmpty)
        #expect(presets.count <= 9)
        for preset in presets {
            let title = preset.localizedTitle(localeCode: locale).trimmingCharacters(in: .whitespacesAndNewlines)
            #expect(!title.isEmpty)
        }
    }
}
