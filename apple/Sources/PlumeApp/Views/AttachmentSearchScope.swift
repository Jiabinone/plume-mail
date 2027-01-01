import Foundation
import PlumeAttachmentsKit
import PlumeModels

struct AttachmentSearchScope {
    let includeIndexedContent: Bool
    let localeCode: String

    var prompt: String {
        AttachmentContentIndexL10n.string(
            includeIndexedContent ? "attachment_index.search.content_prompt" : "attachment_index.search.details_prompt",
            localeCode: localeCode
        )
    }

    var help: String {
        if includeIndexedContent {
            return AttachmentContentIndexL10n.string("attachment_index.search.content_help", localeCode: localeCode)
        }
        return L10n.string("attachments.search.help", localeCode: localeCode)
    }

    struct AccountLabel {
        let compact: String
        let full: String

        init(account: AccountInfo, accounts: [AccountInfo]) {
            let name = account.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let email = account.email.address
            if name.isEmpty || name.caseInsensitiveCompare(email) == .orderedSame {
                compact = email
                full = email
                return
            }

            let sharesName = accounts.contains {
                $0.id != account.id
                    && $0.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                        .caseInsensitiveCompare(name) == .orderedSame
            }
            compact = sharesName ? email : name
            full = "\(name) · \(email)"
        }
    }
}
