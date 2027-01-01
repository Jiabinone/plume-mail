import Foundation
import PlumeAppCore
import PlumeTriageKit

extension CommandPaletteView {
    var selectionContext: String? {
        let selectedMessages = store.selectedMessages
        let localeCode = store.effectiveLocaleCode
        let batchLabel = TriageFlowL10n.format(
            "palette.section.selection_batch",
            localeCode: localeCode,
            Int64(selectedMessages.count)
        )
        return CommandPaletteSelectionPresentation.context(
            selectedCount: selectedMessages.count,
            subject: selectedMessages.first?.subject,
            noSubjectLabel: store.l("common.no_subject"),
            batchLabel: batchLabel
        )
    }
}

enum CommandPaletteSelectionPresentation {
    static func context(
        selectedCount: Int,
        subject: String?,
        noSubjectLabel: String,
        batchLabel: String
    ) -> String? {
        guard selectedCount > 0 else { return nil }
        guard selectedCount == 1 else { return batchLabel }

        let trimmedSubject = subject?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmedSubject.isEmpty ? noSubjectLabel : trimmedSubject
    }

    static func displayedSubtitle(
        for item: CommandPaletteView.PaletteItem,
        selectionContext: String?
    ) -> String? {
        guard !item.subtitle.isEmpty else { return nil }
        guard item.group == .selection,
              let selectionContext,
              !selectionContext.isEmpty
        else {
            return item.subtitle
        }
        if item.subtitle == selectionContext { return nil }

        // Macro steps remain useful in the row while their selected-mail context moves to the group header.
        let macroContextSuffix = " · \(selectionContext)"
        if item.id.hasPrefix("sel-macro-"), item.subtitle.hasSuffix(macroContextSuffix) {
            let detail = String(item.subtitle.dropLast(macroContextSuffix.count))
            return detail.isEmpty ? nil : detail
        }
        return item.subtitle
    }
}

enum CommandPaletteShortcutPresentation {
    static func shortcut(
        actionId: KeyboardActionId?,
        bindings: [KeyboardActionId: KeyBindingCombo]
    ) -> String? {
        guard let actionId, let combo = bindings[actionId], !combo.key.isEmpty else { return nil }
        return combo.displayString
    }
}

/// 首屏以完整命令为边界。分组标题必须和第一条结果一起出现。
enum CommandPaletteViewport {
    static let header: CGFloat = 22
    static let groupGap: CGFloat = 8
    static let gap: CGFloat = 2
    static let inset: CGFloat = 6
    static let limit: CGFloat = 352

    static func rowHeight(hasSubtitle: Bool) -> CGFloat {
        hasSubtitle ? 46 : 34
    }

    static func height(for groups: [[Bool]]) -> CGFloat {
        var height: CGFloat = inset * 2
        for group in groups where !group.isEmpty {
            let groupStart = header + (height > inset * 2 ? groupGap + gap : 0)
            for (index, hasSubtitle) in group.enumerated() {
                let next = height + (index == 0 ? groupStart : 0) + gap + rowHeight(hasSubtitle: hasSubtitle)
                guard next <= limit else { return height }
                height = next
            }
        }
        return height
    }
}
