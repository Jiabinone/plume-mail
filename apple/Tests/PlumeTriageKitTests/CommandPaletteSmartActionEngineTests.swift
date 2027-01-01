import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeSmartActionUtcCalendar() -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    return cal
}

private func makeSmartActionDate(
    year: Int,
    month: Int,
    day: Int,
    hour: Int,
    minute: Int,
    second: Int = 0
) -> Date {
    var comps = DateComponents()
    comps.calendar = makeSmartActionUtcCalendar()
    comps.timeZone = TimeZone(secondsFromGMT: 0)!
    comps.year = year
    comps.month = month
    comps.day = day
    comps.hour = hour
    comps.minute = minute
    comps.second = second
    return comps.date!
}

private func decodeTestFolders(_ json: String) throws -> [FolderInfo] {
    try JSONDecoder().decode([FolderInfo].self, from: Data(json.utf8))
}

@Suite("Command Palette Smart Action Engine Tests")
struct CommandPaletteSmartActionEngineTests {
    // 2026-12-30 is Wednesday 10:00 UTC
    private let baseNow = makeSmartActionDate(year: 2026, month: 12, day: 30, hour: 10, minute: 0)
    private let cal = makeSmartActionUtcCalendar()

    private let sampleLabels: [MailLabel] = [
        MailLabel(id: "lbl-urgent", name: "Urgent", color: "red", position: 0, messageCount: 12),
        MailLabel(id: "lbl-urg-review", name: "Urgent Review", color: "orange", position: 1, messageCount: 4),
        MailLabel(id: "lbl-work", name: "Work", color: "indigo", position: 2, messageCount: 20),
        MailLabel(id: "lbl-invoice", name: "发票报销", color: "green", position: 3, messageCount: 7),
        MailLabel(id: "lbl-proj-a", name: "Project Alpha", color: "blue", position: 4, messageCount: 5),
        MailLabel(id: "lbl-proj-b", name: "Project Beta", color: "teal", position: 5, messageCount: 3),
        MailLabel(id: "lbl-proj-c", name: "Project Gamma", color: "purple", position: 6, messageCount: 2),
        MailLabel(id: "lbl-proj-d", name: "Project Delta", color: "pink", position: 7, messageCount: 1),
    ]

    private let sampleContacts: [ContactCandidate] = [
        ContactCandidate(
            email: "sarah.connor@acme.io",
            displayName: "Sarah Connor",
            interactionCount: 25,
            lastUsedTs: 1_798_000_000,
            isPinned: true
        ),
        ContactCandidate(
            email: "sarah.lee@partner.dev",
            displayName: "Sarah Lee",
            interactionCount: 8,
            lastUsedTs: 1_797_900_000,
            isPinned: false
        ),
        ContactCandidate(
            email: "alex.chen@gmail.com",
            displayName: "Alex Chen",
            interactionCount: 18,
            lastUsedTs: 1_798_100_000,
            isPinned: true
        ),
        ContactCandidate(
            email: "zhiyao.lin@studio.example.com",
            displayName: "林智尧 Lin Zhiyao",
            interactionCount: 20,
            lastUsedTs: 1_798_200_000,
            isPinned: false
        ),
        ContactCandidate(
            email: "s1@example.com",
            displayName: "Sam One",
            interactionCount: 4,
            lastUsedTs: 1_797_000_000
        ),
        ContactCandidate(
            email: "s2@example.com",
            displayName: "Sam Two",
            interactionCount: 3,
            lastUsedTs: 1_797_000_000
        ),
        ContactCandidate(
            email: "s3@example.com",
            displayName: "Sam Three",
            interactionCount: 2,
            lastUsedTs: 1_797_000_000
        ),
    ]

