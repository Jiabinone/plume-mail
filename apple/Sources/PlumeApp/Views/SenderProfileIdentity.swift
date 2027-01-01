import Foundation
import PlumeModels

struct SenderProfileIdentity {
    let accessibilityLabel: String
    let actionHint: String
    let fullIdentity: String
    let hoverHelp: String

    init(sender: EmailAddress, localeCode: String) {
        let name = sender.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let address = sender.address.trimmingCharacters(in: .whitespacesAndNewlines)
        let actionHint = L10n.string("dossier.button_help", localeCode: localeCode)
        self.actionHint = actionHint

        if address.isEmpty {
            accessibilityLabel = name.isEmpty ? actionHint : name
            fullIdentity = name
        } else if name.isEmpty || name.caseInsensitiveCompare(address) == .orderedSame {
            accessibilityLabel = address
            fullIdentity = address
        } else {
            accessibilityLabel = "\(name), \(address)"
            fullIdentity = "\(name) <\(address)>"
        }

        hoverHelp = fullIdentity.isEmpty ? actionHint : "\(actionHint)\n\(fullIdentity)"
    }
}
