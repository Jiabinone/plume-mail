import Foundation

public enum AttachmentRiskLevel: String, Codable, Sendable, Comparable, CaseIterable, Hashable {
    case safe
    case caution
    case highRisk = "high_risk"

    private var severityOrder: Int {
        switch self {
        case .safe: 0
        case .caution: 1
        case .highRisk: 2
        }
    }

    public static func < (lhs: AttachmentRiskLevel, rhs: AttachmentRiskLevel) -> Bool {
        lhs.severityOrder < rhs.severityOrder
    }

    public var systemImage: String {
        switch self {
        case .safe: "checkmark.shield.fill"
        case .caution: "exclamationmark.triangle.fill"
        case .highRisk: "exclamationmark.shield.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AttachmentSafetyL10n.string("attachment_safety.level.\(rawValue)", localeCode: localeCode)
    }

    public func localizedBadgeTitle(localeCode: String) -> String {
        AttachmentSafetyL10n.string("attachment_safety.badge.\(rawValue)", localeCode: localeCode)
    }
}

public enum AttachmentRiskReason: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case bidiOverride = "bidi_override"
    case doubleExtension = "double_extension"
    case executableOrScript = "executable_or_script"
    case macroEnabledDocument = "macro_enabled_document"
    case archiveContainer = "archive_container"
    case activeWebContent = "active_web_content"
    case mimeMismatch = "mime_mismatch"

    public var id: String { rawValue }

    public var defaultLevel: AttachmentRiskLevel {
        switch self {
        case .bidiOverride, .doubleExtension, .executableOrScript, .mimeMismatch:
            return .highRisk
        case .macroEnabledDocument, .archiveContainer, .activeWebContent:
            return .caution
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AttachmentSafetyL10n.string("attachment_safety.reason.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedExplanation(localeCode: String) -> String {
        AttachmentSafetyL10n.string("attachment_safety.reason.\(rawValue).detail", localeCode: localeCode)
    }
}

public struct AttachmentRiskFinding: Codable, Sendable, Hashable, Identifiable {
    public var id: String { "\(reason.rawValue):\(detail ?? "")" }
    public let reason: AttachmentRiskReason
    public let level: AttachmentRiskLevel
    public let detail: String?

    public init(reason: AttachmentRiskReason, level: AttachmentRiskLevel? = nil, detail: String? = nil) {
        self.reason = reason
        self.level = level ?? reason.defaultLevel
        self.detail = detail
    }
}

public struct AttachmentSafetyReport: Codable, Sendable, Hashable {
    public let level: AttachmentRiskLevel
    public let findings: [AttachmentRiskFinding]
    public let effectiveExtension: String?
    public let sanitizedDisplayName: String
    public let normalizedContentType: String

    public var reasons: [AttachmentRiskReason] {
        findings.map(\.reason)
    }

    public var isSafe: Bool { level == .safe }
    public var isHighRisk: Bool { level == .highRisk }
    public var requiresConfirmation: Bool { level == .highRisk }

    public init(
        level: AttachmentRiskLevel,
        findings: [AttachmentRiskFinding],
        effectiveExtension: String?,
        sanitizedDisplayName: String,
        normalizedContentType: String
    ) {
        self.level = level
        self.findings = findings
        self.effectiveExtension = effectiveExtension
        self.sanitizedDisplayName = sanitizedDisplayName
        self.normalizedContentType = normalizedContentType
    }
}

/// Pure, deterministic, offline attachment risk assessment engine.
public enum AttachmentSafetyAnalyzer {
    private static let executableOrScriptExtensions: Set<String> = [
        "exe", "scr", "bat", "cmd", "com", "msi", "ps1", "vbs", "vbe",
        "js", "jse", "wsf", "hta", "lnk", "jar", "command", "sh", "zsh",
        "bash", "app", "pkg", "dmg", "apk", "pif", "reg", "cpl", "msc",
    ]

    private static let macroEnabledExtensions: Set<String> = [
        "docm", "xlsm", "pptm", "dotm", "xltm", "potm",
    ]

    private static let archiveContainerExtensions: Set<String> = [
        "zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz", "iso", "img",
    ]

    private static let activeWebExtensions: Set<String> = [
        "html", "htm", "xhtml", "svg",
    ]

    private static let decoyDocumentOrMediaExtensions: Set<String> = [
        "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "rtf", "txt",
        "csv", "md", "ics", "png", "jpg", "jpeg", "gif", "webp", "heic",
        "bmp", "tif", "tiff", "mp3", "wav", "m4a", "mp4", "mov", "avi", "zip",
    ]

    private static let rasterImageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "bmp", "tif", "tiff", "ico", "avif",
    ]

    private static let highRiskMimeTypes: Set<String> = [
        "application/x-msdownload",
        "application/x-msdos-program",
        "application/x-executable",
        "application/x-sh",
        "application/x-shellscript",
        "application/x-apple-diskimage",
        "application/vnd.microsoft.portable-executable",
        "application/x-dosexec",
        "application/x-bat",
        "application/x-csh",
        "application/javascript",
        "text/javascript",
        "application/x-ms-shortcut",
        "application/vnd.android.package-archive",
        "application/java-archive",
        "application/x-msi",
    ]

    public static func assess(
        filename: String,
        contentType: String,
        sizeBytes: UInt64 = 0
    ) -> AttachmentSafetyReport {
        _ = sizeBytes
        let bidiResult = stripBidiAndControlCharacters(from: filename)
        let sanitizedName = bidiResult.cleaned.isEmpty ? "attachment" : bidiResult.cleaned
        let normalizedMime = normalizeMimeType(contentType)
        let extensionParts = extractExtensionSegments(from: sanitizedName)
        let effectiveExtension = extensionParts.last
        let penultimateExtension = extensionParts.count >= 2 ? extensionParts[extensionParts.count - 2] : nil

        var findings: [AttachmentRiskFinding] = []
        var seenReasons: Set<AttachmentRiskReason> = []

        func addFinding(_ reason: AttachmentRiskReason, detail: String? = nil) {
            guard seenReasons.insert(reason).inserted else { return }
            findings.append(AttachmentRiskFinding(reason: reason, level: reason.defaultLevel, detail: detail))
        }

        if bidiResult.foundBidi {
            addFinding(.bidiOverride, detail: sanitizedName)
        }

        if let ext = effectiveExtension {
            if let prev = penultimateExtension,
               decoyDocumentOrMediaExtensions.contains(prev),
               executableOrScriptExtensions.contains(ext) || activeWebExtensions.contains(ext) {
                addFinding(.doubleExtension, detail: ".\(prev).\(ext)")
            }

            if executableOrScriptExtensions.contains(ext) {
                addFinding(.executableOrScript, detail: ".\(ext)")
            } else if macroEnabledExtensions.contains(ext) {
                addFinding(.macroEnabledDocument, detail: ".\(ext)")
            } else if archiveContainerExtensions.contains(ext) {
                addFinding(.archiveContainer, detail: ".\(ext)")
            } else if activeWebExtensions.contains(ext) {
                addFinding(.activeWebContent, detail: ".\(ext)")
            }
        }

        if highRiskMimeTypes.contains(normalizedMime) {
            addFinding(.executableOrScript, detail: normalizedMime)
            if let ext = effectiveExtension, !executableOrScriptExtensions.contains(ext) {
                addFinding(.mimeMismatch, detail: "\(normalizedMime) vs .\(ext)")
            }
        } else if let ext = effectiveExtension,
                  hasSevereMimeMismatch(normalizedMime: normalizedMime, extension: ext) {
            addFinding(.mimeMismatch, detail: "\(normalizedMime) vs .\(ext)")
        }

        let level = findings.map(\.level).max() ?? .safe
        return AttachmentSafetyReport(
            level: level,
            findings: findings,
            effectiveExtension: effectiveExtension,
            sanitizedDisplayName: sanitizedName,
            normalizedContentType: normalizedMime
        )
    }

    private static func isBidiControlScalar(_ scalar: UnicodeScalar) -> Bool {
        switch scalar.value {
        case 0x202A...0x202E, 0x2066...0x2069, 0x200E, 0x200F, 0x061C:
            return true
        default:
            return false
        }
    }

    private static func stripBidiAndControlCharacters(from raw: String) -> (cleaned: String, foundBidi: Bool) {
        var foundBidi = false
        var scalars = String.UnicodeScalarView()
        scalars.reserveCapacity(raw.unicodeScalars.count)

        for scalar in raw.unicodeScalars {
            if isBidiControlScalar(scalar) {
                foundBidi = true
                continue
            }
            if CharacterSet.controlCharacters.contains(scalar) || CharacterSet.newlines.contains(scalar) {
                continue
            }
            scalars.append(scalar)
        }

        let trimmed = String(scalars).trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed, foundBidi)
    }

