import Foundation
import PlumeModels
import PDFKit
import Security

/// Pure Apple `PDFKit` + `Security` (`SecRandomCopyBytes`) engine for PDF password encryption,
/// permission locking, cryptographic password generation, strength scoring, and leak detection.
public enum PdfEncryptEngine: Sendable {
    private static let passphraseWords: [String] = [
        "amber", "anchor", "arctic", "atlas", "bamboo", "beacon", "birch", "breeze",
        "canyon", "cedar", "cipher", "cobalt", "comet", "copper", "coral", "cosmos",
        "crimson", "crystal", "cypress", "delta", "dune", "echo", "ember", "emerald",
        "falcon", "fjord", "flint", "forest", "frost", "galaxy", "glacier", "granite",
        "harbor", "hazel", "horizon", "indigo", "ivory", "jasper", "juniper", "kestrel",
        "lagoon", "lantern", "laurel", "lichen", "linen", "lotus", "lunar", "maple",
        "marble", "meadow", "mercury", "monarch", "mosaic", "nebula", "nectar", "nimbus",
        "nordic", "obsidian", "ochre", "olive", "onyx", "opal", "orbit", "oriole",
        "osprey", "otter", "pebble", "pelican", "pepper", "petal", "phoenix", "pioneer",
        "planet", "plume", "polar", "poplar", "prairie", "prism", "quartz", "quiver",
        "raven", "redwood", "reef", "ripple", "river", "robin", "saffron", "sage",
        "sapphire", "scarlet", "sequoia", "shadow", "sierra", "signal", "silver", "slate",
        "solstice", "spruce", "starling", "summit", "sundial", "sycamore", "timber", "topaz",
        "torrent", "trillium", "tundra", "umbra", "valley", "velvet", "vernal", "violet",
        "voyager", "walnut", "willow", "winter", "zephyr", "zinc",
    ]

    private static let tokenLower = Array("abcdefghjkmnpqrstuvwxyz")
    private static let tokenUpper = Array("ABCDEFGHJKMNPQRSTUVWXYZ")
    private static let tokenDigits = Array("23456789")
    private static let tokenSymbols = Array("!@#$%^&*-_+=")
    private static let tokenAlphabet = tokenLower + tokenUpper + tokenDigits + tokenSymbols

    private static let weakPasswords: Set<String> = [
        "password", "123456", "12345678", "123456789", "qwerty", "abc123",
        "letmein", "admin", "welcome", "pass123", "iloveyou", "000000", "111111",
    ]

    // MARK: - Attachment Detection

    public static func isPdfAttachment(_ attachment: ComposeAttachment) -> Bool {
        let lowerType = attachment.contentType
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if lowerType == "application/pdf" || lowerType.hasPrefix("application/pdf;") {
            return true
        }
        let lowerName = attachment.filename
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return lowerName.hasSuffix(".pdf")
    }

    // MARK: - Cryptographic Password Generation

    /// Generates an easy-to-communicate hyphenated passphrase backed by `SecRandomCopyBytes`.
    public static func generateStrongPassphrase(wordCount: Int = 4) -> String {
        let clampedCount = min(10, max(2, wordCount))
        var words: [String] = []
        words.reserveCapacity(clampedCount)
        for _ in 0..<clampedCount {
            let idx = secureRandomIndex(upperBound: passphraseWords.count)
            words.append(passphraseWords[idx])
        }
        let suffixNumber = 10 + secureRandomIndex(upperBound: 90)
        if let last = words.popLast() {
            words.append("\(last)\(suffixNumber)")
        }
        return words.joined(separator: "-")
    }

    /// Generates a random ASCII token backed strictly by `SecRandomCopyBytes`.
    public static func generateRandomToken(length: Int = 16) -> String {
        let targetLength = min(64, max(6, length))
        var chars: [Character] = []
        chars.reserveCapacity(targetLength)

        // Ensure class diversity before filling remaining positions.
        chars.append(tokenUpper[secureRandomIndex(upperBound: tokenUpper.count)])
        chars.append(tokenLower[secureRandomIndex(upperBound: tokenLower.count)])
        chars.append(tokenDigits[secureRandomIndex(upperBound: tokenDigits.count)])
        chars.append(tokenSymbols[secureRandomIndex(upperBound: tokenSymbols.count)])

        while chars.count < targetLength {
            chars.append(tokenAlphabet[secureRandomIndex(upperBound: tokenAlphabet.count)])
        }

        // Fisher-Yates shuffle using SecRandomCopyBytes.
        for i in stride(from: chars.count - 1, through: 1, by: -1) {
            let j = secureRandomIndex(upperBound: i + 1)
            if i != j {
                chars.swapAt(i, j)
            }
        }
        return String(chars)
    }

