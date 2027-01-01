import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeAttachmentsKit

@Suite("ZIP Archive Safe Inspector & Threat Radar")
struct ZipArchiveInspectorTests {
    @Test func parsesValidMultiEntryStoredZipWithSafeVerdict() {
        let readme = Data("Plume Mail Q4 Release Notes\n".utf8)
        let changelog = Data("## v1.2.0\n- Added ZIP Safe Inspector\n".utf8)
        let data = ZipArchiveInspectorEngine.buildStoredZip(
            entries: [
                (path: "docs/", data: Data()),
                (path: "docs/README.md", data: readme),
                (path: "CHANGELOG.txt", data: changelog),
            ],
            trailingComment: Data("Plume Archive Comment".utf8)
        )

        let report = ZipArchiveInspectorEngine.inspect(data: data, filename: "Q4-Release-Assets.zip")
        #expect(report != nil)
        guard let report else { return }

        #expect(report.filename == "Q4-Release-Assets.zip")
        #expect(report.archiveSizeBytes == data.count)
        #expect(report.entryCount == 3)
        #expect(report.directoryCount == 1)
        #expect(report.totalCompressedBytes == UInt64(readme.count + changelog.count))
        #expect(report.totalUncompressedBytes == UInt64(readme.count + changelog.count))
        #expect(report.overallSeverity == .safe)
        #expect(report.summaryFindings.isEmpty)
        #expect(!report.isTruncated)
        #expect(!report.isZip64)

        #expect(report.entries[0].isDirectory)
        #expect(report.entries[0].displayName == "docs/")
        #expect(report.entries[1].displayName == "README.md")
        #expect(report.entries[1].compressionMethod == .stored)
        #expect(report.entries[1].modifiedAt != nil)
        #expect(report.entries[1].canSafelyExtract)
    }

    @Test func detectsPathTraversalControlCharsExecutablesDoubleExtensionsNestedAndEncrypted() {
        let data = ZipArchiveInspectorEngine.buildSyntheticZip(entries: [
            ZipSyntheticEntry(path: "../evil.sh", data: Data("echo pwn".utf8)),
            ZipSyntheticEntry(path: "..\\win.cmd", data: Data("@echo off".utf8)),
            ZipSyntheticEntry(path: "/etc/passwd", data: Data("root:x:0:0".utf8)),
            ZipSyntheticEntry(path: "C:\\Windows\\System32\\calc.exe", data: Data("MZ".utf8)),
            ZipSyntheticEntry(path: "bad\u{0000}name.txt", data: Data("hidden".utf8)),
            ZipSyntheticEntry(path: "invoice.pdf.exe", data: Data("MZ".utf8)),
            ZipSyntheticEntry(path: "nested/sub.zip", data: Data("PK".utf8)),
            ZipSyntheticEntry(path: "secret/locked.txt", data: Data("cipher".utf8), isEncrypted: true),
            ZipSyntheticEntry(path: "scripts/install.command", data: Data("#!/bin/sh".utf8)),
        ])

        guard let report = ZipArchiveInspectorEngine.inspect(data: data, filename: "suspicious.zip") else {
            Issue.record("Expected valid central directory parse")
            return
        }

        #expect(report.overallSeverity == .high)
        #expect(report.entryCount == 9)

        #expect(report.entries[0].findings.contains(.zipSlipPath))
        #expect(report.entries[0].findings.contains(.dangerousExecutable))
        #expect(!report.entries[0].canSafelyExtract)

        #expect(report.entries[1].findings.contains(.zipSlipPath))
        #expect(report.entries[1].findings.contains(.dangerousExecutable))

        #expect(report.entries[2].findings.contains(.absolutePath))
        #expect(!report.entries[2].canSafelyExtract)

        #expect(report.entries[3].findings.contains(.absolutePath))
        #expect(report.entries[3].findings.contains(.dangerousExecutable))

        #expect(report.entries[4].findings.contains(.nullByteOrControl))
        #expect(!report.entries[4].canSafelyExtract)

        #expect(report.entries[5].findings.contains(.dangerousExecutable))
        #expect(report.entries[5].findings.contains(.doubleExtensionLure))

        #expect(report.entries[6].findings.contains(.nestedArchive))
        #expect(report.entries[6].highestSeverity == .caution)

        #expect(report.entries[7].findings.contains(.encryptedEntry))
        #expect(report.entries[7].isEncrypted)
        #expect(!report.entries[7].canSafelyExtract)

        #expect(report.entries[8].findings.contains(.dangerousExecutable))
    }

