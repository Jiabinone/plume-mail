import Foundation
import PlumeModels

struct SearchChipPresentation {
    let visibleLabel: String
    let fullLabel: String
    let editLabel: String
    let removeLabel: String
    let editorValue: String

    init(chip: SearchFilterChip, localeCode: String, accountDisplayName: String? = nil) {
        let displayName = accountDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = displayName.flatMap { $0.isEmpty ? nil : $0 }
        let accountLabel = resolvedName ?? L10n.string("search.chip.account.unknown", localeCode: localeCode)

        switch chip.kind {
        case .account:
            editorValue = resolvedName ?? ""
            fullLabel = chip.localizedLabel(localeCode: localeCode, accountDisplayName: accountLabel)
            visibleLabel = chip.localizedLabel(
                localeCode: localeCode,
                accountDisplayName: Self.abbreviated(accountLabel, preserveDomain: true)
            )
        case .from, .to, .label:
            editorValue = chip.value
            fullLabel = chip.localizedLabel(localeCode: localeCode)
            var visibleChip = chip
            visibleChip.value = Self.abbreviated(chip.value, preserveDomain: chip.kind != .label)
            visibleLabel = visibleChip.localizedLabel(localeCode: localeCode)
        default:
            editorValue = chip.value
            fullLabel = chip.localizedLabel(localeCode: localeCode)
            visibleLabel = fullLabel
        }

        editLabel = L10n.format("search.chip.edit.description", localeCode: localeCode, fullLabel)
        removeLabel = L10n.format("search.chip.remove.description", localeCode: localeCode, fullLabel)
    }

    private static func abbreviated(_ value: String, preserveDomain: Bool) -> String {
        let limit = 32
        guard value.count > limit else { return value }

        // 优先完整保留邮箱域名，同时为地址开头留出辨认空间。
        if preserveDomain, let at = value.lastIndex(of: "@"), at != value.startIndex {
            let domain = value[at...]
            let prefixLength = limit - domain.count - 1
            if domain.count > 1, prefixLength >= 5 {
                return "\(value.prefix(prefixLength))…\(domain)"
            }
        }

        return "\(value.prefix(limit / 2))…\(value.suffix((limit - 1) / 2))"
    }
}
