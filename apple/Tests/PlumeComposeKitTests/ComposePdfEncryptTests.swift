import CoreGraphics
import Foundation
import PDFKit
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Suite("Compose PDF Password Encryption & Leak Guard")
struct ComposePdfEncryptTests {

    @Test func pdfAttachmentDetectionMatchesExtensionAndMimeType() {
        let byExtension = ComposeAttachment(filename: "TaxReturn.PDF", contentType: "application/octet-stream", sizeBytes: 1024)
        let byMime = ComposeAttachment(filename: "document", contentType: "application/pdf", sizeBytes: 1024)
        let byMimeParams = ComposeAttachment(filename: "document", contentType: "application/pdf; charset=binary", sizeBytes: 1024)
        let png = ComposeAttachment(filename: "passport.png", contentType: "image/png", sizeBytes: 1024)

        #expect(PdfEncryptEngine.isPdfAttachment(byExtension))
        #expect(PdfEncryptEngine.isPdfAttachment(byMime))
        #expect(PdfEncryptEngine.isPdfAttachment(byMimeParams))
        #expect(!PdfEncryptEngine.isPdfAttachment(png))
    }

    @Test func encryptPdfRoundTripEnforcesPasswordAndPermissionCombinations() throws {
        let sourcePdf = ComposePdfEncryptDemoState.makeDemoPdfBytes()
        #expect(!sourcePdf.isEmpty)

        let combos: [(allowPrinting: Bool, allowCopying: Bool)] = [
            (true, false),
            (false, true),
            (false, false),
            (true, true),
        ]

        for combo in combos {
            let options = PdfEncryptionOptions(
                userPassword: "Plume#User2027",
                ownerPassword: "",
                allowPrinting: combo.allowPrinting,
                allowCopying: combo.allowCopying
            )

            let encryptedData = try PdfEncryptEngine.encryptPdf(data: sourcePdf, options: options)
            #expect(!encryptedData.isEmpty)

            let lockedDoc = try #require(PDFDocument(data: encryptedData))
            #expect(lockedDoc.isEncrypted)
            #expect(lockedDoc.isLocked)
            #expect(!lockedDoc.unlock(withPassword: ""))
            #expect(!lockedDoc.unlock(withPassword: "WrongPassword123"))

            let userDoc = try #require(PDFDocument(data: encryptedData))
            #expect(userDoc.unlock(withPassword: "Plume#User2027"))
            #expect(!userDoc.isLocked)
            #expect(userDoc.pageCount == 1)
            #expect(userDoc.allowsPrinting == combo.allowPrinting)
            #expect(userDoc.allowsCopying == combo.allowCopying)
            #expect(userDoc.permissionsStatus == .user)
        }
    }

    @Test func encryptPdfExplicitOwnerPasswordGrantsOwnerAccessWhileUserRemainsRestricted() throws {
        let sourcePdf = ComposePdfEncryptDemoState.makeDemoPdfBytes()
        let options = PdfEncryptionOptions(
            userPassword: "UserPass#2027",
            ownerPassword: "OwnerMaster#2027",
            allowPrinting: false,
            allowCopying: false
        )

        let encryptedData = try PdfEncryptEngine.encryptPdf(data: sourcePdf, options: options)

        let userDoc = try #require(PDFDocument(data: encryptedData))
        #expect(userDoc.unlock(withPassword: "UserPass#2027"))
        #expect(!userDoc.allowsPrinting)
        #expect(!userDoc.allowsCopying)
        #expect(userDoc.permissionsStatus == .user)

        let ownerDoc = try #require(PDFDocument(data: encryptedData))
        #expect(ownerDoc.unlock(withPassword: "OwnerMaster#2027"))
        #expect(ownerDoc.allowsPrinting)
        #expect(ownerDoc.allowsCopying)
        #expect(ownerDoc.permissionsStatus == .owner)
    }

