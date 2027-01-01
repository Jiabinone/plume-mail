import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeTriageKit

@Test func messageSummaryDecodesMutedAndDefaultsMissingToFalse() throws {
    let mutedJson = """
    {
      "id": "gmail:INBOX:201",
      "account_id": "gmail",
      "folder_path": "INBOX",
      "uid": 201,
      "thread_id": "thread-muted-1",
      "subject": "Long noisy reply-all thread",
      "from": {"name": "Team", "address": "team@example.com"},
      "to": [{"name": "Alice", "address": "alice@example.com"}],
      "date_ts": 1735276800,
      "snippet": "Sounds good!",
      "is_read": true,
      "is_starred": false,
      "is_draft": false,
      "has_attachments": false,
      "needs_reply": false,
      "is_muted": true
    }
    """.data(using: .utf8)!

    let mutedSummary = try JSONDecoder().decode(MessageSummary.self, from: mutedJson)
    #expect(mutedSummary.isMuted == true)

    let legacyJson = """
    {
      "id": "gmail:INBOX:202",
      "account_id": "gmail",
      "folder_path": "INBOX",
      "uid": 202,
      "thread_id": "thread-normal-1",
      "subject": "Regular message without is_muted key",
      "from": {"name": "Bob", "address": "bob@example.com"},
      "to": [{"name": "Alice", "address": "alice@example.com"}],
      "date_ts": 1735276900,
      "snippet": "Hello",
      "is_read": false,
      "is_starred": false,
      "is_draft": false,
      "has_attachments": false,
      "needs_reply": false
    }
    """.data(using: .utf8)!

    let legacySummary = try JSONDecoder().decode(MessageSummary.self, from: legacyJson)
    #expect(legacySummary.isMuted == false)
}

@Test func launchOptionsParsesOpenShortcutsFlagAndEnv() {
    let defaultOpts = PlumeLaunchOptions.parse(arguments: ["PlumeApp"], environment: [:])
    #expect(defaultOpts.openShortcuts == false)

    let flagOpts = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp", "--demo", "--open-shortcuts"],
        environment: [:]
    )
    #expect(flagOpts.openShortcuts == true)
    #expect(flagOpts.demoMode == true)

    let envOpts = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp"],
        environment: ["PLUME_OPEN_SHORTCUTS": "1"]
    )
    #expect(envOpts.openShortcuts == true)
}

@Test func searchQueryParserHandlesMutedOperatorAndChipRoundtrip() {
    let raw = #"is:muted label:"Q4 Launch" roadmap"#
    let parsed = SearchQueryParser.parse(raw)
    #expect(parsed.isMuted == true)
    #expect(parsed.labels == ["Q4 Launch"])
    #expect(parsed.textTerms == ["roadmap"])
    #expect(parsed.hasStructuredFilters == true)

    let roundtripped = parsed.toQueryString()
    #expect(roundtripped == #"is:muted label:"Q4 Launch" roadmap"#)

    let chips = SearchQueryParser.extractChips(from: parsed)
    let mutedChip = chips.first { $0.kind == .muted }
    #expect(mutedChip != nil)
    #expect(mutedChip?.id == "is:muted")
    #expect(mutedChip?.systemImage == "bell.slash.fill")
    #expect(mutedChip?.localizedLabel(localeCode: "en") == "Muted")
    #expect(mutedChip?.localizedLabel(localeCode: "zh-Hans") == "已静音")

    if let mutedChip {
        let afterRemove = SearchQueryParser.removingChip(mutedChip, from: roundtripped)
        #expect(afterRemove == #"label:"Q4 Launch" roadmap"#)

        let afterReapply = SearchQueryParser.applyingChip(mutedChip, to: afterRemove)
        #expect(afterReapply == #"is:muted label:"Q4 Launch" roadmap"#)

        let afterUpdateFalse = SearchQueryParser.updatingChip(mutedChip, newValue: "false", in: afterReapply)
        #expect(afterUpdateFalse == #"label:"Q4 Launch" roadmap"#)
    }
}

@Test func shortcutsCatalogReturnsLocalizedGroupsAndCustomOtpShortcut() {
    let customShortcut = "⇧⌥⌘V"
    let enGroups = ShortcutsCatalog.groups(localeCode: "en", otpShortcutDisplay: customShortcut)
    let zhGroups = ShortcutsCatalog.groups(localeCode: "zh-Hans", otpShortcutDisplay: "")

    #expect(enGroups.count == 4)
    #expect(zhGroups.count == 4)

    for group in enGroups {
        #expect(!group.title.isEmpty)
        #expect(!group.icon.isEmpty)
        #expect(!group.entries.isEmpty)
        for entry in group.entries {
            #expect(!entry.title.isEmpty)
            #expect(!entry.keys.isEmpty)
        }
    }

    for group in zhGroups {
        #expect(!group.title.isEmpty)
        #expect(!group.entries.isEmpty)
    }

    let enOtp = enGroups.flatMap(\.entries).first { $0.id == "shortcuts.item.otp_paste" }
    #expect(enOtp?.keys == [customShortcut])

    let zhOtp = zhGroups.flatMap(\.entries).first { $0.id == "shortcuts.item.otp_paste" }
    #expect(zhOtp?.keys == ["⌥⌃V"])

    #expect(enGroups[0].title != zhGroups[0].title)
}