    // MARK: - Password Strength Evaluation

    public static func evaluatePasswordStrength(_ password: String) -> PdfPasswordStrength {
        let trimmed = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !password.isEmpty, !trimmed.isEmpty else {
            return PdfPasswordStrength(tier: .weak, score: 0)
        }

        let length = password.count
        let lowered = password.lowercased()
        let uniqueCount = Set(password).count

        if weakPasswords.contains(lowered) || uniqueCount <= 2 {
            return PdfPasswordStrength(tier: .weak, score: min(20, length * 2))
        }

        var score = 0

        // Length contribution (max 45)
        switch length {
        case 0..<6:
            score += length * 3
        case 6...7:
            score += 18
        case 8...11:
            score += 28
        case 12...15:
            score += 36
        case 16...19:
            score += 42
        default:
            score += 45
        }

        // Character-class diversity (max 35)
        var hasLower = false
        var hasUpper = false
        var hasDigit = false
        var hasSymbol = false
        for scalar in password.unicodeScalars {
            if CharacterSet.lowercaseLetters.contains(scalar) {
                hasLower = true
            } else if CharacterSet.uppercaseLetters.contains(scalar) {
                hasUpper = true
            } else if CharacterSet.decimalDigits.contains(scalar) {
                hasDigit = true
            } else {
                hasSymbol = true
            }
        }

        var classCount = 0
        if hasLower { score += 8; classCount += 1 }
        if hasUpper { score += 9; classCount += 1 }
        if hasDigit { score += 9; classCount += 1 }
        if hasSymbol { score += 9; classCount += 1 }

        // Multi-word passphrase bonus
        let wordParts = password.split(whereSeparator: { $0 == "-" || $0 == " " || $0 == "_" })
            .filter { $0.count >= 3 }
        if wordParts.count >= 3 && length >= 14 {
            score += 12
        }

        // Uniqueness / entropy contribution (max 20)
        let uniqueRatio = Double(uniqueCount) / Double(max(1, length))
        if uniqueCount >= 10 && uniqueRatio >= 0.65 {
            score += 20
        } else if uniqueCount >= 7 && uniqueRatio >= 0.50 {
            score += 14
        } else if uniqueCount >= 5 {
            score += 8
        }

        // Repeated-character run penalty
        let maxRun = longestRepeatedRun(in: password)
        if maxRun >= 4 {
            score -= 22
        } else if maxRun == 3 && length < 12 {
            score -= 10
        }

        // Sequential character penalty (e.g. 1234, abcd)
        if containsSequentialRun(in: lowered, minRun: 4) {
            score -= 18
        }

        // Enforce strict floor/ceiling rules
        if length < PdfEncryptionOptions.minimumPasswordLength {
            score = min(score, 24)
        } else if classCount == 1 && wordParts.count < 3 && length < 12 {
            score = min(score, 45)
        }

        let clamped = min(100, max(0, score))
        let tier: PdfPasswordStrength.Tier
        switch clamped {
        case 0..<30:
            tier = .weak
        case 30..<55:
            tier = .fair
        case 55..<80:
            tier = .good
        default:
            tier = .strong
        }
        return PdfPasswordStrength(tier: tier, score: clamped)
    }

    // MARK: - PDF Encryption & Secondary Verification

    /// Encrypts PDF data with `PDFKit`, enforces print/copy permission flags with an isolated
    /// random owner password when unspecified, and re-opens the result to verify the lock holds.
    public static func encryptPdf(data: Data, options: PdfEncryptionOptions) throws -> Data {
        let userPassword = options.userPassword
        if userPassword.isEmpty || userPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw PdfEncryptError.emptyPassword
        }
        if userPassword.count < PdfEncryptionOptions.minimumPasswordLength {
            throw PdfEncryptError.passwordTooShort
        }

        guard !data.isEmpty, let document = PDFDocument(data: data) else {
            throw PdfEncryptError.invalidPdfData
        }
        if document.isEncrypted {
            throw PdfEncryptError.alreadyEncrypted
        }
        guard document.pageCount > 0 else {
            throw PdfEncryptError.invalidPdfData
        }

