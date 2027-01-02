import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// AI Multilingual Contact Group Architect, Cross-Language Audience Audit,
/// and Bilingual Broadcast Studio wiring for `ContactsGroupsSectionView`.
extension ContactsGroupsSectionView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode
    }

    var currentPortfolioAudit: ContactGroupAiPortfolioAudit {
        _ = groupsRevision
        return ContactGroupsAiEngine.auditPortfolioWithProfiles(
            groups: groupStore.allGroups(),
            contacts: contactStore.allContacts(),
            localeCode: localeCode,
            isDemo: isDemoActive
        )
    }

    var aiHeaderTriggerButton: some View {
        let audit = currentPortfolioAudit
        return HStack(spacing: 6) {
            if audit.externalExposedCount > 0 {
                Text(ContactGroupsAiL10n.format("groups_ai.drawer.kpi.exposed", localeCode: localeCode, Int64(audit.externalExposedCount)))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.accentDangerSoft))
            }

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAiDrawer.toggle()
                }
            } label: {
                Label(
                    ContactGroupsAiL10n.string("groups_ai.trigger.button", localeCode: localeCode),
                    systemImage: "sparkles"
                )
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: showAiDrawer ? .primary : .secondary, compact: true))
            .help(ContactGroupsAiL10n.string("groups_ai.trigger.help", localeCode: localeCode))
        }
    }

    var aiDrawerSection: some View {
        ContactGroupsAiDrawerView(
            audit: currentPortfolioAudit,
            localeCode: localeCode,
            onSwitchToBcc: { groupId in
                switchGroupToBcc(groupId: groupId)
            },
            onOpenBroadcast: { groupId in
                openAiStudio(tab: .broadcast, groupId: groupId)
            },
            onOpenStudio: {
                openAiStudio(tab: .architect, groupId: displayedGroups.first?.id)
            },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            }
        )
    }

    func aiRowBroadcastButton(for group: ContactGroupRecord) -> some View {
        PlumeIconButton(
            systemImage: "sparkles",
            size: 26,
            iconSize: 11.5,
            helpText: ContactGroupsAiL10n.string("groups_ai.row.broadcast_help", localeCode: localeCode)
        ) {
            openAiStudio(tab: .broadcast, groupId: group.id)
        }
    }

    var aiStudioSheetContent: some View {
        _ = groupsRevision
        return ContactGroupsAiStudioSheetView(
            store: store,
            groups: groupStore.allGroups(),
            contacts: contactStore.allContacts(),
            initialTab: aiStudioInitialTab,
            initialGroupId: aiStudioInitialGroupId,
            isDemoActive: isDemoActive,
            onCreateGroup: { blueprint in
                createGroupFromBlueprint(blueprint)
            },
            onSwitchGroupToBcc: { groupId in
                switchGroupToBcc(groupId: groupId)
            },
            onComposeBroadcast: { group, draft in
                composeBroadcastToGroup(group: group, draft: draft)
            },
            onFeedback: onFeedback
        )
    }

    func openAiStudio(tab: ContactGroupAiStudioTab, groupId: UUID?) {
        aiStudioInitialTab = tab
        aiStudioInitialGroupId = groupId ?? groupStore.allGroups().first?.id
        showAiStudioSheet = true
    }

    func switchGroupToBcc(groupId: UUID) {
        guard var target = groupStore.group(id: groupId) else { return }
        guard target.defaultRole != .bcc else { return }
        target.defaultRole = .bcc
        target.updatedAtTs = Int64(Date().timeIntervalSince1970)
        do {
            let saved = try groupStore.save(target)
            groupsRevision += 1
            onFeedback(
                ContactGroupsAiL10n.format("groups_ai.toast.switched_bcc", localeCode: localeCode, saved.handle),
                false
            )
        } catch {
            onFeedback(error.localizedDescription, true)
        }
    }

    func createGroupFromBlueprint(_ blueprint: ContactGroupAiBlueprint) -> ContactGroupRecord? {
        let trimmedName = blueprint.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveName = trimmedName.isEmpty ? "AI Group" : trimmedName
        let rawHandle = blueprint.handle.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveHandle = rawHandle.isEmpty ? ContactGroupRecord.deriveHandle(from: effectiveName) : rawHandle

        do {
            let saved = try groupStore.saveDraft(
                name: effectiveName,
                handle: effectiveHandle,
                color: blueprint.color,
                defaultRole: blueprint.recommendedRole,
                members: blueprint.groundedMembers
            )
            groupsRevision += 1
            onFeedback(
                ContactGroupsAiL10n.format(
                    "groups_ai.toast.group_saved",
                    localeCode: localeCode,
                    saved.handle,
                    Int64(saved.members.count)
                ),
                false
            )
            return saved
        } catch {
            onFeedback(error.localizedDescription, true)
            return nil
        }
    }

    func composeBroadcastToGroup(group: ContactGroupRecord, draft: ContactGroupAiBroadcastDraft) {
        onComposeToGroup(group)
        store.composeState.subject = draft.subjectTarget
        let existingSignature = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
        if existingSignature.isEmpty {
            store.composeState.body = draft.bodyTarget
        } else {
            store.composeState.body = "\(draft.bodyTarget)\n\n\(existingSignature)"
        }
        store.composeState.suggestedTranslateLanguage = TranslationTargetLanguage.from(code: draft.targetLanguage)
        onFeedback(
            ContactGroupsAiL10n.format("groups_ai.toast.broadcast_composed", localeCode: localeCode, group.handle),
            false
        )
    }
}