    private func makeSampleFolders() throws -> [FolderInfo] {
        try decodeTestFolders("""
        [
          {"account_id":"acct-1","path":"INBOX","display_name":"Inbox","special_use":"inbox","unread_count":3,"total_count":10},
          {"account_id":"acct-1","path":"Archive","display_name":"Archive","special_use":"archive","unread_count":0,"total_count":42},
          {"account_id":"acct-1","path":"Work/Projects","display_name":"Projects","special_use":"custom","unread_count":1,"total_count":8},
          {"account_id":"acct-1","path":"Work/Receipts","display_name":"Receipts","special_use":"custom","unread_count":0,"total_count":5},
          {"account_id":"acct-1","path":"Work/Reports","display_name":"Reports","special_use":"custom","unread_count":0,"total_count":4},
          {"account_id":"acct-1","path":"Work/Reviews","display_name":"Reviews","special_use":"custom","unread_count":0,"total_count":3},
          {"account_id":"acct-1","path":"Work/Roadmap","display_name":"Roadmap","special_use":"custom","unread_count":0,"total_count":2},
          {"account_id":"acct-2","path":"OtherFolder","display_name":"Projects Other","special_use":"custom","unread_count":0,"total_count":1}
        ]
        """)
    }

    // MARK: - 1. Snooze

    @Test func parsesEnglishAndChineseSnoozeQueries() throws {
        let context = CommandPaletteSmartActionTarget(
            hasSelection: true,
            selectionCount: 1,
            canSnoozeOrFollowUp: true,
            labels: sampleLabels,
            folders: try makeSampleFolders(),
            contacts: sampleContacts,
            selectedAccountId: "acct-1"
        )

        let fridayTwoPm = makeSmartActionDate(year: 2027, month: 1, day: 1, hour: 14, minute: 0)
        let twoHoursLater = makeSmartActionDate(year: 2026, month: 12, day: 30, hour: 12, minute: 0)
        let tomorrowNineAm = makeSmartActionDate(year: 2026, month: 12, day: 31, hour: 9, minute: 0)

        let cases: [(query: String, locale: String, expectedDate: Date)] = [
            ("snooze friday 2pm", "en", fridayTwoPm),
            ("SNOOZE:  2h", "en", twoHoursLater),
            ("later tomorrow 9am", "en", tomorrowNineAm),
            ("稍后 明天上午9点", "zh-Hans", tomorrowNineAm),
            ("延后：2小时后", "zh-Hans", twoHoursLater),
            ("稍后2小时后", "zh-Hans", twoHoursLater),
        ]

        for item in cases {
            let results = CommandPaletteSmartActionEngine.parse(
                query: item.query,
                context: context,
                now: baseNow,
                localeCode: item.locale,
                calendar: cal
            )
            #expect(results.count == 1, "Expected 1 snooze suggestion for '\(item.query)'")
            guard let first = results.first else { continue }
            if case .snooze(let date, _) = first.kind {
                #expect(date == item.expectedDate, "Date mismatch for '\(item.query)'")
            } else {
                Issue.record("Expected .snooze kind for '\(item.query)'")
            }
            #expect(!first.title.isEmpty)
            #expect(!first.subtitle.isEmpty)
            #expect(first.trailingMeta != nil)
        }
    }

    // MARK: - 2. Follow-up / Remind

    @Test func parsesEnglishAndChineseFollowUpQueries() throws {
        let context = CommandPaletteSmartActionTarget(
            hasSelection: true,
            selectionCount: 1,
            canSnoozeOrFollowUp: true,
            labels: sampleLabels,
            folders: try makeSampleFolders(),
            contacts: sampleContacts,
            selectedAccountId: "acct-1"
        )

        let threeDaysLater = makeSmartActionDate(year: 2027, month: 1, day: 2, hour: 10, minute: 0)
        let twoHoursLater = makeSmartActionDate(year: 2026, month: 12, day: 30, hour: 12, minute: 0)
        let tomorrowNineAm = makeSmartActionDate(year: 2026, month: 12, day: 31, hour: 9, minute: 0)

        let cases: [(query: String, locale: String, expectedDate: Date)] = [
            ("followup 3d", "en", threeDaysLater),
            ("follow-up tomorrow 9am", "en", tomorrowNineAm),
            ("remind me in 2h", "en", twoHoursLater),
            ("remind 3d", "en", threeDaysLater),
            ("跟进 3天后", "zh-Hans", threeDaysLater),
            ("提醒：2小时后", "zh-Hans", twoHoursLater),
            ("提醒明天上午9点", "zh-Hans", tomorrowNineAm),
        ]

        for item in cases {
            let results = CommandPaletteSmartActionEngine.parse(
                query: item.query,
                context: context,
                now: baseNow,
                localeCode: item.locale,
                calendar: cal
            )
            #expect(results.count == 1, "Expected 1 followUp suggestion for '\(item.query)'")
            guard let first = results.first else { continue }
            if case .followUp(let date, _) = first.kind {
                #expect(date == item.expectedDate, "Date mismatch for '\(item.query)'")
            } else {
                Issue.record("Expected .followUp kind for '\(item.query)'")
            }
        }
    }

