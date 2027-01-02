import Foundation

/// Four Eisenhower decision-triage quadrants combining urgency, importance, and reply effort.
package enum EisenhowerQuadrant: String, CaseIterable, Identifiable, Codable, Sendable {
    case doNow = "do_now"
    case schedule = "schedule"
    case quickDelegate = "quick_delegate"
    case lowPrioritySweep = "low_priority_sweep"

    package var id: String { rawValue }

    package var codeLabel: String {
        switch self {
        case .doNow: "Q1"
        case .schedule: "Q2"
        case .quickDelegate: "Q3"
        case .lowPrioritySweep: "Q4"
        }
    }

    package var sortOrder: Int {
        switch self {
        case .doNow: 0
        case .schedule: 1
        case .quickDelegate: 2
        case .lowPrioritySweep: 3
        }
    }

    package var sfSymbol: String {
        switch self {
        case .doNow: "flame.fill"
        case .schedule: "calendar.badge.clock"
        case .quickDelegate: "bolt.fill"
        case .lowPrioritySweep: "archivebox.fill"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        InboxEisenhowerMatrixL10n.string("matrix.quadrant.\(rawValue).title", localeCode: localeCode)
    }

    package func localizedSubtitle(localeCode: String) -> String {
        InboxEisenhowerMatrixL10n.string("matrix.quadrant.\(rawValue).subtitle", localeCode: localeCode)
    }

    /// Tolerant parser accepting snake_case, camelCase, or shorthand AI quadrant strings.
    package static func from(raw: String) -> EisenhowerQuadrant {
        let norm = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")

        switch norm {
        case "q1", "do_now", "donow", "urgent_important", "do", "critical", "now":
            return .doNow
        case "q2", "schedule", "important_not_urgent", "plan", "defer", "deep_work":
            return .schedule
        case "q3", "quick_delegate", "quickdelegate", "delegate", "quick", "two_min", "blitz":
            return .quickDelegate
        case "q4", "low_priority_sweep", "lowprioritysweep", "sweep", "archive", "delete", "noise", "low":
            return .lowPrioritySweep
        default:
            return .schedule
        }
    }
}

/// Estimated reply/handling effort bucket for an inbox message.
package enum EisenhowerEffortBucket: String, CaseIterable, Identifiable, Codable, Sendable {
    case twoMin = "two_min"
    case short = "short"
    case deepWork = "deep_work"
    case noReply = "no_reply"

    package var id: String { rawValue }

    package var estimatedMinutes: Int {
        switch self {
        case .twoMin: 2
        case .short: 10
        case .deepWork: 25
        case .noReply: 1
        }
    }

    package var sfSymbol: String {
        switch self {
        case .twoMin: "hare.fill"
        case .short: "clock"
        case .deepWork: "brain.head.profile"
        case .noReply: "checkmark.circle"
        }
    }

    package func localizedLabel(localeCode: String) -> String {
        InboxEisenhowerMatrixL10n.string("matrix.effort.\(rawValue)", localeCode: localeCode)
    }

    package static func from(raw: String) -> EisenhowerEffortBucket {
        let norm = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")

        switch norm {
        case "two_min", "twomin", "<2m", "2m", "quick", "fast":
            return .twoMin
        case "short", "5_15m", "medium", "moderate":
            return .short
        case "deep_work", "deepwork", "deep", "long", "20m+", "heavy":
            return .deepWork
        case "no_reply", "noreply", "fyi", "read_only", "none":
            return .noReply
        default:
            return .short
        }
    }
}

/// Quick personal focus presets that bias quadrant ranking and effort prioritization.
package enum EisenhowerFocusPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case balanced = "balanced"
    case fifteenMinSprint = "fifteen_min_sprint"
    case revenueAndClients = "revenue_and_clients"
    case engineeringAndOps = "engineering_and_ops"

    package var id: String { rawValue }

    package var sfSymbol: String {
        switch self {
        case .balanced: "square.grid.2x2"
        case .fifteenMinSprint: "timer"
        case .revenueAndClients: "briefcase.fill"
        case .engineeringAndOps: "wrench.and.screwdriver.fill"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        InboxEisenhowerMatrixL10n.string("matrix.focus.\(rawValue)", localeCode: localeCode)
    }

    package func aiGoalDescription(localeCode: String) -> String {
        let isZh = InboxEisenhowerMatrixL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        switch self {
        case .balanced:
            return isZh
                ? "均衡模式：综合考量截止期限、VIP 发件人与沟通价值。"
                : "Balanced triage across deadlines, VIP senders, and strategic importance."
        case .fifteenMinSprint:
            return isZh
                ? "会议前 15 分钟冲刺：优先暴露 2 分钟可速回或立刻阻断的紧急事项，其余重要长邮件延后。"
                : "15-minute pre-meeting sprint: surface 2-minute quick wins and immediate blockers first; defer deep work."
        case .revenueAndClients:
            return isZh
                ? "客户与营收优先：重点提权外部客户、合同审批、报价与发票续约邮件。"
                : "Clients & revenue priority: elevate customer threads, contract approvals, invoices, and renewals."
        case .engineeringAndOps:
            return isZh
                ? "工程与故障清零：优先处理 CI 失败、线上告警、安全验证与 API 架构阻塞。"
                : "Engineering & ops clearout: elevate CI failures, incident alerts, security checks, and API blockers."
        }
    }
}

/// A single prioritized email card inside the 2x2 Eisenhower matrix.
package struct EisenhowerMatrixItem: Identifiable, Equatable, Codable, Sendable {
    package var id: String { messageId }
    package let messageId: String
    package let senderName: String
    package let senderAddress: String
    package let originalSubject: String
    package var translatedSubject: String?
    package let detectedLanguage: String
    package var quadrant: EisenhowerQuadrant
    package var effort: EisenhowerEffortBucket
    package var urgencyScore: Int
    package var importanceScore: Int
    package var reasonZh: String
    package var reasonEn: String
    package var suggestedReplyStarter: String?
    package let hasDeadlineSignal: Bool
    package let isUnread: Bool
    package let isStarred: Bool
    package let isVip: Bool
    package let dateTs: Int64

    package init(
        messageId: String,
        senderName: String,
        senderAddress: String,
        originalSubject: String,
        translatedSubject: String? = nil,
        detectedLanguage: String,
        quadrant: EisenhowerQuadrant,
        effort: EisenhowerEffortBucket,
        urgencyScore: Int,
        importanceScore: Int,
        reasonZh: String,
        reasonEn: String,
        suggestedReplyStarter: String? = nil,
        hasDeadlineSignal: Bool,
        isUnread: Bool,
        isStarred: Bool,
        isVip: Bool = false,
        dateTs: Int64 = 0
    ) {
        self.messageId = messageId
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.originalSubject = originalSubject
        self.translatedSubject = translatedSubject
        self.detectedLanguage = detectedLanguage
        self.quadrant = quadrant
        self.effort = effort
        self.urgencyScore = min(100, max(0, urgencyScore))
        self.importanceScore = min(100, max(0, importanceScore))
        self.reasonZh = reasonZh
        self.reasonEn = reasonEn
        self.suggestedReplyStarter = suggestedReplyStarter
        self.hasDeadlineSignal = hasDeadlineSignal
        self.isUnread = isUnread
        self.isStarred = isStarred
        self.isVip = isVip
        self.dateTs = dateTs
    }

    package func reason(for localeCode: String) -> String {
        let isZh = InboxEisenhowerMatrixL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        if isZh {
            let trimmed = reasonZh.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? reasonEn : trimmed
        } else {
            let trimmed = reasonEn.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? reasonZh : trimmed
        }
    }
}

/// Complete snapshot of the 2x2 Eisenhower matrix for the current inbox scope and focus goal.
package struct EisenhowerMatrixSnapshot: Equatable, Codable, Sendable {
    package var items: [EisenhowerMatrixItem]
    package var focusPreset: EisenhowerFocusPreset
    package var focusGoal: String
    package var executiveSummaryZh: String
    package var executiveSummaryEn: String
    package var usedLiveAi: Bool
    package var isDemoPreview: Bool
    package var generatedAtTs: Int64

    package init(
        items: [EisenhowerMatrixItem],
        focusPreset: EisenhowerFocusPreset,
        focusGoal: String,
        executiveSummaryZh: String,
        executiveSummaryEn: String,
        usedLiveAi: Bool,
        isDemoPreview: Bool = false,
        generatedAtTs: Int64
    ) {
        self.items = items
        self.focusPreset = focusPreset
        self.focusGoal = focusGoal
        self.executiveSummaryZh = executiveSummaryZh
        self.executiveSummaryEn = executiveSummaryEn
        self.usedLiveAi = usedLiveAi
        self.isDemoPreview = isDemoPreview
        self.generatedAtTs = generatedAtTs
    }

    package func items(in quadrant: EisenhowerQuadrant) -> [EisenhowerMatrixItem] {
        items
            .filter { $0.quadrant == quadrant }
            .sorted { lhs, rhs in
                let lhsScore = lhs.urgencyScore + lhs.importanceScore
                let rhsScore = rhs.urgencyScore + rhs.importanceScore
                if lhsScore != rhsScore { return lhsScore > rhsScore }
                if lhs.isUnread != rhs.isUnread { return lhs.isUnread && !rhs.isUnread }
                return lhs.dateTs > rhs.dateTs
            }
    }

    package func count(in quadrant: EisenhowerQuadrant) -> Int {
        items.reduce(into: 0) { count, item in
            if item.quadrant == quadrant { count += 1 }
        }
    }

    package func estimatedMinutes(in quadrant: EisenhowerQuadrant) -> Int {
        items.reduce(into: 0) { total, item in
            if item.quadrant == quadrant {
                total += item.effort.estimatedMinutes
            }
        }
    }

    package var totalEstimatedMinutes: Int {
        items.reduce(0) { $0 + $1.effort.estimatedMinutes }
    }

    package var crossLanguageCount: Int {
        items.filter { $0.translatedSubject != nil || ($0.detectedLanguage != "ZH" && $0.detectedLanguage != "EN") }.count
    }

    package func executiveSummary(for localeCode: String) -> String {
        let isZh = InboxEisenhowerMatrixL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        if isZh {
            let trimmed = executiveSummaryZh.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? executiveSummaryEn : trimmed
        } else {
            let trimmed = executiveSummaryEn.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? executiveSummaryZh : trimmed
        }
    }
}
