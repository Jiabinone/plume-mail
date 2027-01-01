import Foundation
import PlumeModels

// MARK: - Smart Action Context & Output Models

public struct ContactCandidate: Equatable, Sendable, Hashable {
    public let email: String
    public let displayName: String
    public let interactionCount: Int
    public let lastUsedTs: Int64
    public let isPinned: Bool

    public init(
        email: String,
        displayName: String = "",
        interactionCount: Int = 1,
        lastUsedTs: Int64 = 0,
        isPinned: Bool = false
    ) {
        self.email = email
        self.displayName = displayName
        self.interactionCount = max(1, interactionCount)
        self.lastUsedTs = lastUsedTs
        self.isPinned = isPinned
    }

    public init(suggestion: ContactSuggestion) {
        self.email = suggestion.email
        self.displayName = suggestion.displayName
        self.interactionCount = suggestion.interactionCount
        self.lastUsedTs = suggestion.lastUsedTs
        self.isPinned = suggestion.isPinned
    }

    public var formattedRecipient: String {
        ContactSuggestion(
            email: email,
            displayName: displayName,
            interactionCount: interactionCount,
            lastUsedTs: lastUsedTs,
            isPinned: isPinned,
            source: .mailbox
        ).formattedRecipient
    }
}

public struct CommandPaletteSmartActionTarget: Equatable, Sendable {
    public let hasSelection: Bool
    public let selectionCount: Int
    public let canSnoozeOrFollowUp: Bool
    public let labels: [MailLabel]
    public let folders: [FolderInfo]
    public let contacts: [ContactCandidate]
    public let selectedAccountId: String?
    public let snoozePrefs: SmartSnoozeSchedulePrefs

    public init(
        hasSelection: Bool = false,
        selectionCount: Int = 0,
        canSnoozeOrFollowUp: Bool = false,
        labels: [MailLabel] = [],
        folders: [FolderInfo] = [],
        contacts: [ContactCandidate] = [],
        selectedAccountId: String? = nil,
        snoozePrefs: SmartSnoozeSchedulePrefs = SmartSnoozeSchedulePrefs()
    ) {
        self.hasSelection = hasSelection
        self.selectionCount = hasSelection ? max(1, selectionCount) : max(0, selectionCount)
        self.canSnoozeOrFollowUp = hasSelection && canSnoozeOrFollowUp
        self.labels = labels
        self.folders = folders
        self.contacts = contacts
        self.selectedAccountId = selectedAccountId
        self.snoozePrefs = snoozePrefs
    }
}

public enum CommandPaletteSmartActionKind: Equatable, Sendable {
    case snooze(date: Date, expression: String)
    case followUp(date: Date, expression: String)
    case toggleLabel(labelId: String, labelName: String, color: String)
    case moveToFolder(accountId: String, folderPath: String, folderName: String)
    case composeTo(address: String, displayName: String?)
}

public struct CommandPaletteSmartActionSuggestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let kind: CommandPaletteSmartActionKind
    public let title: String
    public let subtitle: String
    public let icon: String
    public let iconTintColorName: String?
    public let trailingMeta: String?

    public init(
        id: String,
        kind: CommandPaletteSmartActionKind,
        title: String,
        subtitle: String,
        icon: String,
        iconTintColorName: String? = nil,
        trailingMeta: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.iconTintColorName = iconTintColorName
        self.trailingMeta = trailingMeta
    }
}

// MARK: - Natural-Language Parameterized Action Engine

/// Zero-latency, bilingual (EN + ZH-Hans) parser transforming `⌘K` queries into instant actions.
public enum CommandPaletteSmartActionEngine {
    public static let maxSuggestionsPerIntent = 4

    private enum IntentVerb {
        case snooze
        case followUp
        case label
        case move
        case compose
    }

    private struct ParsedVerbCommand {
        let intent: IntentVerb
        let verb: String
        let argument: String
    }

    private static let asciiVerbs: [(verb: String, intent: IntentVerb)] = [
        ("follow-up", .followUp),
        ("followup", .followUp),
        ("compose", .compose),
        ("snooze", .snooze),
        ("remind", .followUp),
        ("later", .snooze),
        ("label", .label),
        ("move", .move),
        ("mail", .compose),
        ("tag", .label),
        ("mv", .move),
        ("to", .compose),
    ]

    private static let chineseVerbs: [(verb: String, intent: IntentVerb)] = [
        ("稍后", .snooze),
        ("延后", .snooze),
        ("跟进", .followUp),
        ("提醒", .followUp),
        ("标签", .label),
        ("移动", .move),
        ("写信", .compose),
    ]