    @Test func encryptPdfRejectsInvalidEmptyShortAndAlreadyEncryptedInputs() throws {
        let validPdf = ComposePdfEncryptDemoState.makeDemoPdfBytes()

        #expect(throws: PdfEncryptError.emptyPassword) {
            _ = try PdfEncryptEngine.encryptPdf(
                data: validPdf,
                options: PdfEncryptionOptions(userPassword: "")
            )
        }
        #expect(throws: PdfEncryptError.emptyPassword) {
            _ = try PdfEncryptEngine.encryptPdf(
                data: validPdf,
                options: PdfEncryptionOptions(userPassword: "      ")
            )
        }
        #expect(throws: PdfEncryptError.passwordTooShort) {
            _ = try PdfEncryptEngine.encryptPdf(
                data: validPdf,
                options: PdfEncryptionOptions(userPassword: "12345")
            )
        }
        #expect(throws: PdfEncryptError.invalidPdfData) {
            _ = try PdfEncryptEngine.encryptPdf(
                data: Data("not-a-pdf".utf8),
                options: PdfEncryptionOptions(userPassword: "ValidPass99")
            )
        }
        #expect(throws: PdfEncryptError.invalidPdfData) {
            _ = try PdfEncryptEngine.encryptPdf(
                data: Data(),
                options: PdfEncryptionOptions(userPassword: "ValidPass99")
            )
        }

        let encryptedOnce = try PdfEncryptEngine.encryptPdf(
            data: validPdf,
            options: PdfEncryptionOptions(userPassword: "FirstLock#2027")
        )
        #expect(throws: PdfEncryptError.alreadyEncrypted) {
            _ = try PdfEncryptEngine.encryptPdf(
                data: encryptedOnce,
                options: PdfEncryptionOptions(userPassword: "SecondLock#2027")
            )
        }
    }

    @Test func cryptographicGeneratorsProduceUniqueStrongValues() {
        let passphraseA = PdfEncryptEngine.generateStrongPassphrase(wordCount: 4)
        let passphraseB = PdfEncryptEngine.generateStrongPassphrase(wordCount: 4)
        #expect(passphraseA != passphraseB)
        #expect(passphraseA.split(separator: "-").count == 4)
        #expect(PdfEncryptEngine.evaluatePasswordStrength(passphraseA).tier == .strong)

        let tokenA = PdfEncryptEngine.generateRandomToken(length: 16)
        let tokenB = PdfEncryptEngine.generateRandomToken(length: 16)
        #expect(tokenA.count == 16)
        #expect(tokenB.count == 16)
        #expect(tokenA != tokenB)
        #expect(PdfEncryptEngine.evaluatePasswordStrength(tokenA).tier == .strong)

        let customLen = PdfEncryptEngine.generateRandomToken(length: 24)
        #expect(customLen.count == 24)
    }

    @Test func passwordStrengthEvaluationClassifiesWeakFairGoodStrong() {
        let empty = PdfEncryptEngine.evaluatePasswordStrength("")
        let spaces = PdfEncryptEngine.evaluatePasswordStrength("      ")
        let tooShort = PdfEncryptEngine.evaluatePasswordStrength("Ab1!x")
        let repeated = PdfEncryptEngine.evaluatePasswordStrength("aaaaaaaaaa")
        let common = PdfEncryptEngine.evaluatePasswordStrength("password")
        let fair = PdfEncryptEngine.evaluatePasswordStrength("sunshine")
        let good = PdfEncryptEngine.evaluatePasswordStrength("PlumeMail99")
        let strong = PdfEncryptEngine.evaluatePasswordStrength("V9#kP2!mX8$qL4@w")

        #expect(empty.score == 0 && empty.tier == .weak)
        #expect(spaces.score == 0 && spaces.tier == .weak)
        #expect(tooShort.tier == .weak)
        #expect(repeated.tier == .weak)
        #expect(common.tier == .weak)
        #expect(fair.tier == .fair)
        #expect(good.tier == .good)
        #expect(strong.tier == .strong)
        #expect((0...100).contains(strong.score))
    }

    @Test func leakDetectorFindsCaseSensitiveMatchesInSubjectAndBodyWithoutFalsePositives() {
        let active: [(filename: String, password: String)] = [
            ("Tax-2026.pdf", "Cedar#Beacon99"),
            ("Short.pdf", "12345"),
            ("Empty.pdf", ""),
            ("Contract.pdf", "Quartz-River42"),
        ]

        let cleanMatches = PdfEncryptEngine.detectPasswordLeaks(
            subject: "2026 Tax Return Attached",
            body: "Hi Alice, I sent the password separately via Signal (not cedar#beacon99).",
            activePasswords: active
        )
        #expect(cleanMatches.isEmpty)

        let subjectAndBodyMatches = PdfEncryptEngine.detectPasswordLeaks(
            subject: "Signed PDF (pw: Cedar#Beacon99)",
            body: "Use Quartz-River42 to open the second document, and ignore 12345.",
            activePasswords: active
        )
        #expect(subjectAndBodyMatches.count == 2)
        #expect(subjectAndBodyMatches[0] == PdfPasswordLeakMatch(
            attachmentFilename: "Tax-2026.pdf",
            inSubject: true,
            inBody: false
        ))
        #expect(subjectAndBodyMatches[1] == PdfPasswordLeakMatch(
            attachmentFilename: "Contract.pdf",
            inSubject: false,
            inBody: true
        ))
    }

    @MainActor
    @Test func demoStateEncryptsAndReencryptsIdempotently() throws {
        let demo = ComposePdfEncryptDemoState()
        #expect(ComposePdfEncryptDemoState.demoPdfId == UUID(uuidString: "A1000000-0000-0000-0000-000000000007"))

        let att = demo.sampleAttachment(localeCode: "en")
        #expect(att.id == ComposePdfEncryptDemoState.demoPdfId)
        #expect(att.filename == "Tax-Return-2026-Confidential.pdf")

        let shortFailure = demo.encrypt(
            attachment: att,
            options: PdfEncryptionOptions(userPassword: "123")
        )
        #expect(shortFailure == .failure(.passwordTooShort))
        #expect(!demo.encryptedIds.contains(att.id))

        let firstResult = try demo.encrypt(
            attachment: att,
            options: PdfEncryptionOptions(userPassword: "DemoLock#2027", allowPrinting: true, allowCopying: false)
        ).get()
        #expect(firstResult.verifiedEncrypted)
        #expect(demo.encryptedIds.contains(att.id))
        #expect(demo.activePasswords[att.id] == "DemoLock#2027")

        let lockedDoc = try #require(PDFDocument(data: demo.currentPdfBytes))
        #expect(lockedDoc.isEncrypted && lockedDoc.isLocked)

        // Idempotent re-encryption inside same demo session replaces password cleanly.
        let secondResult = try demo.encrypt(
            attachment: att,
            options: PdfEncryptionOptions(userPassword: "UpdatedLock#99", allowPrinting: false, allowCopying: false)
        ).get()
        #expect(secondResult.verifiedEncrypted)
        #expect(demo.activePasswords[att.id] == "UpdatedLock#99")
        let relockedDoc = try #require(PDFDocument(data: demo.currentPdfBytes))
        #expect(relockedDoc.unlock(withPassword: "UpdatedLock#99"))
        #expect(!relockedDoc.allowsPrinting)
        #expect(!relockedDoc.allowsCopying)
    }

    @Test func pdfEncryptL10nHasCompleteEnAndZhHansKeyAndPlaceholderParity() throws {
        let enKeys = Set(PdfEncryptL10n.enTable.keys)
        let zhKeys = Set(PdfEncryptL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(PdfEncryptL10n.allKeys == enKeys)
        #expect(!enKeys.isEmpty)

        let placeholderRegex = try NSRegularExpression(pattern: "%(?:\\.\\d+f|lld|@|d|f|s)")
        for key in enKeys {
            let enVal = PdfEncryptL10n.enTable[key]!
            let zhVal = PdfEncryptL10n.zhHansTable[key]!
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

        #expect(PdfEncryptL10n.string("pdf_encrypt.popover.title", localeCode: "en") == "PDF Encryption & Guard")
        #expect(PdfEncryptL10n.string("pdf_encrypt.popover.title", localeCode: "zh-Hans") == "PDF 加密与权限锁")
        #expect(!PdfEncryptError.alreadyEncrypted.localizedMessage(localeCode: "zh-Hans").isEmpty)
        #expect(PdfPasswordStrength.Tier.strong.localizedLabel(localeCode: "zh-Hans") == "强")
    }
}