    private static func normalizeMimeType(_ raw: String) -> String {
        let base = raw.split(separator: ";", maxSplits: 1).first.map(String.init) ?? raw
        return base.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func extractExtensionSegments(from sanitizedName: String) -> [String] {
        let lastComponent = sanitizedName
            .split(whereSeparator: { $0 == "/" || $0 == "\\" })
            .last
            .map(String.init) ?? sanitizedName

        var cleaned = lastComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasSuffix(".") || cleaned.hasSuffix(" ") {
            cleaned.removeLast()
        }
        guard !cleaned.isEmpty else { return [] }

        // Ignore a single leading dot (e.g. ".gitignore" has no extension).
        let effectiveName = cleaned.hasPrefix(".") ? String(cleaned.dropFirst()) : cleaned
        let rawSegments = effectiveName
            .split(separator: ".", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }

        guard rawSegments.count >= 2 else { return [] }
        return Array(rawSegments.dropFirst())
    }

    private static func hasSevereMimeMismatch(normalizedMime: String, extension ext: String) -> Bool {
        guard !normalizedMime.isEmpty, normalizedMime != "application/octet-stream" else {
            return false
        }

        if normalizedMime == "application/pdf" || normalizedMime == "application/x-pdf" {
            return ext != "pdf"
        }

        if normalizedMime.hasPrefix("image/") {
            if normalizedMime == "image/svg+xml" {
                return ext != "svg"
            }
            return !rasterImageExtensions.contains(ext)
        }

        if normalizedMime == "text/html" || normalizedMime == "application/xhtml+xml" {
            return !["html", "htm", "xhtml"].contains(ext)
        }

        if normalizedMime == "text/plain" {
            return executableOrScriptExtensions.contains(ext)
                || activeWebExtensions.contains(ext)
                || macroEnabledExtensions.contains(ext)
                || archiveContainerExtensions.contains(ext)
                || ext == "pdf"
        }

        return false
    }
}
