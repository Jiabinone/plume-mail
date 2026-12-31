import Foundation
import Testing
@testable import PlumeModels

@Test func safeCommonAttachmentsReportSafe() {
    let cases: [(String, String, UInt64, String)] = [
        ("Stripe-Receipt-2026-12.pdf", "application/pdf", 12_400, "pdf"),
        ("Plume-Icon-Preview.png", "image/png", 4_096, "png"),
        ("vacation-photo.JPG", "image/jpeg", 2_048_000, "jpg"),
        ("invite.ics", "text/calendar; method=REQUEST; charset=UTF-8", 1_024, "ics"),
        ("Plume-HIG-Checklist.txt", "text/plain; charset=utf-8", 512, "txt"),
        ("Shortcuts-Reference.md", "text/markdown", 768, "md"),
        ("Q1-Summary.xlsx", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", 42_000, "xlsx"),
        ("report.2026.pdf", "application/octet-stream", 8_192, "pdf"),
        ("Report.PDF", "Application/PDF; name=\"Report.PDF\"", 8_192, "pdf"),
    ]

    for (filename, mime, size, expectedExt) in cases {
        let report = AttachmentSafetyAnalyzer.assess(
            filename: filename,
            contentType: mime,
            sizeBytes: size
        )
        #expect(report.level == .safe, "Expected .safe for \(filename) (\(mime))")
        #expect(report.findings.isEmpty, "Expected no findings for \(filename)")
        #expect(report.effectiveExtension == expectedExt)
        #expect(!report.requiresConfirmation)
    }
}

@Test func executableAndScriptAttachmentsReportHighRisk() {
    let dangerousFiles = [
        ("Setup.exe", "application/x-msdownload", "exe"),
        ("Install.dmg", "application/x-apple-diskimage", "dmg"),
        ("Update.pkg", "application/octet-stream", "pkg"),
        ("RunMe.command", "text/plain", "command"),
        ("bootstrap.sh", "application/x-sh", "sh"),
        ("Payload.ps1", "application/octet-stream", "ps1"),
        ("Helper.app", "application/octet-stream", "app"),
        ("launcher.bat", "application/octet-stream", "bat"),
        ("macro.vbs", "text/plain", "vbs"),
        ("script.js", "application/javascript", "js"),
        ("installer.msi", "application/x-msi", "msi"),
        ("app.apk", "application/vnd.android.package-archive", "apk"),
        ("agent.jar", "application/java-archive", "jar"),
        ("shortcut.lnk", "application/x-ms-shortcut", "lnk"),
    ]

    for (filename, mime, expectedExt) in dangerousFiles {
        let report = AttachmentSafetyAnalyzer.assess(
            filename: filename,
            contentType: mime,
            sizeBytes: 24_576
        )
        #expect(report.level == .highRisk, "Expected .highRisk for \(filename)")
        #expect(report.reasons.contains(.executableOrScript), "Expected .executableOrScript for \(filename)")
        #expect(report.effectiveExtension == expectedExt)
        #expect(report.requiresConfirmation)
    }
}

@Test func doubleExtensionAndTrailingWhitespaceObfuscationDetected() {
    let spoofed = AttachmentSafetyAnalyzer.assess(
        filename: "Invoice_2026.PDF.EXE   ",
        contentType: "application/octet-stream",
        sizeBytes: 98_304
    )
    #expect(spoofed.level == .highRisk)
    #expect(spoofed.effectiveExtension == "exe")
    #expect(spoofed.reasons.contains(.doubleExtension))
    #expect(spoofed.reasons.contains(.executableOrScript))
    #expect(spoofed.sanitizedDisplayName == "Invoice_2026.PDF.EXE")

    let trailingDot = AttachmentSafetyAnalyzer.assess(
        filename: "Contract.docx.command. ",
        contentType: "application/octet-stream",
        sizeBytes: 2_048
    )
    #expect(trailingDot.level == .highRisk)
    #expect(trailingDot.effectiveExtension == "command")
    #expect(trailingDot.reasons.contains(.doubleExtension))
    #expect(trailingDot.reasons.contains(.executableOrScript))

    let phishingHtml = AttachmentSafetyAnalyzer.assess(
        filename: "Statement.pdf.html",
        contentType: "text/html",
        sizeBytes: 4_096
    )
    #expect(phishingHtml.level == .highRisk)
    #expect(phishingHtml.effectiveExtension == "html")
    #expect(phishingHtml.reasons.contains(.doubleExtension))

    // Version numbers in filename should not falsely trigger doubleExtension
    let versionedDmg = AttachmentSafetyAnalyzer.assess(
        filename: "Plume-v1.2.dmg",
        contentType: "application/x-apple-diskimage",
        sizeBytes: 15_000_000
    )
    #expect(versionedDmg.level == .highRisk)
    #expect(versionedDmg.reasons.contains(.executableOrScript))
    #expect(!versionedDmg.reasons.contains(.doubleExtension))
}

@Test func bidiControlCharactersDetectedAndStrippedFromDisplayName() {
    // Classic RTLO attack: renders visually as "invoice_exe.pdf" while real extension is .exe
    let rtlo = AttachmentSafetyAnalyzer.assess(
        filename: "invoice_\u{202E}fdp.exe",
        contentType: "application/octet-stream",
        sizeBytes: 64_000
    )
    #expect(rtlo.level == .highRisk)
    #expect(rtlo.reasons.contains(.bidiOverride))
    #expect(rtlo.reasons.contains(.executableOrScript))
    #expect(!rtlo.sanitizedDisplayName.contains("\u{202E}"))
    #expect(rtlo.sanitizedDisplayName == "invoice_fdp.exe")

    // Isolate control characters (U+2066..U+2069) even with .pdf suffix
    let isolate = AttachmentSafetyAnalyzer.assess(
        filename: "tax_\u{2067}2026\u{2069}.pdf",
        contentType: "application/pdf",
        sizeBytes: 12_000
    )
    #expect(isolate.level == .highRisk)
    #expect(isolate.reasons.contains(.bidiOverride))
    #expect(isolate.sanitizedDisplayName == "tax_2026.pdf")
}

@Test func cautionCategoriesFlaggedAppropriately() {
    let macro = AttachmentSafetyAnalyzer.assess(
        filename: "Q4-Budget.xlsm",
        contentType: "application/vnd.ms-excel.sheet.macroEnabled.12",
        sizeBytes: 85_000
    )
    #expect(macro.level == .caution)
    #expect(macro.reasons == [.macroEnabledDocument])
    #expect(!macro.requiresConfirmation)

    let archive = AttachmentSafetyAnalyzer.assess(
        filename: "Q4-Release-Assets.zip",
        contentType: "application/zip",
        sizeBytes: 1_200_000
    )
    #expect(archive.level == .caution)
    #expect(archive.reasons == [.archiveContainer])

    let tarGz = AttachmentSafetyAnalyzer.assess(
        filename: "logs-backup.tar.gz",
        contentType: "application/gzip",
        sizeBytes: 512_000
    )
    #expect(tarGz.level == .caution)
    #expect(tarGz.reasons == [.archiveContainer])
    #expect(!tarGz.reasons.contains(.doubleExtension))

    let svg = AttachmentSafetyAnalyzer.assess(
        filename: "diagram.svg",
        contentType: "image/svg+xml",
        sizeBytes: 3_200
    )
    #expect(svg.level == .caution)
    #expect(svg.reasons == [.activeWebContent])
}

@Test func mimeMismatchDetectedAsHighRisk() {
    let pdfClaimedHtml = AttachmentSafetyAnalyzer.assess(
        filename: "invoice.html",
        contentType: "application/pdf",
        sizeBytes: 8_192
    )
    #expect(pdfClaimedHtml.level == .highRisk)
    #expect(pdfClaimedHtml.reasons.contains(.mimeMismatch))
    #expect(pdfClaimedHtml.reasons.contains(.activeWebContent))

    let pngClaimedSvg = AttachmentSafetyAnalyzer.assess(
        filename: "avatar.svg",
        contentType: "image/png",
        sizeBytes: 4_096
    )
    #expect(pngClaimedSvg.level == .highRisk)
    #expect(pngClaimedSvg.reasons.contains(.mimeMismatch))

    let disguisedExecutableMime = AttachmentSafetyAnalyzer.assess(
        filename: "invoice.pdf",
        contentType: "application/x-msdownload",
        sizeBytes: 45_000
    )
    #expect(disguisedExecutableMime.level == .highRisk)
    #expect(disguisedExecutableMime.reasons.contains(.mimeMismatch))
    #expect(disguisedExecutableMime.reasons.contains(.executableOrScript))
}

@Test func attachmentSafetyL10nEnAndZhParity() {
    let enKeys = Set(AttachmentSafetyL10n.enTable.keys)
    let zhKeys = Set(AttachmentSafetyL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = AttachmentSafetyL10n.enTable[key]!
        let zhVal = AttachmentSafetyL10n.zhHansTable[key]!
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

    for reason in AttachmentRiskReason.allCases {
        #expect(!reason.localizedTitle(localeCode: "en").isEmpty)
        #expect(!reason.localizedTitle(localeCode: "zh-Hans").isEmpty)
        #expect(!reason.localizedExplanation(localeCode: "en").isEmpty)
        #expect(!reason.localizedExplanation(localeCode: "zh-Hans").isEmpty)
    }
}

@Test func edgeCasesDotfilesEmptyNamesAndOrderingHandledSafely() {
    #expect(AttachmentRiskLevel.safe < AttachmentRiskLevel.caution)
    #expect(AttachmentRiskLevel.caution < AttachmentRiskLevel.highRisk)

    let empty = AttachmentSafetyAnalyzer.assess(filename: "   ", contentType: "", sizeBytes: 0)
    #expect(empty.level == .safe)
    #expect(empty.sanitizedDisplayName == "attachment")
    #expect(empty.effectiveExtension == nil)

    let dotfile = AttachmentSafetyAnalyzer.assess(filename: ".gitignore", contentType: "text/plain", sizeBytes: 64)
    #expect(dotfile.level == .safe)
    #expect(dotfile.effectiveExtension == nil)

    let traversalExe = AttachmentSafetyAnalyzer.assess(
        filename: "../../evil.exe",
        contentType: "application/octet-stream",
        sizeBytes: 1024
    )
    #expect(traversalExe.level == .highRisk)
    #expect(traversalExe.effectiveExtension == "exe")
    #expect(traversalExe.reasons.contains(.executableOrScript))

    let htmlDisguisedAsPdf = AttachmentSafetyAnalyzer.assess(
        filename: "receipt.pdf",
        contentType: "text/html; charset=utf-8",
        sizeBytes: 2048
    )
    #expect(htmlDisguisedAsPdf.level == .highRisk)
    #expect(htmlDisguisedAsPdf.reasons.contains(.mimeMismatch))
}
