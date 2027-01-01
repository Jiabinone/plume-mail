import Foundation
import PlumeModels

/// A candidate pair of attachment versions matched across emails for comparison.
public struct AttachmentVersionPair: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let baseStem: String
    public let fileExtension: String
    public let older: IndexedAttachmentItem
    public let newer: IndexedAttachmentItem
    public let isSameSender: Bool
    public let confidence: Double

    public init(
        baseStem: String,
        fileExtension: String,
        older: IndexedAttachmentItem,
        newer: IndexedAttachmentItem,
        isSameSender: Bool,
        confidence: Double
    ) {
        self.id = "\(older.id)->\(newer.id)"
        self.baseStem = baseStem
        self.fileExtension = fileExtension
        self.older = older
        self.newer = newer
        self.isSameSender = isSameSender
        self.confidence = min(1.0, max(0.0, confidence))
    }
}

/// Presentation mode inside the Version Diff Studio.
public enum AttachmentDiffMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case unified
    case sideBySide
    case table

    public var id: String { rawValue }
}

/// Semantic kind of a diff line or inline diff span.
public enum AttachmentDiffLineKind: String, Sendable, Equatable, Hashable {
    case unchanged
    case added
    case removed
    case modified
}

/// Word/token-level inline segment for modified lines.
public struct AttachmentInlineDiffSpan: Identifiable, Sendable, Equatable, Hashable {
    public let id: Int
    public let text: String
    public let kind: AttachmentDiffLineKind

    public var isChanged: Bool { kind != .unchanged }

    public init(id: Int, text: String, kind: AttachmentDiffLineKind) {
        self.id = id
        self.text = text
        self.kind = kind
    }
}

/// Single line entry in a computed diff report.
public struct AttachmentDiffLine: Identifiable, Sendable, Equatable, Hashable {
    public let id: Int
    public let oldLineNumber: Int?
    public let newLineNumber: Int?
    public let kind: AttachmentDiffLineKind
    public let oldText: String
    public let newText: String
    public let inlineSegments: [AttachmentInlineDiffSpan]?

    public init(
        id: Int,
        oldLineNumber: Int?,
        newLineNumber: Int?,
        kind: AttachmentDiffLineKind,
        oldText: String,
        newText: String,
        inlineSegments: [AttachmentInlineDiffSpan]? = nil
    ) {
        self.id = id
        self.oldLineNumber = oldLineNumber
        self.newLineNumber = newLineNumber
        self.kind = kind
        self.oldText = oldText
        self.newText = newText
        self.inlineSegments = inlineSegments
    }

    public var isChanged: Bool { kind != .unchanged }
}

/// Change status for a CSV/TSV cell diff entry.
public enum AttachmentCsvCellStatus: String, Sendable, Equatable, Hashable {
    case added
    case removed
    case modified
}

/// Cell-level semantic difference for CSV/TSV attachments.
public struct AttachmentCsvCellDiff: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let rowIndex: Int
    public let columnIndex: Int
    public let columnHeader: String
    public let oldValue: String
    public let newValue: String
    public let status: AttachmentCsvCellStatus

    public init(
        rowIndex: Int,
        columnIndex: Int,
        columnHeader: String,
        oldValue: String,
        newValue: String,
        status: AttachmentCsvCellStatus
    ) {
        self.id = "\(rowIndex):\(columnIndex)"
        self.rowIndex = rowIndex
        self.columnIndex = columnIndex
        self.columnHeader = columnHeader
        self.oldValue = oldValue
        self.newValue = newValue
        self.status = status
    }
}

/// Aggregate metrics and hunk navigation anchors for a diff report.
public struct AttachmentDiffStats: Sendable, Equatable, Hashable {
    public let addedLines: Int
    public let removedLines: Int
    public let modifiedLines: Int
    public let unchangedLines: Int
    public let similarityRatio: Double
    public let hunkIndices: [Int]
    public let usedFallback: Bool

    public init(
        addedLines: Int,
        removedLines: Int,
        modifiedLines: Int,
        unchangedLines: Int,
        similarityRatio: Double,
        hunkIndices: [Int],
        usedFallback: Bool
    ) {
        self.addedLines = addedLines
        self.removedLines = removedLines
        self.modifiedLines = modifiedLines
        self.unchangedLines = unchangedLines
        self.similarityRatio = min(1.0, max(0.0, similarityRatio))
        self.hunkIndices = hunkIndices
        self.usedFallback = usedFallback
    }

    public var totalChangedLines: Int { addedLines + removedLines + modifiedLines }
}

/// Full diff report combining line-level diff, optional CSV table diff, and statistics.
public struct AttachmentDiffReport: Sendable, Equatable, Hashable {
    public let olderName: String
    public let newerName: String
    public let lines: [AttachmentDiffLine]
    public let csvChanges: [AttachmentCsvCellDiff]
    public let stats: AttachmentDiffStats
    public let isCsvModeAvailable: Bool
    public let truncated: Bool