    @Test func detectsZipBombRatioAndOversizedUncompressed() {
        let data = ZipArchiveInspectorEngine.buildSyntheticZip(entries: [
            // 60x ratio at 2 MB -> caution zipBombRatio
            ZipSyntheticEntry(
                path: "moderate-expansion.txt",
                data: Data("A".utf8),
                compressionMethod: 8,
                declaredCompressedSize: 35_000,
                declaredUncompressedSize: 2_100_000
            ),
            // 200 MB uncompressed / 100 KB compressed -> high zipBombRatio
            ZipSyntheticEntry(
                path: "bomb.txt",
                data: Data("B".utf8),
                compressionMethod: 8,
                declaredCompressedSize: 100 * 1024,
                declaredUncompressedSize: 200 * 1024 * 1024
            ),
            // 300 MB entry -> oversizedUncompressed
            ZipSyntheticEntry(
                path: "huge.bin",
                data: Data("C".utf8),
                compressionMethod: 8,
                declaredCompressedSize: 10 * 1024 * 1024,
                declaredUncompressedSize: 300 * 1024 * 1024
            ),
        ])

        guard let report = ZipArchiveInspectorEngine.inspect(data: data, filename: "bomb.zip") else {
            Issue.record("Expected synthetic central directory parse")
            return
        }

        #expect(report.overallSeverity == .high)
        #expect(report.entries[0].findings.contains(.zipBombRatio))
        #expect(report.entries[0].highestSeverity == .caution)

        #expect(report.entries[1].findings.contains(.zipBombRatio))
        #expect(report.entries[1].highestSeverity == .high)

        #expect(report.entries[2].findings.contains(.oversizedUncompressed))
        #expect(report.entries[2].highestSeverity == .high)
        #expect(report.summaryFindings.contains(.zipBombRatio))
        #expect(report.summaryFindings.contains(.oversizedUncompressed))
    }

    @Test func saturatesZip64ArchiveSizeTotalsWithoutWrapping() {
        func appendLE16(_ data: inout Data, _ v: UInt16) {
            data.append(UInt8(v & 0xFF)); data.append(UInt8((v >> 8) & 0xFF))
        }
        func appendLE32(_ data: inout Data, _ v: UInt32) {
            for shift in stride(from: 0, through: 24, by: 8) { data.append(UInt8((v >> shift) & 0xFF)) }
        }
        func appendLE64(_ data: inout Data, _ v: UInt64) {
            for shift in stride(from: 0, through: 56, by: 8) { data.append(UInt8((v >> shift) & 0xFF)) }
        }
        func appendZip64CDEntry(_ data: inout Data, name: String, compressed: UInt64, uncompressed: UInt64) {
            let nameBytes = Data(name.utf8)
            var extra = Data()
            appendLE16(&extra, 0x0001) // ZIP64 extra field header ID
            appendLE16(&extra, 16)     // uncompressed (8) + compressed (8)
            appendLE64(&extra, uncompressed)
            appendLE64(&extra, compressed)

            appendLE32(&data, 0x0201_4B50) // Central Directory signature
            appendLE16(&data, 45); appendLE16(&data, 45)
            appendLE16(&data, 0x0800); appendLE16(&data, 8)
            appendLE16(&data, 0); appendLE16(&data, 0)
            appendLE32(&data, 0)
            appendLE32(&data, 0xFFFF_FFFF) // trigger ZIP64 compressed size
            appendLE32(&data, 0xFFFF_FFFF) // trigger ZIP64 uncompressed size
            appendLE16(&data, UInt16(nameBytes.count))
            appendLE16(&data, UInt16(extra.count))
            appendLE16(&data, 0); appendLE16(&data, 0); appendLE16(&data, 0)
            appendLE32(&data, 0); appendLE32(&data, 0)
            data.append(nameBytes)
            data.append(extra)
        }

        var cd = Data()
        appendZip64CDEntry(&cd, name: "part1.bin", compressed: UInt64.max - 10, uncompressed: UInt64.max - 10)
        appendZip64CDEntry(&cd, name: "part2.bin", compressed: 500, uncompressed: 500)

        var archive = cd
        appendLE32(&archive, 0x0605_4B50) // EOCD signature
        appendLE16(&archive, 0); appendLE16(&archive, 0)
        appendLE16(&archive, 2); appendLE16(&archive, 2)
        appendLE32(&archive, UInt32(cd.count))
        appendLE32(&archive, 0) // CD starts at offset 0
        appendLE16(&archive, 0)

        guard let report = ZipArchiveInspectorEngine.inspect(data: archive, filename: "crafted-zip64.zip") else {
            Issue.record("Expected crafted ZIP64 central directory to parse")
            return
        }

        #expect(report.isZip64)
        #expect(report.entryCount == 2)
        #expect(report.totalCompressedBytes == UInt64.max)
        #expect(report.totalUncompressedBytes == UInt64.max)
        #expect(report.overallRatio == 1.0)
        #expect(report.overallSeverity == .high)
    }

