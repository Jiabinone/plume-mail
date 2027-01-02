import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Plume Atelier 760×560 Studio Sheet for synthesizing multi-recipient dual-language emails,
/// calibrating cultural honorifics, and guarding cross-language numeric/date/URL fact parity.
package struct ComposeDualLanguageAudienceStudioSheetView: View {
    private enum PreviewTab: String, CaseIterable, Identifiable {
        case combined, perLanguage, factParity
        var id: String { rawValue }
    }

    @Bindable package var store: AppStore
    package let isMarkdown: Bool
    package let onDraftMutated: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var primaryLanguage: TranslationTargetLanguage
    @State private var secondaryLanguage: TranslationTargetLanguage
    @State private var tertiaryLanguage: TranslationTargetLanguage?
    @State private var selectedLayout: ComposeDualLanguageLayout = .stackedBilingual
    @State private var selectedTone: ComposeDualLanguageTone = .formalHonorific
    @State private var useGlossary: Bool = true
    @State private var applyDualSubject: Bool = true
    @State private var selectedTab: PreviewTab = .combined

    @State private var result: ComposeDualLanguageSynthesisResult? = nil
    @State private var editableCombinedBody: String = ""
    @State private var isGenerating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copiedSectionId: String? = nil
    @State private var copiedCombinedFeedback: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil

    package init(store: AppStore, isMarkdown: Bool, onDraftMutated: @escaping () -> Void) {
        self.store = store
        self.isMarkdown = isMarkdown
        self.onDraftMutated = onDraftMutated

        let defaultPrimary: TranslationTargetLanguage = AppLanguage.from(code: store.effectiveLocaleCode) == .zhHans ? .zhHans : .en
        let initial = ComposeDualLanguageAudienceEngine.detectAudience(
            to: store.composeState.to, cc: store.composeState.cc, bcc: store.composeState.bcc,
            defaultPrimary: defaultPrimary, localeCode: store.effectiveLocaleCode
        )
        let primary = initial.suggestedPrimary
        let secondary = initial.suggestedSecondary ?? (primary == .en ? .zhHans : .en)
        _primaryLanguage = State(initialValue: primary)
        _secondaryLanguage = State(initialValue: secondary)
        _tertiaryLanguage = State(initialValue: initial.suggestedTertiary)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool { store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint }
    private var defaultPrimaryLanguage: TranslationTargetLanguage { AppLanguage.from(code: localeCode) == .zhHans ? .zhHans : .en }

    private var detection: ComposeAudienceDetectionSummary {
        ComposeDualLanguageAudienceEngine.detectAudience(
            to: store.composeState.to, cc: store.composeState.cc, bcc: store.composeState.bcc,
            defaultPrimary: defaultPrimaryLanguage, localeCode: localeCode
        )
    }

    private func l(_ key: String) -> String { ComposeDualLanguageAudienceL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String { ComposeDualLanguageAudienceL10n.formatArgs(key, localeCode: localeCode, arguments: args) }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                audienceDetectionStrip
                controlsPanel
                statusBannerStack
                previewWorkspace.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(PlumeMetrics.space4)
            .background(palette.canvasDetail)
            SettingsFooterBar { footerContent }
        }
        .frame(width: 760, height: 560)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if isDemoActive && result == nil && !store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                triggerSynthesis()
            }
        }
        .onChange(of: selectedLayout) { _, newLayout in
            guard let existing = result else { return }
            let updatedCombined = ComposeDualLanguageAudienceEngine.composeCombinedBody(
                sections: existing.sections, executiveSummary: existing.executiveSummary,
                layout: newLayout, isMarkdown: isMarkdown, localeCode: localeCode
            )
            result = ComposeDualLanguageSynthesisResult(
                dualSubject: existing.dualSubject, executiveSummary: existing.executiveSummary,
                sections: existing.sections, combinedBody: updatedCombined,
                factParity: existing.factParity, usedDemoFallback: existing.usedDemoFallback,
                glossaryCount: existing.glossaryCount, layout: newLayout
            )
            editableCombinedBody = updatedCombined
        }
        .onDisappear {
            generationTask?.cancel(); generationTask = nil
            feedbackTask?.cancel(); feedbackTask = nil
        }
    }

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "globe").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("dual_lang.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("dual_lang.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)

            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            pillBadge(
                glossaryCount > 0 ? lf("dual_lang.badge.glossary_locked_fmt", Int64(glossaryCount)) : l("dual_lang.badge.glossary_none"),
                icon: glossaryCount > 0 ? "lock.doc" : "doc.text",
                fg: glossaryCount > 0 ? palette.accentPrimary : palette.inkSecondary,
                bg: glossaryCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle
            )
            modePill

            Button(l("dual_lang.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private var modePill: some View {
        if isAiEnabled && !isCloudBlockedByPrivacy && (result?.usedDemoFallback != true || !isDemoActive) {
            let text = isLocalEndpoint ? lf("dual_lang.badge.live_local_fmt", endpointHost) : lf("dual_lang.badge.live_cloud_fmt", endpointHost)
            pillBadge(text, icon: "sparkles", fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary, bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft)
        } else if isDemoActive {
            pillBadge(l("dual_lang.badge.demo"), icon: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
        } else {
            pillBadge(l("dual_lang.badge.ai_off"), icon: "bolt.slash", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    private var audienceDetectionStrip: some View {
        let summary = detection
        let presets = ComposeDualLanguageAudienceEngine.demoPresets(localeCode: localeCode)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("dual_lang.audience.heading")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                if !summary.recipients.isEmpty {
                    pillBadge(
                        summary.isMixedAudience ? lf("dual_lang.audience.mixed_badge_fmt", Int64(summary.languageCount)) : l("dual_lang.audience.single_badge"),
                        icon: summary.isMixedAudience ? "person.2.wave.2" : "person.fill",
                        fg: summary.isMixedAudience ? palette.accentAi : palette.inkSecondary,
                        bg: summary.isMixedAudience ? palette.accentAiSoft : palette.surfaceSubtle
                    )
                }
                Spacer(minLength: PlumeMetrics.space2)
                Menu {
                    ForEach(presets) { preset in
                        Button(preset.title) { applyPreset(preset) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles.rectangle.stack").font(.system(size: 10.5, weight: .semibold))
                        Text(l("dual_lang.audience.preset_menu")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            }

            if summary.recipients.isEmpty {
                Text(l("dual_lang.audience.empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(summary.recipients) { recipient in
                            HStack(spacing: 5) {
                                Text(recipient.shortLanguageCode)
                                    .plumeFont(PlumeTypography.badgeCount).foregroundStyle(palette.accentPrimary)
                                    .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(palette.accentPrimarySoft))
                                Text(recipient.displayName).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary).lineLimit(1)
                                Text("· \(recipient.reasonTag)").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.canvasList))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var controlsPanel: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                languagePickerColumn(title: l("dual_lang.controls.primary"), selection: $primaryLanguage)
                languagePickerColumn(title: l("dual_lang.controls.secondary"), selection: $secondaryLanguage)

                VStack(alignment: .leading, spacing: 3) {
                    Text(l("dual_lang.controls.tertiary")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $tertiaryLanguage) {
                        Text(l("dual_lang.controls.tertiary_none")).tag(nil as TranslationTargetLanguage?)
                        ForEach(TranslationTargetLanguage.allCases) { lang in Text(lang.nativeName).tag(Optional(lang)) }
                    }
                    .labelsHidden().controlSize(.small).frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 3) {
                    Text(l("dual_lang.controls.tone")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $selectedTone) {
                        ForEach(ComposeDualLanguageTone.allCases) { tone in Text(tone.localizedTitle(localeCode: localeCode)).tag(tone) }
                    }
                    .labelsHidden().controlSize(.small).frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: PlumeMetrics.space3) {
                Picker("", selection: $selectedLayout) {
                    ForEach(ComposeDualLanguageLayout.allCases) { layout in Text(layout.localizedTitle(localeCode: localeCode)).tag(layout) }
                }
                .pickerStyle(.segmented).labelsHidden().controlSize(.small).frame(maxWidth: 340)

                if TranslationGlossaryStore.shared.enabledCount > 0 {
                    Toggle(lf("dual_lang.controls.use_glossary", Int64(TranslationGlossaryStore.shared.enabledCount)), isOn: $useGlossary)
                        .toggleStyle(.checkbox).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
                }
                Spacer(minLength: PlumeMetrics.space2)

                Button { triggerSynthesis() } label: {
                    HStack(spacing: 5) {
                        if isGenerating { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "wand.and.stars").font(.system(size: 11, weight: .semibold)) }
                        Text(isGenerating ? l("dual_lang.controls.regenerating") : l("dual_lang.controls.generate"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func languagePickerColumn(title: String, selection: Binding<TranslationTargetLanguage>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            Picker("", selection: selection) {
                ForEach(TranslationTargetLanguage.allCases) { lang in Text(lang.nativeName).tag(lang) }
            }
            .labelsHidden().controlSize(.small).frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var statusBannerStack: some View {
        if isCloudBlockedByPrivacy {
            inlineBanner(l("dual_lang.banner.privacy_blocked"), icon: "lock.shield", fg: palette.accentWarning, bg: palette.accentWarningSoft)
        } else if !isAiEnabled && !isDemoActive {
            inlineBanner(l("dual_lang.banner.ai_disabled"), icon: "info.circle", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
        if let errorMessage {
            inlineBanner(errorMessage, icon: "exclamationmark.triangle.fill", fg: palette.accentDanger, bg: palette.accentDangerSoft)
        }
    }

    private func inlineBanner(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.caption).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(fg).padding(.horizontal, 10).padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg))
    }

    @ViewBuilder
    private var previewWorkspace: some View {
        if let current = result {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    factParityStrip(current.factParity)
                    Spacer(minLength: PlumeMetrics.space2)
                    Picker("", selection: $selectedTab) {
                        Text(l("dual_lang.tab.combined")).tag(PreviewTab.combined)
                        Text(l("dual_lang.tab.per_language")).tag(PreviewTab.perLanguage)
                        Text(l("dual_lang.tab.fact_parity")).tag(PreviewTab.factParity)
                    }
                    .pickerStyle(.segmented).labelsHidden().controlSize(.small).frame(width: 340)
                }

                switch selectedTab {
                case .combined: combinedPreviewTab(current)
                case .perLanguage: perLanguageTab(current)
                case .factParity: factParityTab(current.factParity)
                }
            }
        } else {
            VStack(spacing: PlumeMetrics.space2 + 2) {
                Image(systemName: "text.bubble.rtl").font(.system(size: 26)).foregroundStyle(palette.accentAi)
                Text(l("dual_lang.empty.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("dual_lang.empty.desc")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 460)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private func factParityStrip(_ report: ComposeDualLanguageFactParityReport) -> some View {
        let passed = report.isPassed
        let text = passed
            ? (report.checkedTokenCount > 0 ? lf("dual_lang.fact.pass_fmt", Int64(report.checkedTokenCount)) : l("dual_lang.fact.pass_empty"))
            : lf("dual_lang.fact.warn_fmt", Int64(report.issues.count), Int64(report.checkedTokenCount))
        return pillBadge(
            text, icon: passed ? "checkmark.seal.fill" : "exclamationmark.triangle.fill",
            fg: passed ? palette.accentSuccess : palette.accentDanger,
            bg: passed ? palette.accentSuccessSoft : palette.accentDangerSoft
        )
    }

    private func combinedPreviewTab(_ synthesis: ComposeDualLanguageSynthesisResult) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(l("dual_lang.preview.dual_subject")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                Text(synthesis.dualSubject).plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            TextEditor(text: $editableCombinedBody)
                .font(.system(size: 12.5)).scrollContentBackground(.hidden).padding(8)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func perLanguageTab(_ synthesis: ComposeDualLanguageSynthesisResult) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                ForEach(synthesis.sections) { section in
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        HStack(spacing: PlumeMetrics.space2) {
                            pillBadge(section.languageLabel, icon: "character.bubble", fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                            Text(section.etiquetteNote).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
                            Spacer()
                            Button { copyText(section.standaloneMessageText, sectionId: section.id) } label: {
                                Text(copiedSectionId == section.id ? l("dual_lang.preview.copied_badge") : l("dual_lang.preview.copy_section"))
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                            Button(l("dual_lang.preview.replace_with_section")) {
                                applyBodyToDraft(section.standaloneMessageText, subject: nil)
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                        }

                        Text(section.standaloneMessageText)
                            .plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))

                        if !section.culturalChecks.isEmpty {
                            HStack(spacing: 6) {
                                ForEach(section.culturalChecks, id: \.self) { check in
                                    pillBadge(check, icon: "checkmark.circle", fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                                }
                            }
                        }
                    }
                    .padding(PlumeMetrics.space3)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
    }

    private func factParityTab(_ report: ComposeDualLanguageFactParityReport) -> some View {
        Group {
            if report.issues.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "checkmark.shield.fill").font(.system(size: 26)).foregroundStyle(palette.accentSuccess)
                    Text(l("dual_lang.fact.empty_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(lf("dual_lang.fact.empty_desc_fmt", Int64(report.checkedTokenCount)))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        ForEach(report.issues) { issue in
                            HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
                                pillBadge(issue.kind.localizedTitle(localeCode: localeCode), icon: "exclamationmark.triangle", fg: palette.accentDanger, bg: palette.accentDangerSoft)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(issue.token).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                                    Text(issue.explanation).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                                    Text(lf("dual_lang.fact.missing_in_fmt", issue.missingInLanguages.joined(separator: ", ")))
                                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentDanger)
                                }
                                Spacer()
                            }
                            .padding(PlumeMetrics.space3)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.accentDanger.opacity(0.28), lineWidth: 1))
                        }
                    }
                }
            }
        }
    }

    private var footerContent: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if result != nil {
                Toggle(l("dual_lang.footer.apply_subject"), isOn: $applyDualSubject)
                    .toggleStyle(.checkbox).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            } else if isDemoActive {
                Text(l("dual_lang.footer.demo_badge_note")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            }
            Spacer(minLength: PlumeMetrics.space2)

            Button { copyText(editableCombinedBody, sectionId: nil) } label: {
                Text(copiedCombinedFeedback ? l("dual_lang.preview.copied_badge") : l("dual_lang.footer.copy_combined"))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(editableCombinedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Button(l("dual_lang.footer.apply_draft")) {
                applyBodyToDraft(editableCombinedBody, subject: applyDualSubject ? result?.dualSubject : nil)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(editableCombinedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func applyPreset(_ preset: ComposeDualLanguageDemoPreset) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.to = preset.to; store.composeState.cc = preset.cc
            store.composeState.subject = preset.subject; store.composeState.body = preset.body
            primaryLanguage = preset.primary; secondaryLanguage = preset.secondary; tertiaryLanguage = preset.tertiary
            onDraftMutated()
        }
        triggerSynthesis()
    }

    private func triggerSynthesis() {
        generationTask?.cancel()
        generationTask = Task { await runSynthesis() }
    }

    @MainActor
    private func runSynthesis() async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = useGlossary ? TranslationGlossaryStore.shared.enabledEntries : []
        let glossaryParams = useGlossary ? TranslationGlossaryStore.shared.rpcGlossaryParams : []
        let rawSubject = store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawBody = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)

        if rawSubject.isEmpty && rawBody.isEmpty && !isDemoActive {
            errorMessage = l("dual_lang.banner.empty_draft"); return
        }
        errorMessage = nil; isGenerating = true; defer { isGenerating = false }

        if !isAiEnabled || isCloudBlockedByPrivacy {
            if isDemoActive {
                applyResult(makeDemoFallback(rawSubject: rawSubject, rawBody: rawBody, glossaryCount: glossaryEntries.count))
            } else {
                errorMessage = isCloudBlockedByPrivacy ? l("dual_lang.banner.privacy_blocked") : l("dual_lang.banner.ai_disabled")
            }
            return
        }

        do {
            let prompt = ComposeDualLanguageAudienceEngine.buildPrompt(
                subject: rawSubject, body: rawBody, primary: primaryLanguage, secondary: secondaryLanguage,
                tertiary: tertiaryLanguage, layout: selectedLayout, tone: selectedTone,
                recipients: detection.recipients, isMarkdown: isMarkdown, localeCode: localeCode, glossary: glossaryEntries
            )
            let res = try await store.client.aiCompleteText(
                system: prompt.system, prompt: prompt.user, scenario: "translation",
                outputLanguage: primaryLanguage.aiLanguageCode, responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            guard !Task.isCancelled else { return }
            applyResult(ComposeDualLanguageAudienceEngine.parseResponse(
                res.text, rawSubject: rawSubject, rawBody: rawBody, primary: primaryLanguage, secondary: secondaryLanguage,
                tertiary: tertiaryLanguage, layout: selectedLayout, isMarkdown: isMarkdown,
                glossaryCount: glossaryEntries.count, localeCode: localeCode
            ))
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                applyResult(makeDemoFallback(rawSubject: rawSubject, rawBody: rawBody, glossaryCount: glossaryEntries.count))
            } else {
                errorMessage = lf("dual_lang.error.prefix_fmt", error.localizedDescription)
            }
        }
    }

    private func makeDemoFallback(rawSubject: String, rawBody: String, glossaryCount: Int) -> ComposeDualLanguageSynthesisResult {
        ComposeDualLanguageAudienceEngine.buildDemoResult(
            subject: rawSubject, body: rawBody, primary: primaryLanguage, secondary: secondaryLanguage,
            tertiary: tertiaryLanguage, layout: selectedLayout, tone: selectedTone,
            recipients: detection.recipients, isMarkdown: isMarkdown, glossaryCount: glossaryCount,
            localeCode: localeCode, usedDemoFallback: true
        )
    }

    private func applyResult(_ newResult: ComposeDualLanguageSynthesisResult) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            result = newResult
            editableCombinedBody = newResult.combinedBody
        }
    }

    private func applyBodyToDraft(_ text: String, subject: String?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let split = ComposeSignatureHelper.splitBodyAndSignature(store.composeState.body, signature: store.activeComposeSignature)
        let rebuilt = ComposeSignatureHelper.rejoin(editableBody: trimmed, trailingSignatureBlock: split.trailingSignatureBlock)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.body = rebuilt
            if let subject, !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                store.composeState.subject = subject
            }
            onDraftMutated()
        }
        dismiss()
    }

    private func copyText(_ text: String, sectionId: String?) {
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(text, forType: .string)
        copiedSectionId = sectionId; copiedCombinedFeedback = (sectionId == nil)
        feedbackTask?.cancel()
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copiedSectionId = nil; copiedCombinedFeedback = false }
        }
    }

    private func pillBadge(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).lineLimit(1)
        }
        .foregroundStyle(fg).padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule(style: .continuous).fill(bg))
    }
}
