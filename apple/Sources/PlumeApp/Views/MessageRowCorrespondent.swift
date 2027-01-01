import PlumeModels
import PlumeAppCore

enum MessageRowCorrespondent {
    struct Presentation: Equatable {
        let primaryLabel: String
        let overflowLabel: String?
        let accessibilityLabel: String
        let isRecipient: Bool
    }

    static func isOutgoingView(selection: SidebarSelection, folders: [FolderInfo]) -> Bool {
        switch selection {
        case .smart(.sent), .smart(.drafts):
            return true
        case .folder(let accountId, let path, _):
            return folders.first(where: { $0.accountId == accountId && $0.path == path })
                .map { $0.specialUse == .sent || $0.specialUse == .drafts } ?? false
        case .smart, .label:
            return false
        }
    }

    static func presentation(
        for message: MessageSummary,
        isOutgoingView: Bool,
        localeCode: String
    ) -> Presentation {
        guard isOutgoingView else {
            return Presentation(
                primaryLabel: message.from.displayLabel,
                overflowLabel: nil,
                accessibilityLabel: message.from.displayLabel,
                isRecipient: false
            )
        }

        guard !message.to.isEmpty else {
            // 仅有密送等情况可能没有可见收件人，不要把自己的名字当成收件人。
            let label = L10n.string(
                message.isDraft ? "message_row.recipients.none" : "message_row.recipients.unavailable",
                localeCode: localeCode
            )
            return Presentation(primaryLabel: label, overflowLabel: nil, accessibilityLabel: label, isRecipient: true)
        }

        let first = message.to[0]
        let overflowLabel = message.to.count > 1
            ? L10n.format("detail.recipients.more", localeCode: localeCode, Int64(message.to.count - 1))
            : nil

        let fullRecipients = message.to.map { recipient in
            if let name = recipient.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                return "\(name) <\(recipient.address)>"
            }
            return recipient.address
        }.joined(separator: ", ")
        let accessibilityLabel = L10n.format(
            "message_row.recipients.accessibility",
            localeCode: localeCode,
            fullRecipients
        )
        return Presentation(
            primaryLabel: first.displayLabel,
            overflowLabel: overflowLabel,
            accessibilityLabel: accessibilityLabel,
            isRecipient: true
        )
    }
}
