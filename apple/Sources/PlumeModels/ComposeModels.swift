import Foundation

public enum ComposeAttachmentLimits {
    /// Maximum allowed byte size per attachment and combined per outbound message (25 MiB).
    public static let maxTotalBytes: Int = 25 * 1024 * 1024

    public static func wouldExceedLimit(existingBytes: Int, addingBytes: Int) -> Bool {
        let existing = max(0, existingBytes)
        let adding = max(0, addingBytes)
        return adding > maxTotalBytes - existing
    }

    public static func totalBytes(of attachments: [ComposeAttachment]) -> Int {
        attachments.reduce(0) { partial, att in
            att.error == nil ? partial + max(0, att.sizeBytes) : partial
        }
    }

    public static func wouldExceedLimit(existingAttachments: [ComposeAttachment], addingBytes: Int) -> Bool {
        wouldExceedLimit(existingBytes: totalBytes(of: existingAttachments), addingBytes: addingBytes)
    }
}

public struct ComposeRecipientValidation: Sendable, Equatable {
    public let to: [EmailAddress]
    public let cc: [EmailAddress]
    public let bcc: [EmailAddress]
    public let isValid: Bool

    public init(to: [EmailAddress], cc: [EmailAddress], bcc: [EmailAddress], isValid: Bool) {
        self.to = to
        self.cc = cc
        self.bcc = bcc
        self.isValid = isValid
    }

    public static func validate(to rawTo: String, cc rawCc: String, bcc rawBcc: String) -> ComposeRecipientValidation {
        let to = AccountOnboardingHelper.parseRecipientAddresses(rawTo)
        let cc = AccountOnboardingHelper.parseRecipientAddresses(rawCc)
        let bcc = AccountOnboardingHelper.parseRecipientAddresses(rawBcc)
        let hasPrimaryRecipient = !to.isEmpty || !bcc.isEmpty
        let allValid = to.allSatisfy { AccountOnboardingHelper.isValidEmail($0.address) }
            && cc.allSatisfy { AccountOnboardingHelper.isValidEmail($0.address) }
            && bcc.allSatisfy { AccountOnboardingHelper.isValidEmail($0.address) }
        return ComposeRecipientValidation(
            to: to,
            cc: cc,
            bcc: bcc,
            isValid: hasPrimaryRecipient && allValid
        )
    }
}

public struct OutboxAttachmentRef: Codable, Sendable, Equatable, Hashable {
    public var uploadId: String
    public var filename: String
    public var contentType: String
    public var path: String

    enum CodingKeys: String, CodingKey {
        case filename, path
        case uploadId = "upload_id"
        case contentType = "content_type"
    }

    public init(uploadId: String, filename: String, contentType: String, path: String) {
        self.uploadId = uploadId
        self.filename = filename
        self.contentType = contentType
        self.path = path
    }
}

public struct UploadAttachmentResult: Codable, Sendable, Equatable, Hashable {
    public var uploadId: String
    public var filename: String
    public var contentType: String
    public var sizeBytes: Int
    public var path: String

    enum CodingKeys: String, CodingKey {
        case filename, path
        case uploadId = "upload_id"
        case contentType = "content_type"
        case sizeBytes = "size_bytes"
    }

    public init(uploadId: String, filename: String, contentType: String, sizeBytes: Int, path: String) {
        self.uploadId = uploadId
        self.filename = filename
        self.contentType = contentType
        self.sizeBytes = sizeBytes
        self.path = path
    }

    public var outboxRef: OutboxAttachmentRef {
        OutboxAttachmentRef(
            uploadId: uploadId,
            filename: filename,
            contentType: contentType,
            path: path
        )
    }
}

public struct ComposeAttachment: Identifiable, Sendable, Equatable, Hashable {
    public var id: UUID
    public var uploadId: String?
    public var filename: String
    public var contentType: String
    public var sizeBytes: Int
    public var path: String?
    public var isUploading: Bool
    public var error: String?

