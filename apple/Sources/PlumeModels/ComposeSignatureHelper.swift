import Foundation

/// Pure, deterministic helper for inserting, swapping, and isolating per-account email signatures
/// using the standard RFC 3676 signature separator (`"\n\n-- \n"`).
///
/// Placement contract:
/// - Signatures are placed at the tail of the compose body separated by `"\n\n-- \n"`.
/// - For an empty body, `applyInitialSignature` produces `"\n\n-- \n<sig>"` so the cursor starts
///   cleanly at the top above two blank lines.
/// - For non-empty or quoted reply/forward bodies, the signature is appended at the tail so
///   `splitBodyAndSignature` and `swapSignature` are 100% lossless and round-trip safe
///   (`editableBody + trailingSignatureBlock == body`).
public enum ComposeSignatureHelper {
    public static let delimiter = "\n\n-- \n"
    private static let singleLineDelimiter = "\n-- \n"
    private static let bareDelimiter = "-- \n"

    /// Normalizes line endings to `\n`, trims trailing horizontal whitespace (` `, `\t`) on each
    /// line, and trims leading/trailing blank lines.
    /// Returns `nil` for `nil` or whitespace-only signatures.
    public static func normalize(_ signature: String?) -> String? {
        guard let raw = signature else { return nil }
        let lf = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        var lines = lf.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            var s = String(line)
            while let last = s.last, last == " " || last == "\t" {
                s.removeLast()
            }
            return s
        }
        while let first = lines.first, first.isEmpty {
            lines.removeFirst()
        }
        while let last = lines.last, last.isEmpty {
            lines.removeLast()
        }
        guard !lines.isEmpty else { return nil }
        return lines.joined(separator: "\n")
    }

    /// Inserts `signature` at the tail of `body` if non-empty and not already present.
    public static func applyInitialSignature(body: String, signature: String?) -> String {
        guard let norm = normalize(signature) else {
            return body
        }
        if trailingRange(ofNormalizedSignature: norm, in: body) != nil {
            return body
        }
        if body.isEmpty {
            return delimiter + norm
        }
        let trimmedTail = trimTrailingNewlines(body)
        if trimmedTail.isEmpty {
            return delimiter + norm
        }
        return trimmedTail + delimiter + norm
    }

    /// Cleanly swaps `oldSignature` for `newSignature` when switching the From account.
    ///
    /// - When `oldSignature` is `nil` (previous account had no signature) and `newSignature` is non-empty,
    ///   inserts `newSignature` unless already present.
    /// - When `oldSignature` is found at the tail (or as a delimited block), replaces it with `newSignature`
    ///   (or removes it cleanly when `newSignature` is `nil`).
    /// - When `oldSignature` was non-empty but is no longer present in `body` (e.g. the user manually
    ///   deleted or rewrote their signature), returns `body` unchanged to avoid corrupting user text or
    ///   duplicating `-- `.
    public static func swapSignature(
        in body: String,
        from oldSignature: String?,
        to newSignature: String?
    ) -> String {
        let oldNorm = normalize(oldSignature)
        let newNorm = normalize(newSignature)

        if oldNorm == newNorm {
            return body
        }

        guard let oldNorm else {
            guard let newNorm else { return body }
            return applyInitialSignature(body: body, signature: newNorm)
        }

        if let matchStart = trailingRange(ofNormalizedSignature: oldNorm, in: body) {
            let prefix = String(body[..<matchStart])
            guard let newNorm else {
                return prefix
            }
            if prefix.isEmpty {
                return delimiter + newNorm
            }
            return trimTrailingNewlines(prefix) + delimiter + newNorm
        }

        // Handle rare case where an exact signature block sits mid-body (e.g. user typed below it).
        let exactBlock = delimiter + oldNorm
        if let range = body.range(of: exactBlock, options: .backwards) {
            let afterIsBoundary = range.upperBound == body.endIndex
                || body[range.upperBound] == "\n"
            if afterIsBoundary {
                var updated = body
                if let newNorm {
                    updated.replaceSubrange(range, with: delimiter + newNorm)
                } else {
                    updated.removeSubrange(range)
                }
                return updated
            }
        }

        // Old signature was manually deleted or edited by the user; leave body untouched.
        return body
    }

    /// Splits a compose body into `(editableBody, trailingSignatureBlock)` so AI Polish can
    /// rewrite `editableBody` alone while preserving the trailing signature intact.
    ///
    /// Guarantees `editableBody + trailingSignatureBlock == body`.
    public static func splitBodyAndSignature(
        _ body: String,
        signature: String?
    ) -> (editableBody: String, trailingSignatureBlock: String) {
        if let norm = normalize(signature),
           let start = trailingRange(ofNormalizedSignature: norm, in: body) {
            return (String(body[..<start]), String(body[start...]))
        }

        // Fall back to a standard RFC 3676 trailing `\n\n-- \n` separator if present.
        if let range = body.range(of: delimiter, options: .backwards) {
            return (String(body[..<range.lowerBound]), String(body[range.lowerBound...]))
        }
        if body.hasPrefix(bareDelimiter) {
            return ("", body)
        }

        return (body, "")
    }

    /// Re-attaches a previously split `trailingSignatureBlock` onto an edited or AI-polished body
    /// without duplicating blank lines or delimiters.
    public static func rejoin(editableBody: String, trailingSignatureBlock: String) -> String {
        guard !trailingSignatureBlock.isEmpty else {
            return editableBody
        }
        if editableBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return trailingSignatureBlock
        }
        let cleanedBody = trimTrailingNewlines(editableBody)
        let normalizedBlock: String
        if trailingSignatureBlock.hasPrefix("\n\n") {
            normalizedBlock = trailingSignatureBlock
        } else if trailingSignatureBlock.hasPrefix("\n") {
            normalizedBlock = "\n" + trailingSignatureBlock
        } else {
            normalizedBlock = "\n\n" + trailingSignatureBlock
        }
        return cleanedBody + normalizedBlock
    }

    /// Applies an AI-polished body onto `currentBody`, preserving only the live trailing
    /// signature currently present in `currentBody` for `activeSignature`.
    /// Never resurrects a previously removed signature after switching accounts or manual deletion.
    public static func applyPolishedBody(
        _ polishedBody: String,
        toCurrentBody currentBody: String,
        activeSignature: String?
    ) -> String {
        let liveTrailing = splitBodyAndSignature(
            currentBody,
            signature: activeSignature
        ).trailingSignatureBlock
        return rejoin(
            editableBody: polishedBody,
            trailingSignatureBlock: liveTrailing
        )
    }

    // MARK: - Private Helpers

    /// Finds the start index of a trailing signature block matching `norm`, tolerating trailing
    /// whitespace/newlines and either `"\n\n-- \n"`, `"\n-- \n"`, or leading `"-- \n"`.
    private static func trailingRange(
        ofNormalizedSignature norm: String,
        in body: String
    ) -> String.Index? {
        var effectiveEnd = body.endIndex
        while effectiveEnd > body.startIndex {
            let prev = body.index(before: effectiveEnd)
            let ch = body[prev]
            if ch == "\n" || ch == "\r" || ch == " " || ch == "\t" {
                effectiveEnd = prev
            } else {
                break
            }
        }
        let trimmedSlice = body[..<effectiveEnd]

        for candidateDelimiter in [delimiter, singleLineDelimiter] {
            let target = candidateDelimiter + norm
            if trimmedSlice.hasSuffix(target) {
                return trimmedSlice.index(trimmedSlice.endIndex, offsetBy: -target.count)
            }
        }
        let bareTarget = bareDelimiter + norm
        if trimmedSlice == bareTarget {
            return body.startIndex
        }
        return nil
    }

    private static func trimTrailingNewlines(_ text: String) -> String {
        var end = text.endIndex
        while end > text.startIndex {
            let prev = text.index(before: end)
            if text[prev] == "\n" || text[prev] == "\r" {
                end = prev
            } else {
                break
            }
        }
        return String(text[..<end])
    }
}
