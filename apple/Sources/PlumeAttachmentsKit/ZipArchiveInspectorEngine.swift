import Compression
import Foundation
import PlumeModels

/// Pure-Swift, zero-third-party-dependency ZIP Central Directory inspector,
/// Threat Radar analyzer, and safe single-file isolation extractor.
public enum ZipArchiveInspectorEngine: Sendable {
    public static let maxInspectedEntries = 5_000
    public static let defaultMaxExtractBytes: UInt64 = 50 * 1024 * 1024
    public static let singleEntryOversizedBytes: UInt64 = 250 * 1024 * 1024
    public static let archiveOversizedBytes: UInt64 = 1_024 * 1024 * 1024
    public static let zipBombMinUncompressedBytes: UInt64 = 1_048_576
    public static let zipBombCautionRatio: Double = 50.0
    public static let zipBombHighRatio: Double = 100.0

    private static let eocdSignature: UInt32 = 0x0605_4B50
    private static let zip64LocatorSignature: UInt32 = 0x0706_4B50
    private static let zip64EocdSignature: UInt32 = 0x0606_4B50
    private static let centralDirSignature: UInt32 = 0x0201_4B50
    private static let localHeaderSignature: UInt32 = 0x0403_4B50

    private static let executableExtensions: Set<String> = [
        "sh", "command", "exe", "bat", "cmd", "com", "ps1", "dmg", "pkg",
        "js", "jse", "vbs", "vbe", "wsf", "hta", "scr", "docm", "xlsm",
        "pptm", "apk", "msi", "app", "jar", "lnk", "reg", "cpl", "msc",
    ]
    private static let decoyDocumentExtensions: Set<String> = [
        "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "csv",
        "rtf", "md", "png", "jpg", "jpeg", "gif", "webp", "heic", "mp3", "mp4", "mov", "zip",
    ]
    private static let nestedArchiveExtensions: Set<String> = [
        "zip", "tar", "gz", "tgz", "7z", "rar", "bz2", "xz", "iso",
    ]
    private static let bidiScalarValues: Set<UInt32> = [
        0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E, 0x2066, 0x2067, 0x2068, 0x2069,
    ]

    // MARK: - Attachment Detection

    /// Returns `true` when an attachment is a `.zip` file or carries a ZIP MIME type.
    public static func isZipAttachment(filename: String, contentType: String) -> Bool {
        if filename.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasSuffix(".zip") {
            return true
        }
        let mime = contentType.split(separator: ";", maxSplits: 1).first?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        return mime == "application/zip" || mime == "application/x-zip-compressed" || mime == "application/x-zip"
    }

    // MARK: - Central Directory Inspection

