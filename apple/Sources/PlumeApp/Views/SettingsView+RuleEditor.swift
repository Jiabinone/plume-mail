import PlumeModels
import PlumeAppCore
import SwiftUI

// MARK: - Rule Editor Sheet

struct MailRuleEditorSheet: View {
    private struct PreviewTrigger: Hashable {
        let accountId: String?
        let matchMode: RuleMatchMode
        let conditions: [RuleCondition]
    }

    @Bindable var store: AppStore
    let isEditingExisting: Bool
    let aiExplanation: String?
    let initialPreview: RulePreviewResult?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette

    @State private var draft: MailRule
    @State private var previewResult: RulePreviewResult?
    @State private var isLoadingPreview: Bool = false
    @State private var previewError: String? = nil
    @State private var didConsumeInitialPreview: Bool = false
    @State private var isSaving: Bool = false
    @State private var saveError: String? = nil

    init(
        store: AppStore,
        session: MailRuleEditorSession
    ) {
        self.store = store
        self.isEditingExisting = session.isEditingExisting
        self.aiExplanation = session.aiExplanation
        self.initialPreview = session.initialPreview
        _draft = State(initialValue: MailRuleHelper.normalizedForEditor(session.rule))
        _previewResult = State(initialValue: session.initialPreview)
    }

    private var previewTrigger: PreviewTrigger {
        PreviewTrigger(
            accountId: draft.accountId,
            matchMode: draft.matchMode,
            conditions: draft.conditions
        )
    }

    private var validationError: String? {
        MailRuleHelper.clientValidationError(for: draft, localeCode: store.effectiveLocaleCode)
    }

    private var availableFolders: [FolderInfo] {
        let scoped: [FolderInfo]
        if let aid = draft.accountId, !aid.isEmpty {
            scoped = store.folders.filter { $0.accountId == aid }
        } else {
            scoped = store.folders
        }
        var seen = Set<String>()
        var unique: [FolderInfo] = []
        for folder in scoped where seen.insert(folder.path).inserted {
            unique.append(folder)
        }
        return unique
    }

    var body: some View {
        VStack(spacing: 0) {
            // Sheet Header
            HStack(spacing: PlumeMetrics.space2) {
                Text(store.l(isEditingExisting ? "rules.editor.title_edit" : "rules.editor.title_new"))
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)

                Spacer()

                PlumeIconButton(systemImage: "xmark", size: 26, iconSize: 11) {
                    dismiss()
                }
                .focusEffectDisabled()
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.vertical, PlumeMetrics.space3)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            // Scrollable Editor Form
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    if let explanation = aiExplanation, !explanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        aiExplanationBanner(explanation)
                    }