    public static func parse(
        query: String,
        context: CommandPaletteSmartActionTarget,
        now: Date = Date(),
        localeCode: String = "en",
        calendar: Calendar = .current
    ) -> [CommandPaletteSmartActionSuggestion] {
        guard let parsed = extractVerbCommand(from: query) else {
            return []
        }

        switch parsed.intent {
        case .snooze:
            return buildSnoozeSuggestions(
                argument: parsed.argument,
                context: context,
                now: now,
                localeCode: localeCode,
                calendar: calendar
            )
        case .followUp:
            return buildFollowUpSuggestions(
                verb: parsed.verb,
                argument: parsed.argument,
                context: context,
                now: now,
                localeCode: localeCode,
                calendar: calendar
            )
        case .label:
            return buildLabelSuggestions(
                argument: parsed.argument,
                context: context,
                localeCode: localeCode
            )
        case .move:
            return buildMoveSuggestions(
                verb: parsed.verb,
                argument: parsed.argument,
                context: context,
                localeCode: localeCode
            )
        case .compose:
            return buildComposeSuggestions(
                verb: parsed.verb,
                argument: parsed.argument,
                context: context,
                localeCode: localeCode
            )
        }
    }

    // MARK: - Verb Extraction

    private static func extractVerbCommand(from rawQuery: String) -> ParsedVerbCommand? {
        let normalized = rawQuery
            .replacingOccurrences(of: "　", with: " ")
            .replacingOccurrences(of: "：", with: ":")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return nil }

        let lower = normalized.lowercased()

        for entry in asciiVerbs where lower.hasPrefix(entry.verb) {
            let afterVerb = normalized.dropFirst(entry.verb.count)
            guard let firstAfter = afterVerb.first,
                  firstAfter.isWhitespace || firstAfter == ":" else {
                continue
            }
            let arg = stripLeadingSeparatorAndSpaces(afterVerb)
            guard !arg.isEmpty else { return nil }
            return ParsedVerbCommand(intent: entry.intent, verb: entry.verb, argument: arg)
        }

        for entry in chineseVerbs where normalized.hasPrefix(entry.verb) {
            let afterVerb = normalized.dropFirst(entry.verb.count)
            let arg = stripLeadingSeparatorAndSpaces(afterVerb)
            guard !arg.isEmpty else { return nil }
            return ParsedVerbCommand(intent: entry.intent, verb: entry.verb, argument: arg)
        }

