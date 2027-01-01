import Foundation
import PlumeModels

public enum DailyBriefingTriageAction: String, Codable, Sendable, CaseIterable, Hashable {
    case markRead
    case archive
    case star
    case snoozeTomorrow

    public var outcomeLabelKey: String {
        switch self {
        case .markRead: return "briefing.deck.outcome.marked_read"
        case .archive: return "briefing.deck.outcome.archived"
        case .star: return "briefing.deck.outcome.starred"
        case .snoozeTomorrow: return "briefing.deck.outcome.snoozed"
        }
    }

    public var systemImage: String {
        switch self {
        case .markRead: return "envelope.open"
        case .archive: return "archivebox"
        case .star: return "star.fill"
        case .snoozeTomorrow: return "clock"
        }
    }

    public func localizedOutcome(localeCode: String) -> String {
        DailyBriefingActionL10n.string(outcomeLabelKey, localeCode: localeCode)
    }
}

public typealias DailyBriefingTriageOutcome = DailyBriefingTriageAction

public enum DailyBriefingSectionBatchAction: String, Sendable, Hashable {
    case markRead
    case archive
}

public struct DailyBriefingProgress: Equatable, Sendable {
    public let totalCount: Int
    public let handledCount: Int

    public init(totalCount: Int, handledCount: Int) {
        let clampedTotal = max(0, totalCount)
        self.totalCount = clampedTotal
        self.handledCount = min(clampedTotal, max(0, handledCount))
    }

    public var remainingCount: Int {
        max(0, totalCount - handledCount)
    }

    public var fraction: Double {
        guard totalCount > 0 else { return 1.0 }
        return min(1.0, max(0.0, Double(handledCount) / Double(totalCount)))
    }

    public var completionRatio: Double {
        fraction
    }

    public var isComplete: Bool {
        totalCount == 0 || handledCount >= totalCount
    }

    public var isAllHandled: Bool {
        isComplete
    }
}

public enum DailyBriefingActionEngine: Sendable {
    /// Maps backend message state flags to an initial triage outcome using deterministic precedence:
    /// archived > snoozed > starred > read.
    public static func initialOutcome(for item: BriefingItem) -> DailyBriefingTriageAction? {
        if item.isArchived {
            return .archive
        }
        if item.isSnoozed {
            return .snoozeTomorrow
        }
        if item.isStarred {
            return .star
        }
        if item.isRead {
            return .markRead
        }
        return nil
    }

    /// Hydrates triage outcomes from backend `BriefingItem` state flags without overwriting
    /// explicit in-session user triage decisions already present in `existing`.
    public static func hydratedOutcomes(
        for briefing: AiDailyBriefingResult,
        existing: [String: DailyBriefingTriageAction] = [:]
    ) -> [String: DailyBriefingTriageAction] {
        var result = existing
        for section in briefing.sections {
            for item in section.items {
                let trimmedId = item.messageId.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedId.isEmpty, result[trimmedId] == nil else {
                    continue
                }
                if let outcome = initialOutcome(for: item) {
                    result[trimmedId] = outcome
                }
            }
        }
        return result
    }

