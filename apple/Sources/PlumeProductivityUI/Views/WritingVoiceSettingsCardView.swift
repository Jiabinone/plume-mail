import AppKit
import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Compact Plume Atelier card in `Settings -> AI` summarizing the user's
/// Personal Bilingual Writing Voice & Style DNA profile and launching the 3-tab Studio.
package struct WritingVoiceSettingsCardView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @State private var voiceStore = WritingVoiceDnaStore.shared
    @State private var showStudioSheet: Bool = false

    package init(store: AppStore) {
        self.store = store
    }

    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var locale: String { store.effectiveLocaleCode }

    private func t(_ key: String) -> String {
        WritingVoiceDnaL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = WritingVoiceDnaL10n.resolvedLocaleCode(from: locale)
        return String(format: t(key), locale: Locale(identifier: resolved), arguments: args)
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { voiceStore.profile.isEnabled },
            set: { voiceStore.setEnabled($0) }
        )
    }

    package var body: some View {
        let profile = voiceStore.profile
        SettingsSectionCard(
            title: t("card.title"),
            footer: t("card.footer"),
            headerAccessory: {
                headerBadges(profile: profile)
            }
        ) {
            Text(t("card.description"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            SettingsRowDivider()

            SettingsToggleRow(label: t("card.toggle"), isOn: enabledBinding)

            SettingsRowDivider()

            profileSummaryStrip(profile: profile)

            SettingsRowDivider()

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    showStudioSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(t("card.action.open_studio"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()

                Button {
                    copyStyleDirective(profile: profile)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 11, weight: .semibold))
                        Text(t("card.action.copy_directive"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                Spacer(minLength: 0)
            }
        }
        .task(id: "\(isDemoActive)-\(locale)") {
            voiceStore.configureForMode(isDemo: isDemoActive, localeCode: locale)
        }
        .sheet(isPresented: $showStudioSheet) {
            WritingVoiceDnaStudioSheetView(store: store)
        }
    }

    private func headerBadges(profile: WritingVoiceProfile) -> some View {
        HStack(spacing: 6) {
            if isDemoActive {
                Text(t("card.badge.demo"))
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.accentWarningSoft))
            }

            HStack(spacing: 4) {
                Circle()
                    .fill(profile.isEnabled ? palette.accentSuccess : palette.inkTertiary)
                    .frame(width: 6, height: 6)
                Text(t(profile.isEnabled ? "card.badge.active" : "card.badge.paused"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
            }
            .foregroundStyle(profile.isEnabled ? palette.accentSuccess : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(profile.isEnabled ? palette.accentSuccessSoft : palette.surfaceSubtle))
        }
    }

    private func profileSummaryStrip(profile: WritingVoiceProfile) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "person.text.rectangle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(profile.profileName)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }

            Text(profile.summary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    metricPill(
                        tf("card.pill.direct", Int64(profile.traits.directness)),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                    metricPill(
                        tf("card.pill.concise", Int64(profile.traits.conciseness)),
                        fg: palette.accentAi,
                        bg: palette.accentAiSoft
                    )
                    metricPill(
                        tf("card.pill.warmth", Int64(profile.traits.warmth)),
                        fg: palette.inkSecondary,
                        bg: palette.surfaceCard
                    )
                    metricPill(
                        tf("card.pill.cliches", Int64(profile.activeClicheCount)),
                        fg: palette.accentWarning,
                        bg: palette.accentWarningSoft
                    )
                    metricPill(
                        tf("card.pill.personas", Int64(profile.languagePersonas.count)),
                        fg: palette.accentSuccess,
                        bg: palette.accentSuccessSoft
                    )
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func metricPill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.keycap)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(bg))
    }

    private func copyStyleDirective(profile: WritingVoiceProfile) {
        let target = TranslationTargetLanguage.from(code: store.settings.ai.targetLanguage)
        let directive = WritingVoiceDnaEngine.compileStyleDirective(
            profile: profile,
            targetLanguage: target,
            localeCode: locale
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(directive, forType: .string)
        store.showActionToast(t("card.toast.copied_directive"))
    }
}

// MARK: - Studio Subviews (Shared within Owned Views)

struct WritingVoicePersonasTabView: View {
    @Bindable var voiceStore: WritingVoiceDnaStore
    @Binding var selectedLanguage: TranslationTargetLanguage
    let locale: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func t(_ key: String) -> String { WritingVoiceDnaL10n.string(key, localeCode: locale) }

    private var activePersona: WritingVoiceLanguagePersona {
        voiceStore.profile.persona(for: selectedLanguage)
            ?? WritingVoiceLanguagePersona(
                id: selectedLanguage.rawValue,
                languageCode: selectedLanguage.rawValue,
                registerLabel: "",
                preferredGreeting: "",
                preferredClosing: "",
                culturalRule: ""
            )
    }

    private func updateSelectedPersona(_ mutate: (inout WritingVoiceLanguagePersona) -> Void) {
        var copy = activePersona
        mutate(&copy)
        voiceStore.updatePersona(copy)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let compiled = WritingVoiceDnaEngine.compileStyleDirective(
            profile: voiceStore.profile,
            targetLanguage: selectedLanguage,
            localeCode: locale
        )
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(t("personas.banner.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(t("personas.banner.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(TranslationTargetLanguage.allCases) { lang in
                                let selected = selectedLanguage == lang
                                Button {
                                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                        selectedLanguage = lang
                                    }
                                } label: {
                                    Text(lang.nativeName)
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(selected ? .semibold : .medium)
                                        .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6)
                                        .background(Capsule().fill(selected ? palette.accentAiSoft : palette.surfaceCard))
                                        .overlay(Capsule().strokeBorder(selected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .focusEffectDisabled()
                            }
                        }
                        .padding(.top, 4)
                    }
                }

                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    HStack(spacing: PlumeMetrics.space3) {
                        personaField(t("personas.field.register"), placeholder: t("personas.field.register_ph"), text: Binding(
                            get: { activePersona.registerLabel },
                            set: { val in updateSelectedPersona { $0.registerLabel = val } }
                        ))
                        personaField(t("personas.field.greeting"), placeholder: t("personas.field.greeting_ph"), text: Binding(
                            get: { activePersona.preferredGreeting },
                            set: { val in updateSelectedPersona { $0.preferredGreeting = val } }
                        ))
                        personaField(t("personas.field.closing"), placeholder: t("personas.field.closing_ph"), text: Binding(
                            get: { activePersona.preferredClosing },
                            set: { val in updateSelectedPersona { $0.preferredClosing = val } }
                        ))
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text(t("personas.field.cultural_rule"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                        TextEditor(text: Binding(
                            get: { activePersona.culturalRule },
                            set: { val in updateSelectedPersona { $0.culturalRule = val } }
                        ))
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.inkPrimary)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(minHeight: 86, maxHeight: 110)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                }
                .padding(PlumeMetrics.space3)
                .background(shape.fill(palette.surfaceCard))
                .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))

                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    Text(t("personas.preview.title"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    Text(compiled)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .padding(PlumeMetrics.space3)
                .background(shape.fill(palette.surfaceCard))
                .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func personaField(_ title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            SettingsInputField(placeholder: placeholder, text: text)
        }
    }
}

struct WritingVoiceSandboxTabView: View {
    @Binding var sandboxDraft: String
    @Binding var sandboxTarget: TranslationTargetLanguage
    @Binding var calibrationResult: WritingVoiceCalibrationResult?
    let isCalibrating: Bool
    let locale: String
    let onRunCalibration: () -> Void
    let onCopyOutput: (WritingVoiceCalibrationResult) -> Void
    let onOpenCompose: (WritingVoiceCalibrationResult) -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String { WritingVoiceDnaL10n.string(key, localeCode: locale) }
    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = WritingVoiceDnaL10n.resolvedLocaleCode(from: locale)
        return String(format: t(key), locale: Locale(identifier: resolved), arguments: args)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                inputCard
                if let result = calibrationResult {
                    resultCard(result)
                } else {
                    emptyCard
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var inputCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let presets = WritingVoiceDnaEngine.sandboxPresets()
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(t("sandbox.presets.label"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(presets) { preset in
                            Button {
                                sandboxDraft = preset.sourceDraft
                                sandboxTarget = preset.defaultTarget
                                calibrationResult = nil
                            } label: {
                                Text(preset.localizedTitle(localeCode: locale))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.accentAi)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(palette.accentAiSoft.opacity(0.75)))
                            }
                            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                            .focusEffectDisabled()
                        }
                    }
                }
                Spacer(minLength: 8)
                Text(t("sandbox.target_lang"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $sandboxTarget) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .frame(width: 130)
            }

            Text(t("sandbox.input.label"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            TextEditor(text: $sandboxDraft)
                .font(.system(size: 12.5))
                .foregroundStyle(palette.inkPrimary)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(minHeight: 102, maxHeight: 128)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            HStack {
                Spacer(minLength: 0)
                Button(action: onRunCalibration) {
                    HStack(spacing: 6) {
                        if isCalibrating {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        Text(t(isCalibrating ? "sandbox.running" : "sandbox.run_btn"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isCalibrating || sandboxDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .focusEffectDisabled()
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func resultCard(_ result: WritingVoiceCalibrationResult) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space2) {
                pill(tf("sandbox.result.match_score", Int64(result.voiceMatchScore)), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                pill(
                    t(result.usedDemoFallback ? "sandbox.result.badge_demo" : "sandbox.result.badge_ai"),
                    fg: result.usedDemoFallback ? palette.accentWarning : palette.accentAi,
                    bg: result.usedDemoFallback ? palette.accentWarningSoft : palette.accentAiSoft
                )
                Spacer(minLength: 4)
                Button { onCopyOutput(result) } label: {
                    Label(t("sandbox.result.copy_output"), systemImage: "doc.on.doc")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                Button { onOpenCompose(result) } label: {
                    Label(t("sandbox.result.open_compose"), systemImage: "square.and.pencil")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()
            }

            HStack(spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(t("sandbox.result.cliches_stripped"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                    if result.clichesEliminated.isEmpty {
                        Text(t("sandbox.result.no_cliches_found"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 5) {
                                ForEach(result.clichesEliminated, id: \.self) { phrase in
                                    Text(phrase)
                                        .plumeFont(PlumeTypography.keycap)
                                        .foregroundStyle(palette.accentDanger)
                                        .strikethrough(true, color: palette.accentDanger)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(Capsule().fill(palette.accentDangerSoft))
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 4) {
                    Text(t("sandbox.result.signals_applied"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            ForEach(result.styleSignalsApplied, id: \.self) { sig in
                                pill(sig, fg: palette.accentAi, bg: palette.accentAiSoft)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(t("sandbox.result.output_pane")) · \(result.targetLanguage.nativeName)")
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.accentPrimary)
                    if !result.rewrittenSubject.isEmpty {
                        Text("\(t("sandbox.result.subject_label")) \(result.rewrittenSubject)")
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                    }
                    Text(result.rewrittenBody)
                        .plumeFont(PlumeTypography.body)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                VStack(alignment: .leading, spacing: 6) {
                    Text(t("sandbox.result.back_pane"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    Text(result.backTranslation)
                        .plumeFont(PlumeTypography.body)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            if !result.rationale.isEmpty {
                Text(result.rationale)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var emptyCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "waveform.and.magnifyingglass")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(palette.accentAi)
            Text(t("sandbox.empty.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(t("sandbox.empty.subtitle"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.keycap)
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(bg))
    }
}
