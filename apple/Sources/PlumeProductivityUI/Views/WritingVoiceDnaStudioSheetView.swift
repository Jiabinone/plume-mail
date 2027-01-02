import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// 3-Tab Personal Bilingual Writing Voice & Style DNA Studio Sheet (860×640).
package struct WritingVoiceDnaStudioSheetView: View {
    @Bindable package var store: AppStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette

    @State private var voiceStore = WritingVoiceDnaStore.shared
    @State private var activeTab: WritingVoiceStudioTab = .dna

    // Tab 1: DNA & Miner state
    @State private var isExtracting: Bool = false
    @State private var newOpeningText: String = ""
    @State private var newClosingText: String = ""
    @State private var newHabitText: String = ""
    @State private var newClichePhrase: String = ""
    @State private var newClicheReplacement: String = ""
    @State private var newClicheLang: String = "en"

    // Tab 2: Personas state
    @State private var selectedPersonaLanguage: TranslationTargetLanguage = .en

    // Tab 3: Sandbox state
    @State private var sandboxDraft: String = WritingVoiceDnaEngine.sandboxPresets().first?.sourceDraft ?? ""
    @State private var sandboxTarget: TranslationTargetLanguage = WritingVoiceDnaEngine.sandboxPresets().first?.defaultTarget ?? .en
    @State private var isCalibrating: Bool = false
    @State private var calibrationResult: WritingVoiceCalibrationResult? = nil

    // Shared feedback
    @State private var statusBanner: String? = nil
    @State private var errorBanner: String? = nil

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

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            Group {
                switch activeTab {
                case .dna:
                    dnaTabBody
                case .personas:
                    WritingVoicePersonasTabView(
                        voiceStore: voiceStore,
                        selectedLanguage: $selectedPersonaLanguage,
                        locale: locale
                    )
                case .sandbox:
                    WritingVoiceSandboxTabView(
                        sandboxDraft: $sandboxDraft,
                        sandboxTarget: $sandboxTarget,
                        calibrationResult: $calibrationResult,
                        isCalibrating: isCalibrating,
                        locale: locale,
                        onRunCalibration: { Task { await runCalibrationSandbox() } },
                        onCopyOutput: { copyCalibrationOutput($0) },
                        onOpenCompose: { openResultInCompose($0) }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            SettingsFooterBar {
                footerContent
            }
        }
        .frame(width: 860, height: 640)
        .background(palette.canvasDetail)
        .task(id: "\(isDemoActive)-\(locale)") {
            voiceStore.configureForMode(isDemo: isDemoActive, localeCode: locale)
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(t("studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(t("studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Picker("", selection: $activeTab) {
                Text(t("studio.tab.dna")).tag(WritingVoiceStudioTab.dna)
                Text(t("studio.tab.personas")).tag(WritingVoiceStudioTab.personas)
                Text(t("studio.tab.sandbox")).tag(WritingVoiceStudioTab.sandbox)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 340)

            Button(t("studio.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Tab 1: Voice DNA & Sent-Mail Miner

    private var dnaTabBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                minerBannerCard
                identityAndTraitsCard
                habitsAndPhrasesCard
                clichesBlocklistCard
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var minerBannerCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(t("dna.miner.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                }
                Text(t("dna.miner.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                voiceStore.resetToDefault(localeCode: locale)
                errorBanner = nil
                statusBanner = t("dna.miner.reset_ok")
            } label: {
                Text(t("dna.miner.reset_btn"))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()

            Button {
                Task { await extractVoiceFromSentMail() }
            } label: {
                HStack(spacing: 6) {
                    if isExtracting {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    Text(t(isExtracting ? "dna.miner.extracting" : "dna.miner.extract_btn"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isExtracting)
            .focusEffectDisabled()
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.45 : 0.6)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1))
    }

    private var identityAndTraitsCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            Text(t("dna.identity.section"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            HStack(spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(t("dna.identity.name"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    SettingsInputField(
                        placeholder: t("dna.identity.name_placeholder"),
                        text: Binding(
                            get: { voiceStore.profile.profileName },
                            set: { voiceStore.updateProfileName($0) }
                        )
                    )
                }
                .frame(width: 260)

                VStack(alignment: .leading, spacing: 4) {
                    Text(t("dna.identity.summary"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    SettingsInputField(
                        placeholder: t("dna.identity.summary_placeholder"),
                        text: Binding(
                            get: { voiceStore.profile.summary },
                            set: { voiceStore.updateSummary($0) }
                        )
                    )
                }
            }

            SettingsRowDivider()

            Text(t("dna.traits.section"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: PlumeMetrics.space4),
                    GridItem(.flexible(), spacing: PlumeMetrics.space4),
                ],
                spacing: PlumeMetrics.space3
            ) {
                traitSlider(
                    title: t("dna.trait.directness"),
                    hint: t("dna.trait.directness_hint"),
                    value: Binding(
                        get: { Double(voiceStore.profile.traits.directness) },
                        set: {
                            var next = voiceStore.profile.traits
                            next.directness = Int($0.rounded())
                            voiceStore.updateTraits(next)
                        }
                    )
                )
                traitSlider(
                    title: t("dna.trait.warmth"),
                    hint: t("dna.trait.warmth_hint"),
                    value: Binding(
                        get: { Double(voiceStore.profile.traits.warmth) },
                        set: {
                            var next = voiceStore.profile.traits
                            next.warmth = Int($0.rounded())
                            voiceStore.updateTraits(next)
                        }
                    )
                )
                traitSlider(
                    title: t("dna.trait.conciseness"),
                    hint: t("dna.trait.conciseness_hint"),
                    value: Binding(
                        get: { Double(voiceStore.profile.traits.conciseness) },
                        set: {
                            var next = voiceStore.profile.traits
                            next.conciseness = Int($0.rounded())
                            voiceStore.updateTraits(next)
                        }
                    )
                )
                traitSlider(
                    title: t("dna.trait.formality"),
                    hint: t("dna.trait.formality_hint"),
                    value: Binding(
                        get: { Double(voiceStore.profile.traits.formality) },
                        set: {
                            var next = voiceStore.profile.traits
                            next.formality = Int($0.rounded())
                            voiceStore.updateTraits(next)
                        }
                    )
                )
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func traitSlider(title: String, hint: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 4)
                Text("\(Int(value.wrappedValue.rounded()))%")
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(palette.accentPrimary)
            }
            Slider(value: value, in: 0...100, step: 1)
                .controlSize(.small)
            Text(hint)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
        }
    }

    private var habitsAndPhrasesCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            Text(t("dna.habits.section"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                phraseChipColumn(
                    title: t("dna.habits.openings"),
                    items: voiceStore.profile.preferredOpenings,
                    placeholder: t("dna.habits.add_opening_ph"),
                    inputText: $newOpeningText,
                    onAdd: {
                        voiceStore.addOpening(newOpeningText)
                        newOpeningText = ""
                    },
                    onRemove: { voiceStore.removeOpening($0) }
                )

                phraseChipColumn(
                    title: t("dna.habits.closings"),
                    items: voiceStore.profile.preferredClosings,
                    placeholder: t("dna.habits.add_closing_ph"),
                    inputText: $newClosingText,
                    onAdd: {
                        voiceStore.addClosing(newClosingText)
                        newClosingText = ""
                    },
                    onRemove: { voiceStore.removeClosing($0) }
                )
            }

            SettingsRowDivider()

            VStack(alignment: .leading, spacing: 6) {
                Text(t("dna.habits.structural"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)

                ForEach(voiceStore.profile.structuralHabits, id: \.self) { habit in
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.accentSuccess)
                        Text(habit)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer(minLength: 4)
                        Button {
                            voiceStore.removeStructuralHabit(habit)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }

                HStack(spacing: 6) {
                    SettingsInputField(
                        placeholder: t("dna.habits.add_habit_ph"),
                        text: $newHabitText,
                        commitOnBlur: false,
                        onCommit: {
                            voiceStore.addStructuralHabit(newHabitText)
                            newHabitText = ""
                        }
                    )
                    Button(t("dna.habits.add_btn")) {
                        voiceStore.addStructuralHabit(newHabitText)
                        newHabitText = ""
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(newHabitText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func phraseChipColumn(
        title: String,
        items: [String],
        placeholder: String,
        inputText: Binding<String>,
        onAdd: @escaping () -> Void,
        onRemove: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(items, id: \.self) { item in
                        HStack(spacing: 4) {
                            Text(item)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkPrimary)
                            Button {
                                onRemove(item)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(palette.inkTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(palette.surfaceSubtle))
                        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                }
            }

            HStack(spacing: 6) {
                SettingsInputField(
                    placeholder: placeholder,
                    text: inputText,
                    commitOnBlur: false,
                    onCommit: onAdd
                )
                Button(t("dna.habits.add_btn"), action: onAdd)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(inputText.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var clichesBlocklistCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(t("dna.cliches.section"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Text(t("dna.cliches.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }

            HStack(spacing: 6) {
                SettingsInputField(placeholder: t("dna.cliches.phrase_ph"), text: $newClichePhrase, commitOnBlur: false)
                    .frame(width: 220)
                SettingsInputField(placeholder: t("dna.cliches.replace_ph"), text: $newClicheReplacement, commitOnBlur: false)
                Picker("", selection: $newClicheLang) {
                    Text("EN").tag("en")
                    Text("中文").tag("zh-Hans")
                    Text("日本語").tag("ja")
                    Text(t("dna.cliches.lang_all")).tag("all")
                }
                .labelsHidden()
                .frame(width: 84)

                Button(t("dna.cliches.add_btn")) {
                    voiceStore.addCliche(
                        phrase: newClichePhrase,
                        replacementHint: newClicheReplacement,
                        languageCode: newClicheLang
                    )
                    newClichePhrase = ""
                    newClicheReplacement = ""
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(newClichePhrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            VStack(spacing: 6) {
                ForEach(voiceStore.profile.bannedCliches) { rule in
                    HStack(spacing: 8) {
                        Toggle("", isOn: Binding(
                            get: { rule.isEnabled },
                            set: { _ in voiceStore.toggleCliche(id: rule.id) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)

                        Text(rule.phrase)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.medium)
                            .foregroundStyle(rule.isEnabled ? palette.accentDanger : palette.inkTertiary)
                            .strikethrough(rule.isEnabled, color: palette.accentDanger.opacity(0.65))

                        Text(rule.languageCode.uppercased())
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.surfaceSubtle))

                        if !rule.replacementHint.isEmpty {
                            Text("\(t("dna.cliches.instead_of")) \(rule.replacementHint)")
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 4)

                        Button {
                            voiceStore.removeCliche(id: rule.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer Bar

    @ViewBuilder
    private var footerContent: some View {
        if let err = errorBanner {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(palette.accentDanger)
            Text(err)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(1)
        } else if let ok = statusBanner {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(palette.accentSuccess)
            Text(ok)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentSuccess)
                .lineLimit(1)
        } else {
            Text(t(isDemoActive ? "studio.footer.demo_hint" : "studio.footer.saved_hint"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
            if voiceStore.profile.extractedSampleCount > 0 {
                Text("·")
                    .foregroundStyle(palette.inkTertiary)
                Text(tf("studio.footer.samples_count", Int64(voiceStore.profile.extractedSampleCount)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
        }

        Spacer(minLength: PlumeMetrics.space2)

        Button {
            let directive = WritingVoiceDnaEngine.compileStyleDirective(
                profile: voiceStore.profile,
                targetLanguage: activeTab == .sandbox ? sandboxTarget : selectedPersonaLanguage,
                localeCode: locale
            )
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(directive, forType: .string)
            errorBanner = nil
            statusBanner = t("studio.footer.directive_copied")
        } label: {
            Label(t("card.action.copy_directive"), systemImage: "doc.on.doc")
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
        .focusEffectDisabled()

        Button(t("studio.done")) {
            dismiss()
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .primary))
        .focusEffectDisabled()
    }

    // MARK: - Actions & AI Bridge

    private func makeAiCompletionFn() -> WritingVoiceCompleteTextFn {
        let client = store.client
        return { system, prompt, scenario, outputLanguage, responseFormat in
            let res = try await client.aiCompleteText(
                system: system,
                prompt: prompt,
                scenario: scenario,
                outputLanguage: outputLanguage,
                responseFormat: responseFormat
            )
            return res.text
        }
    }

    private func extractVoiceFromSentMail() async {
        isExtracting = true
        errorBanner = nil
        statusBanner = nil
        defer { isExtracting = false }

        var samples = await loadSentExtractionSamples()
        if samples.isEmpty && isDemoActive {
            samples = WritingVoiceDnaEngine.demoSentSamples(localeCode: locale)
        }

        do {
            let updated = try await WritingVoiceDnaEngine.extractVoiceDna(
                samples: samples,
                currentProfile: voiceStore.profile,
                aiEnabled: store.settings.ai.enabled,
                isDemo: isDemoActive,
                localeCode: locale,
                completeText: makeAiCompletionFn()
            )
            voiceStore.updateProfile(updated)
            statusBanner = tf("dna.miner.extracted_ok", Int64(updated.extractedSampleCount))
        } catch WritingVoiceEngineError.noSamples {
            errorBanner = t("error.no_samples")
        } catch WritingVoiceEngineError.aiDisabled {
            errorBanner = t("error.ai_disabled")
        } catch WritingVoiceEngineError.malformedPayload {
            errorBanner = t("error.malformed_payload")
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    private func loadSentExtractionSamples() async -> [WritingVoiceExtractionSample] {
        var collected: [MessageSummary] = []
        if let sentSmart = try? await store.client.listMessages(smartFolder: .sent, limit: 12), !sentSmart.isEmpty {
            collected = sentSmart
        } else if let sentFolder = try? await store.client.listMessages(accountId: nil, folder: "Sent", limit: 12), !sentFolder.isEmpty {
            collected = sentFolder
        } else {
            let ownAddresses = Set(store.accounts.map { $0.email.address.lowercased() })
            collected = store.messages.filter { msg in
                msg.folderPath.localizedCaseInsensitiveContains("sent")
                    || ownAddresses.contains(msg.from.address.lowercased())
            }
        }

        return collected.prefix(12).map { msg in
            let recipient = msg.to.map(\.displayLabel).joined(separator: ", ")
            return WritingVoiceExtractionSample(
                subject: msg.subject,
                snippet: msg.snippet,
                recipientHint: recipient
            )
        }
    }

    private func runCalibrationSandbox() async {
        isCalibrating = true
        errorBanner = nil
        statusBanner = nil
        defer { isCalibrating = false }

        do {
            let res = try await WritingVoiceDnaEngine.calibrateDraft(
                draft: sandboxDraft,
                targetLanguage: sandboxTarget,
                profile: voiceStore.profile,
                nativeLocaleCode: locale,
                aiEnabled: store.settings.ai.enabled,
                isDemo: isDemoActive,
                completeText: makeAiCompletionFn()
            )
            calibrationResult = res
        } catch WritingVoiceEngineError.emptyDraft {
            errorBanner = t("error.empty_draft")
        } catch WritingVoiceEngineError.aiDisabled {
            errorBanner = t("error.ai_disabled")
        } catch WritingVoiceEngineError.malformedPayload {
            errorBanner = t("error.malformed_payload")
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    private func copyCalibrationOutput(_ result: WritingVoiceCalibrationResult) {
        let content = result.rewrittenSubject.isEmpty
            ? result.rewrittenBody
            : "\(result.rewrittenSubject)\n\n\(result.rewrittenBody)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
        errorBanner = nil
        statusBanner = t("sandbox.result.copied_output")
    }

    private func openResultInCompose(_ result: WritingVoiceCalibrationResult) {
        store.prepareNewCompose()
        store.composeState.subject = result.rewrittenSubject
        store.composeState.body = result.rewrittenBody
        store.composeState.suggestedTranslateLanguage = result.targetLanguage
        openWindow(id: "compose")
        store.showActionToast(t("sandbox.result.opened_compose"))
        dismiss()
    }
}