        return nil
    }

    private static func stripLeadingSeparatorAndSpaces(_ raw: Substring) -> String {
        var rest = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if rest.first == ":" {
            rest = String(rest.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return rest
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    private static func strippingLeadingFiller(_ arg: String, word: String) -> String? {
        let lower = arg.lowercased()
        let prefixWithSpace = word + " "
        guard lower.hasPrefix(prefixWithSpace) else { return nil }
        let remainder = String(arg.dropFirst(prefixWithSpace.count))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return remainder.isEmpty ? nil : remainder
    }

    // MARK: - Intent Builders

    private static func buildSnoozeSuggestions(
        argument: String,
        context: CommandPaletteSmartActionTarget,
        now: Date,
        localeCode: String,
        calendar: Calendar
    ) -> [CommandPaletteSmartActionSuggestion] {
        guard context.hasSelection, context.canSnoozeOrFollowUp else { return [] }
        guard let resolution = SmartSnoozeParser.parse(
            argument,
            now: now,
            calendar: calendar,
            prefs: context.snoozePrefs
        ) else {
            return []
        }

        let formattedTime = ReminderTimeFormatter.compactLabel(
            until: resolution.targetDate,
            now: now,
            localeCode: localeCode,
            calendar: calendar
        )
        let title = CommandPaletteSmartActionL10n.format(
            "smart_action.snooze.title",
            localeCode: localeCode,
            formattedTime
        )
        let subtitle = CommandPaletteSmartActionL10n.format(
            "smart_action.snooze.subtitle",
            localeCode: localeCode,
            formattedTime,
            argument
        )
        let badge = CommandPaletteSmartActionL10n.string("smart_action.snooze.badge", localeCode: localeCode)

        return [
            CommandPaletteSmartActionSuggestion(
                id: "smart-snooze-\(Int64(resolution.targetDate.timeIntervalSince1970))",
                kind: .snooze(date: resolution.targetDate, expression: argument),
                title: title,
                subtitle: subtitle,
                icon: "clock.badge.checkmark",
                iconTintColorName: nil,
                trailingMeta: badge
            )
        ]
    }

    private static func buildFollowUpSuggestions(
        verb: String,
        argument: String,
        context: CommandPaletteSmartActionTarget,
        now: Date,
        localeCode: String,
        calendar: Calendar
    ) -> [CommandPaletteSmartActionSuggestion] {
        guard context.hasSelection, context.canSnoozeOrFollowUp else { return [] }

        let timeArg: String = if verb == "remind", let stripped = strippingLeadingFiller(argument, word: "me") {
            stripped
        } else {
            argument
        }

        guard let resolution = SmartSnoozeParser.parse(
            timeArg,
            now: now,
            calendar: calendar,
            prefs: context.snoozePrefs
        ) else {
            return []
        }

        let formattedTime = ReminderTimeFormatter.compactLabel(
            until: resolution.targetDate,
            now: now,
            localeCode: localeCode,
            calendar: calendar
        )
        let title = CommandPaletteSmartActionL10n.format(
            "smart_action.followup.title",
            localeCode: localeCode,
            formattedTime
        )
        let subtitle = CommandPaletteSmartActionL10n.format(
            "smart_action.followup.subtitle",
            localeCode: localeCode,
            argument
        )
        let badge = CommandPaletteSmartActionL10n.string("smart_action.followup.badge", localeCode: localeCode)

        return [
            CommandPaletteSmartActionSuggestion(
                id: "smart-followup-\(Int64(resolution.targetDate.timeIntervalSince1970))",
                kind: .followUp(date: resolution.targetDate, expression: argument),
                title: title,
                subtitle: subtitle,
                icon: "bell.badge",
                iconTintColorName: nil,
                trailingMeta: badge
            )
        ]
    }

    private static func buildLabelSuggestions(
        argument: String,
        context: CommandPaletteSmartActionTarget,
        localeCode: String
    ) -> [CommandPaletteSmartActionSuggestion] {
        guard context.hasSelection, !context.labels.isEmpty else { return [] }
        let foldedQuery = foldText(argument)
        guard !foldedQuery.isEmpty else { return [] }

        var scored: [(label: MailLabel, tier: Int)] = []
        scored.reserveCapacity(context.labels.count)

        for label in context.labels {
            let foldedName = foldText(label.name)
            guard let tier = matchTier(query: foldedQuery, candidates: [foldedName]) else { continue }
            scored.append((label, tier))
        }

        scored.sort { lhs, rhs in
            if lhs.tier != rhs.tier { return lhs.tier < rhs.tier }
            if lhs.label.position != rhs.label.position { return lhs.label.position < rhs.label.position }
            if lhs.label.messageCount != rhs.label.messageCount { return lhs.label.messageCount > rhs.label.messageCount }
            let cmp = lhs.label.name.localizedCaseInsensitiveCompare(rhs.label.name)
            if cmp != .orderedSame { return cmp == .orderedAscending }
            return lhs.label.id < rhs.label.id
        }

        let subtitle: String = if context.selectionCount > 1 {
            CommandPaletteSmartActionL10n.format(
                "smart_action.label.subtitle_batch",
                localeCode: localeCode,
                Int64(context.selectionCount)
            )
        } else {
            CommandPaletteSmartActionL10n.string("smart_action.label.subtitle_single", localeCode: localeCode)
        }
        let badge = CommandPaletteSmartActionL10n.string("smart_action.label.badge", localeCode: localeCode)

        return scored.prefix(maxSuggestionsPerIntent).map { entry in
            let label = entry.label
            return CommandPaletteSmartActionSuggestion(
                id: "smart-label-\(label.id)",
                kind: .toggleLabel(labelId: label.id, labelName: label.name, color: label.color),
                title: CommandPaletteSmartActionL10n.format(
                    "smart_action.label.title",
                    localeCode: localeCode,
                    label.name
                ),
                subtitle: subtitle,
                icon: "tag.fill",
                iconTintColorName: label.color,
                trailingMeta: badge
            )
        }
    }

    private static func buildMoveSuggestions(
        verb: String,
        argument: String,
        context: CommandPaletteSmartActionTarget,
        localeCode: String
    ) -> [CommandPaletteSmartActionSuggestion] {
        guard context.hasSelection else { return [] }

        let scopedFolders = context.folders.filter { folder in
            guard !folder.path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            if let accountId = context.selectedAccountId, !accountId.isEmpty {
                return folder.accountId == accountId
            }
            return true
        }
        guard !scopedFolders.isEmpty else { return [] }

        let directHits = rankFolders(scopedFolders, query: argument, localeCode: localeCode)
        let hits: [(folder: FolderInfo, tier: Int, displayTitle: String)]
        if directHits.isEmpty,
           (verb == "move" || verb == "mv"),
           let stripped = strippingLeadingFiller(argument, word: "to") {
            hits = rankFolders(scopedFolders, query: stripped, localeCode: localeCode)
        } else {
            hits = directHits
        }

        let badge = CommandPaletteSmartActionL10n.string("smart_action.move.badge", localeCode: localeCode)

        return hits.prefix(maxSuggestionsPerIntent).map { entry in
            let folder = entry.folder
            let subtitle: String = if context.selectionCount > 1 {
                CommandPaletteSmartActionL10n.format(
                    "smart_action.move.subtitle_batch",
                    localeCode: localeCode,
                    Int64(context.selectionCount),
                    folder.path
                )
            } else {
                CommandPaletteSmartActionL10n.format(
                    "smart_action.move.subtitle_single",
                    localeCode: localeCode,
                    folder.path
                )
            }
            return CommandPaletteSmartActionSuggestion(
                id: "smart-move-\(folder.accountId)-\(folder.path)",
                kind: .moveToFolder(
                    accountId: folder.accountId,
                    folderPath: folder.path,
                    folderName: entry.displayTitle
                ),
                title: CommandPaletteSmartActionL10n.format(
                    "smart_action.move.title",
                    localeCode: localeCode,
                    entry.displayTitle
                ),
                subtitle: subtitle,
                icon: folderIcon(for: folder.specialUse),
                iconTintColorName: nil,
                trailingMeta: badge
            )
        }
    }

    private static func rankFolders(
        _ folders: [FolderInfo],
        query: String,
        localeCode: String
    ) -> [(folder: FolderInfo, tier: Int, displayTitle: String)] {
        let foldedQuery = foldText(query)
        guard !foldedQuery.isEmpty else { return [] }

        var scored: [(folder: FolderInfo, tier: Int, displayTitle: String)] = []
        scored.reserveCapacity(folders.count)

        for folder in folders {
            let displayTitle = folder.specialUse.localizedTitle(localeCode: localeCode)
                ?? (folder.displayName.isEmpty ? folder.path : folder.displayName)
            var candidates = [
                foldText(folder.displayName),
                foldText(folder.path),
                foldText(displayTitle),
            ]
            if folder.specialUse != .custom {
                candidates.append(foldText(folder.specialUse.rawValue))
                if let enTitle = folder.specialUse.localizedTitle(localeCode: "en") {
                    candidates.append(foldText(enTitle))
                }
                if let zhTitle = folder.specialUse.localizedTitle(localeCode: "zh-Hans") {
                    candidates.append(foldText(zhTitle))
                }
            }
            guard let tier = matchTier(query: foldedQuery, candidates: candidates) else { continue }
            scored.append((folder, tier, displayTitle))
        }

        scored.sort { lhs, rhs in
            if lhs.tier != rhs.tier { return lhs.tier < rhs.tier }
            if lhs.displayTitle.count != rhs.displayTitle.count {
                return lhs.displayTitle.count < rhs.displayTitle.count
            }
            let cmp = lhs.displayTitle.localizedCaseInsensitiveCompare(rhs.displayTitle)
            if cmp != .orderedSame { return cmp == .orderedAscending }
            return lhs.folder.id < rhs.folder.id
        }
        return scored
    }

    private static func buildComposeSuggestions(
        verb: String,
        argument: String,
        context: CommandPaletteSmartActionTarget,
        localeCode: String
    ) -> [CommandPaletteSmartActionSuggestion] {
        var effectiveArg = argument
        var matchedContacts = rankContacts(context.contacts, query: effectiveArg)

        if matchedContacts.isEmpty,
           (verb == "compose" || verb == "mail"),
           let stripped = strippingLeadingFiller(argument, word: "to") {
            effectiveArg = stripped
            matchedContacts = rankContacts(context.contacts, query: effectiveArg)
        }

        let badge = CommandPaletteSmartActionL10n.string("smart_action.compose.badge", localeCode: localeCode)
        var suggestions: [CommandPaletteSmartActionSuggestion] = []

        let trimmedEmail = effectiveArg.trimmingCharacters(in: .whitespacesAndNewlines)
        if AccountOnboardingHelper.isValidEmail(trimmedEmail) {
            let normalizedEmail = trimmedEmail.lowercased()
            let alreadyMatched = matchedContacts.contains {
                $0.email.lowercased() == normalizedEmail
            }
            if !alreadyMatched {
                suggestions.append(
                    CommandPaletteSmartActionSuggestion(
                        id: "smart-compose-\(normalizedEmail)",
                        kind: .composeTo(address: normalizedEmail, displayName: nil),
                        title: CommandPaletteSmartActionL10n.format(
                            "smart_action.compose.title",
                            localeCode: localeCode,
                            normalizedEmail
                        ),
                        subtitle: CommandPaletteSmartActionL10n.format(
                            "smart_action.compose.subtitle_direct",
                            localeCode: localeCode,
                            normalizedEmail
                        ),
                        icon: "square.and.pencil",
                        iconTintColorName: nil,
                        trailingMeta: badge
                    )
                )
            }
        }

        for contact in matchedContacts {
            if suggestions.count >= maxSuggestionsPerIntent { break }
            let cleanName = contact.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let optionalName: String? = (cleanName.isEmpty || cleanName.caseInsensitiveCompare(contact.email) == .orderedSame)
                ? nil
                : cleanName
            let titleTarget = optionalName ?? contact.email
            let subtitle = optionalName != nil
                ? contact.email
                : CommandPaletteSmartActionL10n.format(
                    "smart_action.compose.subtitle_direct",
                    localeCode: localeCode,
                    contact.email
                )
            suggestions.append(
                CommandPaletteSmartActionSuggestion(
                    id: "smart-compose-\(contact.email.lowercased())",
                    kind: .composeTo(address: contact.email, displayName: optionalName),
                    title: CommandPaletteSmartActionL10n.format(
                        "smart_action.compose.title",
                        localeCode: localeCode,
                        titleTarget
                    ),
                    subtitle: subtitle,
                    icon: "square.and.pencil",
                    iconTintColorName: nil,
                    trailingMeta: badge
                )
            )
        }

        return suggestions
    }

    private static func rankContacts(
        _ contacts: [ContactCandidate],
        query: String
    ) -> [ContactCandidate] {
        let foldedQuery = foldText(query)
        guard !foldedQuery.isEmpty else { return [] }

        var scored: [(contact: ContactCandidate, tier: Int)] = []
        scored.reserveCapacity(contacts.count)

        for contact in contacts {
            let foldedName = foldText(contact.displayName)
            let foldedEmail = foldText(contact.email)
            let localPart = foldedEmail.split(separator: "@", maxSplits: 1).first.map(String.init) ?? ""
            var candidates = [foldedName, foldedEmail, localPart]
            for word in foldedName.split(whereSeparator: \.isWhitespace) where word.count > 0 {
                candidates.append(String(word))
            }
            guard let tier = matchTier(query: foldedQuery, candidates: candidates) else { continue }
            scored.append((contact, tier))
        }

        scored.sort { lhs, rhs in
            if lhs.tier != rhs.tier { return lhs.tier < rhs.tier }
            if lhs.contact.isPinned != rhs.contact.isPinned { return lhs.contact.isPinned && !rhs.contact.isPinned }
            if lhs.contact.interactionCount != rhs.contact.interactionCount {
                return lhs.contact.interactionCount > rhs.contact.interactionCount
            }
            if lhs.contact.lastUsedTs != rhs.contact.lastUsedTs {
                return lhs.contact.lastUsedTs > rhs.contact.lastUsedTs
            }
            return lhs.contact.email < rhs.contact.email
        }

        return Array(scored.prefix(maxSuggestionsPerIntent).map(\.contact))
    }

    // MARK: - Fuzzy Matching & Formatting Helpers

    private static func folderIcon(for specialUse: SpecialUse) -> String {
        switch specialUse {
        case .inbox: "tray"
        case .archive, .all: "archivebox"
        case .trash: "trash"
        case .junk: "xmark.octagon"
        case .sent: "paperplane"
        case .drafts: "doc.text"
        case .flagged: "star"
        case .custom: "folder"
        }
    }

    private static func foldText(_ raw: String) -> String {
        raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func matchTier(query: String, candidates: [String]) -> Int? {
        guard !query.isEmpty else { return nil }
        var best: Int?

        for candidate in candidates where !candidate.isEmpty {
            let tier: Int?
            if candidate == query {
                tier = 0
            } else if candidate.hasPrefix(query) {
                tier = 1
            } else if candidate.contains(query) {
                tier = 2
            } else if isSubsequence(query, in: candidate) {
                tier = 3
            } else {
                tier = nil
            }
            if let tier, best == nil || tier < best! {
                best = tier
                if tier == 0 { return 0 }
            }
        }
        return best
    }

    private static func isSubsequence(_ needle: String, in haystack: String) -> Bool {
        guard !needle.isEmpty, needle.count <= haystack.count else { return false }
        var needleIdx = needle.startIndex
        for ch in haystack {
            if ch == needle[needleIdx] {
                needleIdx = needle.index(after: needleIdx)
                if needleIdx == needle.endIndex {
                    return true
                }
            }
        }
        return false
    }
}
