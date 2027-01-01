import Foundation
import PlumeModels

/// Display mode inside Email Revision Diff Studio.
public enum EmailDiffViewMode: String, CaseIterable, Sendable, Identifiable {
    case unified
    case sideBySide
    case changesOnly

    public var id: String { rawValue }

    public func label(localeCode: String) -> String {
        switch self {
        case .unified:
            return EmailRevisionDiffL10n.string("email_diff.mode.unified", localeCode: localeCode)
        case .sideBySide:
            return EmailRevisionDiffL10n.string("email_diff.mode.side_by_side", localeCode: localeCode)
        case .changesOnly:
            return EmailRevisionDiffL10n.string("email_diff.mode.changes_only", localeCode: localeCode)
        }
    }
}

/// Line-level diff classification.
public enum EmailDiffLineKind: String, Sendable, Equatable, Hashable {
    case unchanged
    case added
    case removed
    case modified
}

/// Inline word/token-level span classification for modified lines.
public enum EmailDiffTokenKind: String, Sendable, Equatable, Hashable {
    case unchanged
    case added
    case removed
}

/// A single inline token span within a modified line.
public struct EmailDiffTokenSpan: Sendable, Equatable, Hashable {
    public let kind: EmailDiffTokenKind
    public let text: String

    public init(kind: EmailDiffTokenKind, text: String) {
        self.kind = kind
        self.text = text
    }
}

/// A single aligned row in the computed line diff.
public struct EmailDiffLine: Sendable, Equatable, Identifiable {
    public let id: Int
    public let kind: EmailDiffLineKind
    public let baseLineNumber: Int?
    public let targetLineNumber: Int?
    public let baseText: String
    public let targetText: String
    public let inlineSpans: [EmailDiffTokenSpan]

    public var isChanged: Bool {
        kind != .unchanged
    }

    public init(
        id: Int,
        kind: EmailDiffLineKind,
        baseLineNumber: Int?,
        targetLineNumber: Int?,
        baseText: String,
        targetText: String,
        inlineSpans: [EmailDiffTokenSpan] = []
    ) {
        self.id = id
        self.kind = kind
        self.baseLineNumber = baseLineNumber
        self.targetLineNumber = targetLineNumber
        self.baseText = baseText
        self.targetText = targetText
        self.inlineSpans = inlineSpans
    }
}

/// Collapsible display row entry for Unified / Side-by-Side / Changes-Only presentation.
public enum EmailDiffDisplayRow: Sendable, Equatable, Identifiable {
    case line(EmailDiffLine)
    case collapsed(id: String, hiddenCount: Int)

    public var id: String {
        switch self {
        case .line(let line):
            return "line-\(line.id)"
        case .collapsed(let id, _):
            return id
        }
    }
}

/// Aggregate metrics for an email body diff.
public struct EmailDiffStats: Sendable, Equatable {
    public let addedLines: Int
    public let removedLines: Int
    public let modifiedLines: Int
    public let unchangedLines: Int
    public let similarityRatio: Double
    public let hunkLineIds: [Int]
    public let truncated: Bool

    public var totalChangedLines: Int {
        addedLines + removedLines + modifiedLines
    }

    public init(
        addedLines: Int,
        removedLines: Int,
        modifiedLines: Int,
        unchangedLines: Int,
        similarityRatio: Double,
        hunkLineIds: [Int],
        truncated: Bool = false
    ) {
        self.addedLines = addedLines
        self.removedLines = removedLines
        self.modifiedLines = modifiedLines
        self.unchangedLines = unchangedLines
        self.similarityRatio = similarityRatio
        self.hunkLineIds = hunkLineIds
        self.truncated = truncated
    }
}

/// Normalized input representation for a single email message.
public struct EmailDiffInput: Sendable, Equatable, Identifiable {
    public let id: String
    public let subject: String
    public let senderName: String
    public let senderAddress: String
    public let date: Date
    public let textBody: String
    public let htmlBody: String?
    public let snippet: String
    public let usedSnippetFallback: Bool

    public var senderDisplay: String {
        let trimmed = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? senderAddress : trimmed
    }

    public init(
        id: String,
        subject: String,
        senderName: String,
        senderAddress: String,
        date: Date,
        textBody: String,
        htmlBody: String? = nil,
        snippet: String = "",
        usedSnippetFallback: Bool = false
    ) {
        self.id = id
        self.subject = subject
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.date = date
        self.textBody = textBody
        self.htmlBody = htmlBody
        self.snippet = snippet
        self.usedSnippetFallback = usedSnippetFallback
    }

    public init(summary: MessageSummary, detail: MessageDetail?) {
        let bodyText = detail?.textBody ?? ""
        let htmlText = detail?.htmlBody ?? detail?.sanitizedHtml
        let hasBody = !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !(htmlText?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        self.init(
            id: summary.id,
            subject: summary.subject,
            senderName: summary.from.name ?? "",
            senderAddress: summary.from.address,
            date: summary.date,
            textBody: hasBody ? bodyText : summary.snippet,
            htmlBody: htmlText,
            snippet: summary.snippet,
            usedSnippetFallback: !hasBody && !summary.snippet.isEmpty
        )
    }
}

/// Complete computed result returned by `EmailRevisionDiffEngine`.
public struct EmailDiffResult: Sendable, Equatable {
    public let lines: [EmailDiffLine]
    public let stats: EmailDiffStats
    public let contextLines: Int
    public let stripQuotesAndSignatures: Bool
    public let normalizedBaseText: String
    public let normalizedTargetText: String