    /// Computes deduplicated catch-up progress across all sections of a briefing.
    public static func progress(
        for briefing: AiDailyBriefingResult,
        handledIds: Set<String>
    ) -> DailyBriefingProgress {
        var uniqueIds: Set<String> = []
        for section in briefing.sections {
            for item in section.items {
                let trimmed = item.messageId.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    uniqueIds.insert(trimmed)
                }
            }
        }
        let handled = uniqueIds.reduce(into: 0) { count, id in
            if handledIds.contains(id) {
                count += 1
            }
        }
        return DailyBriefingProgress(totalCount: uniqueIds.count, handledCount: handled)
    }

    /// Returns items to render in a section, optionally hiding already-handled entries.
    public static func visibleItems(
        in section: BriefingSection,
        handledIds: Set<String>,
        hideHandled: Bool
    ) -> [BriefingItem] {
        guard hideHandled else { return section.items }
        return section.items.filter { !handledIds.contains($0.messageId) }
    }

    /// Returns deduplicated in-order message IDs in `section` that have not yet been handled.
    public static func unhandledMessageIds(
        in section: BriefingSection,
        handledIds: Set<String>
    ) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for item in section.items {
            let trimmed = item.messageId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !handledIds.contains(trimmed),
                  seen.insert(trimmed).inserted else {
                continue
            }
            result.append(trimmed)
        }
        return result
    }

    /// Returns whether a section kind allows safe one-click Archive Section batching.
    public static func supportsSectionArchive(kind: BriefingSectionKind) -> Bool {
        switch kind {
        case .billsAndDeliveries, .highlights:
            return true
        case .urgentReplies, .followUps:
            return false
        }
    }

    /// Returns unhandled message IDs safe for section-level batch archiving.
    /// Restricts to informational/low-friction sections and excludes `.high` urgency items.
    public static func archivableMessageIds(
        in section: BriefingSection,
        handledIds: Set<String>
    ) -> [String] {
        guard supportsSectionArchive(kind: section.kind) else {
            return []
        }
        var seen: Set<String> = []
        var result: [String] = []
        for item in section.items where item.urgency != .high {
            let trimmed = item.messageId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !handledIds.contains(trimmed),
                  seen.insert(trimmed).inserted else {
                continue
            }
            result.append(trimmed)
        }
        return result
    }

    /// Returns available section-level batch actions given current handled state.
    public static func availableBatchActions(
        for section: BriefingSection,
        handledIds: Set<String>
    ) -> [DailyBriefingSectionBatchAction] {
        var actions: [DailyBriefingSectionBatchAction] = []
        if !unhandledMessageIds(in: section, handledIds: handledIds).isEmpty {
            actions.append(.markRead)
        }
        if !archivableMessageIds(in: section, handledIds: handledIds).isEmpty {
            actions.append(.archive)
        }
        return actions
    }

    /// Computes tomorrow at 09:00:00 local time using the start of day so times after 09:00 never skip a day.
    public static func tomorrowMorningDate(
        from now: Date = Date(),
        calendar: Calendar = .current
    ) -> Date {
        let todayStart = calendar.startOfDay(for: now)
        let tomorrowStart = calendar.date(byAdding: .day, value: 1, to: todayStart)
            ?? todayStart.addingTimeInterval(86_400)
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrowStart)
            ?? tomorrowStart.addingTimeInterval(9 * 3600)
    }

    /// Renders a bilingual Markdown checklist export with `[x]`/`[ ]` checkboxes and `plume://message/<id>` deep links.
    public static func renderMarkdownBriefing(
        briefing: AiDailyBriefingResult,
        windowHours: Int,
        handledIds: Set<String>,
        localeCode: String
    ) -> String {
        let title = DailyBriefingActionL10n.string("briefing.deck.md.title", localeCode: localeCode)
        let progress = progress(for: briefing, handledIds: handledIds)
        let effectiveWindow = max(1, windowHours)

        var lines: [String] = []
        lines.append("# \(title)")
        lines.append("")
        let cleanHeadline = sanitizeSingleLine(briefing.headline)
        if !cleanHeadline.isEmpty {
            lines.append("> \(cleanHeadline)")
            lines.append("")
        }

        lines.append(
            DailyBriefingActionL10n.format(
                "briefing.deck.md.window",
                localeCode: localeCode,
                Int64(effectiveWindow),
                Int64(briefing.analyzedCount)
            )
        )
        lines.append(
            DailyBriefingActionL10n.format(
                "briefing.deck.md.progress",
                localeCode: localeCode,
                Int64(progress.handledCount),
                Int64(progress.totalCount)
            )
        )

        let nonEmptySections = briefing.sections.filter { !$0.items.isEmpty }
        if nonEmptySections.isEmpty {
            lines.append("")
            lines.append(DailyBriefingActionL10n.string("briefing.deck.md.empty", localeCode: localeCode))
            return lines.joined(separator: "\n")
        }

        let urgentTag = DailyBriefingActionL10n.string("briefing.deck.md.urgency_high", localeCode: localeCode)
        let noSubject = DailyBriefingActionL10n.string("briefing.deck.md.no_subject", localeCode: localeCode)
        let openLabel = DailyBriefingActionL10n.string("briefing.deck.md.open_link", localeCode: localeCode)

        for section in nonEmptySections {
            lines.append("")
            lines.append("## \(sanitizeSingleLine(section.title)) (\(section.items.count))")
            lines.append("")

            for item in section.items {
                let checkbox = handledIds.contains(item.messageId) ? "[x]" : "[ ]"
                let sender = sanitizeSingleLine(item.senderName)
                let rawSubject = sanitizeSingleLine(item.subject)
                let subject = rawSubject.isEmpty ? noSubject : rawSubject
                let summary = sanitizeSingleLine(item.summary)
                let urgencyPrefix = item.urgency == .high ? "\(urgentTag) " : ""
                let deepLink = PlumeDeepLinkBuilder.messageURLString(id: item.messageId)

                var entry = "- \(checkbox) \(urgencyPrefix)**\(sender)** — \(subject)"
                if !summary.isEmpty {
                    entry += ": \(summary)"
                }
                entry += " ([\(openLabel)](\(deepLink)))"
                lines.append(entry)
            }
        }

        return lines.joined(separator: "\n")
    }

    private static func sanitizeSingleLine(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