    /// Parses a ZIP archive's Central Directory without decompressing entry payloads.
    /// Returns `nil` when `data` does not contain a valid, bounds-checked ZIP structure.
    public static func inspect(data: Data, filename: String, isDemoSample: Bool = false) -> ZipArchiveInspectionReport? {
        guard let eocdOffset = findEOCDOffset(in: data),
              let eocd = parseEOCD(in: data, at: eocdOffset) else { return nil }

        var isZip64 = eocd.requiresZip64
        var totalEntriesExpected = UInt64(eocd.totalEntries16)
        var cdSize = UInt64(eocd.cdSize32)
        var cdOffset = UInt64(eocd.cdOffset32)

        if let zip64 = parseZip64Info(in: data, eocdOffset: eocdOffset) {
            isZip64 = true; totalEntriesExpected = zip64.totalEntries
            cdSize = zip64.cdSize; cdOffset = zip64.cdOffset
        }

        guard cdOffset <= UInt64(data.count), cdSize <= UInt64(data.count) - cdOffset else { return nil }
        let cdStart = Int(cdOffset)
        let cdEnd = cdStart + Int(cdSize)

        var entries: [ZipEntryInfo] = []
        var cursor = cdStart
        var isTruncated = false
        var directoryCount = 0
        var totalCompressedBytes: UInt64 = 0
        var totalUncompressedBytes: UInt64 = 0

        while cursor + 46 <= cdEnd {
            if entries.count >= maxInspectedEntries { isTruncated = true; break }
            guard readUInt32(in: data, at: cursor) == centralDirSignature else {
                if entries.isEmpty && totalEntriesExpected > 0 { return nil }
                break
            }
            guard let parsed = parseCentralDirectoryEntry(in: data, at: cursor, cdEnd: cdEnd, index: entries.count) else {
                if entries.isEmpty { return nil }
                isTruncated = true; break
            }
            if parsed.usedZip64Extra { isZip64 = true }
            entries.append(parsed.entry)
            if parsed.entry.isDirectory {
                directoryCount += 1
            } else {
                totalCompressedBytes = saturatingAdd(totalCompressedBytes, parsed.entry.compressedSize)
                totalUncompressedBytes = saturatingAdd(totalUncompressedBytes, parsed.entry.uncompressedSize)
            }
            cursor = parsed.nextCursor
        }

        if totalEntriesExpected > UInt64(maxInspectedEntries) && entries.count >= maxInspectedEntries { isTruncated = true }
        if totalEntriesExpected > 0 && entries.isEmpty && cdSize >= 46 { return nil }

        let overallRatio = computeRatio(uncompressed: totalUncompressedBytes, compressed: totalCompressedBytes)
        var summarySet = Set<ZipRiskKind>()
        var overallSeverity: ZipRiskSeverity = .safe

        for entry in entries {
            entry.findings.forEach { summarySet.insert($0) }
            overallSeverity = max(overallSeverity, entry.highestSeverity)
        }
        if totalUncompressedBytes >= archiveOversizedBytes {
            summarySet.insert(.oversizedUncompressed); overallSeverity = max(overallSeverity, .high)
        }
        if isTruncated {
            summarySet.insert(.tooManyEntries); overallSeverity = max(overallSeverity, .caution)
        }

        return ZipArchiveInspectionReport(
            filename: filename,
            archiveSizeBytes: data.count,
            entryCount: entries.count,
            directoryCount: directoryCount,
            totalCompressedBytes: totalCompressedBytes,
            totalUncompressedBytes: totalUncompressedBytes,
            overallRatio: overallRatio,
            overallSeverity: overallSeverity,
            isZip64: isZip64,
            isTruncated: isTruncated,
            isDemoSample: isDemoSample,
            entries: entries,
            summaryFindings: ZipRiskKind.allCases.filter { summarySet.contains($0) }
        )
    }

    // MARK: - Safe Single-File Extraction

    /// Safely extracts a single non-directory, unencrypted, traversal-free entry in memory.
    public static func extractSingleEntry(
        from data: Data,
        entry: ZipEntryInfo,
        maxBytes: UInt64 = defaultMaxExtractBytes
    ) throws -> ZipExtractionResult {
        if entry.isDirectory { throw ZipExtractionError.isDirectory }
        if entry.isEncrypted { throw ZipExtractionError.encryptedEntry }
        if entry.findings.contains(.zipSlipPath)
            || entry.findings.contains(.absolutePath)
            || entry.findings.contains(.nullByteOrControl) {
            throw ZipExtractionError.unsafePath
        }
        if entry.uncompressedSize > maxBytes {
            throw ZipExtractionError.sizeLimitExceeded(actual: entry.uncompressedSize, limit: maxBytes)
        }
        if case .other(let methodCode) = entry.compressionMethod {
            throw ZipExtractionError.unsupportedMethod(methodCode)
        }
        guard entry.localHeaderOffset <= UInt64(Int.max) else { throw ZipExtractionError.malformedHeader }
        let offset = Int(entry.localHeaderOffset)
        guard offset >= 0, offset + 30 <= data.count, readUInt32(in: data, at: offset) == localHeaderSignature else {
            throw ZipExtractionError.malformedHeader
        }
        guard let localFlags = readUInt16(in: data, at: offset + 6),
              let localMethod = readUInt16(in: data, at: offset + 8),
              let localNameLen = readUInt16(in: data, at: offset + 26),
              let localExtraLen = readUInt16(in: data, at: offset + 28) else {
            throw ZipExtractionError.malformedHeader
        }
        if (localFlags & 0x0001) != 0 { throw ZipExtractionError.encryptedEntry }
        if localMethod != entry.compressionMethod.rawValue && localMethod != 0 && localMethod != 8 {
            throw ZipExtractionError.unsupportedMethod(localMethod)
        }

        let payloadStart = offset + 30 + Int(localNameLen) + Int(localExtraLen)
        guard entry.compressedSize <= UInt64(Int.max) else { throw ZipExtractionError.malformedHeader }
        let compressedLen = Int(entry.compressedSize)
        guard payloadStart >= 0, compressedLen >= 0, payloadStart <= data.count - compressedLen else {
            throw ZipExtractionError.malformedHeader
        }

        let sliceStart = data.startIndex + payloadStart
        let compressedSlice = data[sliceStart..<(sliceStart + compressedLen)]

        let output: Data
        switch entry.compressionMethod {
        case .stored:
            if UInt64(compressedSlice.count) > maxBytes {
                throw ZipExtractionError.sizeLimitExceeded(actual: UInt64(compressedSlice.count), limit: maxBytes)
            }
            if UInt64(compressedSlice.count) != entry.uncompressedSize { throw ZipExtractionError.malformedHeader }
            output = Data(compressedSlice)
        case .deflate:
            output = try decompressRawDeflate(Data(compressedSlice), expectedUncompressedSize: entry.uncompressedSize, maxBytes: maxBytes)
        case .other(let code):
            throw ZipExtractionError.unsupportedMethod(code)
        }

        if (entry.crc32 != 0 || !output.isEmpty) && crc32(output) != entry.crc32 {
            throw ZipExtractionError.decompressionFailed
        }
        return ZipExtractionResult(entryId: entry.id, sanitizedFilename: sanitizeLeafFilename(entry.entryPath), data: output)
    }