        var resolvedOwnerPassword = options.ownerPassword
        if resolvedOwnerPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            repeat {
                resolvedOwnerPassword = generateRandomToken(length: 24)
            } while resolvedOwnerPassword == userPassword
        }

        var permissionMask: UInt = 0
        if options.allowPrinting {
            permissionMask |= PDFAccessPermissions.allowsHighQualityPrinting.rawValue
            permissionMask |= PDFAccessPermissions.allowsLowQualityPrinting.rawValue
        }
        if options.allowCopying {
            permissionMask |= PDFAccessPermissions.allowsContentCopying.rawValue
        }

        let writeOptions: [PDFDocumentWriteOption: Any] = [
            .userPasswordOption: userPassword,
            .ownerPasswordOption: resolvedOwnerPassword,
            .accessPermissionsOption: NSNumber(value: permissionMask),
        ]

        guard let encryptedData = document.dataRepresentation(options: writeOptions),
              !encryptedData.isEmpty else {
            throw PdfEncryptError.writeFailed
        }

        // Secondary verification: re-open bytes and assert encrypted + locked + empty password rejected.
        guard let verifyDoc = PDFDocument(data: encryptedData),
              verifyDoc.isEncrypted,
              verifyDoc.isLocked,
              !verifyDoc.unlock(withPassword: "") else {
            throw PdfEncryptError.verificationFailed
        }

        // Confirm the intended user password unlocks and enforces requested permissions.
        guard let userVerifyDoc = PDFDocument(data: encryptedData),
              userVerifyDoc.unlock(withPassword: userPassword),
              !userVerifyDoc.isLocked,
              userVerifyDoc.allowsPrinting == options.allowPrinting,
              userVerifyDoc.allowsCopying == options.allowCopying else {
            throw PdfEncryptError.verificationFailed
        }

        return encryptedData
    }

    // MARK: - Password Leak Detection

    /// Checks whether any active PDF password (>= 6 characters, case-sensitive) appears in the
    /// compose subject or body. Never logs or returns plaintext passwords.
    public static func detectPasswordLeaks(
        subject: String,
        body: String,
        activePasswords: [(filename: String, password: String)]
    ) -> [PdfPasswordLeakMatch] {
        var matches: [PdfPasswordLeakMatch] = []
        for entry in activePasswords {
            guard !entry.password.isEmpty,
                  entry.password.count >= PdfEncryptionOptions.minimumPasswordLength else {
                continue
            }
            let inSubject = subject.range(of: entry.password, options: [.literal]) != nil
            let inBody = body.range(of: entry.password, options: [.literal]) != nil
            if inSubject || inBody {
                matches.append(
                    PdfPasswordLeakMatch(
                        attachmentFilename: entry.filename,
                        inSubject: inSubject,
                        inBody: inBody
                    )
                )
            }
        }
        return matches
    }

    // MARK: - Private Helpers

    private static func secureRandomIndex(upperBound: Int) -> Int {
        precondition(upperBound > 0)
        let bound = UInt32(upperBound)
        let limit = UInt32.max - (UInt32.max % bound)
        var value: UInt32 = 0
        repeat {
            let status = withUnsafeMutableBytes(of: &value) { buffer in
                SecRandomCopyBytes(kSecRandomDefault, MemoryLayout<UInt32>.size, buffer.baseAddress!)
            }
            precondition(status == errSecSuccess, "SecRandomCopyBytes failed with status \(status)")
        } while value >= limit
        return Int(value % bound)
    }

    private static func longestRepeatedRun(in text: String) -> Int {
        var best = 0
        var current = 0
        var prev: Character?
        for ch in text {
            if ch == prev {
                current += 1
            } else {
                prev = ch
                current = 1
            }
            if current > best {
                best = current
            }
        }
        return best
    }

    private static func containsSequentialRun(in lowercased: String, minRun: Int) -> Bool {
        let scalars = Array(lowercased.unicodeScalars)
        guard scalars.count >= minRun else { return false }
        var ascending = 1
        var descending = 1
        for i in 1..<scalars.count {
            let diff = Int64(scalars[i].value) - Int64(scalars[i - 1].value)
            ascending = (diff == 1) ? (ascending + 1) : 1
            descending = (diff == -1) ? (descending + 1) : 1
            if ascending >= minRun || descending >= minRun {
                return true
            }
        }
        return false
    }
}
