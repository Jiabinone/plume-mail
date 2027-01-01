import Foundation

enum ComposeRecipientDisclosure {
    static func initiallyExpanded(value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func isVisible(value: String, isExpanded: Bool) -> Bool {
        isExpanded || initiallyExpanded(value: value)
    }
}