    public init(
        lines: [EmailDiffLine],
        stats: EmailDiffStats,
        contextLines: Int,
        stripQuotesAndSignatures: Bool,
        normalizedBaseText: String,
        normalizedTargetText: String
    ) {
        self.lines = lines
        self.stats = stats
        self.contextLines = contextLines
        self.stripQuotesAndSignatures = stripQuotesAndSignatures
        self.normalizedBaseText = normalizedBaseText
        self.normalizedTargetText = normalizedTargetText
    }
}

/// Suggested Base + Compare message IDs for auto-selecting a thread diff pair.
public struct EmailDiffPairSuggestion: Sendable, Equatable {
    public let baseId: String
    public let targetId: String

    public init(baseId: String, targetId: String) {
        self.baseId = baseId
        self.targetId = targetId
    }
}

/// Container for built-in `--demo` revision comparison samples.
public enum EmailDiffDemoData: Sendable {
    public static let baseDemoId = "demo-revision-base-v1"
    public static let targetDemoId = "demo-revision-target-v2"

    public static func samplePair(localeCode: String) -> (base: EmailDiffInput, target: EmailDiffInput) {
        let now = Date()
        let baseDate = now.addingTimeInterval(-3600 * 18)
        let targetDate = now.addingTimeInterval(-3600 * 2)
        let isZh = localeCode.lowercased().hasPrefix("zh")

        let baseBody = isZh
            ? """
              Hi 团队，

              附上 Q2 云原生邮件网关合作报价（v1 初稿），请审阅：
              1. 授权规模：150 席位（含标准邮件归档与基础检索）
              2. 年度总价：$12,800 USD（支持按季度付款）
              3. 交付周期：2027-02-15 前完成沙箱联调
              4. 售后支持：工作日 5×8 邮件工单响应

              如需调整商务条款，请直接回复本邮件。

              -- 
              林澄 · 商务合作总监
              CloudGate Tech

              在 2027-01-01 08:30，采购部 <procurement@acme.example.com> 写道：
              > 请提供最新版 Q2 报价与 SLA 说明。
              > 谢谢！
              """
            : """
              Hi Team,

              Please review the Q2 Cloud Mail Gateway proposal (Draft v1):
              1. License scope: 150 seats (includes standard archiving and basic search)
              2. Annual total: $12,800 USD (quarterly billing supported)
              3. Delivery milestone: Sandbox integration by 2027-02-15
              4. Support SLA: Business-hours 5x8 email ticket response

              Let us know if you need any commercial adjustments.

              -- 
              Claire Lin · Commercial Partnerships
              CloudGate Tech

              On Fri, Jan 1, 2027 at 8:30 AM Procurement <procurement@acme.example.com> wrote:
              > Please share the updated Q2 quote and SLA terms.
              > Thanks!
              """

        let targetBody = isZh
            ? """
              Hi 团队，

              附上 Q2 云原生邮件网关合作报价（v2 终稿，已对齐法务意见），请审阅：
              1. 授权规模：220 席位（含标准邮件归档与 AI 全文语义检索）
              2. 年度总价：$14,500 USD（年付享 95 折优惠）
              3. 交付周期：2027-02-28 前完成生产环境灰度上线
              4. 售后支持：工作日 7×24 专属群与电话响应
              5. 安全合规：新增 ISO 27001 审计日志导出模块

              如需调整商务条款，请直接回复本邮件。

              -- 
              林澄 · 商务合作总监
              CloudGate Tech

              在 2027-01-01 14:15，法务审核 <legal@acme.example.com> 写道：
              > 席位已上调至 220，请同步补充审计日志交付项。
              """
            : """
              Hi Team,

              Please review the Q2 Cloud Mail Gateway proposal (Final v2, legal-approved):
              1. License scope: 220 seats (includes standard archiving and AI semantic search)
              2. Annual total: $14,500 USD (5% discount for annual prepayment)
              3. Delivery milestone: Production canary rollout by 2027-02-28
              4. Support SLA: 7x24 dedicated channel and phone escalation
              5. Compliance: Added ISO 27001 audit-log export module

              Let us know if you need any commercial adjustments.

              -- 
              Claire Lin · Commercial Partnerships
              CloudGate Tech

              On Fri, Jan 1, 2027 at 2:15 PM Legal Review <legal@acme.example.com> wrote:
              > Seat count increased to 220; please include audit-log export in scope.
              """

        let subjectBase = isZh ? "Q2 云原生邮件网关合作报价 (v1)" : "Q2 Cloud Mail Gateway Proposal (v1)"
        let subjectTarget = isZh ? "Re: Q2 云原生邮件网关合作报价 (v2 终稿)" : "Re: Q2 Cloud Mail Gateway Proposal (v2 Final)"

        let base = EmailDiffInput(
            id: baseDemoId,
            subject: subjectBase,
            senderName: isZh ? "林澄" : "Claire Lin",
            senderAddress: "claire@cloudgate.example.com",
            date: baseDate,
            textBody: baseBody
        )
        let target = EmailDiffInput(
            id: targetDemoId,
            subject: subjectTarget,
            senderName: isZh ? "林澄" : "Claire Lin",
            senderAddress: "claire@cloudgate.example.com",
            date: targetDate,
            textBody: targetBody
        )
        return (base, target)
    }
}