    // MARK: - 3. Label Fuzzy Matching

    @Test func fuzzyMatchesAndRanksLabelsCappedAtFour() throws {
        let singleCtx = CommandPaletteSmartActionTarget(
            hasSelection: true,
            selectionCount: 1,
            canSnoozeOrFollowUp: true,
            labels: sampleLabels,
            folders: try makeSampleFolders(),
            contacts: sampleContacts,
            selectedAccountId: "acct-1"
        )

        let urgentHits = CommandPaletteSmartActionEngine.parse(
            query: "label urgent",
            context: singleCtx,
            now: baseNow,
            localeCode: "en",
            calendar: cal
        )
        #expect(urgentHits.count == 2)
        if case .toggleLabel(let id, _, _) = urgentHits.first?.kind {
            #expect(id == "lbl-urgent")
        } else {
            Issue.record("Expected lbl-urgent first")
        }

        // Subsequence fuzzy match ("urgt" -> "Urgent")
        let fuzzyHits = CommandPaletteSmartActionEngine.parse(
            query: "tag urgt",
            context: singleCtx,
            now: baseNow,
            localeCode: "en",
            calendar: cal
        )
        #expect(!fuzzyHits.isEmpty)
        if case .toggleLabel(let id, _, _) = fuzzyHits.first?.kind {
            #expect(id == "lbl-urgent")
        }

        // Chinese verb + full-width colon
        let zhHits = CommandPaletteSmartActionEngine.parse(
            query: "标签：发票",
            context: singleCtx,
            now: baseNow,
            localeCode: "zh-Hans",
            calendar: cal
        )
        #expect(zhHits.count == 1)
        if case .toggleLabel(let id, _, _) = zhHits.first?.kind {
            #expect(id == "lbl-invoice")
        }

        // Capped at top 4 even when 4+ labels match
        let projHits = CommandPaletteSmartActionEngine.parse(
            query: "label project",
            context: singleCtx,
            now: baseNow,
            localeCode: "en",
            calendar: cal
        )
        #expect(projHits.count == 4)

        // Multi-selection allowed for labels and reflects batch count in subtitle
        let batchCtx = CommandPaletteSmartActionTarget(
            hasSelection: true,
            selectionCount: 3,
            canSnoozeOrFollowUp: false,
            labels: sampleLabels,
            folders: try makeSampleFolders(),
            contacts: sampleContacts,
            selectedAccountId: "acct-1"
        )
        let batchHits = CommandPaletteSmartActionEngine.parse(
            query: "label work",
            context: batchCtx,
            now: baseNow,
            localeCode: "en",
            calendar: cal
        )
        #expect(batchHits.count == 1)
        #expect(batchHits[0].subtitle.contains("3"))
    }

    // MARK: - 4. Move Folder Matching & Account Scoping

    @Test func fuzzyMatchesAccountScopedFoldersForMove() throws {
        let context = CommandPaletteSmartActionTarget(
            hasSelection: true,
            selectionCount: 2,
            canSnoozeOrFollowUp: false,
            labels: sampleLabels,
            folders: try makeSampleFolders(),
            contacts: sampleContacts,
            selectedAccountId: "acct-1"
        )

        // English move + filler "to"
        let archiveHits = CommandPaletteSmartActionEngine.parse(
            query: "move to archive",
            context: context,
            now: baseNow,
            localeCode: "en",
            calendar: cal
        )
        #expect(archiveHits.count == 1)
        if case .moveToFolder(let accountId, let path, _) = archiveHits.first?.kind {
            #expect(accountId == "acct-1")
            #expect(path == "Archive")
        } else {
            Issue.record("Expected Archive folder match")
        }

        // Account scoping excludes acct-2 "Projects Other"
        let projectHits = CommandPaletteSmartActionEngine.parse(
            query: "mv projects",
            context: context,
            now: baseNow,
            localeCode: "en",
            calendar: cal
        )
        #expect(projectHits.count == 1)
        if case .moveToFolder(let accountId, let path, _) = projectHits.first?.kind {
            #expect(accountId == "acct-1")
            #expect(path == "Work/Projects")
        }

        // Chinese localized special-use matching ("移动 归档")
        let zhArchive = CommandPaletteSmartActionEngine.parse(
            query: "移动 归档",
            context: context,
            now: baseNow,
            localeCode: "zh-Hans",
            calendar: cal
        )
        #expect(zhArchive.count == 1)
        if case .moveToFolder(_, let path, _) = zhArchive.first?.kind {
            #expect(path == "Archive")
        }

        // Cap at 4 results ("Work/..." matches 5 folders in acct-1)
        let workHits = CommandPaletteSmartActionEngine.parse(
            query: "move work",
            context: context,
            now: baseNow,
            localeCode: "en",
            calendar: cal
        )
        #expect(workHits.count == 4)
    }

