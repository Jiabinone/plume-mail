import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct NotificationRulesAiArchitectSheetView: View {
    package enum StudioTab: CaseIterable, Identifiable {
        case compiler, auditor, brief
        package var id: Self { self }

        var titleKey: String {
            switch self {
            case .compiler: "notif_ai.sheet.tab.compiler"
            case .auditor: "notif_ai.sheet.tab.auditor"
            case .brief: "notif_ai.sheet.tab.brief"
            }
        }

        var iconName: String {
            switch self {
            case .compiler: "wand.and.stars"
            case .auditor: "shield.lefthalf.filled"
            case .brief: "doc.text.fill"
            }
        }
    }

    @Bindable package var store: AppStore
    @Bindable package var rulesStore: NotificationRulesStore
    package let localeCode: String
    package let isDemoActive: Bool
    package let initialTab: StudioTab
    package let initialAuditReport: NotificationAiAuditReport?
    package let onAuditUpdated: (NotificationAiAuditReport) -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: StudioTab
    @State private var promptText: String = ""
    @State private var compiledPatch: NotificationAiCompiledPatch? = nil
    @State private var isCompiling: Bool = false
    @State private var compileError: String? = nil
    @State private var compileAppliedBanner: Bool = false

    @State private var auditReport: NotificationAiAuditReport?
    @State private var isAuditing: Bool = false
    @State private var auditError: String? = nil
    @State private var auditorFeedback: String? = nil
    @State private var copiedBrief: Bool = false
    @State private var copyTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        rulesStore: NotificationRulesStore,
        localeCode: String,
        isDemoActive: Bool,
        initialTab: StudioTab = .compiler,
        initialAuditReport: NotificationAiAuditReport?,
        onAuditUpdated: @escaping (NotificationAiAuditReport) -> Void,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.store = store
        self.rulesStore = rulesStore
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self.initialTab = initialTab
        self.initialAuditReport = initialAuditReport
        self.onAuditUpdated = onAuditUpdated
        self.onOpenAiSettings = onOpenAiSettings
        self._activeTab = State(initialValue: initialTab)
        self._auditReport = State(initialValue: initialAuditReport)
    }

    private func t(_ key: String) -> String { NotificationRulesAiL10n.string(key, localeCode: localeCode) }
    private func tf(_ key: String, _ args: CVarArg...) -> String { NotificationRulesAiL10n.format(key, localeCode: localeCode, arguments: args) }

    private var resolvedAuditReport: NotificationAiAuditReport {
        auditReport ?? NotificationRulesAiEngine.auditLocally(
            config: rulesStore.config,
            accounts: store.accounts,
            localeCode: localeCode,
            isDemoFallback: isDemoActive
        )
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            tabBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            Group {
                switch activeTab {
                case .compiler: compilerTabContent
                case .auditor: auditorTabContent
                case .brief: briefTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 840, height: 600)
        .background(palette.canvasDetail)
        .onAppear {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if auditReport == nil { refreshLocalAuditSnapshot() }
            if isDemoActive && compiledPatch == nil && promptText.isEmpty {
                promptText = t(NotificationAiIntentPreset.financeBillingExceptionGuard.promptKey)
                Task { await compileIntent() }
            }
        }
        .onDisappear { copyTask?.cancel() }
    }

    // MARK: - Chrome

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1)
                Image(systemName: "wand.and.stars").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(t("notif_ai.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(t("notif_ai.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(t("notif_ai.sheet.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled().keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasList)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 4) {
                ForEach(StudioTab.allCases) { tab in
                    let isSelected = activeTab == tab
                    let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = tab }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.iconName).font(.system(size: 11, weight: .semibold))
                            Text(t(tab.titleKey)).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                        }
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(shape.fill(isSelected ? palette.surfaceCardElevated : Color.clear))
                        .overlay(shape.strokeBorder(isSelected ? palette.accentAi.opacity(0.28) : Color.clear, lineWidth: 1))
                        .contentShape(shape)
                    }
                    .buttonStyle(.plain).focusEffectDisabled()
                }
            }
            .padding(3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))

            Spacer()

            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            if glossaryCount > 0 {
                pillBadge(tf("notif_ai.sheet.glossary_badge", Int64(glossaryCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
            pillBadge(
                tf("notif_ai.entry.calm_pill", Int64(resolvedAuditReport.calmScore)),
                fg: severityColor(resolvedAuditReport.overallSeverity),
                bg: severityBackground(resolvedAuditReport.overallSeverity)
            )
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2).background(palette.canvasList.opacity(0.6))
    }

    // MARK: - Tab 1: NL → Bilingual Matrix Compiler

    private var compilerTabContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                promptComposerCard
                if let compileError, !compileError.isEmpty {
                    bannerBox(compileError, icon: "exclamationmark.triangle.fill", fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }
                if compileAppliedBanner {
                    bannerBox(t("notif_ai.compiler.applied_banner"), icon: "checkmark.circle.fill", fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                }
                if let patch = compiledPatch {
                    diffPreviewCard(patch)
                    bilingualExplanationCard(patch)
                    factGuardCard(patch.factGuard)
                } else {
                    emptyCompilerCard
                }
            }
            .padding(PlumeMetrics.space4).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var promptComposerCard: some View {
        let fieldShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let canCompile = !promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isCompiling

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space4),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                Text(t("notif_ai.compiler.prompt_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)

                TextField("", text: $promptText, prompt: Text(t("notif_ai.compiler.prompt_placeholder")).foregroundStyle(palette.inkTertiary), axis: .vertical)
                    .lineLimit(2...4).textFieldStyle(.plain).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, PlumeMetrics.space2 + 2).padding(.vertical, PlumeMetrics.space2)
                    .background(fieldShape.fill(palette.surfaceSubtle)).overlay(fieldShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

                VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
                    Text(t("notif_ai.compiler.presets_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    PlumeFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: PlumeMetrics.space2) {
                        ForEach(NotificationAiIntentPreset.allCases) { preset in
                            Button {
                                promptText = t(preset.promptKey)
                                compileAppliedBanner = false
                            } label: { Label(t(preset.titleKey), systemImage: preset.iconName) }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
                        }
                    }
                }

                HStack(spacing: PlumeMetrics.space2) {
                    if !store.settings.ai.enabled && !isDemoActive {
                        Image(systemName: "info.circle").font(.system(size: 11)).foregroundStyle(palette.inkSecondary)
                        Text(t("notif_ai.drawer.ai_disabled_hint")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
                        Button(t("notif_ai.drawer.ai_disabled_cta")) { dismiss(); onOpenAiSettings() }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
                    }
                    Spacer()
                    Button { Task { await compileIntent() } } label: {
                        HStack(spacing: 6) {
                            if isCompiling { ProgressView().controlSize(.mini).scaleEffect(0.75) }
                            else { Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)) }
                            Text(t(isCompiling ? "notif_ai.compiler.compiling" : "notif_ai.compiler.compile_button"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false)).focusEffectDisabled().disabled(!canCompile)
                }
            }
        }
    }

    private var emptyCompilerCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space4, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space4, trailing: PlumeMetrics.space4),
            elevation: .flat
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "bell.badge.waveform").font(.system(size: 18, weight: .medium)).foregroundStyle(palette.inkTertiary)
                Text(t("notif_ai.compiler.empty_preview")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func diffPreviewCard(_ patch: NotificationAiCompiledPatch) -> some View {
        let hasDiff = patch.hasEffectiveDiff(comparedTo: rulesStore.config)
        let sortedCategories = patch.categoryChanges.keys.sorted { $0.rawValue < $1.rawValue }

        return SettingsSectionCard(
            title: t("notif_ai.compiler.diff_header"),
            headerAccessory: {
                Button { applyCompiledPatch(patch) } label: {
                    Label(t("notif_ai.compiler.apply_button"), systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).focusEffectDisabled().disabled(!hasDiff)
            }
        ) {
            if !hasDiff {
                Text(t("notif_ai.compiler.diff_empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            } else {
                if !sortedCategories.isEmpty {
                    diffGroup("notif_ai.compiler.diff_categories") {
                        PlumeFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                            ForEach(sortedCategories) { cat in
                                if let nextMode = patch.categoryChanges[cat] {
                                    diffChip(
                                        label: cat.localizedTitle(localeCode: localeCode),
                                        before: rulesStore.config.deliveryMode(for: cat).localizedShortTitle(localeCode: localeCode),
                                        after: nextMode.localizedShortTitle(localeCode: localeCode),
                                        fg: nextMode == .off ? palette.inkSecondary : palette.accentPrimary,
                                        bg: nextMode == .off ? palette.surfaceSubtle : palette.accentPrimarySoft
                                    )
                                }
                            }
                        }
                    }
                }
                if let nextPrivacy = patch.contentPrivacy, nextPrivacy != rulesStore.config.contentPrivacy {
                    diffGroup("notif_ai.compiler.diff_privacy") {
                        diffChip(
                            label: t("notif_ai.fact.privacy"),
                            before: rulesStore.config.contentPrivacy.localizedTitle(localeCode: localeCode),
                            after: nextPrivacy.localizedTitle(localeCode: localeCode),
                            fg: palette.accentAi,
                            bg: palette.accentAiSoft
                        )
                    }
                }
                if !patch.accountOverrides.isEmpty {
                    diffGroup("notif_ai.compiler.diff_accounts") {
                        PlumeFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                            ForEach(Array(patch.accountOverrides.keys.sorted()), id: \.self) { accountId in
                                if let nextMode = patch.accountOverrides[accountId] {
                                    let accountName = store.accounts.first(where: { $0.id == accountId })?.displayName ?? accountId
                                    diffChip(
                                        label: accountName,
                                        before: rulesStore.config.accountMode(for: accountId).localizedTitle(localeCode: localeCode),
                                        after: nextMode.localizedTitle(localeCode: localeCode),
                                        fg: palette.accentWarning,
                                        bg: palette.accentWarningSoft
                                    )
                                }
                            }
                        }
                    }
                }
                if !patch.senderRulesToUpsert.isEmpty {
                    diffGroup("notif_ai.compiler.diff_senders") {
                        PlumeFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                            ForEach(patch.senderRulesToUpsert) { rule in
                                let isAlways = rule.action == .always
                                HStack(spacing: 5) {
                                    Text(rule.pattern).font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                    Text("·")
                                    Text(rule.action.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.timestamp)
                                }
                                .foregroundStyle(isAlways ? palette.accentSuccess : palette.accentDanger)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(isAlways ? palette.accentSuccessSoft : palette.accentDangerSoft))
                            }
                        }
                    }
                }
            }
        }
    }

    private func diffGroup<Content: View>(_ titleKey: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t(titleKey)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            content()
        }
    }

    private func bilingualExplanationCard(_ patch: NotificationAiCompiledPatch) -> some View {
        SettingsSectionCard(title: t("notif_ai.compiler.explanation_header")) {
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                languageBox(title: t("notif_ai.compiler.lang_zh"), summary: patch.plainSummaryZh, impact: patch.impactNoteZh)
                languageBox(title: t("notif_ai.compiler.lang_en"), summary: patch.plainSummaryEn, impact: patch.impactNoteEn)
            }
            if !patch.safetyWarnings.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(t("notif_ai.compiler.warnings_header")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning)
                    ForEach(patch.safetyWarnings, id: \.self) { warning in
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10.5)).foregroundStyle(palette.accentWarning)
                            Text(warning).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                        }
                    }
                }
                .padding(PlumeMetrics.space2).frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
            }
        }
    }

    private func factGuardCard(_ guardReport: NotificationAiFactGuardReport) -> some View {
        let fg = guardReport.allMatched ? palette.accentSuccess : palette.accentWarning
        let bg = guardReport.allMatched ? palette.accentSuccessSoft : palette.accentWarningSoft
        let badgeKey = guardReport.allMatched ? "notif_ai.compiler.fact_guard_pass" : "notif_ai.compiler.fact_guard_warn"

        return SettingsSectionCard(
            title: t("notif_ai.compiler.fact_guard_header"),
            headerAccessory: { pillBadge(tf(badgeKey, Int64(guardReport.matchedCount), Int64(guardReport.totalCount)), fg: fg, bg: bg) }
        ) {
            if guardReport.items.isEmpty {
                Text("✓ 0 constraint mismatches").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            } else {
                PlumeFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                    ForEach(guardReport.items) { item in
                        HStack(spacing: 5) {
                            Image(systemName: item.matched ? "checkmark.circle.fill" : "exclamationmark.circle.fill").font(.system(size: 10.5))
                            Text("\(t(item.labelKey)): \(item.expectedValue) → \(item.actualValue)").plumeFont(PlumeTypography.timestamp)
                        }
                        .foregroundStyle(item.matched ? palette.accentSuccess : palette.accentWarning)
                        .padding(.horizontal, 8).padding(.vertical, 3.5)
                        .background(Capsule().fill(item.matched ? palette.accentSuccessSoft : palette.accentWarningSoft))
                    }
                }
            }
        }
    }

    // MARK: - Tab 2: Bilingual Noise & Privacy Auditor

    private var auditorTabContent: some View {
        let report = resolvedAuditReport
        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                if let auditorFeedback, !auditorFeedback.isEmpty {
                    bannerBox(auditorFeedback, icon: "checkmark.circle.fill", fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                }
                if let auditError, !auditError.isEmpty {
                    bannerBox(auditError, icon: "exclamationmark.triangle.fill", fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }

                SettingsSectionCard(
                    title: t("notif_ai.auditor.score_title"),
                    headerAccessory: {
                        Button { Task { await reAuditWithAiIfPossible() } } label: {
                            HStack(spacing: 5) {
                                if isAuditing { ProgressView().controlSize(.mini).scaleEffect(0.75) }
                                else { Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold)) }
                                Text(t("notif_ai.auditor.refresh"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled().disabled(isAuditing)
                    }
                ) {
                    HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                        languageBox(title: t("notif_ai.compiler.lang_zh"), summary: report.executiveSummaryZh, impact: "")
                        languageBox(title: t("notif_ai.compiler.lang_en"), summary: report.executiveSummaryEn, impact: "")
                    }
                }

                if report.findings.isEmpty {
                    PlumeGlassCard(
                        cornerRadius: PlumeMetrics.radiusMd,
                        padding: EdgeInsets(top: PlumeMetrics.space4, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space4, trailing: PlumeMetrics.space4),
                        elevation: .flat
                    ) {
                        HStack(spacing: PlumeMetrics.space2 + 2) {
                            Image(systemName: "checkmark.seal.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(palette.accentSuccess)
                            Text(t("notif_ai.auditor.empty")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ForEach(report.findings) { findingCard($0) }
                    }
                }
            }
            .padding(PlumeMetrics.space4).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func findingCard(_ finding: NotificationAiFinding) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let fg = severityColor(finding.severity)
        let bg = severityBackground(finding.severity)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                pillBadge(t(finding.severity.l10nKey), fg: fg, bg: bg)
                pillBadge(t(finding.kind.l10nKey), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                Spacer()
                if let patch = finding.recommendedPatch {
                    Button { applyAuditPatch(patch) } label: {
                        Label(patch.localizedTitle(localeCode: localeCode), systemImage: "wrench.and.screwdriver.fill")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).focusEffectDisabled()
                }
            }
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                languageBox(title: "中文", summary: finding.titleZh, impact: finding.detailZh)
                languageBox(title: "EN", summary: finding.titleEn, impact: finding.detailEn)
            }
            if let patch = finding.recommendedPatch {
                Text("\(patch.rationaleZh)  |  \(patch.rationaleEn)")
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(fg.opacity(0.26), lineWidth: 1))
    }

    // MARK: - Tab 3: Bilingual Alert Policy Brief

    private var briefTabContent: some View {
        let markdown = NotificationRulesAiEngine.exportBilingualPolicyBrief(
            config: rulesStore.config, accounts: store.accounts, audit: resolvedAuditReport, localeCode: localeCode
        )
        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                SettingsSectionCard(
                    title: t("notif_ai.brief.title"),
                    footer: t("notif_ai.brief.subtitle"),
                    headerAccessory: {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(markdown, forType: .string)
                            copiedBrief = true
                            copyTask?.cancel()
                            copyTask = Task {
                                try? await Task.sleep(for: .seconds(2))
                                if !Task.isCancelled { copiedBrief = false }
                            }
                        } label: {
                            Label(t(copiedBrief ? "notif_ai.brief.copied" : "notif_ai.brief.copy"), systemImage: copiedBrief ? "checkmark.circle.fill" : "doc.on.doc")
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: copiedBrief ? .primary : .secondary, compact: true)).focusEffectDisabled()
                    }
                ) {
                    Text(markdown)
                        .font(.system(size: 11.5, weight: .regular, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }
            }
            .padding(PlumeMetrics.space4).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Small UI Helpers

    private func diffChip(label: String, before: String, after: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 5) {
            Text(label).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
            Text("\(before) → \(after)").plumeFont(PlumeTypography.timestamp)
        }
        .foregroundStyle(fg).padding(.horizontal, 8).padding(.vertical, 4).background(Capsule().fill(bg))
    }

    private func languageBox(title: String, summary: String, impact: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
            Text(summary).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
            if !impact.isEmpty {
                Text(impact).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PlumeMetrics.space2 + 2).frame(maxWidth: .infinity, alignment: .leading).background(shape.fill(palette.surfaceSubtle))
    }

    private func bannerBox(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(fg)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading).background(shape.fill(bg))
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 7.5).padding(.vertical, 2.5).background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    private func severityColor(_ severity: NotificationAiRiskSeverity) -> Color {
        switch severity {
        case .calm: palette.accentSuccess
        case .caution: palette.accentWarning
        case .noisyOrLeaky: palette.accentDanger
        }
    }

    private func severityBackground(_ severity: NotificationAiRiskSeverity) -> Color {
        switch severity {
        case .calm: palette.accentSuccessSoft
        case .caution: palette.accentWarningSoft
        case .noisyOrLeaky: palette.accentDangerSoft
        }
    }

    // MARK: - Actions & AI RPCs

    private func refreshLocalAuditSnapshot() {
        let local = NotificationRulesAiEngine.auditLocally(config: rulesStore.config, accounts: store.accounts, localeCode: localeCode, isDemoFallback: isDemoActive)
        auditReport = local
        onAuditUpdated(local)
    }

    private func compileIntent() async {
        let trimmed = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isCompiling else { return }
        compileError = nil; compileAppliedBanner = false; isCompiling = true
        defer { isCompiling = false }

        if isDemoActive {
            compiledPatch = NotificationRulesAiEngine.compileLocallyFallback(
                intent: trimmed, currentConfig: rulesStore.config, accounts: store.accounts, localeCode: localeCode, isDemoFallback: true
            )
            return
        }

        let cacheKey = NotificationRulesAiEngine.compileCacheKey(
            intent: trimmed, currentConfig: rulesStore.config, glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint, outputLocale: localeCode
        )
        if let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = NotificationRulesAiEngine.decodeCache(NotificationAiCompiledPatch.self, from: cachedJson) {
            cached.fromCache = true; compiledPatch = cached; return
        }

        if store.settings.ai.enabled {
            let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
            let prompt = NotificationRulesAiEngine.buildCompilePrompt(
                intent: trimmed, currentConfig: rulesStore.config, accounts: store.accounts, glossary: glossaryParams, outputLocale: localeCode
            )
            let targetLang = NotificationRulesAiL10n.isChineseLocale(localeCode) ? "zh-CN" : "en"
            do {
                let res = try await store.client.aiCompleteText(
                    system: "Plume Notification Matrix Compiler",
                    prompt: prompt,
                    scenario: "analysis",
                    outputLanguage: targetLang,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                if let parsed = NotificationRulesAiEngine.parseCompiledPatch(
                    res.text, intent: trimmed, currentConfig: rulesStore.config, accounts: store.accounts, localeCode: localeCode
                ) {
                    compiledPatch = parsed
                    if let encoded = NotificationRulesAiEngine.encodeCache(parsed) {
                        try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                    }
                    return
                }
            } catch {
                compileError = error.localizedDescription
            }
        }

        compiledPatch = NotificationRulesAiEngine.compileLocallyFallback(
            intent: trimmed, currentConfig: rulesStore.config, accounts: store.accounts, localeCode: localeCode, isDemoFallback: false
        )
    }

    private func applyCompiledPatch(_ patch: NotificationAiCompiledPatch) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            patch.apply(to: rulesStore)
            compileAppliedBanner = true
            refreshLocalAuditSnapshot()
        }
    }

    private func applyAuditPatch(_ patch: NotificationAiPatchAction) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            rulesStore.config = patch.apply(to: rulesStore.config)
            refreshLocalAuditSnapshot()
            auditorFeedback = tf("notif_ai.auditor.patch_applied_hint", patch.localizedTitle(localeCode: localeCode), Int64(resolvedAuditReport.calmScore))
        }
    }

    private func reAuditWithAiIfPossible() async {
        auditError = nil
        let local = NotificationRulesAiEngine.auditLocally(config: rulesStore.config, accounts: store.accounts, localeCode: localeCode, isDemoFallback: isDemoActive)
        auditReport = local; onAuditUpdated(local)
        guard !isDemoActive, store.settings.ai.enabled else { return }

        isAuditing = true; defer { isAuditing = false }
        let cacheKey = NotificationRulesAiEngine.auditCacheKey(
            config: rulesStore.config, accounts: store.accounts, glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint, outputLocale: localeCode
        )
        if let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = NotificationRulesAiEngine.decodeCache(NotificationAiAuditReport.self, from: cachedJson) {
            cached.fromCache = true; auditReport = cached; onAuditUpdated(cached); return
        }

        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let prompt = NotificationRulesAiEngine.buildAuditPrompt(config: rulesStore.config, accounts: store.accounts, localReport: local, glossary: glossaryParams, outputLocale: localeCode)
        let targetLang = NotificationRulesAiL10n.isChineseLocale(localeCode) ? "zh-CN" : "en"
        do {
            let res = try await store.client.aiCompleteText(
                system: "Plume Notification Hygiene Audit",
                prompt: prompt,
                scenario: "analysis",
                outputLanguage: targetLang,
                responseFormat: "json",
                glossary: glossaryParams
            )
            if let enhanced = NotificationRulesAiEngine.parseAuditEnhancement(res.text, baseReport: local) {
                auditReport = enhanced; onAuditUpdated(enhanced)
                if let encoded = NotificationRulesAiEngine.encodeCache(enhanced) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            }
        } catch {
            auditError = error.localizedDescription
        }
    }
}
