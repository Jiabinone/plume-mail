import Foundation
import PlumeModels

// MARK: - Inline Quick Reply Plan & Helpers

/// Fully resolved payload for sending an inline quick reply or handing it off to Compose.
public struct QuickReplyPlan: Sendable, Equatable {
    public var to: [EmailAddress]
    public var cc: [EmailAddress]
    public var subject: String
    public var inReplyTo: String?
    public var references: [String]
    public var body: String

    public init(
        to: [EmailAddress],
        cc: [EmailAddress] = [],
        subject: String,
        inReplyTo: String? = nil,
        references: [String] = [],
        body: String = ""
    ) {
        self.to = to
        self.cc = cc
        self.subject = subject
        self.inReplyTo = inReplyTo
        self.references = references
        self.body = body
    }
}

/// Pure value-level helpers for the inline quick reply composer.
public enum QuickReplyHelper {
    /// Strips repeated leading `Re:` / `RE:` / `回复:` / `回复：` prefixes and prepends a single `"Re: "`.
    public static func normalizedReplySubject(_ raw: String) -> String {
        var current = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = ["re:", "re：", "回复:", "回复："]
        var stripped = true
        while stripped {
            stripped = false
            let lower = current.lowercased()
            for prefix in prefixes {
                if lower.hasPrefix(prefix) {
                    current = String(current.dropFirst(prefix.count))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    stripped = true
                    break
                }
            }
        }
        guard !current.isEmpty else { return "Re: " }
        return "Re: \(current)"
    }

    /// Computes reply recipients for a message.
    ///
    /// - Always puts `detail.summary.from` in `to`, unless `from` matches `selfEmail`
    ///   (case-insensitively) and `detail.summary.to` contains at least one other recipient,
    ///   in which case `to` uses `detail.summary.to` excluding `selfEmail`.
    /// - When `replyAll` is `true`, appends remaining `detail.summary.to` and `detail.cc`
    ///   entries into `cc`, deduplicated case-insensitively against `to`, `cc`, and `selfEmail`.
    public static func buildRecipients(
        detail: MessageDetail,
        selfEmail: String?,
        replyAll: Bool
    ) -> (to: [EmailAddress], cc: [EmailAddress]) {
        let selfKey = normalizedAddressKey(selfEmail)
        let fromKey = normalizedAddressKey(detail.summary.from.address)

        var seen: Set<String> = []
        var toList: [EmailAddress] = []

        let isSelfSender = selfKey != nil && fromKey == selfKey
        if isSelfSender {
            let otherToRecipients = detail.summary.to.filter { recipient in
                guard let key = normalizedAddressKey(recipient.address) else { return false }
                return key != selfKey
            }
            if !otherToRecipients.isEmpty {
                for recipient in otherToRecipients {
                    guard let key = normalizedAddressKey(recipient.address),
                          seen.insert(key).inserted else { continue }
                    toList.append(recipient)
                }
            } else if let key = fromKey, seen.insert(key).inserted {
                toList.append(detail.summary.from)
            }
        } else if let key = fromKey, seen.insert(key).inserted {
            toList.append(detail.summary.from)
        }

        guard replyAll else {
            return (to: toList, cc: [])
        }

        var ccList: [EmailAddress] = []
        for recipient in detail.summary.to + detail.cc {
            guard let key = normalizedAddressKey(recipient.address) else { continue }
            if let selfKey, key == selfKey { continue }
            if seen.insert(key).inserted {
                ccList.append(recipient)
            }
        }

        return (to: toList, cc: ccList)
    }

    /// Builds `In-Reply-To` and deduplicated, order-preserving `References` header chains.
    public static func buildReferences(detail: MessageDetail) -> (inReplyTo: String?, references: [String]) {
        let trimmedMessageId = detail.summary.messageIdHeader?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let inReplyTo = (trimmedMessageId?.isEmpty == false) ? trimmedMessageId : nil

        var seen: Set<String> = []
        var refs: [String] = []
        for ref in detail.references {
            let trimmed = ref.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            refs.append(trimmed)
        }
        if let inReplyTo, seen.insert(inReplyTo).inserted {
            refs.append(inReplyTo)
        }
        return (inReplyTo: inReplyTo, references: refs)
    }

    /// Builds a complete `QuickReplyPlan` for sending or expanding into Compose.
    public static func buildPlan(
        detail: MessageDetail,
        selfEmail: String?,
        replyAll: Bool,
        body: String
    ) -> QuickReplyPlan {
        let recipients = buildRecipients(detail: detail, selfEmail: selfEmail, replyAll: replyAll)
        let subject = normalizedReplySubject(detail.summary.subject)
        let refs = buildReferences(detail: detail)
        return QuickReplyPlan(
            to: recipients.to,
            cc: recipients.cc,
            subject: subject,
            inReplyTo: refs.inReplyTo,
            references: refs.references,
            body: body
        )
    }

    /// Returns `true` when the trimmed body is non-empty and at least one valid recipient exists.
    public static func canSend(body: String, to: [EmailAddress]) -> Bool {
        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        return to.contains { isValidEmailAddress($0.address) }
    }

    /// Expands a trailing `/shortcut` token (or whole-text `/shortcut`) using `ReplyTemplateRenderer`.
    /// Returns `nil` when no template shortcut matches.
    public static func expandSlashShortcut(
        in draft: String,
        templates: [ReplyTemplate],
        senderName: String,
        subject: String,
        myName: String,
        date: Date = Date()
    ) -> String? {
        let context = ReplyTemplateRenderer.Context(
            senderName: senderName,
            subject: subject,
            myName: myName,
            date: date
        )
        return ReplyTemplateRenderer.expandTrailingSlash(
            in: draft,
            templates: templates,
            context: context
        )?.expanded
    }

    // MARK: - Private Helpers

    private static func normalizedAddressKey(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func isValidEmailAddress(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains(where: { $0.isWhitespace }) else {
            return false
        }
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[0].isEmpty && !parts[1].isEmpty
    }
}
