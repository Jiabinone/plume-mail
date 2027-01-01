import Foundation
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

extension CommandPaletteView {
    /// Loads cached contacts once on palette appear without doing disk I/O during typing.
    func loadSmartActionContacts() {
        let contactStore = ContactAutocompleteStore(
            storageURL: ContactAutocompleteStore.defaultStorageURL(isDemoMode: isPaletteDemoMode)
        )
        _ = contactStore.seedDemoContactsIfEmpty(isDemoMode: isPaletteDemoMode)

        var byEmail: [String: ContactCandidate] = [:]
        for entry in contactStore.allContacts() {
            let norm = entry.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !norm.isEmpty else { continue }
            byEmail[norm] = ContactCandidate(suggestion: entry)
        }

        for msg in store.messages {
            let participants = [msg.from] + msg.to
            for addr in participants {
                let norm = addr.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard AccountOnboardingHelper.isValidEmail(norm), byEmail[norm] == nil else { continue }
                let cleanName = (addr.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                byEmail[norm] = ContactCandidate(
                    email: norm,
                    displayName: cleanName,
                    interactionCount: 1,
                    lastUsedTs: msg.dateTs,
                    isPinned: msg.isVip
                )
            }
        }

        smartActionContacts = Array(byEmail.values)
    }

    func buildSmartActionItems(query: String, localeCode: String) -> [PaletteItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let selectedTargets = store.selectedMessages
        let canSnoozeOrFollowUp = selectedTargets.count == 1 && !selectedTargets[0].isDraft
        let selectedAccountId = selectedTargets.first?.accountId

        let context = CommandPaletteSmartActionTarget(
            hasSelection: !selectedTargets.isEmpty,
            selectionCount: selectedTargets.count,
            canSnoozeOrFollowUp: canSnoozeOrFollowUp,
            labels: store.labels,
            folders: store.folders,
            contacts: smartActionContacts,
            selectedAccountId: selectedAccountId,
            snoozePrefs: SmartSnoozeController.shared.schedulePrefs
        )

        let suggestions = CommandPaletteSmartActionEngine.parse(
            query: trimmed,
            context: context,
            now: Date(),
            localeCode: localeCode
        )

        return suggestions.map { suggestion in
            PaletteItem(
                id: suggestion.id,
                group: .smartAction,
                title: suggestion.title,
                subtitle: suggestion.subtitle,
                searchKeywords: trimmed,
                icon: suggestion.icon,
                iconTintColorName: suggestion.iconTintColorName,
                trailingMeta: suggestion.trailingMeta,
                shortcut: nil
            ) {
                executeSmartAction(suggestion.kind, selectedTargets: selectedTargets)
            }
        }
    }

    private func executeSmartAction(
        _ kind: CommandPaletteSmartActionKind,
        selectedTargets: [MessageSummary]
    ) {
        switch kind {
        case .snooze(let date, _):
            guard let target = selectedTargets.first else { return }
            Task { await store.snoozeMessage(target, until: date) }

        case .followUp(let date, _):
            guard let target = selectedTargets.first else { return }
            Task { await store.setFollowUp(target, until: date) }

        case .toggleLabel(let labelId, _, _):
            guard !selectedTargets.isEmpty else { return }
            if selectedTargets.count == 1, let only = selectedTargets.first {
                Task { await store.toggleMessageLabel(messageId: only.id, labelId: labelId) }
            } else {
                let allHaveLabel = selectedTargets.allSatisfy { msg in
                    msg.labels.contains { $0.id == labelId }
                }
                let ids = selectedTargets.map(\.id)
                Task {
                    await store.batchSetMessageLabels(
                        messageIds: ids,
                        addLabelIds: allHaveLabel ? [] : [labelId],
                        removeLabelIds: allHaveLabel ? [labelId] : []
                    )
                }
            }

        case .moveToFolder(let accountId, let folderPath, _):
            guard !selectedTargets.isEmpty else { return }
            let accountScoped = selectedTargets.filter { $0.accountId == accountId }
            let targets = accountScoped.isEmpty ? selectedTargets : accountScoped
            Task { await store.moveMessages(targets, toFolder: folderPath) }

        case .composeTo(let address, let displayName):
            store.prepareNewCompose()
            store.composeState.to = ContactCandidate(
                email: address,
                displayName: displayName ?? ""
            ).formattedRecipient
            openWindow(id: "compose")
        }
    }
}
