import Foundation
import PlumeModels

public enum ComposeAttachmentBudgetTier: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case healthy
    case warning
    case exceeded
}

public enum ComposeAttachmentRiskKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case sensitiveCredential
    case executableOrScript
    case duplicateFilename
}

public enum ComposeAttachmentSortMode: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case addedOrder
    case largestFirst
}

public struct ComposeAttachmentBudgetReport: Sendable, Equatable {
    public let totalBytes: Int
    public let maxBytes: Int
    public let usageRatio: Double
    public let tier: ComposeAttachmentBudgetTier
    public let exceedsStrictProviderAdvisory: Bool
    public let uploadingCount: Int
    public let failedCount: Int
    public let risksByAttachmentId: [UUID: [ComposeAttachmentRiskKind]]
    public let totalRiskyCount: Int
    public let largestAttachmentId: UUID?

    public init(
        totalBytes: Int,
        maxBytes: Int,
        usageRatio: Double,
        tier: ComposeAttachmentBudgetTier,
        exceedsStrictProviderAdvisory: Bool,
        uploadingCount: Int,
        failedCount: Int,
        risksByAttachmentId: [UUID: [ComposeAttachmentRiskKind]],
        totalRiskyCount: Int,
        largestAttachmentId: UUID?
    ) {
        self.totalBytes = totalBytes
        self.maxBytes = maxBytes
        self.usageRatio = usageRatio
        self.tier = tier
        self.exceedsStrictProviderAdvisory = exceedsStrictProviderAdvisory
        self.uploadingCount = uploadingCount
        self.failedCount = failedCount
        self.risksByAttachmentId = risksByAttachmentId
        self.totalRiskyCount = totalRiskyCount
        self.largestAttachmentId = largestAttachmentId
    }
}

public enum ComposeAttachmentBudgetEngine: Sendable {
    /// Stricter outbound attachment threshold common on Exchange, iCloud, and corporate relays (20 MiB).
    public static let strictProviderAdvisoryBytes: Int = 20 * 1024 * 1024
    public static let warningRatioThreshold: Double = 0.75

    private static let sensitiveExtensions: Set<String> = [
        "pem", "key", "p12", "pfx", "env", "kdbx", "id_rsa", "id_ed25519"
    ]

    private static let sensitiveExactBasenames: Set<String> = [
        ".env", "id_rsa", "id_ed25519", ".id_rsa", ".id_ed25519"
    ]

    private static let executableExtensions: Set<String> = [
        "exe", "dmg", "pkg", "app", "sh", "bat", "cmd", "ps1", "msi"
    ]

    /// Analyzes compose attachments for size budget health, strict-provider advisories,
    /// upload/failure status, and per-file safety/duplicate risks.
    public static func analyze(
        _ attachments: [ComposeAttachment],
        maxBytes: Int = ComposeAttachmentLimits.maxTotalBytes
    ) -> ComposeAttachmentBudgetReport {
        let clampedMax = max(1, maxBytes)
        let activeBytes = ComposeAttachmentLimits.totalBytes(of: attachments)
        let usageRatio = maxBytes <= 0
            ? (activeBytes > 0 ? Double.infinity : 0.0)
            : Double(activeBytes) / Double(clampedMax)
        let exceedsStrictProviderAdvisory = activeBytes > strictProviderAdvisoryBytes

        let tier: ComposeAttachmentBudgetTier
        if activeBytes > max(0, maxBytes) {
            tier = .exceeded
        } else if usageRatio >= warningRatioThreshold || exceedsStrictProviderAdvisory {
            tier = .warning
        } else {
            tier = .healthy
        }

        let uploadingCount = attachments.reduce(0) { $0 + ($1.isUploading ? 1 : 0) }
        let failedCount = attachments.reduce(0) { $0 + ($1.error != nil ? 1 : 0) }

        var filenameCounts: [String: Int] = [:]
        for attachment in attachments {
            let normalized = normalizedFilename(attachment.filename)
            if !normalized.isEmpty {
                filenameCounts[normalized, default: 0] += 1
            }
        }

        var risksByAttachmentId: [UUID: [ComposeAttachmentRiskKind]] = [:]
        for attachment in attachments {
            let risks = detectRisks(for: attachment, filenameCounts: filenameCounts)
            if !risks.isEmpty {
                risksByAttachmentId[attachment.id] = risks
            }
        }

        let activeAttachments = attachments.filter { $0.error == nil }
        let largestPool = activeAttachments.isEmpty ? attachments : activeAttachments
        let largestAttachmentId = largestPool.max(by: { lhs, rhs in
            lhs.sizeBytes < rhs.sizeBytes
        })?.id

        return ComposeAttachmentBudgetReport(
            totalBytes: activeBytes,
            maxBytes: maxBytes,
            usageRatio: usageRatio,
            tier: tier,
            exceedsStrictProviderAdvisory: exceedsStrictProviderAdvisory,
            uploadingCount: uploadingCount,
            failedCount: failedCount,
            risksByAttachmentId: risksByAttachmentId,
            totalRiskyCount: risksByAttachmentId.count,
            largestAttachmentId: largestAttachmentId
        )
    }

