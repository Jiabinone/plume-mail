import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

struct McpAgentAiStudioSheetView: View {
    enum StudioTab: String, CaseIterable, Identifiable {
        case compiler
        case guardrail
        case audit
        var id: String { rawValue }
    }

    @Bindable var store: AppStore
    let clientTarget: McpClientTarget
    let currentProfile: McpPermissionProfile
    let connection: McpConnectionTarget
    let generatedConfigJSON: String
    @Binding var intentText: String
    let initialReport: McpAgentAiReport
    let onApplyProfile: (McpPermissionProfile) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: StudioTab = .compiler
    @State private var compiledReport: McpAgentAiReport? = nil
    @State private var isCompiling: Bool = false
    @State private var appliedNotice: Bool = false

    @State private var guardrailLanguage: McpAiExportLanguage = .en
    @State private var guardrailPlaybook: McpAiGuardrailPlaybook? = nil
    @State private var isGeneratingGuardrail: Bool = false

    @State private var auditExportLanguage: McpAiExportLanguage = .en
    @State private var copiedKind: String? = nil

    @State private var compileTask: Task<Void, Never>? = nil
    @State private var guardrailTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var locale: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }

    private var activeReport: McpAgentAiReport {
        compiledReport ?? initialReport
    }

    private func t(_ key: String) -> String {
        McpAgentAiL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        McpAgentAiL10n.format(key, localeCode: locale, arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            if !isAiEnabled && !isDemoActive {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }
            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .onAppear { bootstrapStudio() }
        .onDisappear {
            compileTask?.cancel()
            guardrailTask?.cancel()
            copyResetTask?.cancel()
        }
        .onChange(of: guardrailLanguage) { _, _ in
            runGenerateGuardrail(forceRefresh: false)
        }
    }

    // MARK: - Header & Banners

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 6) {
                    Text(t("mcp.ai.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if isDemoActive {
                        badgePill(t("mcp.ai.studio.badge_demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                }
                Text(t("mcp.ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Picker("", selection: $activeTab) {
                Text(t("mcp.ai.studio.tab.compiler")).tag(StudioTab.compiler)
                Text(t("mcp.ai.studio.tab.guardrail")).tag(StudioTab.guardrail)
                Text(t("mcp.ai.studio.tab.audit")).tag(StudioTab.audit)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 318)

            Button(t("mcp.ai.studio.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accentAi)
            Text(t("mcp.ai.studio.ai_disabled_banner"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.accentAiSoft.opacity(0.55))
    }

    @ViewBuilder
    private var tabContent: some View {
        switch activeTab {
        case .compiler: compilerTabView
        case .guardrail: guardrailTabView
        case .audit: auditTabView
        }
    }

    // MARK: - Tab 1: NL Least-Privilege Compiler

    private var compilerTabView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                PlumeGlassCard(
                    cornerRadius: PlumeMetrics.radiusMd,
                    padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(t("mcp.ai.compiler.prompt_label"))
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)

                        ZStack(alignment: .topLeading) {
                            TextEditor(text: $intentText)
                                .font(.system(size: 12.5))
                                .scrollContentBackground(.hidden)
                                .padding(6)
                                .frame(height: 74)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                                )

                            if intentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(t("mcp.ai.compiler.prompt_placeholder"))
                                    .plumeFont(PlumeTypography.callout)
                                    .foregroundStyle(palette.inkTertiary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 10)
                                    .allowsHitTesting(false)
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text(t("mcp.ai.compiler.presets_label"))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(McpAiIntentPreset.allCases) { preset in
                                        Button {
                                            intentText = preset.promptText(localeCode: locale)
                                            runCompilePolicy(forceRefresh: false)
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: "wand.and.stars")
                                                    .font(.system(size: 10, weight: .semibold))
                                                Text(preset.localizedTitle(localeCode: locale))
                                                    .plumeFont(PlumeTypography.caption)
                                                    .lineLimit(1)
                                            }
                                            .foregroundStyle(palette.accentAi)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4.5)
                                            .background(Capsule().fill(palette.accentAiSoft))
                                        }
                                        .buttonStyle(PlumePressButtonStyle())
                                    }
                                }
                            }
                        }

                        HStack {
                            if appliedNotice {
                                Label(t("mcp.ai.compiler.applied_notice"), systemImage: "checkmark.circle.fill")
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.accentSuccess)
                            }
                            Spacer()
                            Button {
                                runCompilePolicy(forceRefresh: true)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 11))
                                    Text(isCompiling ? t("mcp.ai.compiler.compiling") : t("mcp.ai.compiler.compile_button"))
                                }
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                            .disabled(isCompiling || intentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }

                diffComparisonCard(report: activeReport)
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func diffComparisonCard(report: McpAgentAiReport) -> some View {
        let riskColor = riskBadgeColors(report.overallRisk)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(t("mcp.ai.compiler.diff_title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    badgePill(report.overallRisk.localizedTitle(localeCode: locale), fg: riskColor.fg, bg: riskColor.bg)
                    if report.usedLiveAi {
                        badgePill(t("mcp.ai.studio.badge_live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    } else if report.fromCache {
                        badgePill(t("mcp.ai.studio.badge_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    } else if report.isDemo {
                        badgePill(t("mcp.ai.studio.badge_demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                    Spacer()
                }

                SettingsRowDivider()

                HStack(spacing: 10) {
                    Text(t("mcp.ai.compiler.field_header"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 220, alignment: .leading)
                    Text(t("mcp.ai.compiler.current_header"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 110, alignment: .leading)
                    Text(t("mcp.ai.compiler.recommended_header"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 120, alignment: .leading)
                    Spacer()
                }

                ForEach(report.diffItems) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 10) {
                            Text(item.fieldLabel)
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkPrimary)
                                .frame(width: 220, alignment: .leading)
                            Text(item.currentValue)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .frame(width: 110, alignment: .leading)
                            Text(item.recommendedValue)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(item.changed ? .semibold : .regular)
                                .foregroundStyle(item.changed ? palette.accentAi : palette.inkSecondary)
                                .frame(width: 120, alignment: .leading)
                            Spacer()
                        }
                        Text(item.rationale)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .padding(.vertical, 3)
                }

                Text(report.rationale)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                HStack {
                    badgePill(report.factCheck.summary, fg: report.factCheck.isVerified ? palette.accentSuccess : palette.accentWarning, bg: report.factCheck.isVerified ? palette.accentSuccessSoft : palette.accentWarningSoft)
                    Spacer()
                    Button {
                        onApplyProfile(report.recommendedProfile)
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            appliedNotice = true
                        }
                        runGenerateGuardrail(forceRefresh: false)
                    } label: {
                        Label(t("mcp.ai.compiler.apply_config"), systemImage: "lock.shield.fill")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }
            }
        }
    }

    // MARK: - Tab 2: 7-Language Guardrail Playbook

    private var guardrailTabView: some View {
        let playbook = guardrailPlaybook ?? McpAgentAiEngine.buildLocalGuardrailPlaybook(
            client: clientTarget,
            profile: currentProfile,
            connection: connection,
            targetLanguage: guardrailLanguage,
            uiLocaleCode: locale,
            glossaryEntries: TranslationGlossaryStore.shared.enabledEntries,
            isDemo: isDemoActive
        )

        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(t("mcp.ai.guardrail.target_label"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                badgePill("\(clientTarget.localizedTitle(localeCode: locale)) · \(playbook.targetFileHint)", fg: palette.inkPrimary, bg: palette.surfaceSubtle)

                Text(t("mcp.ai.guardrail.language_label"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $guardrailLanguage) {
                    ForEach(McpAiExportLanguage.allCases) { lang in
                        Text(lang.localizedTitle(localeCode: locale)).tag(lang)
                    }
                }
                .labelsHidden()
                .frame(width: 170)

                Spacer()

                badgePill(
                    tf("mcp.ai.guardrail.glossary_pill", Int64(playbook.glossaryCount)),
                    fg: palette.accentAi,
                    bg: palette.accentAiSoft
                )

                Button {
                    runGenerateGuardrail(forceRefresh: true)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(isGeneratingGuardrail ? t("mcp.ai.guardrail.generating") : t("mcp.ai.guardrail.regenerate"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGeneratingGuardrail)
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, 10)
            .background(palette.canvasList.opacity(0.6))

            Divider().overlay(palette.borderSubtle)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    PlumeGlassCard(
                        cornerRadius: PlumeMetrics.radiusMd,
                        padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
                    ) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(t("mcp.ai.guardrail.prompt_title"))
                                    .plumeFont(PlumeTypography.callout)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkPrimary)
                                if playbook.usedLiveAi {
                                    badgePill(t("mcp.ai.studio.badge_live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                                } else if playbook.fromCache {
                                    badgePill(t("mcp.ai.studio.badge_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                                } else if playbook.isDemo {
                                    badgePill(t("mcp.ai.studio.badge_demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
                                }
                                Spacer()
                                Button {
                                    copyText(playbook.systemPrompt, kind: "guardrail")
                                } label: {
                                    Label(
                                        copiedKind == "guardrail" ? t("mcp.ai.guardrail.copied") : t("mcp.ai.guardrail.copy_prompt"),
                                        systemImage: copiedKind == "guardrail" ? "checkmark" : "doc.on.doc"
                                    )
                                }
                                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            }

                            Text(playbook.systemPrompt)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        }
                    }

                    PlumeGlassCard(
                        cornerRadius: PlumeMetrics.radiusMd,
                        padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
                        elevation: .flat,
                        accentBarColor: palette.accentSuccess
                    ) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text(t("mcp.ai.guardrail.backtrans_title"))
                                    .plumeFont(PlumeTypography.callout)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkPrimary)
                                badgePill(t("mcp.ai.guardrail.backtrans_badge"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                                Spacer()
                            }
                            Text(playbook.backTranslation)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .textSelection(.enabled)
                        }
                    }
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    // MARK: - Tab 3: Security Posture & Compliance Brief

    private var auditTabView: some View {
        let report = activeReport
        let markdown = McpAgentAiEngine.renderComplianceMarkdown(
            report: report,
            playbook: guardrailPlaybook,
            configJSON: generatedConfigJSON,
            exportLanguage: auditExportLanguage,
            uiLocaleCode: locale
        )

        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                PlumeGlassCard(
                    cornerRadius: PlumeMetrics.radiusMd,
                    padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(t("mcp.ai.audit.summary_title"))
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                            Spacer()
                            let colors = riskBadgeColors(report.overallRisk)
                            badgePill(
                                tf("mcp.ai.drawer.score_badge", Int64(report.securityScore), report.overallRisk.localizedTitle(localeCode: locale)),
                                fg: colors.fg,
                                bg: colors.bg
                            )
                        }
                        SettingsRowDivider()
                        HStack(spacing: 8) {
                            Text(t("mcp.ai.audit.connection_label"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                            Text(report.connectionSummary)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary)
                            Spacer()
                        }
                        HStack(spacing: 8) {
                            Text(t("mcp.ai.audit.fact_guard_title"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                            Text(report.factCheck.summary)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(report.factCheck.isVerified ? palette.accentSuccess : palette.accentWarning)
                            Spacer()
                        }
                    }
                }

                PlumeGlassCard(
                    cornerRadius: PlumeMetrics.radiusMd,
                    padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(t("mcp.ai.audit.checks_title"))
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        ForEach(report.auditChecks) { check in
                            let colors = riskBadgeColors(check.riskLevel)
                            HStack(alignment: .top, spacing: 8) {
                                badgePill(
                                    t(check.passed ? "mcp.ai.audit.status_pass" : "mcp.ai.audit.status_warn"),
                                    fg: check.passed ? palette.accentSuccess : colors.fg,
                                    bg: check.passed ? palette.accentSuccessSoft : colors.bg
                                )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(check.title)
                                        .plumeFont(PlumeTypography.callout)
                                        .foregroundStyle(palette.inkPrimary)
                                    Text(check.detail)
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(palette.inkSecondary)
                                    Text(check.recommendation)
                                        .plumeFont(PlumeTypography.timestamp)
                                        .foregroundStyle(palette.inkTertiary)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }

                PlumeGlassCard(
                    cornerRadius: PlumeMetrics.radiusMd,
                    padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text(t("mcp.ai.audit.markdown_title"))
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                            Spacer()
                            Text(t("mcp.ai.audit.export_lang_label"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                            Picker("", selection: $auditExportLanguage) {
                                ForEach(McpAiExportLanguage.allCases) { lang in
                                    Text(lang.localizedTitle(localeCode: locale)).tag(lang)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 155)
                            Button {
                                copyText(markdown, kind: "markdown")
                            } label: {
                                Label(
                                    copiedKind == "markdown" ? t("mcp.ai.guardrail.copied") : t("mcp.ai.audit.copy_markdown"),
                                    systemImage: copiedKind == "markdown" ? "checkmark" : "doc.text"
                                )
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            Button {
                                copyText("\(markdown)\n\n```json\n\(generatedConfigJSON)\n```", kind: "bundle")
                            } label: {
                                Label(
                                    copiedKind == "bundle" ? t("mcp.ai.guardrail.copied") : t("mcp.ai.audit.copy_bundle"),
                                    systemImage: copiedKind == "bundle" ? "checkmark" : "doc.on.doc"
                                )
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        }

                        Text(markdown)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    // MARK: - Helpers & Async Orchestration

    private func bootstrapStudio() {
        let defaultLang = McpAiExportLanguage.from(localeCode: locale)
        guardrailLanguage = defaultLang
        auditExportLanguage = defaultLang
        if isDemoActive && intentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            intentText = McpAgentAiEngine.demoDefaultIntent(localeCode: locale)
        }
        compiledReport = McpAgentAiEngine.auditAndCompileLocally(
            client: clientTarget,
            profile: currentProfile,
            connection: connection,
            intentText: intentText,
            localeCode: locale,
            isDemo: isDemoActive
        )
        runGenerateGuardrail(forceRefresh: false)
    }

    private func runCompilePolicy(forceRefresh: Bool) {
        compileTask?.cancel()
        let prompt = intentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        isCompiling = true
        appliedNotice = false
        compileTask = Task {
            let report = await McpAgentAiCoordinator.compilePolicy(
                client: clientTarget,
                currentProfile: currentProfile,
                connection: connection,
                intentText: prompt,
                forceRefresh: forceRefresh,
                store: store,
                locale: locale,
                isDemo: isDemoActive
            )
            guard !Task.isCancelled else { return }
            await MainActor.run {
                compiledReport = report
                isCompiling = false
            }
        }
    }

    private func runGenerateGuardrail(forceRefresh: Bool) {
        guardrailTask?.cancel()
        isGeneratingGuardrail = true
        let targetLang = guardrailLanguage
        guardrailTask = Task {
            let pb = await McpAgentAiCoordinator.generateGuardrailPlaybook(
                client: clientTarget,
                profile: currentProfile,
                connection: connection,
                targetLanguage: targetLang,
                forceRefresh: forceRefresh,
                store: store,
                locale: locale,
                isDemo: isDemoActive
            )
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guardrailPlaybook = pb
                isGeneratingGuardrail = false
            }
        }
    }

    private func copyText(_ text: String, kind: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedKind = kind
        }
        copyResetTask = Task {
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    copiedKind = nil
                }
            }
        }
    }

    private func riskBadgeColors(_ risk: McpAiRiskLevel) -> (fg: Color, bg: Color) {
        switch risk {
        case .lowReadOnly: (palette.accentSuccess, palette.accentSuccessSoft)
        case .moderateTriage: (palette.accentPrimary, palette.accentPrimarySoft)
        case .elevatedSend: (palette.accentWarning, palette.accentWarningSoft)
        case .criticalTransport: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }
}