    public init(
        olderName: String,
        newerName: String,
        lines: [AttachmentDiffLine],
        csvChanges: [AttachmentCsvCellDiff],
        stats: AttachmentDiffStats,
        isCsvModeAvailable: Bool,
        truncated: Bool
    ) {
        self.olderName = olderName
        self.newerName = newerName
        self.lines = lines
        self.csvChanges = csvChanges
        self.stats = stats
        self.isCsvModeAvailable = isCsvModeAvailable
        self.truncated = truncated
    }
}

// MARK: - Demo Fixtures

extension AttachmentVersionDiffEngine {
    public static func demoPairs() -> [AttachmentVersionPair] {
        let msaV1 = IndexedAttachmentItem(
            messageId: "demo-diff-msa-1", accountId: "demo-work", partId: "1",
            filename: "MSA_Contract_v1.pdf", contentType: "application/pdf", sizeBytes: 184_320,
            category: .pdfInvoice, senderName: "Claire Vance (Legal)",
            senderAddr: "legal@acme-partners.example", subject: "MSA Contract Draft v1 for Review",
            messageDateTs: 1_765_440_000
        )
        let msaV2 = IndexedAttachmentItem(
            messageId: "demo-diff-msa-2", accountId: "demo-work", partId: "1",
            filename: "MSA_Contract_v2_final.pdf", contentType: "application/pdf", sizeBytes: 192_512,
            category: .pdfInvoice, senderName: "Claire Vance (Legal)",
            senderAddr: "legal@acme-partners.example", subject: "Re: MSA Contract Draft v1 — Final Redline",
            messageDateTs: 1_765_785_600
        )
        let budgetV1 = IndexedAttachmentItem(
            messageId: "demo-diff-budget-1", accountId: "demo-work", partId: "2",
            filename: "Q4_Budget_v1.csv", contentType: "text/csv", sizeBytes: 8_420,
            category: .documents, senderName: "Marcus Chen (Finance)",
            senderAddr: "finance@plume.example", subject: "Q4 Operating Budget Initial Sheet",
            messageDateTs: 1_765_353_600
        )
        let budgetV2 = IndexedAttachmentItem(
            messageId: "demo-diff-budget-2", accountId: "demo-work", partId: "2",
            filename: "Q4_Budget_Revised.csv", contentType: "text/csv", sizeBytes: 9_110,
            category: .documents, senderName: "Marcus Chen (Finance)",
            senderAddr: "finance@plume.example", subject: "Updated Q4 Operating Budget (Approved Revisions)",
            messageDateTs: 1_765_699_200
        )
        return detectVersionPairs(from: [msaV1, msaV2, budgetV1, budgetV2])
    }

    public static func demoText(for item: IndexedAttachmentItem) -> String? {
        demoTexts()[item.id]
    }

    public static func demoTexts() -> [String: String] {
        [
            "demo-diff-msa-1::1": """
            MASTER SERVICES AGREEMENT (DRAFT v1)
            Effective Date: January 1, 2027
            1. Scope of Services
            Provider shall deliver cloud email infrastructure and security auditing services.
            2. Payment Terms
            Client shall pay all undisputed invoices within Net 30 days of receipt.
            Late balances accrue interest at 1.0% per month.
            3. Liability Cap
            Aggregate liability shall not exceed $100,000 USD under this Agreement.
            4. Termination for Convenience
            Either party may terminate upon 30 days prior written notice.
            5. 保密义务 (Confidentiality)
            双方应对商业机密与客户数据承担 2 年保密义务。
            """,
            "demo-diff-msa-2::1": """
            MASTER SERVICES AGREEMENT (FINAL v2)
            Effective Date: January 15, 2027
            1. Scope of Services
            Provider shall deliver cloud email infrastructure, AI triage, and security auditing services.
            2. Payment Terms
            Client shall pay all undisputed invoices within Net 45 days of receipt.
            Late balances accrue interest at 1.5% per month after a 10-day grace period.
            3. Liability Cap
            Aggregate liability shall not exceed $250,000 USD under this Agreement.
            4. Termination for Convenience
            Either party may terminate upon 60 days prior written notice.
            5. 保密义务 (Confidentiality)
            双方应对商业机密与客户数据承担 3 年保密义务，并支持 SOC 2 Type II 审计。
            6. Governing Law
            This Agreement is governed by the laws of the State of California.
            """,
            "demo-diff-budget-1::2": """
            Department,Vendor,Category,Amount_USD,Status
            Engineering,"Cloudflare, Inc.",CDN & WAF,12400,Approved
            Engineering,AWS Production,Compute & Storage,28500,Approved
            Marketing,Linear & Figma,Design Tools,3200,Pending
            Legal,Acme Partners,Contract Review,6500,Approved
            """,
            "demo-diff-budget-2::2": """
            Department,Vendor,Category,Amount_USD,Status
            Engineering,"Cloudflare, Inc.",CDN & WAF,14800,Approved
            Engineering,AWS Production,Compute & Storage,26900,Approved
            Legal,Acme Partners,Contract Review,8200,Approved
            Security,Vanta Compliance,SOC 2 Audit,11500,Approved
            """,
        ]
    }
}