    /// Returns attachments in either insertion order or deterministic largest-first order.
    public static func sorted(
        _ attachments: [ComposeAttachment],
        mode: ComposeAttachmentSortMode
    ) -> [ComposeAttachment] {
        switch mode {
        case .addedOrder:
            return attachments
        case .largestFirst:
            return attachments.enumerated().sorted { lhs, rhs in
                if lhs.element.sizeBytes != rhs.element.sizeBytes {
                    return lhs.element.sizeBytes > rhs.element.sizeBytes
                }
                return lhs.offset < rhs.offset
            }.map(\.element)
        }
    }

    /// In-memory sample attachments for `--demo --open-compose` visual QA (`PLUME_DEMO_ATTACHMENTS=budget`).
    public static func demoBudgetAttachments(localeCode: String = "en") -> [ComposeAttachment] {
        let mib = 1024 * 1024
        let kib = 1024
        let errorText = ComposeAttachmentBudgetL10n.string("compose.budget.demo_upload_error", localeCode: localeCode)
        return [
            ComposeAttachment(
                id: UUID(uuidString: "A1000000-0000-0000-0000-000000000001")!,
                uploadId: "demo-att-1",
                filename: "staging-deploy.pem",
                sizeBytes: 24 * kib
            ),
            ComposeAttachment(
                id: UUID(uuidString: "A1000000-0000-0000-0000-000000000002")!,
                uploadId: "demo-att-2",
                filename: "Q4-Product-Walkthrough.mov",
                sizeBytes: (12 * mib) + (600 * kib)
            ),
            ComposeAttachment(
                id: UUID(uuidString: "A1000000-0000-0000-0000-000000000003")!,
                uploadId: "demo-att-3",
                filename: "Release-Assets-Bundle.zip",
                sizeBytes: (6 * mib) + (800 * kib)
            ),
            ComposeAttachment(
                id: UUID(uuidString: "A1000000-0000-0000-0000-000000000004")!,
                uploadId: "demo-att-4",
                filename: "Release-Assets-Bundle.zip",
                sizeBytes: (2 * mib) + (100 * kib)
            ),
            ComposeAttachment(
                id: UUID(uuidString: "A1000000-0000-0000-0000-000000000005")!,
                filename: "install-helper.sh",
                sizeBytes: 14 * kib,
                error: errorText
            ),
        ]
    }

    private static func normalizedFilename(_ filename: String) -> String {
        filename
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private static func detectRisks(
        for attachment: ComposeAttachment,
        filenameCounts: [String: Int]
    ) -> [ComposeAttachmentRiskKind] {
        var risks: [ComposeAttachmentRiskKind] = []
        let basename = sanitizedLowercaseBasename(attachment.filename)
        let ext = (basename as NSString).pathExtension

        if sensitiveExtensions.contains(ext)
            || sensitiveExactBasenames.contains(basename)
            || basename.hasPrefix(".env.") {
            risks.append(.sensitiveCredential)
        }

        if executableExtensions.contains(ext) {
            risks.append(.executableOrScript)
        }

        let normalized = normalizedFilename(attachment.filename)
        if !normalized.isEmpty, (filenameCounts[normalized] ?? 0) >= 2 {
            risks.append(.duplicateFilename)
        }

        return risks
    }

    private static func sanitizedLowercaseBasename(_ rawFilename: String) -> String {
        var component = (rawFilename.trimmingCharacters(in: .whitespacesAndNewlines) as NSString)
            .lastPathComponent
            .lowercased()
        while component.hasSuffix(".") || component.hasSuffix(" ") {
            component.removeLast()
        }
        return component
    }
}
