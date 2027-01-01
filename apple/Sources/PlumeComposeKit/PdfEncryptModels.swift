import CoreGraphics
import CoreText
import Foundation
import PlumeModels
import Observation
import PDFKit

/// Encryption options for locking an outbound PDF attachment.
public struct PdfEncryptionOptions: Codable, Sendable, Equatable, Hashable {
    public static let minimumPasswordLength = 6

    public var userPassword: String
    public var ownerPassword: String
    public var allowPrinting: Bool
    public var allowCopying: Bool

    public init(
        userPassword: String = "",
        ownerPassword: String = "",
        allowPrinting: Bool = true,
        allowCopying: Bool = false
    ) {
        self.userPassword = userPassword
        self.ownerPassword = ownerPassword
        self.allowPrinting = allowPrinting
        self.allowCopying = allowCopying
    }
}

/// Strength rating for a PDF open password.
public struct PdfPasswordStrength: Codable, Sendable, Equatable, Hashable {
    public enum Tier: String, Codable, Sendable, CaseIterable, Comparable {
        case weak
        case fair
        case good
        case strong

        private var rank: Int {
            switch self {
            case .weak: return 0
            case .fair: return 1
            case .good: return 2
            case .strong: return 3
            }
        }

        public static func < (lhs: Tier, rhs: Tier) -> Bool {
            lhs.rank < rhs.rank
        }

        public func localizedLabel(localeCode: String) -> String {
            PdfEncryptL10n.string("pdf_encrypt.strength.\(rawValue)", localeCode: localeCode)
        }
    }

    public let tier: Tier
    public let score: Int

    public init(tier: Tier, score: Int) {
        self.tier = tier
        self.score = min(100, max(0, score))
    }

    public func localizedLabel(localeCode: String) -> String {
        tier.localizedLabel(localeCode: localeCode)
    }
}

/// Verified metadata summary produced after encrypting a PDF attachment.
/// Intentionally omits any plaintext password material.
public struct PdfEncryptResult: Codable, Sendable, Equatable, Hashable {
    public let attachmentId: UUID
    public let originalBytes: Int
    public let encryptedBytes: Int
    public let allowPrinting: Bool
    public let allowCopying: Bool
    public let verifiedEncrypted: Bool
    public let appliedAtTs: Int64

    public init(
        attachmentId: UUID,
        originalBytes: Int,
        encryptedBytes: Int,
        allowPrinting: Bool,
        allowCopying: Bool,
        verifiedEncrypted: Bool,
        appliedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.attachmentId = attachmentId
        self.originalBytes = max(0, originalBytes)
        self.encryptedBytes = max(0, encryptedBytes)
        self.allowPrinting = allowPrinting
        self.allowCopying = allowCopying
        self.verifiedEncrypted = verifiedEncrypted
        self.appliedAtTs = appliedAtTs
    }

    public var sizeDeltaBytes: Int {
        encryptedBytes - originalBytes
    }
}

/// Match descriptor emitted when an active PDF password is detected inside the email subject or body.
/// Never stores or echoes the plaintext password.
public struct PdfPasswordLeakMatch: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String { attachmentFilename }
    public let attachmentFilename: String
    public let inSubject: Bool
    public let inBody: Bool

    public init(attachmentFilename: String, inSubject: Bool, inBody: Bool) {
        self.attachmentFilename = attachmentFilename
        self.inSubject = inSubject
        self.inBody = inBody
    }
}

/// Typed failures for PDF password encryption and verification.
public enum PdfEncryptError: Error, Sendable, Equatable {
    case invalidPdfData
    case alreadyEncrypted
    case emptyPassword
    case passwordTooShort
    case writeFailed
    case verificationFailed

