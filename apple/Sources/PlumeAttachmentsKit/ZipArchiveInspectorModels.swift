import Foundation
import PlumeModels

/// Overall or per-entry security risk severity for a ZIP archive.
public enum ZipRiskSeverity: String, Codable, Sendable, CaseIterable, Comparable {
    case safe
    case caution
    case high

    private var rank: Int {
        switch self {
        case .safe: return 0
        case .caution: return 1
        case .high: return 2
        }
    }

    public static func < (lhs: ZipRiskSeverity, rhs: ZipRiskSeverity) -> Bool {
        lhs.rank < rhs.rank
    }
}

/// Specific security or structural risk findings detected inside a ZIP archive.
public enum ZipRiskKind: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case zipSlipPath = "zip_slip_path"
    case absolutePath = "absolute_path"
    case nullByteOrControl = "null_byte_or_control"
    case zipBombRatio = "zip_bomb_ratio"
    case oversizedUncompressed = "oversized_uncompressed"
    case encryptedEntry = "encrypted_entry"
    case dangerousExecutable = "dangerous_executable"
    case doubleExtensionLure = "double_extension_lure"
    case nestedArchive = "nested_archive"
    case tooManyEntries = "too_many_entries"

    public var id: String { rawValue }

    /// Default severity when this finding is raised.
    public var defaultSeverity: ZipRiskSeverity {
        switch self {
        case .zipSlipPath, .absolutePath, .nullByteOrControl,
             .zipBombRatio, .oversizedUncompressed,
             .dangerousExecutable, .doubleExtensionLure:
            return .high
        case .encryptedEntry, .nestedArchive, .tooManyEntries:
            return .caution
        }
    }

    /// Context-aware severity (for example, Zip-Bomb ratios between 50x and 99x are caution).
    public func severity(compressionRatio: Double = 0, uncompressedSize: UInt64 = 0) -> ZipRiskSeverity {
        if self == .zipBombRatio {
            if uncompressedSize >= 1_048_576 && compressionRatio >= 100.0 {
                return .high
            }
            return .caution
        }
        return defaultSeverity
    }
}

/// Compression method recorded in a ZIP Central Directory header.
public enum ZipCompressionMethod: Codable, Sendable, Equatable, Hashable {
    case stored
    case deflate
    case other(UInt16)

    public init(rawValue: UInt16) {
        switch rawValue {
        case 0: self = .stored
        case 8: self = .deflate
        default: self = .other(rawValue)
        }
    }

    public var rawValue: UInt16 {
        switch self {
        case .stored: return 0
        case .deflate: return 8
        case .other(let code): return code
        }
    }

    public var displayName: String {
        switch self {
        case .stored: return "Stored"
        case .deflate: return "Deflate"
        case .other(let code): return "Method \(code)"
        }
    }

    public var isExtractableSupported: Bool {
        switch self {
        case .stored, .deflate: return true
        case .other: return false
        }
    }
}

/// Filter chips for browsing entries inside the ZIP inspector UI.
public enum ZipEntryFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case risky
    case executables
    case nested
    case folders

    public var id: String { rawValue }
}

/// Metadata and threat-radar assessment for a single ZIP Central Directory entry.
public struct ZipEntryInfo: Identifiable, Codable, Sendable, Equatable {
    public let id: Int
    public let entryPath: String
    public let displayName: String
    public let isDirectory: Bool
    public let compressionMethod: ZipCompressionMethod
    public let compressedSize: UInt64
    public let uncompressedSize: UInt64
    public let crc32: UInt32
    public let isEncrypted: Bool
    public let localHeaderOffset: UInt64
    public let modifiedAt: Date?
    public let compressionRatio: Double
    public let findings: [ZipRiskKind]
    public let highestSeverity: ZipRiskSeverity

    public init(
        id: Int,
        entryPath: String,
        displayName: String,
        isDirectory: Bool,
        compressionMethod: ZipCompressionMethod,
        compressedSize: UInt64,
        uncompressedSize: UInt64,
        crc32: UInt32,
        isEncrypted: Bool,
        localHeaderOffset: UInt64,
        modifiedAt: Date? = nil,
        compressionRatio: Double,
        findings: [ZipRiskKind],
        highestSeverity: ZipRiskSeverity
    ) {
        self.id = id
        self.entryPath = entryPath
        self.displayName = displayName
        self.isDirectory = isDirectory
        self.compressionMethod = compressionMethod
        self.compressedSize = compressedSize
        self.uncompressedSize = uncompressedSize
        self.crc32 = crc32
        self.isEncrypted = isEncrypted
        self.localHeaderOffset = localHeaderOffset
        self.modifiedAt = modifiedAt
        self.compressionRatio = compressionRatio
        self.findings = findings
        self.highestSeverity = highestSeverity
    }