    public init(
        id: UUID = UUID(),
        uploadId: String? = nil,
        filename: String,
        contentType: String? = nil,
        sizeBytes: Int,
        path: String? = nil,
        isUploading: Bool = false,
        error: String? = nil
    ) {
        self.id = id
        self.uploadId = uploadId
        self.filename = filename
        let resolvedType = contentType?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.contentType = (resolvedType?.isEmpty == false ? resolvedType! : Self.inferContentType(forFilename: filename))
        self.sizeBytes = max(0, sizeBytes)
        self.path = path
        self.isUploading = isUploading
        self.error = error
    }

    public var outboxRef: OutboxAttachmentRef? {
        guard let uploadId, !uploadId.isEmpty, !isUploading, error == nil else {
            return nil
        }
        return OutboxAttachmentRef(
            uploadId: uploadId,
            filename: filename,
            contentType: contentType,
            path: path ?? ""
        )
    }

    public var sfSymbolName: String {
        Self.sfSymbolName(forFilename: filename, contentType: contentType)
    }

    public var formattedSize: String {
        Self.formattedByteSize(sizeBytes)
    }

    public static func inferContentType(forFilename filename: String) -> String {
        let ext = (filename as NSString).pathExtension.lowercased()
        switch ext {
        case "pdf":
            return "application/pdf"
        case "png":
            return "image/png"
        case "jpg", "jpeg":
            return "image/jpeg"
        case "gif":
            return "image/gif"
        case "webp":
            return "image/webp"
        case "txt":
            return "text/plain"
        case "md":
            return "text/markdown"
        case "csv":
            return "text/csv"
        case "json":
            return "application/json"
        case "zip":
            return "application/zip"
        case "doc":
            return "application/msword"
        case "docx":
            return "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        case "xls":
            return "application/vnd.ms-excel"
        case "xlsx":
            return "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        case "ppt":
            return "application/vnd.ms-powerpoint"
        case "pptx":
            return "application/vnd.openxmlformats-officedocument.presentationml.presentation"
        default:
            return "application/octet-stream"
        }
    }

    public static func sfSymbolName(forFilename filename: String, contentType: String) -> String {
        let ext = (filename as NSString).pathExtension.lowercased()
        let mime = contentType.lowercased()

        if ext == "pdf" || mime == "application/pdf" {
            return "doc.richtext"
        }
        if mime.hasPrefix("image/") || ["png", "jpg", "jpeg", "gif", "webp", "heic", "svg"].contains(ext) {
            return "photo"
        }
        if mime == "application/zip" || ["zip", "gz", "tgz", "tar", "7z", "rar"].contains(ext) {
            return "doc.zipper"
        }
        if ["xls", "xlsx", "csv"].contains(ext)
            || mime.contains("spreadsheet")
            || mime == "application/vnd.ms-excel"
            || mime == "text/csv" {
            return "tablecells"
        }
        if ["ppt", "pptx"].contains(ext)
            || mime.contains("presentation")
            || mime == "application/vnd.ms-powerpoint" {
            return "rectangle.on.rectangle.angled"
        }
        if ["json", "xml", "html", "swift", "rs", "py", "js", "ts"].contains(ext)
            || mime == "application/json" {
            return "chevron.left.forwardslash.chevron.right"
        }
        if ["txt", "md", "doc", "docx"].contains(ext)
            || mime.hasPrefix("text/")
            || mime == "application/msword"
            || mime.contains("wordprocessingml") {
            return "doc.text"
        }
        return "doc"
    }

    public static func formattedByteSize(_ bytes: Int) -> String {
        let clamped = max(0, bytes)
        let kib = 1024
        let mib = 1024 * 1024
        if clamped < kib {
            return "\(clamped) B"
        }
        if clamped < mib {
            return formatUnit(Double(clamped) / Double(kib), unit: "KB")
        }
        return formatUnit(Double(clamped) / Double(mib), unit: "MB")
    }

    public static func clipboardImageFilename(date: Date = Date()) -> String {
        let timestamp = PlumeDateFormatterPool.shared.string(
            from: date,
            dateFormat: "yyyyMMdd-HHmmss",
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: TimeZone(secondsFromGMT: 0) ?? .gmt
        )
        return "screenshot-\(timestamp).png"
    }

    private static func formatUnit(_ value: Double, unit: String) -> String {
        let rounded = (value * 10).rounded() / 10
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(rounded)) \(unit)"
        }
        return String(format: "%.1f %@", rounded, unit)
    }
}