    @Test func truncatesSafelyWhenExceedingMaxEntryCap() {
        let entries = (0..<5_005).map { idx in
            ZipSyntheticEntry(path: "item-\(idx).txt", data: Data())
        }
        let data = ZipArchiveInspectorEngine.buildSyntheticZip(entries: entries)

        guard let report = ZipArchiveInspectorEngine.inspect(data: data, filename: "many.zip") else {
            Issue.record("Expected parse of large central directory")
            return
        }

        #expect(report.entryCount == ZipArchiveInspectorEngine.maxInspectedEntries)
        #expect(report.isTruncated)
        #expect(report.summaryFindings.contains(.tooManyEntries))
        #expect(report.overallSeverity >= .caution)
    }

    @Test func returnsNilSafelyOnEmptyOrCorruptedBytes() {
        #expect(ZipArchiveInspectorEngine.inspect(data: Data(), filename: "empty.zip") == nil)
        #expect(ZipArchiveInspectorEngine.inspect(data: Data("not a zip archive".utf8), filename: "fake.zip") == nil)

        let valid = ZipArchiveInspectorEngine.buildStoredZip(entries: [("a.txt", Data("hello".utf8))])
        let truncated = valid.prefix(valid.count - 12)
        #expect(ZipArchiveInspectorEngine.inspect(data: Data(truncated), filename: "truncated.zip") == nil)
    }