    /// True if this entry can be safely extracted to a user-selected destination.
    public var canSafelyExtract: Bool {
        !isDirectory
            && !isEncrypted
            && compressionMethod.isExtractableSupported
            && !findings.contains(.zipSlipPath)
            && !findings.contains(.absolutePath)
            && !findings.contains(.nullByteOrControl)
    }
}

/// Complete local inspection report for a ZIP archive.
public struct ZipArchiveInspectionReport: Codable, Sendable, Equatable {
    public let filename: String
    public let archiveSizeBytes: Int
    public let entryCount: Int
    public let directoryCount: Int
    public let totalCompressedBytes: UInt64
    public let totalUncompressedBytes: UInt64
    public let overallRatio: Double
    public let overallSeverity: ZipRiskSeverity
    public let isZip64: Bool
    public let isTruncated: Bool
    public let isDemoSample: Bool
    public let entries: [ZipEntryInfo]
    public let summaryFindings: [ZipRiskKind]

    public var riskyEntryCount: Int {
        entries.filter { !$0.findings.isEmpty }.count
    }

    public init(
        filename: String,
        archiveSizeBytes: Int,
        entryCount: Int,
        directoryCount: Int,
        totalCompressedBytes: UInt64,
        totalUncompressedBytes: UInt64,
        overallRatio: Double,
        overallSeverity: ZipRiskSeverity,
        isZip64: Bool,
        isTruncated: Bool,
        isDemoSample: Bool = false,
        entries: [ZipEntryInfo],
        summaryFindings: [ZipRiskKind]
    ) {
        self.filename = filename
        self.archiveSizeBytes = archiveSizeBytes
        self.entryCount = entryCount
        self.directoryCount = directoryCount
        self.totalCompressedBytes = totalCompressedBytes
        self.totalUncompressedBytes = totalUncompressedBytes
        self.overallRatio = overallRatio
        self.overallSeverity = overallSeverity
        self.isZip64 = isZip64
        self.isTruncated = isTruncated
        self.isDemoSample = isDemoSample
        self.entries = entries
        self.summaryFindings = summaryFindings
    }
}

/// Result of safely extracting a single entry in memory.
public struct ZipExtractionResult: Sendable, Equatable {
    public let entryId: Int
    public let sanitizedFilename: String
    public let data: Data

    public init(entryId: Int, sanitizedFilename: String, data: Data) {
        self.entryId = entryId
        self.sanitizedFilename = sanitizedFilename
        self.data = data
    }
}

/// Typed safety and structural errors thrown during single-file extraction.
public enum ZipExtractionError: Error, Sendable, Equatable {
    case encryptedEntry
    case unsafePath
    case isDirectory
    case unsupportedMethod(UInt16)
    case sizeLimitExceeded(actual: UInt64, limit: UInt64)
    case malformedHeader
    case decompressionFailed
}

/// Descriptor used by `ZipArchiveInspectorEngine.buildStoredZip` and test helpers.
public struct ZipSyntheticEntry: Sendable {
    public let path: String
    public let data: Data
    public let isDirectory: Bool
    public let isEncrypted: Bool
    public let compressionMethod: UInt16
    public let declaredCompressedSize: UInt32?
    public let declaredUncompressedSize: UInt32?
    public let dosTime: UInt16
    public let dosDate: UInt16
    public let utf8Flag: Bool

    public init(
        path: String,
        data: Data = Data(),
        isDirectory: Bool = false,
        isEncrypted: Bool = false,
        compressionMethod: UInt16 = 0,
        declaredCompressedSize: UInt32? = nil,
        declaredUncompressedSize: UInt32? = nil,
        dosTime: UInt16 = 0x5280,
        dosDate: UInt16 = 0x5C21,
        utf8Flag: Bool = true
    ) {
        self.path = path
        self.data = data
        self.isDirectory = isDirectory
        self.isEncrypted = isEncrypted
        self.compressionMethod = compressionMethod
        self.declaredCompressedSize = declaredCompressedSize
        self.declaredUncompressedSize = declaredUncompressedSize
        self.dosTime = dosTime
        self.dosDate = dosDate
        self.utf8Flag = utf8Flag
    }
}
