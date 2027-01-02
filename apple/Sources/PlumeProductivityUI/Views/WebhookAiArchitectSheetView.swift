import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// 820×600 Atelier Studio Sheet housing the 3-tab AI Bilingual Webhook Architect:
/// 1. NL Rule Compiler, 2. Bilingual Alert Localizer, 3. Privacy & PII Audit.
struct WebhookAiArchitectSheetView: View {
    enum ArchitectTab: String, CaseIterable, Identifiable {
        case compiler, localizer, audit
        var id: String { rawValue }
    }

    @Bindable var store: AppStore
    @Bindable var webhookStore: WebhookNotifierStore
    let selectedRule: WebhookRule?
    let onApplyDraft: (WebhookAiCompiledRuleDraft, Bool) -> Void
    let onHardenRule: (WebhookRule) -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: ArchitectTab = .compiler
    @State private var nlPrompt: String = ""
    @State private var compiledDraft: WebhookAiCompiledRuleDraft? = nil
    @State private var isCompiling: Bool = false
    @State private var compilerFeedback: String? = nil

    @State private var sampleOptions: [WebhookAiSampleEmail] = []
    @State private var selectedSampleId: String = ""
    @State private var previewChannel: WebhookChannelKind = .slack
    @State private var targetLanguage: WebhookAiAlertLanguage = .zhHans
    @State private var alertFormat: WebhookAiAlertFormat = .bilingualStacked
    @State private var localizedPreview: WebhookAiLocalizedAlertPreview? = nil
    @State private var isLocalizing: Bool = false
    @State private var localizerError: String? = nil
    @State private var copiedKind: String? = nil
    @State private var auditFeedback: String? = nil

    @State private var compileTask: Task<Void, Never>? = nil
    @State private var localizeTask: Task<Void, Never>? = nil

