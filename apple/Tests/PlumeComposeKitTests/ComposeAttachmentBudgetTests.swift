import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Test func emptyAttachmentsProduceHealthyZeroBudgetReport() {
    let report = ComposeAttachmentBudgetEngine.analyze([])

    #expect(report.totalBytes == 0)
    #expect(report.maxBytes == ComposeAttachmentLimits.maxTotalBytes)
    #expect(report.usageRatio == 0)
    #expect(report.tier == .healthy)
    #expect(!report.exceedsStrictProviderAdvisory)
    #expect(report.uploadingCount == 0)
    #expect(report.failedCount == 0)
    #expect(report.risksByAttachmentId.isEmpty)
    #expect(report.totalRiskyCount == 0)
    #expect(report.largestAttachmentId == nil)
}

@Test func budgetTiersSwitchAtSeventyFivePercentAndOneHundredPercentAndExcludeErrors() {
    let maxBytes = ComposeAttachmentLimits.maxTotalBytes // 25 MiB = 26_214_400
    let seventyFivePercent = (maxBytes * 3) / 4          // 18.75 MiB = 19_660_800
    let twentyMiB = 20 * 1024 * 1024

    // Just below 75% -> healthy
    let healthyReport = ComposeAttachmentBudgetEngine.analyze([
        ComposeAttachment(filename: "report.pdf", sizeBytes: seventyFivePercent - 1),
    ])
    #expect(healthyReport.tier == .healthy)
    #expect(!healthyReport.exceedsStrictProviderAdvisory)

    // Exactly 75% -> warning, below 20 MiB advisory
    let warningAt75 = ComposeAttachmentBudgetEngine.analyze([
        ComposeAttachment(filename: "report.pdf", sizeBytes: seventyFivePercent),
    ])
    #expect(warningAt75.tier == .warning)
    #expect(warningAt75.usageRatio == 0.75)
    #expect(!warningAt75.exceedsStrictProviderAdvisory)

    // Exactly 20 MiB -> still not exceeding 20 MiB advisory; 20 MiB + 1 -> exceeds advisory
    let at20MiB = ComposeAttachmentBudgetEngine.analyze([
        ComposeAttachment(filename: "deck.pdf", sizeBytes: twentyMiB),
    ])
    #expect(at20MiB.tier == .warning)
    #expect(!at20MiB.exceedsStrictProviderAdvisory)

    let over20MiB = ComposeAttachmentBudgetEngine.analyze([
        ComposeAttachment(filename: "deck.pdf", sizeBytes: twentyMiB + 1),
    ])
    #expect(over20MiB.tier == .warning)
    #expect(over20MiB.exceedsStrictProviderAdvisory)

    // Exactly 100% -> warning (not exceeded yet)
    let exactMax = ComposeAttachmentBudgetEngine.analyze([
        ComposeAttachment(filename: "archive.zip", sizeBytes: maxBytes),
    ])
    #expect(exactMax.tier == .warning)
    #expect(exactMax.usageRatio == 1.0)

    // Over 100% -> exceeded
    let exceeded = ComposeAttachmentBudgetEngine.analyze([
        ComposeAttachment(filename: "a.zip", sizeBytes: maxBytes),
        ComposeAttachment(filename: "b.txt", sizeBytes: 1),
    ])
    #expect(exceeded.tier == .exceeded)
    #expect(exceeded.usageRatio > 1.0)

    // Errored attachments are excluded from active byte totals, while uploading attachments count
    let small = ComposeAttachment(filename: "notes.txt", sizeBytes: 1_024)
    let uploading = ComposeAttachment(filename: "video.mov", sizeBytes: 10_000_000, isUploading: true)
    let failedHuge = ComposeAttachment(filename: "huge.bin", sizeBytes: 24_000_000, error: "Upload timed out")
    let mixed = ComposeAttachmentBudgetEngine.analyze([small, uploading, failedHuge])

    #expect(mixed.totalBytes == 10_001_024)
    #expect(mixed.tier == .healthy)
    #expect(mixed.uploadingCount == 1)
    #expect(mixed.failedCount == 1)
    #expect(mixed.largestAttachmentId == uploading.id)
}