    public func localizedMessage(localeCode: String) -> String {
        switch self {
        case .invalidPdfData:
            return PdfEncryptL10n.string("pdf_encrypt.error.invalid_pdf", localeCode: localeCode)
        case .alreadyEncrypted:
            return PdfEncryptL10n.string("pdf_encrypt.error.already_encrypted", localeCode: localeCode)
        case .emptyPassword:
            return PdfEncryptL10n.string("pdf_encrypt.error.empty_password", localeCode: localeCode)
        case .passwordTooShort:
            return PdfEncryptL10n.string("pdf_encrypt.error.password_too_short", localeCode: localeCode)
        case .writeFailed:
            return PdfEncryptL10n.string("pdf_encrypt.error.write_failed", localeCode: localeCode)
        case .verificationFailed:
            return PdfEncryptL10n.string("pdf_encrypt.error.verification_failed", localeCode: localeCode)
        }
    }
}

/// Self-contained in-memory demo state for `--demo` (`PLUME_DEMO_ATTACHMENTS=budget`),
/// sharing `demoPdfId` with the attachment budget preview so encryption works without accounts.
@Observable
@MainActor
public final class ComposePdfEncryptDemoState {
    public static let demoPdfId = UUID(uuidString: "A1000000-0000-0000-0000-000000000007")!

    public let originalPdfBytes: Data
    public var currentPdfBytes: Data
    public var encryptedIds: Set<UUID> = []
    public var lastResults: [UUID: PdfEncryptResult] = [:]
    public var activePasswords: [UUID: String] = [:]

    public init() {
        let seed = Self.makeDemoPdfBytes()
        self.originalPdfBytes = seed
        self.currentPdfBytes = seed
    }

    public func sampleAttachment(localeCode: String) -> ComposeAttachment {
        ComposeAttachment(
            id: Self.demoPdfId,
            uploadId: "demo-att-7",
            filename: PdfEncryptL10n.string("pdf_encrypt.demo.pdf_filename", localeCode: localeCode),
            contentType: "application/pdf",
            sizeBytes: currentPdfBytes.count
        )
    }

    public func encrypt(
        attachment: ComposeAttachment,
        sourceOverride: Data? = nil,
        options: PdfEncryptionOptions
    ) -> Result<PdfEncryptResult, PdfEncryptError> {
        let sourceData = sourceOverride ?? originalPdfBytes
        do {
            let encryptedData = try PdfEncryptEngine.encryptPdf(data: sourceData, options: options)
            let result = PdfEncryptResult(
                attachmentId: attachment.id,
                originalBytes: sourceData.count,
                encryptedBytes: encryptedData.count,
                allowPrinting: options.allowPrinting,
                allowCopying: options.allowCopying,
                verifiedEncrypted: true
            )
            if attachment.id == Self.demoPdfId {
                currentPdfBytes = encryptedData
            }
            encryptedIds.insert(attachment.id)
            lastResults[attachment.id] = result
            activePasswords[attachment.id] = options.userPassword
            return .success(result)
        } catch let error as PdfEncryptError {
            return .failure(error)
        } catch {
            return .failure(.writeFailed)
        }
    }

    nonisolated public static func makeDemoPdfBytes() -> Data {
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        let out = NSMutableData()
        guard let consumer = CGDataConsumer(data: out as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else {
            return Data()
        }
        ctx.beginPDFPage(nil)
        ctx.setFillColor(CGColor(red: 0.99, green: 0.99, blue: 1.0, alpha: 1.0))
        ctx.fill(box)

        ctx.setFillColor(CGColor(red: 0.14, green: 0.18, blue: 0.28, alpha: 1.0))
        ctx.fill(CGRect(x: 48, y: 716, width: 516, height: 28))

        let title = "Plume Mail Confidential Summary" as CFString
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 16, nil)
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: CGColor(red: 0.12, green: 0.15, blue: 0.22, alpha: 1.0),
        ]
        let attrStr = CFAttributedStringCreate(nil, title, attrs as CFDictionary)!
        let line = CTLineCreateWithAttributedString(attrStr)
        ctx.textPosition = CGPoint(x: 48, y: 660)
        CTLineDraw(line, ctx)

        ctx.endPDFPage()
        ctx.closePDF()
        return out as Data
    }
}
