#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI
import UniformTypeIdentifiers

extension WorkspaceSpaceStudioSheetView {
    var policyStore: WorkspaceSpaceLanguagePolicyStore { .shared }

    var portfolioAuditReport: WorkspaceSpaceAuditReport {
        WorkspaceSpaceAiEngine.auditPortfolio(
            spaces: spaceStore.spaces,
            accounts: store.accounts,
            rollups: rollupItems,
            policies: policyStore.policiesBySpaceId,
            localeCode: localeCode
        )
    }

    var aiArchitectHeaderButton: some View {
        HStack(spacing: 6) {
            Button {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiDrawer.toggle()
                }
            } label: {
                Label(
                    WorkspaceSpaceAiL10n.string("spaces_ai.header.radar", localeCode: localeCode),
                    systemImage: "sparkles"
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(showAiDrawer ? palette.inkOnAccent : palette.accentAi)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: showAiDrawer ? .primary : .secondary, compact: true))
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .help(WorkspaceSpaceAiL10n.string("spaces_ai.header.radar_help", localeCode: localeCode))

            Button {
                showAiArchitectSheet = true
            } label: {
                Label(
                    WorkspaceSpaceAiL10n.string("spaces_ai.header.button", localeCode: localeCode),
                    systemImage: "wand.and.stars"
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentAi)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .help(WorkspaceSpaceAiL10n.string("spaces_ai.header.button_help", localeCode: localeCode))
        }
    }