    // MARK: - 5. Compose Contact Matching & Direct Email Fallback

    @Test func matchesContactsAndDirectEmailsWithoutSelection() throws {
        let noSelectionCtx = CommandPaletteSmartActionTarget(
            hasSelection: false,
            selectionCount: 0,
            canSnoozeOrFollowUp: false,
            labels: sampleLabels,
            folders: try makeSampleFolders(),
            contacts: sampleContacts,
            selectedAccountId: nil
        )

        // Contact match ranked by pinned / interaction count
        let sarahHits = CommandPaletteSmartActionEngine.parse(
            query: "compose sarah",
            context: noSelectionCtx,
            now: baseNow,
            localeCode: "en",
            calendar: cal
        )
        #expect(sarahHits.count == 2)
        if case .composeTo(let addr, let name) = sarahHits.first?.kind {
            #expect(addr == "sarah.connor@acme.io")
            #expect(name == "Sarah Connor")
        } else {
            Issue.record("Expected sarah.connor@acme.io first")
        }

        // Chinese verb + contact
        let zhContact = CommandPaletteSmartActionEngine.parse(
            query: "写信 林智尧",
            context: noSelectionCtx,
            now: baseNow,
            localeCode: "zh-Hans",
            calendar: cal
        )
        #expect(zhContact.count == 1)
        if case .composeTo(let addr, _) = zhContact.first?.kind {
            #expect(addr == "zhiyao.lin@studio.example.com")
        }

        // Direct email fallback when no contact matches
        let directEmailHits = CommandPaletteSmartActionEngine.parse(
            query: "to NewUser@Example.ORG",
            context: noSelectionCtx,
            now: baseNow,
            localeCode: "en",
            calendar: cal
        )
        #expect(directEmailHits.count == 1)
        if case .composeTo(let addr, let name) = directEmailHits.first?.kind {
            #expect(addr == "newuser@example.org")
            #expect(name == nil)
        } else {
            Issue.record("Expected direct email composeTo suggestion")
        }

        // Direct email already in contacts must NOT duplicate
        let existingEmailHits = CommandPaletteSmartActionEngine.parse(
            query: "mail alex.chen@gmail.com",
            context: noSelectionCtx,
            now: baseNow,
            localeCode: "en",
            calendar: cal
        )
        #expect(existingEmailHits.count == 1)
        if case .composeTo(let addr, let name) = existingEmailHits.first?.kind {
            #expect(addr == "alex.chen@gmail.com")
            #expect(name == "Alex Chen")
        }

        // Capped at 4 contacts
        let samHits = CommandPaletteSmartActionEngine.parse(
            query: "compose s",
            context: noSelectionCtx,
            now: baseNow,
            localeCode: "en",
            calendar: cal
        )
        #expect(samHits.count == 4)
    }

    // MARK: - 6. Selection Gating & Invalid Queries

    @Test func enforcesSelectionGuardsAndRejectsInvalidQueries() throws {
        let noSelectionCtx = CommandPaletteSmartActionTarget(
            hasSelection: false,
            selectionCount: 0,
            canSnoozeOrFollowUp: false,
            labels: sampleLabels,
            folders: try makeSampleFolders(),
            contacts: sampleContacts,
            selectedAccountId: "acct-1"
        )

        // Selection-dependent commands yield empty when no message is selected
        for q in ["snooze 2h", "followup 3d", "label urgent", "move archive"] {
            #expect(
                CommandPaletteSmartActionEngine.parse(
                    query: q,
                    context: noSelectionCtx,
                    now: baseNow,
                    localeCode: "en",
                    calendar: cal
                ).isEmpty,
                "Expected empty for '\(q)' when no selection"
            )
        }

