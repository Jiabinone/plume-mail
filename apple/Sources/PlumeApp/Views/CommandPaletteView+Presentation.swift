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