@Test func detectsSensitiveCredentialExecutableAndDuplicateFilenameRisks() {
    let sensitiveNames = [
        "prod-cert.pem",
        "DEPLOY.KEY",
        "signing.p12",
        "legacy.pfx",
        ".env",
        ".env.production",
        "secrets.env",
        "vault.kdbx",
        "backup.id_rsa",
        "id_rsa",
        "id_ed25519",
        ".id_ed25519",
    ]
    for name in sensitiveNames {
        let item = ComposeAttachment(filename: name, sizeBytes: 512)
        let report = ComposeAttachmentBudgetEngine.analyze([item])
        #expect(
            report.risksByAttachmentId[item.id] == [.sensitiveCredential],
            "Expected sensitiveCredential for \(name)"
        )
    }

    let executableNames = [
        "Setup.exe",
        "Plume-Installer.DMG ",
        "package.pkg",
        "Helper.app",
        "deploy.sh.",
        "run.bat",
        "launch.cmd",
        "audit.ps1",
        "driver.msi",
    ]
    for name in executableNames {
        let item = ComposeAttachment(filename: name, sizeBytes: 2_048)
        let report = ComposeAttachmentBudgetEngine.analyze([item])
        #expect(
            report.risksByAttachmentId[item.id] == [.executableOrScript],
            "Expected executableOrScript for \(name)"
        )
    }

    let dupA = ComposeAttachment(filename: "Q4-Summary.pdf", sizeBytes: 4_096)
    let dupB = ComposeAttachment(filename: " q4-summary.PDF ", sizeBytes: 8_192)
    let safeUnique = ComposeAttachment(filename: "Appendix.txt", sizeBytes: 1_024)
    let combinedDupExec = ComposeAttachment(filename: "Deploy.sh", sizeBytes: 512)
    let combinedDupExec2 = ComposeAttachment(filename: "deploy.sh", sizeBytes: 512)

    let report = ComposeAttachmentBudgetEngine.analyze([
        dupA,
        dupB,
        safeUnique,
        combinedDupExec,
        combinedDupExec2,
    ])

    #expect(report.risksByAttachmentId[dupA.id] == [.duplicateFilename])
    #expect(report.risksByAttachmentId[dupB.id] == [.duplicateFilename])
    #expect(report.risksByAttachmentId[safeUnique.id] == nil)
    #expect(report.risksByAttachmentId[combinedDupExec.id] == [.executableOrScript, .duplicateFilename])
    #expect(report.risksByAttachmentId[combinedDupExec2.id] == [.executableOrScript, .duplicateFilename])
    #expect(report.totalRiskyCount == 4)
}

@Test func sortedPreservesAddedOrderAndDeterministicallySortsLargestFirst() {
    let first = ComposeAttachment(filename: "small.txt", sizeBytes: 500)
    let second = ComposeAttachment(filename: "tie-first.pdf", sizeBytes: 4_096)
    let third = ComposeAttachment(filename: "huge.mov", sizeBytes: 12_000_000)
    let fourth = ComposeAttachment(filename: "tie-second.pdf", sizeBytes: 4_096)
    let input = [first, second, third, fourth]

    let added = ComposeAttachmentBudgetEngine.sorted(input, mode: .addedOrder)
    #expect(added.map(\.id) == input.map(\.id))

    let largestFirst = ComposeAttachmentBudgetEngine.sorted(input, mode: .largestFirst)
    #expect(largestFirst.map(\.id) == [third.id, second.id, fourth.id, first.id])
}

@Test func demoBudgetAttachmentsShowcaseWarningTierRisksAndSorting() {
    let enDemo = ComposeAttachmentBudgetEngine.demoBudgetAttachments(localeCode: "en")
    let zhDemo = ComposeAttachmentBudgetEngine.demoBudgetAttachments(localeCode: "zh-Hans")

    #expect(enDemo.count >= 4)
    #expect(enDemo.count == zhDemo.count)

    let enReport = ComposeAttachmentBudgetEngine.analyze(enDemo)
    #expect(enReport.tier == .warning)
    #expect(enReport.exceedsStrictProviderAdvisory)
    #expect(enReport.failedCount >= 1)
    #expect(enReport.totalRiskyCount >= 3)

    let allKinds = Set(enReport.risksByAttachmentId.values.flatMap { $0 })
    #expect(allKinds.contains(.sensitiveCredential))
    #expect(allKinds.contains(.executableOrScript))
    #expect(allKinds.contains(.duplicateFilename))

    let sorted = ComposeAttachmentBudgetEngine.sorted(enDemo, mode: .largestFirst)
    #expect(sorted.map(\.id) != enDemo.map(\.id))
    #expect(sorted.first?.id == enReport.largestAttachmentId)
}

@Test func composeAttachmentBudgetL10nEnAndZhParity() {
    let enKeys = Set(ComposeAttachmentBudgetL10n.enTable.keys)
    let zhKeys = Set(ComposeAttachmentBudgetL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = ComposeAttachmentBudgetL10n.enTable[key]!
        let zhVal = ComposeAttachmentBudgetL10n.zhHansTable[key]!
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enMatches = placeholderRegex.matches(
            in: enVal,
            range: NSRange(enVal.startIndex..., in: enVal)
        ).map { String(enVal[Range($0.range, in: enVal)!]) }
        let zhMatches = placeholderRegex.matches(
            in: zhVal,
            range: NSRange(zhVal.startIndex..., in: zhVal)
        ).map { String(zhVal[Range($0.range, in: zhVal)!]) }
        #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
    }

    #expect(ComposeAttachmentBudgetL10n.string("compose.budget.title", localeCode: "en") == "Attachments")
    #expect(ComposeAttachmentBudgetL10n.string("compose.budget.title", localeCode: "zh-Hans") == "附件")
    #expect(ComposeAttachmentBudgetL10n.format("compose.budget.clear_failed", localeCode: "en", Int64(2)) == "Clear Failed (2)")
    #expect(ComposeAttachmentBudgetL10n.format("compose.budget.clear_failed", localeCode: "zh-Hans", Int64(2)) == "清除失败 (2)")
}
