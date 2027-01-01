import PlumeModels
import PlumeAppCore
import PlumeTriageUI
import PlumeTriageKit
import SwiftUI

// MARK: - Smart Mail Rules

struct RulesSettingsPresentation {
    enum SavedRules: Equatable {
        case loading, empty, available
    }

    private var initialRefreshFinished = false
    private var templatesExpandedByUser: Bool?

    func savedRules(hasRules: Bool) -> SavedRules {
        if hasRules { return .available }
        return initialRefreshFinished ? .empty : .loading
    }

    func showsTemplates(hasRules: Bool) -> Bool {
        templatesExpandedByUser ?? (savedRules(hasRules: hasRules) == .empty)
    }

    mutating func didFinishInitialRefresh() {
        initialRefreshFinished = true
    }

    mutating func setTemplatesExpanded(_ isExpanded: Bool) {
        templatesExpandedByUser = isExpanded
    }
}

struct RulesSettingsTab: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @State private var presentation = RulesSettingsPresentation()
    @State private var aiPrompt: String = ""
    @State private var pendingDeleteRule: MailRule? = nil
    @State private var pendingImportPreview: MailRuleImportPreview? = nil
    @State private var showSieveStudio: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            SettingsScrollContainer {
                // Header (two crisp single-line rows so Import/Export/Sieve never wrap asymmetrically)
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                        Text(store.l("rules.title"))
                            .plumeFont(PlumeTypography.windowTitle)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        Spacer(minLength: PlumeMetrics.space2)

                        Button {
                            store.openNewRuleEditor()
                        } label: {
                            Label(store.l("rules.new_button"), systemImage: "plus")
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                        .focusEffectDisabled()
                    }

                    HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                        Button {
                            if let preview = RulePortabilityFilePanel.previewImport(store: store) {
                                pendingImportPreview = preview
                            }
                        } label: {
                            Label(
                                RuleTemplatesAndPortabilityL10n.string(
                                    "rules.portability.import_button",
                                    localeCode: store.effectiveLocaleCode
                                ),
                                systemImage: "square.and.arrow.down"
                            )
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .focusEffectDisabled()

                        Button {
                            RulePortabilityFilePanel.exportRules(store: store)
                        } label: {
                            Label(
                                RuleTemplatesAndPortabilityL10n.string(
                                    "rules.portability.export_button",
                                    localeCode: store.effectiveLocaleCode
                                ),
                                systemImage: "square.and.arrow.up"
                            )
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .focusEffectDisabled()
                        .disabled(store.mailRules.isEmpty)

                        Button {
                            showSieveStudio = true
                        } label: {
                            Label(
                                SieveRulesL10n.string(
                                    "sieve.settings.button",
                                    localeCode: store.effectiveLocaleCode
                                ),
                                systemImage: "terminal"
                            )
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .help(
                            SieveRulesL10n.string(
                                "sieve.settings.button_help",
                                localeCode: store.effectiveLocaleCode
                            )
                        )
                        .focusEffectDisabled()

                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, PlumeMetrics.space1)

                // Inline status / error toast strip
                if let err = store.ruleErrorMessage, !err.isEmpty {
                    ruleFeedbackStrip(
                        text: err,
                        icon: "exclamationmark.triangle.fill",
                        tint: palette.accentDanger,
                        background: palette.accentDangerSoft
                    ) {
                        store.ruleErrorMessage = nil
                    }
                } else if let status = store.ruleStatusMessage, !status.isEmpty {
                    ruleFeedbackStrip(
                        text: status,
                        icon: "checkmark.circle.fill",
                        tint: palette.accentSuccess,
                        background: palette.accentSuccessSoft
                    ) {
                        store.ruleStatusMessage = nil
                    }
                }

                savedRulesCard

                RuleTemplatesGalleryView(
                    store: store,
                    isExpanded: Binding(
                        get: { presentation.showsTemplates(hasRules: !store.mailRules.isEmpty) },
                        set: { presentation.setTemplatesExpanded($0) }
                    )
                )

                // Inline AI Rule Builder Card
                SettingsSectionCard(
                    title: store.l("rules.ai.section"),
                    footer: store.l("rules.ai.hint")
                ) {
                    HStack(spacing: PlumeMetrics.space2 + 2) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(palette.accentAi)
                            .frame(width: 20)

                        SettingsInputField(
                            placeholder: store.l("rules.ai.placeholder"),
                            text: $aiPrompt,
                            commitOnBlur: false,
                            onCommit: triggerAiGenerate
                        )

                        let canGenerate = !aiPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !store.aiRuleParsing
                        Button {
                            triggerAiGenerate()
                        } label: {
                            HStack(spacing: 6) {
                                if store.aiRuleParsing {
                                    ProgressView()
                                        .controlSize(.mini)
                                        .scaleEffect(0.75)
                                }
                                Text(store.l(store.aiRuleParsing ? "rules.ai.generating" : "rules.ai.generate"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: canGenerate ? .primary : .secondary, compact: true))
                        .focusEffectDisabled()
                        .disabled(!canGenerate)
                    }
                }

                // Conflict Auditor & Live Dry-Run Simulator
                RulesAuditorAndSimulatorView(store: store)

                // Rule Execution Audit Log & Activity Studio
                RuleExecutionLogView(store: store)

                // Auto-Expiry & Inbox Retention Policies Card
                RetentionPoliciesView(store: store)

                // Custom Labels Manager & Health Studio Card
                LabelManagerSettingsCardView(store: store)
            }

            SettingsFooterBar {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkSecondary)
                Text(store.l("rules.list.footer"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                Spacer()
            }
        }
        .onAppear {
            Task {
                await store.refreshMailRules()
                presentation.didFinishInitialRefresh()
            }
        }
        .sheet(item: $store.mailRuleEditorSession, onDismiss: {
            store.dismissRuleEditor()
        }) { session in
            MailRuleEditorSheet(
                store: store,
                session: session
            )
        }
        .sheet(item: $pendingImportPreview) { preview in
            RuleImportPreviewSheet(
                store: store,
                preview: preview
            )
        }
        .sheet(isPresented: $showSieveStudio) {
            SieveStudioSheetView(store: store)
        }
        .sheet(
            isPresented: Binding(
                get: { store.isLabelManagerPresented },
                set: { store.isLabelManagerPresented = $0 }
            )
        ) {
            LabelManagerStudioSheetView(store: store)
        }
        .alert(
            store.l("rules.delete_confirm.title"),
            isPresented: Binding(
                get: { pendingDeleteRule != nil },
                set: { if !$0 { pendingDeleteRule = nil } }
            ),
            presenting: pendingDeleteRule
        ) { rule in
            Button(store.l("action.cancel"), role: .cancel) {
                pendingDeleteRule = nil
            }
            Button(store.l("action.delete"), role: .destructive) {
                let targetId = rule.id
                pendingDeleteRule = nil
                Task { await store.deleteMailRule(id: targetId) }
            }
        } message: { rule in
            Text(store.lf("rules.delete_confirm.message", rule.name))
        }
    }

    private func triggerAiGenerate() {
        let prompt = aiPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, !store.aiRuleParsing else { return }
        Task {
            await store.generateMailRuleWithAI(prompt: prompt)
            if store.mailRuleEditorSession != nil {
                aiPrompt = ""
            }
        }
    }

    private func ruleFeedbackStrip(
        text: String,
        icon: String,
        tint: Color,
        background: Color,
        onDismiss: @escaping () -> Void
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(shape.fill(background))
        .overlay(shape.strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }

    @ViewBuilder
    private var savedRulesCard: some View {
        switch presentation.savedRules(hasRules: !store.mailRules.isEmpty) {
        case .loading:
            HStack(spacing: PlumeMetrics.space2) {
                ProgressView()
                    .controlSize(.small)
                Text(rulePresentationText("rules.list.loading"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(.horizontal, PlumeMetrics.space1)
        case .empty:
            SettingsSectionCard(title: store.l("rules.empty.title")) {
                emptyRuleShortcuts
            }
        case .available:
            SettingsSectionCard(title: store.lf("rules.list.section", Int64(store.mailRules.count))) {
                ForEach(Array(store.mailRules.enumerated()), id: \.element.id) { index, rule in
                    if index > 0 {
                        SettingsRowDivider()
                    }
                    ruleRow(rule)
                }
            }
        }
    }

    private var emptyRuleShortcuts: some View {
        let templates = MailRuleHelper.starterTemplates(localeCode: store.effectiveLocaleCode)
        let shortcutKeys = ["rules.empty.shortcut_invoice", "rules.empty.shortcut_promotions"]
        return HStack(spacing: PlumeMetrics.space2) {
            ForEach(Array(zip(templates, shortcutKeys)), id: \.1) { template, shortcutKey in
                Button {
                    store.openNewRuleEditor(template: template)
                } label: {
                    Label(rulePresentationText(shortcutKey), systemImage: "plus.circle")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
            }
        }
    }

    private func rulePresentationText(_ key: String) -> String {
        RuleTemplatesAndPortabilityL10n.string(key, localeCode: store.effectiveLocaleCode)
    }

    private func ruleRow(_ rule: MailRule) -> some View {
        let locale = store.effectiveLocaleCode
        let isRunning = store.runningRuleIds.contains(rule.id)
        let condSummary = MailRuleHelper.conditionSummary(for: rule, localeCode: locale)
        let actSummary = MailRuleHelper.actionSummary(for: rule, localeCode: locale)
        let preview = "\(condSummary) → \(actSummary)"

        return HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            Toggle(
                rule.name,
                isOn: Binding(
                    get: { rule.enabled },
                    set: { _ in
                        Task { await store.toggleMailRuleEnabled(rule) }
                    }
                )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
            .focusEffectDisabled()

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(rule.name)
                        .help(rule.name)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if rule.hitCount > 0 {
                        rulePill(
                            store.lf("rules.badge.hits", Int64(rule.hitCount)),
                            foreground: palette.accentPrimary,
                            background: palette.accentPrimarySoft
                        )
                    }

                    if rule.stopProcessing {
                        rulePill(
                            store.l("rules.badge.stop"),
                            foreground: palette.inkSecondary,
                            background: palette.surfaceSubtle
                        )
                    }
                }

                RuleConditionPreview(condition: condSummary, action: actSummary)
                    .help(preview)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(preview)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 4) {
                if isRunning {
                    ProgressView()
                        .controlSize(.mini)
                        .frame(width: 26, height: 26)
                } else {
                    PlumeIconButton(
                        systemImage: "play.fill",
                        size: 26,
                        iconSize: 10.5,
                        helpText: store.l("rules.action.run_now_help")
                    ) {
                        Task { await store.runMailRuleNow(id: rule.id) }
                    }
                    .focusEffectDisabled()
                }

                PlumeIconButton(
                    systemImage: "pencil",
                    size: 26,
                    iconSize: 11.5,
                    helpText: store.l("rules.action.edit_help")
                ) {
                    store.openEditRuleEditor(rule)
                }
                .focusEffectDisabled()

                PlumeIconButton(
                    systemImage: "trash",
                    isDestructive: true,
                    size: 26,
                    iconSize: 11.5,
                    helpText: store.l("rules.action.delete_help")
                ) {
                    pendingDeleteRule = rule
                }
                .focusEffectDisabled()
            }
        }
    }

    private func rulePill(_ text: String, foreground: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(foreground)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(background))
    }
}

/// 条件较长时把动作放到下一行，避免用户只能看见触发条件。
struct RuleConditionPreview: View {
    @Environment(\.plumePalette) private var palette
    let condition: String
    let action: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text("\(condition) → \(action)").fixedSize()
            VStack(alignment: .leading, spacing: 2) {
                Text(condition).lineLimit(2)
                Text("→ \(action)").fontWeight(.medium).lineLimit(2)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(palette.isDark ? palette.inkPrimary.opacity(0.9) : palette.inkSecondary)
        .plumeFont(PlumeTypography.caption)
    }
}