        // Multi-selection disables snooze & followUp while keeping label & move
        let multiSelectionCtx = CommandPaletteSmartActionTarget(
            hasSelection: true,
            selectionCount: 3,
            canSnoozeOrFollowUp: false,
            labels: sampleLabels,
            folders: try makeSampleFolders(),
            contacts: sampleContacts,
            selectedAccountId: "acct-1"
        )
        #expect(
            CommandPaletteSmartActionEngine.parse(
                query: "snooze 2h",
                context: multiSelectionCtx,
                now: baseNow,
                localeCode: "en",
                calendar: cal
            ).isEmpty
        )
        #expect(
            CommandPaletteSmartActionEngine.parse(
                query: "remind 3d",
                context: multiSelectionCtx,
                now: baseNow,
                localeCode: "en",
                calendar: cal
            ).isEmpty
        )
        #expect(
            !CommandPaletteSmartActionEngine.parse(
                query: "label urgent",
                context: multiSelectionCtx,
                now: baseNow,
                localeCode: "en",
                calendar: cal
            ).isEmpty
        )

        // Invalid / non-matching / verb-only / boundary-word queries return empty
        let fullCtx = CommandPaletteSmartActionTarget(
            hasSelection: true,
            selectionCount: 1,
            canSnoozeOrFollowUp: true,
            labels: sampleLabels,
            folders: try makeSampleFolders(),
            contacts: sampleContacts,
            selectedAccountId: "acct-1"
        )
        let invalidQueries = [
            "",
            "   \n ",
            "snooze",
            "snooze   ",
            "label:",
            "move ",
            "compose ",
            "tomorrow", // must NOT match "to"
            "mailbox",  // must NOT match "mail"
            "labeled",  // must NOT match "label"
            "reminder", // must NOT match "remind"
            "movement", // must NOT match "move"
            "snooze banana",
            "followup 2020-01-01",
            "compose not-an-email",
            "compose bad@domain",
            "label nonexistent-xyz-999",
            "move nonexistent-folder-999",
        ]
        for q in invalidQueries {
            #expect(
                CommandPaletteSmartActionEngine.parse(
                    query: q,
                    context: fullCtx,
                    now: baseNow,
                    localeCode: "en",
                    calendar: cal
                ).isEmpty,
                "Expected empty for invalid/non-action query '\(q)'"
            )
        }
    }

    // MARK: - 7. EN / ZH-Hans Localization Parity

    @Test func smartActionL10nHasExactEnAndZhKeyParity() {
        let enKeys = Set(CommandPaletteSmartActionL10n.enTable.keys)
        let zhKeys = Set(CommandPaletteSmartActionL10n.zhHansTable.keys)
        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)

        let requiredKeys = [
            "palette.section.smart_actions",
            "smart_action.snooze.title",
            "smart_action.snooze.subtitle",
            "smart_action.snooze.badge",
            "smart_action.followup.title",
            "smart_action.followup.subtitle",
            "smart_action.followup.badge",
            "smart_action.label.title",
            "smart_action.label.subtitle_single",
            "smart_action.label.subtitle_batch",
            "smart_action.label.badge",
            "smart_action.move.title",
            "smart_action.move.subtitle_single",
            "smart_action.move.subtitle_batch",
            "smart_action.move.badge",
            "smart_action.compose.title",
            "smart_action.compose.subtitle_direct",
            "smart_action.compose.badge",
        ]

        for key in requiredKeys {
            #expect(enKeys.contains(key), "Missing required L10n key '\(key)'")
        }

        for key in enKeys {
            let en = CommandPaletteSmartActionL10n.enTable[key]!
            let zh = CommandPaletteSmartActionL10n.zhHansTable[key]!
            #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(CommandPaletteSmartActionL10n.string(key, localeCode: "en") == en)
            #expect(CommandPaletteSmartActionL10n.string(key, localeCode: "zh-Hans") == zh)
        }
    }
}