    /// Strips directory prefixes, traversal segments, and control/bidi characters.
    public static func sanitizeLeafFilename(_ rawPath: String) -> String {
        let components = rawPath.split(whereSeparator: { $0 == "/" || $0 == "\\" })
            .map(String.init).filter { !$0.isEmpty && $0 != "." && $0 != ".." }
        let cleaned = (components.last ?? "").unicodeScalars.filter {
            $0.value >= 0x20 && $0.value != 0x7F && !bidiScalarValues.contains($0.value)
        }
        var sanitized = String(String.UnicodeScalarView(cleaned)).trimmingCharacters(in: .whitespacesAndNewlines)
        while sanitized.hasPrefix(".") && sanitized.count > 1 { sanitized.removeFirst() }
        return (sanitized.isEmpty || sanitized == "." || sanitized == "..") ? "extracted-file" : sanitized
    }

    // MARK: - Markdown Safety Report

    /// Generates a bilingual Markdown safety inspection report suitable for clipboard export.
    public static func exportMarkdownReport(report: ZipArchiveInspectionReport, localeCode: String) -> String {
        let l = { (key: String) in ZipArchiveInspectorL10n.string(key, localeCode: localeCode) }
        let verdictLabel = l("zip_inspector.severity.\(report.overallSeverity.rawValue)")
        let compStr = AttachmentSizeFormatter.format(bytes: report.totalCompressedBytes, localeCode: localeCode)
        let uncompStr = AttachmentSizeFormatter.format(bytes: report.totalUncompressedBytes, localeCode: localeCode)
        let ratioStr = String(format: "%.1f×", locale: Locale(identifier: localeCode), report.overallRatio)
        let summaryText = report.summaryFindings.isEmpty
            ? l("zip_inspector.report.no_risks")
            : report.summaryFindings.map { l("zip_inspector.risk.\($0.rawValue)") }.joined(separator: ", ")

        var lines: [String] = [
            "# \(l("zip_inspector.report.title"))", "",
            "- **\(l("zip_inspector.report.file"))**: `\(report.filename)`",
            "- **\(l("zip_inspector.report.verdict"))**: **\(verdictLabel)**",
            "- **\(l("zip_inspector.report.entries"))**: \(report.entryCount) (\(report.directoryCount) dir)",
            "- **\(l("zip_inspector.report.sizes"))**: \(compStr) → \(uncompStr)",
            "- **\(l("zip_inspector.report.ratio"))**: \(ratioStr)",
            "- **\(l("zip_inspector.report.summary_risks"))**: \(summaryText)", "",
            l("zip_inspector.report.table_header"),
            "| --- | --- | --- | --- | --- | --- |",
        ]

        for entry in report.entries.prefix(200) {
            let safePath = entry.entryPath.replacingOccurrences(of: "|", with: "\\|")
                .replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
            let eComp = AttachmentSizeFormatter.format(bytes: entry.compressedSize, localeCode: localeCode)
            let eUncomp = AttachmentSizeFormatter.format(bytes: entry.uncompressedSize, localeCode: localeCode)
            let eRatio = String(format: "%.1f×", locale: Locale(identifier: localeCode), entry.compressionRatio)
            let findingsStr = entry.findings.isEmpty
                ? l("zip_inspector.severity.safe")
                : entry.findings.map { l("zip_inspector.risk.\($0.rawValue)") }.joined(separator: ", ")
            lines.append("| `\(safePath)` | \(entry.compressionMethod.displayName) | \(eComp) | \(eUncomp) | \(eRatio) | \(findingsStr) |")
        }
        if report.isTruncated {
            lines.append(""); lines.append(l("zip_inspector.report.truncated_note"))
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Demo & Builder Utilities

    /// Builds a deterministic in-memory ZIP archive for `--demo` fallback previews and tests.
    public static func makeDemoArchive(includeSimulatedThreats: Bool = true) -> Data {
        var entries: [ZipSyntheticEntry] = [
            ZipSyntheticEntry(path: "docs/", isDirectory: true),
            ZipSyntheticEntry(
                path: "docs/Release-Notes.md",
                data: Data("""
                # Plume Mail Q4 Release Notes

                - Local-first Rust IMAP/SMTP daemon
                - Zero-telemetry attachment Threat Radar
                - Safe single-file ZIP extraction without shell unzip
                """.utf8)
            ),
            ZipSyntheticEntry(
                path: "docs/Signing-Checksums.txt",
                data: Data("SHA256 (PlumeMail.dmg) = e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855\n".utf8)
            ),
        ]
        if includeSimulatedThreats {
            let nested = buildStoredZip(entries: [("icons/app-1024.txt", Data("icon-manifest-placeholder".utf8))])
            entries.append(ZipSyntheticEntry(path: "assets/legacy-icons.zip", data: nested))
            entries.append(ZipSyntheticEntry(
                path: "scripts/verify-install.command",
                data: Data("#!/bin/zsh\necho \"Demo script — blocked from direct run\"\n".utf8)
            ))
        }
        return buildSyntheticZip(entries: entries)
    }

    public static func makeDemoInspectionArchive() -> Data { makeDemoArchive(includeSimulatedThreats: true) }

    /// Builds a valid Stored (method 0) ZIP archive from `(path, data)` tuples.
    public static func buildStoredZip(entries: [(path: String, data: Data)], trailingComment: Data = Data()) -> Data {
        buildSyntheticZip(
            entries: entries.map {
                ZipSyntheticEntry(path: $0.path, data: $0.data, isDirectory: $0.path.hasSuffix("/") || $0.path.hasSuffix("\\"))
            },
            trailingComment: trailingComment
        )
    }

    /// Builds a ZIP archive from rich `ZipSyntheticEntry` descriptors for tests & demo samples.
    public static func buildSyntheticZip(entries: [ZipSyntheticEntry], trailingComment: Data = Data()) -> Data {
        struct BuiltRecord {
            let descriptor: ZipSyntheticEntry; let nameBytes: Data; let crc: UInt32
            let localOffset: UInt32; let flags: UInt16; let compressedSize: UInt32; let uncompressedSize: UInt32
        }
        var output = Data()
        var records: [BuiltRecord] = []

        for entry in entries {
            let nameBytes = Data(entry.path.utf8)
            let rawPayload = entry.isDirectory ? Data() : entry.data
            let crc = crc32(rawPayload)
            let flags: UInt16 = (entry.isEncrypted ? 0x0001 : 0x0000) | (entry.utf8Flag ? 0x0800 : 0x0000)
            let payloadBytes = (entry.compressionMethod == 8 && !entry.isDirectory) ? deflateRaw(rawPayload) : rawPayload
            let declaredComp = entry.declaredCompressedSize ?? UInt32(clamping: payloadBytes.count)
            let declaredUncomp = entry.declaredUncompressedSize ?? UInt32(clamping: rawPayload.count)
            let localOffset = UInt32(clamping: output.count)

            appendUInt32(&output, localHeaderSignature)
            appendUInt16(&output, 20); appendUInt16(&output, flags); appendUInt16(&output, entry.compressionMethod)
            appendUInt16(&output, entry.dosTime); appendUInt16(&output, entry.dosDate)
            appendUInt32(&output, crc); appendUInt32(&output, declaredComp); appendUInt32(&output, declaredUncomp)
            appendUInt16(&output, UInt16(clamping: nameBytes.count)); appendUInt16(&output, 0)
            output.append(nameBytes); output.append(payloadBytes)

            records.append(BuiltRecord(
                descriptor: entry, nameBytes: nameBytes, crc: crc, localOffset: localOffset,
                flags: flags, compressedSize: declaredComp, uncompressedSize: declaredUncomp
            ))
        }

        let cdOffset = UInt32(clamping: output.count)
        for rec in records {
            appendUInt32(&output, centralDirSignature)
            appendUInt16(&output, 20); appendUInt16(&output, 20)
            appendUInt16(&output, rec.flags); appendUInt16(&output, rec.descriptor.compressionMethod)
            appendUInt16(&output, rec.descriptor.dosTime); appendUInt16(&output, rec.descriptor.dosDate)
            appendUInt32(&output, rec.crc); appendUInt32(&output, rec.compressedSize); appendUInt32(&output, rec.uncompressedSize)
            appendUInt16(&output, UInt16(clamping: rec.nameBytes.count))
            appendUInt16(&output, 0); appendUInt16(&output, 0); appendUInt16(&output, 0); appendUInt16(&output, 0)
            appendUInt32(&output, rec.descriptor.isDirectory ? 0x10 : 0); appendUInt32(&output, rec.localOffset)
            output.append(rec.nameBytes)
        }

        let cdSize = UInt32(clamping: output.count - Int(cdOffset))
        let count16 = UInt16(clamping: records.count)
        let comment = trailingComment.prefix(Int(UInt16.max))

        appendUInt32(&output, eocdSignature)
        appendUInt16(&output, 0); appendUInt16(&output, 0)
        appendUInt16(&output, count16); appendUInt16(&output, count16)
        appendUInt32(&output, cdSize); appendUInt32(&output, cdOffset)
        appendUInt16(&output, UInt16(comment.count)); output.append(comment)
        return output
    }

    /// Raw RFC 1951 deflate compression using Apple's `Compression` framework.
    public static func deflateRaw(_ input: Data) -> Data {
        if input.isEmpty { return Data([0x03, 0x00]) }
        let capacity = max(64, input.count + 128)
        var dst = Data(count: capacity)
        let written = input.withUnsafeBytes { srcRaw in
            dst.withUnsafeMutableBytes { dstRaw in
                guard let srcBase = srcRaw.bindMemory(to: UInt8.self).baseAddress,
                      let dstBase = dstRaw.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_encode_buffer(dstBase, capacity, srcBase, input.count, nil, COMPRESSION_ZLIB)
            }
        }
        return written == 0 ? input : dst.prefix(written)
    }

    // MARK: - Private Parsing & Threat Analysis

    private struct EOCDRecord {
        let totalEntries16: UInt16; let cdSize32: UInt32; let cdOffset32: UInt32
        var requiresZip64: Bool { totalEntries16 == 0xFFFF || cdSize32 == 0xFFFF_FFFF || cdOffset32 == 0xFFFF_FFFF }
    }
    private struct Zip64EOCDInfo { let totalEntries: UInt64; let cdSize: UInt64; let cdOffset: UInt64 }
    private struct ParsedCDEntry { let entry: ZipEntryInfo; let nextCursor: Int; let usedZip64Extra: Bool }

    private static func findEOCDOffset(in data: Data) -> Int? {
        guard data.count >= 22 else { return nil }
        let minOffset = max(0, data.count - 22 - 65_535)
        var idx = data.count - 22
        var fallback: Int?
        while idx >= minOffset {
            if readUInt32(in: data, at: idx) == eocdSignature, let commentLen = readUInt16(in: data, at: idx + 20) {
                let expectedEnd = idx + 22 + Int(commentLen)
                if expectedEnd == data.count { return idx }
                if fallback == nil && expectedEnd <= data.count { fallback = idx }
            }
            if idx == 0 { break }
            idx -= 1
        }
        return fallback
    }

    private static func parseEOCD(in data: Data, at offset: Int) -> EOCDRecord? {
        guard offset >= 0, offset + 22 <= data.count,
              let total = readUInt16(in: data, at: offset + 10),
              let cdSize = readUInt32(in: data, at: offset + 12),
              let cdOffset = readUInt32(in: data, at: offset + 16) else { return nil }
        return EOCDRecord(totalEntries16: total, cdSize32: cdSize, cdOffset32: cdOffset)
    }

    private static func parseZip64Info(in data: Data, eocdOffset: Int) -> Zip64EOCDInfo? {
        let locatorOffset = eocdOffset - 20
        guard locatorOffset >= 0,
              readUInt32(in: data, at: locatorOffset) == zip64LocatorSignature,
              let zip64Offset = readUInt64(in: data, at: locatorOffset + 8),
              zip64Offset <= UInt64(Int.max) else { return nil }
        let zOffset = Int(zip64Offset)
        guard zOffset >= 0, zOffset + 56 <= data.count,
              readUInt32(in: data, at: zOffset) == zip64EocdSignature,
              let total = readUInt64(in: data, at: zOffset + 32),
              let cdSize = readUInt64(in: data, at: zOffset + 40),
              let cdOffset = readUInt64(in: data, at: zOffset + 48) else { return nil }
        return Zip64EOCDInfo(totalEntries: total, cdSize: cdSize, cdOffset: cdOffset)
    }

    private static func parseCentralDirectoryEntry(in data: Data, at cursor: Int, cdEnd: Int, index: Int) -> ParsedCDEntry? {
        guard cursor + 46 <= cdEnd,
              let flags = readUInt16(in: data, at: cursor + 8),
              let methodRaw = readUInt16(in: data, at: cursor + 10),
              let dosTime = readUInt16(in: data, at: cursor + 12),
              let dosDate = readUInt16(in: data, at: cursor + 14),
              let crc = readUInt32(in: data, at: cursor + 16),
              let comp32 = readUInt32(in: data, at: cursor + 20),
              let uncomp32 = readUInt32(in: data, at: cursor + 24),
              let nameLen = readUInt16(in: data, at: cursor + 28),
              let extraLen = readUInt16(in: data, at: cursor + 30),
              let commentLen = readUInt16(in: data, at: cursor + 32),
              let localOffset32 = readUInt32(in: data, at: cursor + 42) else { return nil }

        let totalRecordLen = 46 + Int(nameLen) + Int(extraLen) + Int(commentLen)
        guard cursor + totalRecordLen <= cdEnd else { return nil }

        let nameStart = data.startIndex + cursor + 46
        let nameSlice = data[nameStart..<(nameStart + Int(nameLen))]
        let entryPath = String(bytes: nameSlice, encoding: .utf8) ?? String(bytes: nameSlice, encoding: .isoLatin1) ?? ""

        var compressedSize = UInt64(comp32)
        var uncompressedSize = UInt64(uncomp32)
        var localOffset = UInt64(localOffset32)
        var usedZip64Extra = false

        if comp32 == 0xFFFF_FFFF || uncomp32 == 0xFFFF_FFFF || localOffset32 == 0xFFFF_FFFF,
           let z64 = parseZip64ExtraField(
               in: data, at: cursor + 46 + Int(nameLen), length: Int(extraLen),
               needUncomp: uncomp32 == 0xFFFF_FFFF, needComp: comp32 == 0xFFFF_FFFF, needOffset: localOffset32 == 0xFFFF_FFFF
           ) {
            usedZip64Extra = true
            if let u = z64.uncompressed { uncompressedSize = u }
            if let c = z64.compressed { compressedSize = c }
            if let o = z64.offset { localOffset = o }
        }

        let isEncrypted = (flags & 0x0001) != 0
        let isDirectory = entryPath.hasSuffix("/") || entryPath.hasSuffix("\\")
        let ratio = isDirectory ? 1.0 : computeRatio(uncompressed: uncompressedSize, compressed: compressedSize)
        let (findings, highestSeverity) = evaluateEntryRisks(
            entryPath: entryPath, isDirectory: isDirectory, isEncrypted: isEncrypted,
            compressedSize: compressedSize, uncompressedSize: uncompressedSize, compressionRatio: ratio
        )

        let entry = ZipEntryInfo(
            id: index,
            entryPath: entryPath,
            displayName: sanitizeDisplayName(entryPath, isDirectory: isDirectory),
            isDirectory: isDirectory,
            compressionMethod: ZipCompressionMethod(rawValue: methodRaw),
            compressedSize: compressedSize,
            uncompressedSize: uncompressedSize,
            crc32: crc,
            isEncrypted: isEncrypted,
            localHeaderOffset: localOffset,
            modifiedAt: decodeDosTimestamp(time: dosTime, date: dosDate),
            compressionRatio: ratio,
            findings: findings,
            highestSeverity: highestSeverity
        )
        return ParsedCDEntry(entry: entry, nextCursor: cursor + totalRecordLen, usedZip64Extra: usedZip64Extra)
    }

    private static func parseZip64ExtraField(
        in data: Data, at start: Int, length: Int, needUncomp: Bool, needComp: Bool, needOffset: Bool
    ) -> (uncompressed: UInt64?, compressed: UInt64?, offset: UInt64?)? {
        var pos = start
        let end = start + length
        while pos + 4 <= end {
            guard let headerId = readUInt16(in: data, at: pos),
                  let fieldSize = readUInt16(in: data, at: pos + 2) else { break }
            let payloadStart = pos + 4
            let payloadEnd = payloadStart + Int(fieldSize)
            if payloadEnd > end { break }
            if headerId == 0x0001 {
                var p = payloadStart
                var uncomp: UInt64?; var comp: UInt64?; var off: UInt64?
                if needUncomp, p + 8 <= payloadEnd { uncomp = readUInt64(in: data, at: p); p += 8 }
                if needComp, p + 8 <= payloadEnd { comp = readUInt64(in: data, at: p); p += 8 }
                if needOffset, p + 8 <= payloadEnd { off = readUInt64(in: data, at: p) }
                return (uncomp, comp, off)
            }
            pos = payloadEnd
        }
        return nil
    }

    private static func evaluateEntryRisks(
        entryPath: String, isDirectory: Bool, isEncrypted: Bool,
        compressedSize: UInt64, uncompressedSize: UInt64, compressionRatio: Double
    ) -> ([ZipRiskKind], ZipRiskSeverity) {
        var findings: [ZipRiskKind] = []
        var maxSeverity: ZipRiskSeverity = .safe

        func add(_ kind: ZipRiskKind, severity overrideSeverity: ZipRiskSeverity? = nil) {
            if !findings.contains(kind) { findings.append(kind) }
            let sev = overrideSeverity ?? kind.severity(compressionRatio: compressionRatio, uncompressedSize: uncompressedSize)
            maxSeverity = max(maxSeverity, sev)
        }

        let pathSegments = entryPath.split(whereSeparator: { $0 == "/" || $0 == "\\" })
        if pathSegments.contains("..") { add(.zipSlipPath) }
        if isAbsoluteEntryPath(entryPath) { add(.absolutePath) }
        if hasControlOrBidiChars(entryPath) { add(.nullByteOrControl) }
        if isEncrypted { add(.encryptedEntry) }

        if !isDirectory {
            if uncompressedSize >= zipBombMinUncompressedBytes {
                if compressedSize == 0 || compressionRatio >= zipBombHighRatio {
                    add(.zipBombRatio, severity: .high)
                } else if compressionRatio >= zipBombCautionRatio {
                    add(.zipBombRatio, severity: .caution)
                }
            }
            if uncompressedSize >= singleEntryOversizedBytes { add(.oversizedUncompressed) }

            let leafName = pathSegments.last.map(String.init) ?? entryPath
            let dotParts = leafName.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
                .split(separator: ".").map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }

            if let finalExt = dotParts.last, dotParts.count >= 2 {
                if executableExtensions.contains(finalExt) {
                    add(.dangerousExecutable)
                    if dotParts.count >= 3 && dotParts.dropFirst().dropLast().contains(where: { decoyDocumentExtensions.contains($0) }) {
                        add(.doubleExtensionLure)
                    }
                }
                if nestedArchiveExtensions.contains(finalExt) { add(.nestedArchive) }
            }
        }
        return (findings, maxSeverity)
    }

    private static func isAbsoluteEntryPath(_ path: String) -> Bool {
        if path.hasPrefix("/") || path.hasPrefix("\\") { return true }
        let scalars = Array(path.unicodeScalars)
        if scalars.count >= 2 && scalars[1] == ":" {
            let first = scalars[0].value
            return (first >= 65 && first <= 90) || (first >= 97 && first <= 122)
        }
        return false
    }

    private static func hasControlOrBidiChars(_ path: String) -> Bool {
        path.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F || bidiScalarValues.contains($0.value) }
    }