    @Test func extractsStoredAndDeflatedCleanEntriesAndEnforcesSafetyGuards() throws {
        let storedText = Data("Clean stored invoice text\n".utf8)
        let deflateText = Data(String(repeating: "Plume Deflate Payload Line\n", count: 40).utf8)

        let archive = ZipArchiveInspectorEngine.buildSyntheticZip(entries: [
            ZipSyntheticEntry(path: "folder/", isDirectory: true),
            ZipSyntheticEntry(path: "folder/nested/clean-stored.txt", data: storedText, compressionMethod: 0),
            ZipSyntheticEntry(path: "folder/clean-deflate.txt", data: deflateText, compressionMethod: 8),
            ZipSyntheticEntry(path: "locked.txt", data: Data("secret".utf8), isEncrypted: true),
            ZipSyntheticEntry(path: "../escape.txt", data: Data("evil".utf8)),
            ZipSyntheticEntry(path: "unsupported.bin", data: Data("xyz".utf8), compressionMethod: 99),
        ])

        guard let report = ZipArchiveInspectorEngine.inspect(data: archive, filename: "mix.zip") else {
            Issue.record("Expected valid report")
            return
        }

        // Clean Stored extraction
        let storedExtracted = try ZipArchiveInspectorEngine.extractSingleEntry(from: archive, entry: report.entries[1])
        #expect(storedExtracted.sanitizedFilename == "clean-stored.txt")
        #expect(storedExtracted.data == storedText)

        // Clean Deflate extraction
        let deflateExtracted = try ZipArchiveInspectorEngine.extractSingleEntry(from: archive, entry: report.entries[2])
        #expect(deflateExtracted.sanitizedFilename == "clean-deflate.txt")
        #expect(deflateExtracted.data == deflateText)

        // Guarded rejections
        #expect(throws: ZipExtractionError.isDirectory) {
            try ZipArchiveInspectorEngine.extractSingleEntry(from: archive, entry: report.entries[0])
        }
        #expect(throws: ZipExtractionError.encryptedEntry) {
            try ZipArchiveInspectorEngine.extractSingleEntry(from: archive, entry: report.entries[3])
        }
        #expect(throws: ZipExtractionError.unsafePath) {
            try ZipArchiveInspectorEngine.extractSingleEntry(from: archive, entry: report.entries[4])
        }
        #expect(throws: ZipExtractionError.unsupportedMethod(99)) {
            try ZipArchiveInspectorEngine.extractSingleEntry(from: archive, entry: report.entries[5])
        }
        #expect(throws: ZipExtractionError.sizeLimitExceeded(actual: UInt64(deflateText.count), limit: 64)) {
            try ZipArchiveInspectorEngine.extractSingleEntry(from: archive, entry: report.entries[2], maxBytes: 64)
        }
    }

    @Test func detectsZipAttachmentNamesAndMimeTypes() {
        #expect(ZipArchiveInspectorEngine.isZipAttachment(filename: "Release.ZIP", contentType: "application/octet-stream"))
        #expect(ZipArchiveInspectorEngine.isZipAttachment(filename: "archive.bin", contentType: "application/zip"))
        #expect(ZipArchiveInspectorEngine.isZipAttachment(filename: "pack", contentType: "application/x-zip-compressed; charset=binary"))
        #expect(!ZipArchiveInspectorEngine.isZipAttachment(filename: "contract.pdf", contentType: "application/pdf"))
    }

    @Test func demoArchiveAndMarkdownReportWorkBilingually() throws {
        let demoBytes = ZipArchiveInspectorEngine.makeDemoArchive()
        guard let report = ZipArchiveInspectorEngine.inspect(
            data: demoBytes,
            filename: "Q4-Release-Assets.zip",
            isDemoSample: true
        ) else {
            Issue.record("Demo archive should parse cleanly")
            return
        }

        #expect(report.isDemoSample)
        #expect(report.entryCount >= 4)
        #expect(report.overallSeverity == .high)

        if let safeEntry = report.entries.first(where: { $0.canSafelyExtract && $0.findings.isEmpty }) {
            let extracted = try ZipArchiveInspectorEngine.extractSingleEntry(from: demoBytes, entry: safeEntry)
            #expect(!extracted.data.isEmpty)
        } else {
            Issue.record("Demo archive should include at least one safe extractable file")
        }

        let enMd = ZipArchiveInspectorEngine.exportMarkdownReport(report: report, localeCode: "en")
        #expect(enMd.contains("ZIP Archive Safety Inspection Report"))
        #expect(enMd.contains("`Q4-Release-Assets.zip`"))
        #expect(enMd.contains("Release-Notes.md"))

        let zhMd = ZipArchiveInspectorEngine.exportMarkdownReport(report: report, localeCode: "zh-Hans")
        #expect(zhMd.contains("ZIP 压缩包安全透视审计报告"))
        #expect(zhMd.contains("`Q4-Release-Assets.zip`"))
        #expect(zhMd.contains("Release-Notes.md"))
    }

    @Test func localizationTablesHaveExactKeyAndPlaceholderParity() {
        let enKeys = Set(ZipArchiveInspectorL10n.enTable.keys)
        let zhKeys = Set(ZipArchiveInspectorL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        for key in enKeys {
            let enValue = ZipArchiveInspectorL10n.enTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let zhValue = ZipArchiveInspectorL10n.zhHansTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            #expect(!enValue.isEmpty, "Empty EN value for key: \(key)")
            #expect(!zhValue.isEmpty, "Empty ZH value for key: \(key)")
            #expect(
                extractFormatSpecifiers(from: enValue) == extractFormatSpecifiers(from: zhValue),
                "Format placeholder mismatch for key: \(key)"
            )
        }
    }

    private func extractFormatSpecifiers(from template: String) -> [String] {
        let pattern = /%(?:lld|\.\d+f|@)/
        return template.matches(of: pattern).map { String($0.output) }
    }
}