    private var locale: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }

    private var activeRuleForAudit: WebhookRule? {
        guard let selectedRule else { return webhookStore.rules.first }
        return webhookStore.rules.first(where: { $0.id == selectedRule.id }) ?? selectedRule
    }

    private var activeSample: WebhookAiSampleEmail {
        sampleOptions.first(where: { $0.id == selectedSampleId })
            ?? sampleOptions.first
            ?? WebhookAiArchitectEngine.demoSampleEmails(localeCode: locale)[0]
    }

    private func t(_ key: String) -> String { WebhookAiArchitectL10n.string(key, localeCode: locale) }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = WebhookAiArchitectL10n.resolvedLocaleCode(from: locale)
        return String(
            format: WebhookAiArchitectL10n.string(key, localeCode: resolved),
            locale: Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en"),
            arguments: args
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            if !isAiEnabled && !isDemoActive {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }
            tabContent.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 820, height: 600)
        .background(palette.canvasDetail)
        .onAppear { bootstrapInitialState() }
        .onDisappear { compileTask?.cancel(); localizeTask?.cancel() }
        .onChange(of: previewChannel) { _, _ in if activeTab == .localizer { runLocalize(forceRefresh: false) } }
        .onChange(of: targetLanguage) { _, _ in if activeTab == .localizer { runLocalize(forceRefresh: false) } }
        .onChange(of: alertFormat) { _, _ in if activeTab == .localizer { runLocalize(forceRefresh: false) } }
        .onChange(of: selectedSampleId) { _, _ in if activeTab == .localizer { runLocalize(forceRefresh: false) } }
    }

    // MARK: - Header & Banners

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 6) {
                    Text(t("webhook.ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if isDemoActive { badgePill(t("webhook.ai.studio.badge_demo"), fg: palette.accentAi, bg: palette.accentAiSoft) }
                }
                Text(t("webhook.ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Picker("", selection: $activeTab) {
                Text(t("webhook.ai.studio.tab.compiler")).tag(ArchitectTab.compiler)
                Text(t("webhook.ai.studio.tab.localizer")).tag(ArchitectTab.localizer)
                Text(t("webhook.ai.studio.tab.audit")).tag(ArchitectTab.audit)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 350)

            Button(t("webhook.ai.studio.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentAi)
            Text(t("webhook.ai.studio.ai_disabled_banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            Spacer()
            Button(t("webhook.ai.studio.open_ai_settings"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.accentAiSoft.opacity(0.55))
    }

    @ViewBuilder
    private var tabContent: some View {
        switch activeTab {
        case .compiler: compilerTabView
        case .localizer: localizerTabView
        case .audit: auditTabView
        }
    }

    // MARK: - Tab 1: NL Rule Compiler

    private var compilerTabView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(t("webhook.ai.compiler.prompt_label")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)

                        ZStack(alignment: .topLeading) {
                            TextEditor(text: $nlPrompt)
                                .font(.system(size: 12.5))
                                .scrollContentBackground(.hidden)
                                .padding(6)
                                .frame(height: 76)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                            if nlPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(t("webhook.ai.compiler.prompt_placeholder"))
                                    .plumeFont(PlumeTypography.callout)
                                    .foregroundStyle(palette.inkTertiary)
                                    .padding(.horizontal, 10).padding(.vertical, 10)
                                    .allowsHitTesting(false)
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text(t("webhook.ai.compiler.presets_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(WebhookAiQuickPromptPreset.allCases) { preset in
                                        Button {
                                            nlPrompt = preset.promptText(localeCode: locale)
                                            runCompile()
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: "wand.and.stars").font(.system(size: 10, weight: .semibold))
                                                Text(preset.chipTitle(localeCode: locale)).plumeFont(PlumeTypography.caption).lineLimit(1)
                                            }
                                            .foregroundStyle(palette.accentAi)
                                            .padding(.horizontal, 9).padding(.vertical, 4.5)
                                            .background(Capsule().fill(palette.accentAiSoft))
                                        }
                                        .buttonStyle(PlumePressButtonStyle())
                                    }
                                }
                            }
                        }

                        HStack {
                            if let compilerFeedback {
                                Label(compilerFeedback, systemImage: "checkmark.circle.fill")
                                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
                            }
                            Spacer()
                            Button { runCompile() } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "sparkles").font(.system(size: 11))
                                    Text(isCompiling ? t("webhook.ai.compiler.compiling") : t("webhook.ai.compiler.compile_button"))
                                }
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                            .disabled(nlPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isCompiling)
                        }
                    }
                }

                if let draft = compiledDraft {
                    compiledDraftCard(draft)
                } else {
                    PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 18, leading: 16, bottom: 18, trailing: 16), elevation: .flat) {
                        HStack(spacing: 10) {
                            Image(systemName: "text.badge.plus").font(.system(size: 20, weight: .light)).foregroundStyle(palette.accentAi)
                            Text(t("webhook.ai.compiler.empty_hint")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func compiledDraftCard(_ draft: WebhookAiCompiledRuleDraft) -> some View {
        let sortedEvents = draft.events.sorted(by: { $0.rawValue < $1.rawValue })
        let privacySummary = tf(
            "webhook.ai.compiler.privacy_summary",
            draft.maskOtpCode ? t("webhook.ai.compiler.on") : t("webhook.ai.compiler.off"),
            draft.includeSnippet ? t("webhook.ai.compiler.on") : t("webhook.ai.compiler.off"),
            Int64(draft.cooldownSeconds)
        )

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Text(t("webhook.ai.compiler.diff_title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    if draft.usedLiveAi {
                        badgePill(t("webhook.ai.studio.badge_live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    } else if draft.isDemo {
                        badgePill(t("webhook.ai.studio.badge_demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                    Spacer()
                }
                SettingsRowDivider()
                draftSpecRow(t("webhook.ai.compiler.field_name"), value: draft.ruleName)
                draftSpecRow(t("webhook.ai.compiler.field_channel"), value: draft.channel.localizedTitle(localeCode: locale))
                draftSpecRow(t("webhook.ai.compiler.field_events"), value: sortedEvents.map { $0.localizedTitle(localeCode: locale) }.joined(separator: " · "))
                draftSpecRow(t("webhook.ai.compiler.field_domains"), value: draft.senderDomainFilter.isEmpty ? t("webhook.ai.compiler.any_filter") : draft.senderDomainFilter)
                draftSpecRow(t("webhook.ai.compiler.field_keywords"), value: draft.subjectKeywordFilter.isEmpty ? t("webhook.ai.compiler.any_filter") : draft.subjectKeywordFilter)
                draftSpecRow(t("webhook.ai.compiler.field_privacy"), value: privacySummary)

                Text(draft.rationale)
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                HStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    if activeRuleForAudit != nil {
                        Button(t("webhook.ai.compiler.apply_selected")) {
                            onApplyDraft(draft, true)
                            compilerFeedback = t("webhook.ai.compiler.applied_feedback")
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    }
                    Button(t("webhook.ai.compiler.create_new")) {
                        onApplyDraft(draft, false)
                        compilerFeedback = t("webhook.ai.compiler.applied_feedback")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }
            }
        }
    }

    private func draftSpecRow(_ label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).frame(width: 112, alignment: .leading)
            Text(value).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    // MARK: - Tab 2: Bilingual Alert Localizer

    private var localizerTabView: some View {
        VStack(spacing: 0) {
            localizerControlsBar
            Divider().overlay(palette.borderSubtle)
            if let localizerError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(palette.accentWarning)
                    Text(localizerError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning)
                    Spacer()
                }
                .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6)
                .background(palette.accentWarningSoft.opacity(0.6))
            }
            HStack(spacing: PlumeMetrics.space3) {
                visualAlertCardPane.frame(maxWidth: .infinity, maxHeight: .infinity)
                sanitizedJsonPane.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var localizerControlsBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(t("webhook.ai.localizer.sample_label")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).frame(width: 72, alignment: .leading)
                Picker("", selection: $selectedSampleId) {
                    ForEach(sampleOptions) { sample in Text("\(sample.senderName) — \(sample.subject)").tag(sample.id) }
                }
                .labelsHidden().frame(maxWidth: 420)
                Spacer()
                badgePill(tf("webhook.ai.localizer.glossary_pill", Int64(TranslationGlossaryStore.shared.enabledCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
                Button { runLocalize(forceRefresh: true) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10.5, weight: .semibold))
                        Text(isLocalizing ? t("webhook.ai.localizer.generating") : t("webhook.ai.localizer.generate_button"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isLocalizing)
            }
            HStack(spacing: 10) {
                Text(t("webhook.ai.localizer.channel_label")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).frame(width: 72, alignment: .leading)
                Picker("", selection: $previewChannel) {
                    ForEach(WebhookChannelKind.allCases) { ch in Text(ch.localizedTitle(localeCode: locale)).tag(ch) }
                }.labelsHidden().frame(width: 150)

                Text(t("webhook.ai.localizer.language_label")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $targetLanguage) {
                    ForEach(WebhookAiAlertLanguage.allCases) { lang in Text(lang.localizedTitle(localeCode: locale)).tag(lang) }
                }.labelsHidden().frame(width: 170)

                Text(t("webhook.ai.localizer.format_label")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $alertFormat) {
                    ForEach(WebhookAiAlertFormat.allCases) { fmt in Text(fmt.localizedTitle(localeCode: locale)).tag(fmt) }
                }.labelsHidden().frame(width: 150)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 10)
        .background(palette.canvasList.opacity(0.6))
    }

    private var visualAlertCardPane: some View {
        let preview = localizedPreview ?? fallbackPreview()
        return PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text(t("webhook.ai.localizer.card_preview_title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Spacer()
                    if preview.usedLiveAi { badgePill(t("webhook.ai.studio.badge_live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft) }
                    else if preview.fromCache { badgePill(t("webhook.ai.studio.badge_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft) }
                    else if preview.isDemo { badgePill(t("webhook.ai.studio.badge_demo"), fg: palette.accentAi, bg: palette.accentAiSoft) }
                }

                HStack(spacing: 6) {
                    badgePill(tf("webhook.ai.localizer.source_lang_badge", preview.sourceLanguage), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    if preview.redactedPiiCount > 0 {
                        badgePill(tf("webhook.ai.localizer.pii_badge", Int64(preview.redactedPiiCount)), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                    } else {
                        badgePill(t("webhook.ai.localizer.pii_clean"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: preview.channel.systemImage).font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                            Text(preview.channel.localizedTitle(localeCode: locale)).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                            Text("·").foregroundStyle(palette.inkTertiary)
                            Text(preview.senderLabel).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
                        }
                        Text(preview.localizedHeadline).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                        Text(preview.localizedBody).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                        if preview.format == .bilingualStacked {
                            Divider().overlay(palette.borderSubtle)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t("webhook.ai.localizer.original_subject_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                                Text(preview.originalSubject).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                            }
                        }
                    }
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(HStack { Rectangle().fill(palette.accentPrimary).frame(width: 3); Spacer() }.clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)))
                }

                HStack {
                    Spacer()
                    Button { copyText("\(preview.localizedHeadline)\n\(preview.localizedBody)", kind: "summary") } label: {
                        Label(copiedKind == "summary" ? t("webhook.ai.localizer.copied") : t("webhook.ai.localizer.copy_summary"), systemImage: copiedKind == "summary" ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
        }
    }

    private var sanitizedJsonPane: some View {
        let preview = localizedPreview ?? fallbackPreview()
        return PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(t("webhook.ai.localizer.json_preview_title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Button { copyText(preview.renderedPayloadJson, kind: "json") } label: {
                        Label(copiedKind == "json" ? t("webhook.ai.localizer.copied") : t("webhook.ai.localizer.copy_json"), systemImage: copiedKind == "json" ? "checkmark" : "curlybraces")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                ScrollView {
                    Text(preview.renderedPayloadJson)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            }
        }
    }

    // MARK: - Tab 3: Privacy & PII Audit

    private var auditTabView: some View {
        Group {
            if let rule = activeRuleForAudit {
                let report = WebhookAiArchitectEngine.auditRule(rule, sampleText: activeSample.snippet, localeCode: locale, isDemo: isDemoActive)
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        auditSummaryCard(rule: rule, report: report)
                        auditFindingsCard(report: report)
                        auditComparisonCard(report: report)
                    }
                    .padding(PlumeMetrics.space4)
                }
            } else {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "shield.slash").font(.system(size: 28, weight: .light)).foregroundStyle(palette.inkTertiary)
                    Text(t("webhook.ai.audit.no_rule")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func auditSummaryCard(rule: WebhookRule, report: WebhookAiRuleAuditReport) -> some View {
        let colors = severityColors(report.overallSeverity)
        return PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14), accentBarColor: colors.fg) {
            HStack(spacing: 12) {
                VStack(alignment: .center, spacing: 2) {
                    Text("\(report.score)").font(.system(size: 24, weight: .bold, design: .rounded)).foregroundStyle(colors.fg).monospacedDigit()
                    Text(t("webhook.ai.audit.score_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                }
                .frame(width: 78).padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(colors.bg))

                VStack(alignment: .leading, spacing: 4) {
                    Text(rule.name.isEmpty ? rule.channel.localizedTitle(localeCode: locale) : rule.name).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(report.headline).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                    Text(tf("webhook.ai.audit.recommended_cooldown", Int64(report.recommendedCooldownSeconds))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 6) {
                    if report.hasAutoFixableFindings {
                        Button {
                            onHardenRule(rule)
                            auditFeedback = t("webhook.ai.audit.hardened_feedback")
                        } label: {
                            Label(t("webhook.ai.audit.apply_all"), systemImage: "wand.and.stars")
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    }
                    if let auditFeedback {
                        Text(auditFeedback).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentSuccess)
                    }
                }
            }
        }
    }

    private func auditFindingsCard(report: WebhookAiRuleAuditReport) -> some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)) {
            VStack(alignment: .leading, spacing: 8) {
                Text(t("webhook.ai.audit.findings_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                if report.findings.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.shield.fill").font(.system(size: 16)).foregroundStyle(palette.accentSuccess)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t("webhook.ai.audit.all_clear_title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                            Text(t("webhook.ai.audit.all_clear_detail")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        }
                    }
                } else {
                    ForEach(report.findings) { finding in
                        let colors = severityColors(finding.severity)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                badgePill(finding.severity.localizedTitle(localeCode: locale), fg: colors.fg, bg: colors.bg)
                                Text(finding.title).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                                Spacer()
                            }
                            Text(finding.detail).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                            Text(finding.recommendedAction).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary)
                        }
                        .padding(9).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    }
                }
            }
        }
    }

    private func auditComparisonCard(report: WebhookAiRuleAuditReport) -> some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)) {
            VStack(alignment: .leading, spacing: 8) {
                Text(t("webhook.ai.audit.comparison_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t("webhook.ai.audit.raw_sample_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                        Text(activeSample.snippet).font(.system(size: 11, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                            .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tf("webhook.ai.audit.redacted_sample_label", Int64(report.redactedPiiCount))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentSuccess)
                        Text(report.safeRedactedSampleSnippet).font(.system(size: 11, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                            .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentSuccessSoft.opacity(0.4)))
                    }
                }
            }
        }
    }

    // MARK: - Helpers & AI Orchestration

    private func bootstrapInitialState() {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)
        if let rule = activeRuleForAudit { previewChannel = rule.channel }
        targetLanguage = WebhookAiArchitectL10n.resolvedLocaleCode(from: locale) == "zh-Hans" ? .zhHans : .en

        var options: [WebhookAiSampleEmail] = store.messages.prefix(8).map { msg in
            WebhookAiSampleEmail(
                id: msg.id, senderName: msg.from.displayLabel, senderAddress: msg.from.address,
                subject: msg.subject, snippet: msg.snippet, isVip: msg.isVip, otpCode: msg.otpCode, isDemo: isDemoActive
            )
        }
        let demos = WebhookAiArchitectEngine.demoSampleEmails(localeCode: locale)
        for demo in demos where !options.contains(where: { $0.id == demo.id }) { options.append(demo) }
        sampleOptions = options
        if selectedSampleId.isEmpty { selectedSampleId = demos.first?.id ?? options.first?.id ?? "" }
        if isDemoActive && nlPrompt.isEmpty {
            nlPrompt = WebhookAiQuickPromptPreset.vipJapaneseSupplierSlack.promptText(localeCode: locale)
            compiledDraft = WebhookAiArchitectEngine.demoCompiledDraft(prompt: nlPrompt, localeCode: locale)
        }
        localizedPreview = fallbackPreview()
    }

    private func runCompile() {
        compileTask?.cancel()
        compilerFeedback = nil
        let promptSnapshot = nlPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !promptSnapshot.isEmpty else { return }
        if isDemoActive || !isAiEnabled {
            compiledDraft = WebhookAiArchitectEngine.compileDraftLocally(
                prompt: promptSnapshot, localeCode: locale, isDemo: isDemoActive || !isAiEnabled
            )
            return
        }
        isCompiling = true
        compileTask = Task { @MainActor in
            defer { isCompiling = false }
            let result = await WebhookAiArchitectCoordinator.compileDraft(
                prompt: promptSnapshot, store: store, locale: locale, isDemo: isDemoActive
            )
            guard !Task.isCancelled else { return }
            compiledDraft = result
        }
    }

    private func runLocalize(forceRefresh: Bool) {
        localizeTask?.cancel()
        localizerError = nil
        let sample = activeSample; let channel = previewChannel; let lang = targetLanguage
        let format = alertFormat; let ruleId = activeRuleForAudit?.id ?? "none"
        if isDemoActive || !isAiEnabled {
            localizedPreview = fallbackPreview()
            return
        }
        isLocalizing = true
        localizeTask = Task { @MainActor in
            defer { isLocalizing = false }
            do {
                let preview = try await WebhookAiArchitectCoordinator.localizeAlert(
                    sample: sample, ruleId: ruleId, channel: channel, language: lang,
                    format: format, forceRefresh: forceRefresh, store: store, locale: locale, isDemo: isDemoActive
                )
                guard !Task.isCancelled else { return }
                localizedPreview = preview
            } catch {
                guard !Task.isCancelled else { return }
                localizerError = error.localizedDescription
                localizedPreview = fallbackPreview()
            }
        }
    }

    private func fallbackPreview() -> WebhookAiLocalizedAlertPreview {
        WebhookAiArchitectEngine.demoLocalizedPreview(
            sample: activeSample, channel: previewChannel, targetLanguage: targetLanguage,
            format: alertFormat, glossaryCount: TranslationGlossaryStore.shared.enabledCount, localeCode: locale
        )
    }

    private func copyText(_ text: String, kind: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { copiedKind = kind }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            if copiedKind == kind { copiedKind = nil }
        }
    }

    private func severityColors(_ severity: WebhookAiRiskSeverity) -> (fg: Color, bg: Color) {
        switch severity {
        case .low: (palette.accentSuccess, palette.accentSuccessSoft)
        case .medium: (palette.accentWarning, palette.accentWarningSoft)
        case .high, .critical: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule().fill(bg)).lineLimit(1)
    }
}
