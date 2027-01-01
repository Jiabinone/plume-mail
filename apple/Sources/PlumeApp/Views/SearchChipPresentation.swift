import Foundation
import PlumeModels

struct SearchChipPresentation {
    let fullLabel: String
    let editLabel: String
    let removeLabel: String
    let editorValue: String

    init(chip: SearchFilterChip, localeCode: String, accountDisplayName: String? = nil) {
        if chip.kind == .account {
            let displayName = accountDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedName = displayName.flatMap { $0.isEmpty ? nil : $0 }
            let accountLabel = resolvedName ?? L10n.string("search.chip.account.unknown", localeCode: localeCode)
            editorValue = resolvedName ?? ""
            fullLabel = chip.localizedLabel(localeCode: localeCode, accountDisplayName: accountLabel)
        } else {
            editorValue = chip.value
            fullLabel = chip.localizedLabel(localeCode: localeCode)
        }

        editLabel = L10n.format("search.chip.edit.description", localeCode: localeCode, fullLabel)
        removeLabel = L10n.format("search.chip.remove.description", localeCode: localeCode, fullLabel)
    }
}