    var aiAuditDrawerSection: some View {
        WorkspaceSpaceAiDrawerView(
            report: portfolioAuditReport,
            localeCode: localeCode,
            onApplyFix: { finding in
                applyAuditQuickFix(finding)
            },
            onOpenArchitect: {
                showAiArchitectSheet = true
            },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            }
        )
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }

    func selectedSpaceLanguagePolicyBanner(for space: WorkspaceSpace) -> some View {
        WorkspaceSpacePolicyInlineCardView(
            space: space,
            accounts: store.accounts,
            policy: policyStore.policy(for: space.id),
            localeCode: localeCode,
            onUpsertPolicy: { updated in
                policyStore.upsert(updated)
                setFeedback(
                    WorkspaceSpaceAiL10n.format("spaces_ai.feedback.policy_saved", localeCode: localeCode, space.name),
                    isError: false
                )
            }
        )
    }

    var aiArchitectSheetContent: some View {
        WorkspaceSpaceAiArchitectSheetView(
            store: store,
            spaces: spaceStore.spaces,
            policiesBySpaceId: policyStore.policiesBySpaceId,
            auditReport: portfolioAuditReport,
            rollupItems: rollupItems,
            localeCode: localeCode,
            isDemoActive: isDemoActive,
            onApplyBlueprint: { blueprint in
                applyAiBlueprint(blueprint)
            },
            onApplyAuditFix: { finding in
                applyAuditQuickFix(finding)
            },
            onOpenAiSettings: {
                showAiArchitectSheet = false
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
        )
    }

    func applyAuditQuickFix(_ finding: WorkspaceSpaceAuditFinding) {
        switch finding.kind {
        case .unassignedAccount:
            guard let accountId = finding.accountId else { return }
            if let targetId = finding.suggestedSpaceId,
               let target = spaceStore.spaces.first(where: { $0.id == targetId }) {
                var nextIds = target.accountIds
                if !nextIds.contains(accountId) {
                    nextIds.append(accountId)
                }
                spaceStore.updateSpace(id: target.id, accountIds: nextIds)
                selectedSpaceId = target.id
                setFeedback(
                    WorkspaceSpaceAiL10n.format("spaces_ai.feedback.account_assigned", localeCode: localeCode, target.name),
                    isError: false
                )
            } else if let account = store.accounts.first(where: { $0.id == accountId }) {
                let isPersonal = WorkspaceSpaceAiEngine.isPersonalFreemail(account)
                let created = spaceStore.createSpace(
                    name: account.displayName.isEmpty ? account.email.address : account.displayName,
                    iconName: isPersonal ? "person.fill" : "briefcase.fill",
                    colorHex: isPersonal ? "#0D8A7B" : "#3B5BDB",
                    accountIds: [accountId],
                    focusQuietHint: isPersonal
                )
                let recommended = WorkspaceSpaceAiEngine.recommendedDefaultPolicy(
                    for: created,
                    accounts: store.accounts,
                    localeCode: localeCode
                )
                policyStore.upsert(recommended)
                selectedSpaceId = created.id
                setFeedback(
                    WorkspaceSpaceAiL10n.format("spaces_ai.feedback.space_created_for_account", localeCode: localeCode, created.name),
                    isError: false
                )
            }

        case .personalWorkMix:
            guard let spaceId = finding.spaceId,
                  let space = spaceStore.spaces.first(where: { $0.id == spaceId }) else { return }
            spaceStore.updateSpace(id: space.id, focusQuietHint: true)
            selectedSpaceId = space.id
            setFeedback(
                WorkspaceSpaceAiL10n.format("spaces_ai.feedback.quiet_enabled", localeCode: localeCode, space.name),
                isError: false
            )

        case .emptySpace, .duplicateCoverage:
            if let spaceId = finding.spaceId {
                selectedSpaceId = spaceId
            }

        case .missingLanguagePolicy:
            guard let spaceId = finding.spaceId,
                  let space = spaceStore.spaces.first(where: { $0.id == spaceId }) else { return }
            let recommended = WorkspaceSpaceAiEngine.recommendedDefaultPolicy(
                for: space,
                accounts: store.accounts,
                localeCode: localeCode
            )
            policyStore.upsert(recommended)
            selectedSpaceId = space.id
            setFeedback(
                WorkspaceSpaceAiL10n.format("spaces_ai.feedback.policy_saved", localeCode: localeCode, space.name),
                isError: false
            )
        }
    }

    func applyAiBlueprint(_ blueprint: WorkspaceSpaceAiBlueprint) {
        let created = spaceStore.createSpace(
            name: blueprint.preferredSpaceName(for: localeCode),
            iconName: blueprint.iconName,
            colorHex: blueprint.colorHex,
            accountIds: blueprint.matchedAccountIds,
            focusQuietHint: blueprint.focusQuietHint,
            defaultSignatureHint: blueprint.defaultSignatureHint
        )
        var boundPolicy = blueprint.policy
        boundPolicy.spaceId = created.id
        policyStore.upsert(boundPolicy)

        selectedSpaceId = created.id
        showAiArchitectSheet = false
        setFeedback(
            WorkspaceSpaceAiL10n.format("spaces_ai.feedback.blueprint_applied", localeCode: localeCode, created.name),
            isError: false
        )
    }

    // MARK: - Relocated JSON Export / Import Panels

    func runExportPanel() {
        guard !spaceStore.spaces.isEmpty else {
            setFeedback(l("spaces.feedback.export_empty"), isError: true)
            return
        }
        #if canImport(AppKit)
        let panel = NSSavePanel()
        panel.title = l("spaces.studio.export_panel_title")
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = l("spaces.studio.export_filename")
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try spaceStore.exportJSON()
            try data.write(to: url, options: .atomic)
            setFeedback(lf("spaces.feedback.exported", Int64(spaceStore.spaces.count), url.lastPathComponent), isError: false)
        } catch {
            setFeedback(lf("spaces.feedback.export_failed", error.localizedDescription), isError: true)
        }
        #endif
    }

    func runImportPanel() {
        #if canImport(AppKit)
        let panel = NSOpenPanel()
        panel.title = l("spaces.studio.import_panel_title")
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let count = try spaceStore.importJSON(data, replaceExisting: false)
            ensureValidSelection()
            setFeedback(lf("spaces.feedback.imported", Int64(count)), isError: false)
        } catch let importErr as WorkspaceSpaceImportError {
            setFeedback(importErr.localizedMessage(localeCode: localeCode), isError: true)
        } catch {
            setFeedback(error.localizedDescription, isError: true)
        }
        #endif
    }
}