    private static func sanitizeDisplayName(_ rawPath: String, isDirectory: Bool) -> String {
        let leaf = sanitizeLeafFilename(rawPath)
        if isDirectory && !rawPath.isEmpty {
            let trimmed = rawPath.trimmingCharacters(in: CharacterSet(charactersIn: "/\\"))
            let last = trimmed.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? leaf
            return "\(last)/"
        }
        return leaf
    }

    private static func saturatingAdd(_ lhs: UInt64, _ rhs: UInt64) -> UInt64 {
        let (sum, overflow) = lhs.addingReportingOverflow(rhs)
        return overflow ? UInt64.max : sum
    }

    private static func computeRatio(uncompressed: UInt64, compressed: UInt64) -> Double {
        if compressed > 0 { return Double(uncompressed) / Double(compressed) }
        return uncompressed > 0 ? Double(uncompressed) : 1.0
    }

    private static func decodeDosTimestamp(time: UInt16, date: UInt16) -> Date? {
        guard date != 0 else { return nil }
        let year = 1980 + Int((date >> 9) & 0x7F)
        let month = Int((date >> 5) & 0x0F); let day = Int(date & 0x1F)
        let hour = Int((time >> 11) & 0x1F); let minute = Int((time >> 5) & 0x3F); let second = Int((time & 0x1F) * 2)
        guard (1...12).contains(month), (1...31).contains(day),
              (0...23).contains(hour), (0...59).contains(minute), (0...59).contains(second) else { return nil }
        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian); components.timeZone = TimeZone(secondsFromGMT: 0)
        components.year = year; components.month = month; components.day = day
        components.hour = hour; components.minute = minute; components.second = second
        return components.date
    }

    private static func decompressRawDeflate(_ compressed: Data, expectedUncompressedSize: UInt64, maxBytes: UInt64) throws -> Data {
        if compressed.isEmpty {
            if expectedUncompressedSize == 0 { return Data() }
            throw ZipExtractionError.decompressionFailed
        }
        let dummy = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
        defer { dummy.deallocate() }
        var stream = compression_stream(dst_ptr: dummy, dst_size: 0, src_ptr: dummy, src_size: 0, state: nil)
        guard compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) != COMPRESSION_STATUS_ERROR else {
            throw ZipExtractionError.decompressionFailed
        }
        defer { compression_stream_destroy(&stream) }

        var output = Data()
        let chunkSize = 65_536
        var buffer = [UInt8](repeating: 0, count: chunkSize)
        return try compressed.withUnsafeBytes { srcRaw in
            guard let srcBase = srcRaw.bindMemory(to: UInt8.self).baseAddress else { throw ZipExtractionError.decompressionFailed }
            stream.src_ptr = srcBase
            stream.src_size = compressed.count
            while true {
                let status: compression_status = buffer.withUnsafeMutableBufferPointer { dstBuf in
                    stream.dst_ptr = dstBuf.baseAddress!; stream.dst_size = chunkSize
                    return compression_stream_process(&stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                }
                let produced = chunkSize - stream.dst_size
                if produced > 0 {
                    let nextSize = UInt64(output.count) + UInt64(produced)
                    if nextSize > maxBytes { throw ZipExtractionError.sizeLimitExceeded(actual: nextSize, limit: maxBytes) }
                    output.append(contentsOf: buffer.prefix(produced))
                }
                switch status {
                case COMPRESSION_STATUS_END: return output
                case COMPRESSION_STATUS_OK: if produced == 0 && stream.src_size == 0 { throw ZipExtractionError.decompressionFailed }
                default: throw ZipExtractionError.decompressionFailed
                }
            }
        }
    }

    // MARK: - Binary Helpers & CRC-32

    public static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB8_8320 : (crc >> 1) }
        }
        return ~crc
    }

    private static func readUInt16(in data: Data, at offset: Int) -> UInt16? {
        guard offset >= 0, offset + 2 <= data.count else { return nil }
        let idx = data.startIndex + offset
        return UInt16(data[idx]) | (UInt16(data[idx + 1]) << 8)
    }

    private static func readUInt32(in data: Data, at offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= data.count else { return nil }
        let idx = data.startIndex + offset
        return UInt32(data[idx]) | (UInt32(data[idx + 1]) << 8) | (UInt32(data[idx + 2]) << 16) | (UInt32(data[idx + 3]) << 24)
    }

    private static func readUInt64(in data: Data, at offset: Int) -> UInt64? {
        guard offset >= 0, offset + 8 <= data.count else { return nil }
        let idx = data.startIndex + offset
        var value: UInt64 = 0
        for shiftIndex in 0..<8 { value |= UInt64(data[idx + shiftIndex]) << (shiftIndex * 8) }
        return value
    }

    private static func appendUInt16(_ data: inout Data, _ value: UInt16) {
        data.append(UInt8(value & 0xFF)); data.append(UInt8((value >> 8) & 0xFF))
    }

    private static func appendUInt32(_ data: inout Data, _ value: UInt32) {
        data.append(UInt8(value & 0xFF)); data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF)); data.append(UInt8((value >> 24) & 0xFF))
    }
}