                    // Name, Scope & Match Mode
                    PlumeGlassCard(
                        cornerRadius: PlumeMetrics.radiusMd,
                        padding: EdgeInsets(
                            top: PlumeMetrics.space3,
                            leading: PlumeMetrics.space4,
                            bottom: PlumeMetrics.space3,
                            trailing: PlumeMetrics.space4
                        ),
                        elevation: .card
                    ) {
                        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                            SettingsControlRow(label: store.l("rules.editor.name_label")) {
                                SettingsInputField(
                                    placeholder: store.l("rules.editor.name_placeholder"),
                                    text: $draft.name
                                )
                                .frame(width: 340)
                            }

                            SettingsRowDivider()

                            SettingsControlRow(label: store.l("rules.editor.account_label")) {
                                Picker(
                                    "",
                                    selection: Binding(
                                        get: { draft.accountId ?? "" },
                                        set: { draft.accountId = $0.isEmpty ? nil : $0 }
                                    )
                                ) {
                                    Text(store.l("rules.editor.account_all")).tag("")
                                    ForEach(store.accounts) { acct in
                                        Text("\(acct.displayName) (\(acct.email.address))")
                                            .tag(acct.id)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 340, alignment: .trailing)
                            }

                            SettingsRowDivider()

                            SettingsControlRow(label: store.l("rules.editor.match_mode_label")) {
                                Picker("", selection: $draft.matchMode) {
                                    ForEach(RuleMatchMode.allCases) { mode in
                                        Text(mode.localizedTitle(localeCode: store.effectiveLocaleCode))
                                            .tag(mode)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.segmented)
                                .frame(width: 240)
                            }
                        }
                    }

                    // Conditions Section
                    SettingsSectionCard(
                        title: store.l("rules.editor.conditions_section"),
                        headerAccessory: {
                            Button {
                                draft.conditions.append(RuleCondition(field: .subject, op: .contains, value: ""))
                            } label: {
                                Label(store.l("rules.editor.add_condition"), systemImage: "plus")
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()
                            .disabled(draft.conditions.count >= 10)
                        }
                    ) {
                        ForEach(Array(draft.conditions.enumerated()), id: \.element.id) { idx, cond in
                            if idx > 0 {
                                SettingsRowDivider()
                            }
                            conditionRow(conditionId: cond.id)
                        }
                    }

                    // Actions Section
                    SettingsSectionCard(
                        title: store.l("rules.editor.actions_section"),
                        headerAccessory: {
                            Button {
                                draft.actions.append(RuleAction(kind: .markRead))
                            } label: {
                                Label(store.l("rules.editor.add_action"), systemImage: "plus")
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()
                            .disabled(draft.actions.count >= 6)
                        }
                    ) {
                        ForEach(Array(draft.actions.enumerated()), id: \.element.id) { idx, act in
                            if idx > 0 {
                                SettingsRowDivider()
                            }
                            actionRow(actionId: act.id)
                        }

                        SettingsRowDivider()

                        SettingsToggleRow(
                            label: store.l("rules.editor.stop_processing"),
                            isOn: $draft.stopProcessing
                        )
                    }

                    // Live Dry-Run Preview Card
                    SettingsSectionCard(title: store.l("rules.editor.preview_section")) {
                        livePreviewContent
                    }
                }
                .padding(.horizontal, PlumeMetrics.space5)
                .padding(.vertical, PlumeMetrics.space4)
            }

            // Footer Bar
            SettingsFooterBar {
                if let err = saveError ?? validationError {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.circle")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.accentDanger)
                        Text(err)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentDanger)
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button(store.l("action.cancel")) {
                    dismiss()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                .focusEffectDisabled()

                Button(store.l(isSaving ? "rules.editor.saving" : "rules.editor.save")) {
                    saveDraft()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary))
                .focusEffectDisabled()
                .disabled(validationError != nil || isSaving)
            }
        }
        .background(palette.canvasList)
        .frame(width: 600, height: 620)
        .onChange(of: draft) { _, _ in
            if saveError != nil {
                saveError = nil
            }
        }
        .task(id: previewTrigger) {
            if !didConsumeInitialPreview, initialPreview != nil {
                didConsumeInitialPreview = true
                return
            }
            didConsumeInitialPreview = true
            await runDebouncedPreview()
        }
    }

    private func aiExplanationBanner(_ explanation: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(store.l("rules.editor.ai_draft_label"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                Text(explanation)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.accentAiSoft))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1))
    }

    @ViewBuilder
    private func conditionRow(conditionId: UUID) -> some View {
        if let index = draft.conditions.firstIndex(where: { $0.id == conditionId }) {
            let cond = draft.conditions[index]
            let locale = store.effectiveLocaleCode
            let fieldBinding = Binding<RuleConditionField>(
                get: { draft.conditions.first(where: { $0.id == conditionId })?.field ?? .subject },
                set: { newField in
                    guard let i = draft.conditions.firstIndex(where: { $0.id == conditionId }) else { return }
                    let oldField = draft.conditions[i].field
                    draft.conditions[i].field = newField
                    if !newField.supportedOperators.contains(draft.conditions[i].op) {
                        draft.conditions[i].op = newField.defaultOperator
                    }
                    let oldIsStructured = oldField.isBooleanField || oldField == .category
                    let newIsStructured = newField.isBooleanField || newField == .category
                    if oldIsStructured != newIsStructured || (oldIsStructured && oldField != newField) {
                        draft.conditions[i].value = newField.defaultValue
                    }
                }
            )
            let opBinding = Binding<RuleConditionOp>(
                get: { draft.conditions.first(where: { $0.id == conditionId })?.op ?? .contains },
                set: { newOp in
                    guard let i = draft.conditions.firstIndex(where: { $0.id == conditionId }) else { return }
                    draft.conditions[i].op = newOp
                }
            )
            let valBinding = Binding<String>(
                get: { draft.conditions.first(where: { $0.id == conditionId })?.value ?? "" },
                set: { newVal in
                    guard let i = draft.conditions.firstIndex(where: { $0.id == conditionId }) else { return }
                    draft.conditions[i].value = newVal
                }
            )

            HStack(spacing: PlumeMetrics.space2) {
                Picker("", selection: fieldBinding) {
                    ForEach(RuleConditionField.allCases) { field in
                        Text(field.localizedTitle(localeCode: locale)).tag(field)
                    }
                }
                .labelsHidden()
                .frame(width: 130)

                Picker("", selection: opBinding) {
                    ForEach(cond.field.supportedOperators) { op in
                        Text(op.localizedTitle(localeCode: locale)).tag(op)
                    }
                }
                .labelsHidden()
                .frame(width: 112)

                if cond.field.isBooleanField {
                    Picker("", selection: valBinding) {
                        Text(store.l("rules.bool.yes")).tag("true")
                        Text(store.l("rules.bool.no")).tag("false")
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(maxWidth: .infinity)
                } else if cond.field == .category {
                    Picker("", selection: valBinding) {
                        ForEach(MailCategory.allCases) { cat in
                            Text(cat.localizedTitle(localeCode: locale)).tag(cat.rawValue)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                } else {
                    SettingsInputField(
                        placeholder: store.l(
                            cond.field == .fromDomain
                                ? "rules.editor.domain_placeholder"
                                : "rules.editor.condition_value_placeholder"
                        ),
                        text: valBinding
                    )
                    .frame(maxWidth: .infinity)
                }

                if draft.conditions.count > 1 {
                    PlumeIconButton(systemImage: "minus.circle", isDestructive: true, size: 24, iconSize: 12) {
                        draft.conditions.removeAll { $0.id == conditionId }
                    }
                    .focusEffectDisabled()
                }
            }
        }
    }

    @ViewBuilder
    private func actionRow(actionId: UUID) -> some View {
        if let index = draft.actions.firstIndex(where: { $0.id == actionId }) {
            let action = draft.actions[index]
            let locale = store.effectiveLocaleCode
            let kindBinding = Binding<RuleActionKind>(
                get: { draft.actions.first(where: { $0.id == actionId })?.kind ?? .archive },
                set: { newKind in
                    guard let i = draft.actions.firstIndex(where: { $0.id == actionId }) else { return }
                    draft.actions[i].kind = newKind
                    draft.actions[i].value = newKind.defaultValue
                }
            )
            let valBinding = Binding<String>(
                get: { draft.actions.first(where: { $0.id == actionId })?.value ?? "" },
                set: { newVal in
                    guard let i = draft.actions.firstIndex(where: { $0.id == actionId }) else { return }
                    draft.actions[i].value = newVal
                }
            )

            HStack(spacing: PlumeMetrics.space2) {
                Picker("", selection: kindBinding) {
                    ForEach(RuleActionKind.allCases) { kind in
                        Text(kind.localizedTitle(localeCode: locale)).tag(kind)
                    }
                }
                .labelsHidden()
                .frame(width: 170)

                switch action.kind {
                case .setCategory:
                    Picker("", selection: valBinding) {
                        ForEach(MailCategory.allCases) { cat in
                            Text(cat.localizedTitle(localeCode: locale)).tag(cat.rawValue)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)

                case .markNeedsReply:
                    Picker("", selection: valBinding) {
                        Text(store.l("rules.bool.yes")).tag("true")
                        Text(store.l("rules.bool.no")).tag("false")
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(maxWidth: .infinity)

                case .moveToFolder:
                    HStack(spacing: PlumeMetrics.space1) {
                        SettingsInputField(
                            placeholder: store.l("rules.editor.folder_placeholder"),
                            text: valBinding
                        )
                        if !availableFolders.isEmpty {
                            Menu {
                                ForEach(availableFolders) { folder in
                                    Button(folder.path) {
                                        valBinding.wrappedValue = folder.path
                                    }
                                }
                            } label: {
                                Image(systemName: "folder")
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.inkSecondary)
                                    .frame(width: 26, height: 26)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .fill(palette.surfaceSubtle)
                                    )
                            }
                            .menuStyle(.button)
                            .buttonStyle(.plain)
                            .menuIndicator(.hidden)
                            .focusEffectDisabled()
                        }
                    }
                    .frame(maxWidth: .infinity)

                case .markRead, .star, .archive:
                    Spacer(minLength: 0)
                }

                if draft.actions.count > 1 {
                    PlumeIconButton(systemImage: "minus.circle", isDestructive: true, size: 24, iconSize: 12) {
                        draft.actions.removeAll { $0.id == actionId }
                    }
                    .focusEffectDisabled()
                }
            }
        }
    }

    @ViewBuilder
    private var livePreviewContent: some View {
        if isLoadingPreview {
            HStack(spacing: PlumeMetrics.space2) {
                ProgressView()
                    .controlSize(.small)
                Text(store.l("rules.editor.preview_loading"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(.vertical, 4)
        } else if let previewError, !previewError.isEmpty {
            Text(previewError)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        } else if let preview = previewResult {
            if preview.matchedCount == 0 {
                HStack(spacing: 6) {
                    Image(systemName: "tray")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkTertiary)
                    Text(store.l("rules.editor.preview_empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
            } else {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accentPrimary)
                        Text(store.lf("rules.editor.preview_count", Int64(preview.matchedCount)))
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                    }

                    let shownSamples = Array(preview.samples.prefix(5))
                    if !shownSamples.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(shownSamples) { sample in
                                HStack(spacing: PlumeMetrics.space2) {
                                    Text(sample.from.displayLabel)
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(.medium)
                                        .foregroundStyle(palette.inkPrimary)
                                        .lineLimit(1)
                                        .frame(width: 140, alignment: .leading)

                                    Text(sample.subject.isEmpty ? store.l("common.no_subject") : sample.subject)
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(palette.inkSecondary)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                        .fill(palette.surfaceSubtle)
                                )
                            }
                        }
                    }

                    if preview.matchedCount > shownSamples.count {
                        Text(store.lf("rules.editor.preview_more", Int64(preview.matchedCount - shownSamples.count)))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                    }
                }
            }
        } else {
            Text(store.l("rules.editor.preview_empty"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
        }
    }

    private func runDebouncedPreview() async {
        // Construct a previewable copy even if the user hasn't finished typing a rule name or actions yet
        var previewDraft = draft
        let trimmedName = previewDraft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedName.isEmpty || trimmedName.count > 120 {
            previewDraft.name = "Preview"
        }
        // Preview only evaluates account scope + conditions; use a valid placeholder action so incomplete action inputs don't block condition preview.
        previewDraft.actions = [RuleAction(kind: .star)]
        // Only run preview when conditions themselves are valid
        if MailRuleHelper.clientValidationError(for: previewDraft, localeCode: store.effectiveLocaleCode) != nil {
            previewResult = nil
            previewError = nil
            isLoadingPreview = false
            return
        }

        isLoadingPreview = true
        previewError = nil
        try? await Task.sleep(nanoseconds: 300_000_000)
        guard !Task.isCancelled else { return }

        do {
            let result = try await store.previewMailRule(previewDraft, limit: 8)
            guard !Task.isCancelled else { return }
            previewResult = result
            previewError = nil
        } catch {
            guard !Task.isCancelled else { return }
            previewError = error.localizedDescription
        }
        isLoadingPreview = false
    }

    private func saveDraft() {
        guard !isSaving, validationError == nil else { return }
        isSaving = true
        saveError = nil
        let toSave = draft
        Task {
            defer { isSaving = false }
            let ok = await store.saveMailRule(toSave)
            if ok {
                dismiss()
            } else {
                saveError = store.ruleErrorMessage
            }
        }
    }
}
