import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// 820×600 Atelier studio sheet for localizing Mail Merge drafts per recipient language,
/// inspecting deterministic `{{placeholder}}` integrity audits, verifying cultural nuance
/// via back-translation, and configuring per-recipient language overrides.
struct ComposeMailMergeAiStudioSheetView: View {
    @Bindable var store: AppStore
    let recipients: [MailMergeRecipient]
    let sourceSubject: String
    let sourceBody: String
    let batchPlan: MailMergeAiBatchPlan

    @Binding var isMultilingualMergeEnabled: Bool
    @Binding var selectedTone: MailMergeAiTone
    @Binding var localizedVariants: [MailMergeAiLanguage: MailMergeLocalizedVariant]
    @Binding var recipientLanguageOverrides: [String: MailMergeAiLanguage]
    @Binding var generatingLanguages: Set<MailMergeAiLanguage>
    @Binding var errorMessage: String?

    let onLocalizeAll: () async -> Void
    let onLocalizeLanguage: (MailMergeAiLanguage, Bool) async -> Void
    let onRefreshBackTranslation: (MailMergeAiLanguage) async -> Void
    let onLoadMultilingualDemo: () async -> Void
    let onAuditVariant: (MailMergeAiLanguage) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State var selectedLanguage: MailMergeAiLanguage
    @State var dirtyBackTranslationLanguages: Set<MailMergeAiLanguage> = []
    @State var autoRefreshBackTranslation: Bool = false
    @State var autoRefreshTask: Task<Void, Never>? = nil

    init(
        store: AppStore,
        recipients: [MailMergeRecipient],
        sourceSubject: String,
        sourceBody: String,
        batchPlan: MailMergeAiBatchPlan,
        isMultilingualMergeEnabled: Binding<Bool>,
        selectedTone: Binding<MailMergeAiTone>,
        localizedVariants: Binding<[MailMergeAiLanguage: MailMergeLocalizedVariant]>,
        recipientLanguageOverrides: Binding<[String: MailMergeAiLanguage]>,
        generatingLanguages: Binding<Set<MailMergeAiLanguage>>,
        errorMessage: Binding<String?>,
        onLocalizeAll: @escaping () async -> Void,
        onLocalizeLanguage: @escaping (MailMergeAiLanguage, Bool) async -> Void,
        onRefreshBackTranslation: @escaping (MailMergeAiLanguage) async -> Void,
        onLoadMultilingualDemo: @escaping () async -> Void,
        onAuditVariant: @escaping (MailMergeAiLanguage) -> Void
    ) {
        self.store = store
        self.recipients = recipients
        self.sourceSubject = sourceSubject
        self.sourceBody = sourceBody
        self.batchPlan = batchPlan
        self._isMultilingualMergeEnabled = isMultilingualMergeEnabled
        self._selectedTone = selectedTone
        self._localizedVariants = localizedVariants
        self._recipientLanguageOverrides = recipientLanguageOverrides
        self._generatingLanguages = generatingLanguages
        self._errorMessage = errorMessage
        self.onLocalizeAll = onLocalizeAll
        self.onLocalizeLanguage = onLocalizeLanguage
        self.onRefreshBackTranslation = onRefreshBackTranslation
        self.onLoadMultilingualDemo = onLoadMultilingualDemo
        self.onAuditVariant = onAuditVariant

        let initialLang = batchPlan.targetLanguages.first ?? batchPlan.sourceLanguage
        _selectedLanguage = State(initialValue: initialLang)
    }

    var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    var canRunAiOrDemo: Bool { isAiLive || isDemoActive }
    private var isLocalizingAny: Bool { !generatingLanguages.isEmpty }
    private var hasDraftContent: Bool {
        !sourceSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !sourceBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var glossaryCount: Int {
        TranslationGlossaryStore.shared.enabledCount
    }

    private var railLanguages: [MailMergeAiLanguage] {
        if batchPlan.targetLanguages.isEmpty {
            return [batchPlan.sourceLanguage] + MailMergeAiLanguage.allCases.filter { $0 != batchPlan.sourceLanguage }
        }
        return [batchPlan.sourceLanguage] + batchPlan.targetLanguages
    }

    private var readyTargetsCount: Int {
        batchPlan.targetLanguages.filter { localizedVariants[$0] != nil }.count
    }

    func l(_ key: String) -> String { MailMergeAiL10n.string(key, localeCode: localeCode) }
    func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = MailMergeAiL10n.resolvedLocaleCode(from: localeCode)
        return String(format: l(key), locale: Locale(identifier: resolved), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            topControlsBar
            if !canRunAiOrDemo {
                Divider().overlay(palette.borderSubtle)
                aiDisabledCard.padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
            }
            if let errorMessage, !errorMessage.isEmpty {
                Divider().overlay(palette.borderSubtle)
                errorBanner(errorMessage)
            }
            Divider().overlay(palette.borderSubtle)
            workspaceBody
            Divider().overlay(palette.borderSubtle)
            SettingsFooterBar { footerBarContent }
        }
        .frame(width: 820, height: 600)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        }
        .onChange(of: batchPlan.targetLanguages) { _, newTargets in
            if !railLanguages.contains(selectedLanguage), let first = newTargets.first {
                selectedLanguage = first
            } else if selectedLanguage == batchPlan.sourceLanguage, let first = newTargets.first {
                selectedLanguage = first
            }
        }
        .onChange(of: selectedLanguage) { _, _ in
            cancelAutoRefreshBackTranslation()
        }
        .onChange(of: autoRefreshBackTranslation) { _, enabled in
            if enabled {
                if dirtyBackTranslationLanguages.contains(selectedLanguage) {
                    scheduleAutoRefreshBackTranslationIfNeeded(for: selectedLanguage)
                }
            } else {
                cancelAutoRefreshBackTranslation()
            }
        }
        .onDisappear {
            cancelAutoRefreshBackTranslation()
        }
    }

    // MARK: - Header & Top Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("merge_ai.studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("merge_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            badgePill(
                lf("merge_ai.studio.glossary_fmt", Int64(glossaryCount)),
                fg: palette.accentPrimary,
                bg: palette.accentPrimarySoft
            )

            badgePill(
                isAiLive ? l("merge_ai.studio.live_badge") : l("merge_ai.studio.demo_badge"),
                fg: isAiLive ? palette.accentSuccess : palette.accentAi,
                bg: isAiLive ? palette.accentSuccessSoft : palette.accentAiSoft
            )

            Button(l("merge_ai.studio.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var topControlsBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                Text(l("merge_ai.tone.label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                HStack(spacing: 5) {
                    ForEach(MailMergeAiTone.allCases) { tone in
                        let selected = selectedTone == tone
                        Button {
                            selectedTone = tone
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: tone.systemImage).font(.system(size: 10, weight: .semibold))
                                Text(tone.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(selected ? .semibold : .medium)
                            }
                            .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(selected ? palette.accentAiSoft : palette.surfaceSubtle))
                            .overlay(Capsule().strokeBorder(selected ? palette.accentAi.opacity(0.42) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                        .focusEffectDisabled()
                    }
                }

                Spacer(minLength: 4)

                Button {
                    cancelAutoRefreshBackTranslation()
                    Task { await onLoadMultilingualDemo(); dirtyBackTranslationLanguages.removeAll() }
                } label: {
                    Label(l("merge_ai.source.load_multilingual_demo"), systemImage: "globe")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isLocalizingAny)
                .help(l("merge_ai.source.load_multilingual_demo_help"))

                Button {
                    cancelAutoRefreshBackTranslation()
                    Task { await onLocalizeAll(); dirtyBackTranslationLanguages.removeAll() }
                } label: {
                    HStack(spacing: 5) {
                        if isLocalizingAny {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "wand.and.stars").font(.system(size: 11, weight: .semibold))
                        }
                        Text(isLocalizingAny ? l("merge_ai.localizing_all") : l("merge_ai.localize_all"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(!canRunAiOrDemo || !hasDraftContent || batchPlan.targetLanguages.isEmpty || isLocalizingAny)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    badgePill(
                        lf("merge_ai.source_lang_fmt", batchPlan.sourceLanguage.nativeLabel),
                        fg: palette.inkPrimary,
                        bg: palette.surfaceSubtle
                    )
                    ForEach(batchPlan.targetLanguages) { lang in
                        let count = batchPlan.languageCounts[lang] ?? 0
                        badgePill(
                            "\(lang.shortCode) · \(count)",
                            fg: localizedVariants[lang] != nil ? palette.accentAi : palette.inkSecondary,
                            bg: localizedVariants[lang] != nil ? palette.accentAiSoft : palette.surfaceSubtle
                        )
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.6))
    }

    // MARK: - Split Workspace

    private var workspaceBody: some View {
        HStack(spacing: 0) {
            leftRail
                .frame(width: 248)
                .background(palette.canvasList.opacity(0.55))

            Divider().overlay(palette.borderSubtle)

            rightInspector
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvasDetail)
        }
    }

    private var leftRail: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(l("merge_ai.rail.languages_title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.top, PlumeMetrics.space3)

                ScrollView(.vertical) {
                    LazyVStack(spacing: 4) {
                        ForEach(railLanguages) { lang in
                            languageRailRow(lang)
                        }
                    }
                    .padding(.horizontal, PlumeMetrics.space2 + 2)
                    .padding(.bottom, PlumeMetrics.space2)
                }
            }
            .frame(maxHeight: .infinity)

            Divider().overlay(palette.borderSubtle)

            VStack(alignment: .leading, spacing: 6) {
                Text(l("merge_ai.overrides.title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.top, PlumeMetrics.space2 + 2)

                if recipients.isEmpty {
                    Text(l("merge_ai.overrides.empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, PlumeMetrics.space3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 4) {
                            ForEach(recipients) { recipient in
                                recipientOverrideRow(recipient)
                            }
                        }
                        .padding(.horizontal, PlumeMetrics.space2 + 2)
                        .padding(.bottom, PlumeMetrics.space2)
                    }
                }
            }
            .frame(height: 186)
        }
    }

    private func languageRailRow(_ lang: MailMergeAiLanguage) -> some View {
        let selected = selectedLanguage == lang
        let count = batchPlan.languageCounts[lang] ?? 0
        let status = variantStatus(for: lang)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedLanguage = lang
            }
        } label: {
            HStack(spacing: 8) {
                Text(lang.shortCode)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(lang.nativeLabel).plumeFont(PlumeTypography.caption)
                        .fontWeight(selected ? .semibold : .medium).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    statusBadgeForRail(status)
                }
                Spacer(minLength: 4)
                if count > 0 {
                    Text(lf("merge_ai.rail.recipients_count_fmt", Int64(count)))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(palette.surfaceCard))
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(shape.fill(selected ? palette.accentAiSoft : Color.clear))
            .overlay(shape.strokeBorder(selected ? palette.accentAi.opacity(0.38) : Color.clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func recipientOverrideRow(_ recipient: MailMergeRecipient) -> some View {
        let resolved = batchPlan.recipientLanguages[recipient.id] ?? batchPlan.sourceLanguage
        let isOverridden = recipientLanguageOverrides[recipient.id] != nil

        return HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(recipient.displayName ?? recipient.email)
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary).lineLimit(1)
                if recipient.displayName != nil {
                    Text(recipient.email).font(.system(size: 10)).foregroundStyle(palette.inkTertiary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Menu {
                Button(l("merge_ai.overrides.auto")) { recipientLanguageOverrides.removeValue(forKey: recipient.id) }
                Divider()
                ForEach(MailMergeAiLanguage.allCases) { lang in
                    Button("\(lang.shortCode) · \(lang.nativeLabel)") { recipientLanguageOverrides[recipient.id] = lang }
                }
            } label: {
                Text(resolved.shortCode)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(isOverridden ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 6).padding(.vertical, 2.5)
                    .background(Capsule().fill(isOverridden ? palette.accentAiSoft : palette.surfaceCard))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle.opacity(0.6)))
    }

    // MARK: - Right Dual-Pane Inspector

    @ViewBuilder
    private var rightInspector: some View {
        if selectedLanguage == batchPlan.sourceLanguage {
            sourceInspectorView
        } else if let variant = localizedVariants[selectedLanguage] {
            localizedVariantInspector(variant)
        } else {
            unlocalizedPromptView
        }
    }

    private var sourceInspectorView: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: 8) {
                    badgePill(l("merge_ai.status.source"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    Text(batchPlan.sourceLanguage.nativeLabel)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    if let firstTarget = batchPlan.targetLanguages.first {
                        Button(l("merge_ai.inspector.select_first_target")) {
                            selectedLanguage = firstTarget
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    }
                }

                Text(lf("merge_ai.inspector.source_desc", batchPlan.sourceLanguage.nativeLabel))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                VStack(alignment: .leading, spacing: 8) {
                    Text(l("merge_ai.inspector.subject_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                    Text(sourceSubject.isEmpty ? "—" : sourceSubject)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Divider().overlay(palette.borderSubtle)

                    Text(l("merge_ai.inspector.body_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                    Text(sourceBody.isEmpty ? "—" : sourceBody)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(PlumeMetrics.space3)
                .background(shape.fill(palette.surfaceCard))
                .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var unlocalizedPromptView: some View {
        let isBusy = generatingLanguages.contains(selectedLanguage)
        return VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                Circle().fill(palette.accentAiSoft).frame(width: 46, height: 46)
                if isBusy {
                    ProgressView().controlSize(.regular)
                } else {
                    Image(systemName: "globe")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                }
            }
            Text(l("merge_ai.inspector.not_generated_title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(lf("merge_ai.inspector.not_generated_subtitle", selectedLanguage.nativeLabel))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            Text(selectedLanguage.culturalNote(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            Button(lf("merge_ai.inspector.generate_this", selectedLanguage.nativeLabel)) {
                let lang = selectedLanguage
                cancelAutoRefreshBackTranslation()
                Task { await onLocalizeLanguage(lang, false); dirtyBackTranslationLanguages.remove(lang) }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
            .disabled(!canRunAiOrDemo || !hasDraftContent || isBusy)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space5)
    }

    private func localizedVariantInspector(_ variant: MailMergeLocalizedVariant) -> some View {
        let isBusy = generatingLanguages.contains(selectedLanguage)
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 8) {
                placeholderAuditPill(variant.placeholderAudit)
                Spacer(minLength: 4)
                if variant.glossaryAppliedCount > 0 {
                    badgePill(
                        lf("merge_ai.inspector.glossary_applied_fmt", Int64(variant.glossaryAppliedCount)),
                        fg: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                }
                if variant.fromCache {
                    badgePill(l("merge_ai.status.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }
                Button {
                    let lang = selectedLanguage
                    cancelAutoRefreshBackTranslation()
                    Task { await onLocalizeLanguage(lang, true); dirtyBackTranslationLanguages.remove(lang) }
                } label: {
                    HStack(spacing: 4) {
                        if isBusy { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10, weight: .semibold)) }
                        Text(l("merge_ai.relocalize"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: variant.placeholderAudit.isValid ? .secondary : .primary, compact: true))
                .disabled(!canRunAiOrDemo || !hasDraftContent || isBusy)
            }

            Text(selectedLanguage.culturalNote(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(l("merge_ai.inspector.localized_editor"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)

                    TextField(
                        l("merge_ai.inspector.subject_label"),
                        text: Binding(
                            get: { localizedVariants[selectedLanguage]?.localizedSubject ?? "" },
                            set: { newValue in
                                guard localizedVariants[selectedLanguage]?.localizedSubject != newValue else { return }
                                localizedVariants[selectedLanguage]?.localizedSubject = newValue
                                handleLocalizedVariantEdited(for: selectedLanguage)
                            }
                        )
                    )
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)

                    TextEditor(
                        text: Binding(
                            get: { localizedVariants[selectedLanguage]?.localizedBody ?? "" },
                            set: { newValue in
                                guard localizedVariants[selectedLanguage]?.localizedBody != newValue else { return }
                                localizedVariants[selectedLanguage]?.localizedBody = newValue
                                handleLocalizedVariantEdited(for: selectedLanguage)
                            }
                        )
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .padding(PlumeMetrics.space2 + 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(cardShape.fill(palette.surfaceCard))
                .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

                backTranslationPane(for: variant)
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Helpers & Footer

    private func variantStatus(for lang: MailMergeAiLanguage) -> MailMergeVariantStatus {
        if lang == batchPlan.sourceLanguage { return .source }
        if generatingLanguages.contains(lang) { return .generating }
        guard let variant = localizedVariants[lang] else { return .pending }
        if !variant.placeholderAudit.isValid { return .warning }
        return variant.fromCache ? .cached : .ready
    }

    @ViewBuilder
    private func statusBadgeForRail(_ status: MailMergeVariantStatus) -> some View {
        switch status {
        case .source:
            Text(l("merge_ai.status.source")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary)
        case .generating:
            Text(l("merge_ai.status.generating")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentAi)
        case .ready:
            Text(l("merge_ai.status.ready")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentSuccess)
        case .cached:
            Text(l("merge_ai.status.cached")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary)
        case .warning:
            Text(l("merge_ai.status.warning")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning)
        case .pending:
            Text(l("merge_ai.status.pending")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
        case .failed:
            Text(l("merge_ai.status.failed")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentDanger)
        }
    }

    private func placeholderAuditPill(_ audit: MailMergePlaceholderAudit) -> some View {
        if audit.expectedKeys.isEmpty {
            return badgePill(l("merge_ai.audit.none"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
        if audit.isValid {
            return badgePill(
                lf("merge_ai.audit.valid_fmt", Int64(audit.expectedKeys.count), Int64(audit.expectedKeys.count)),
                fg: palette.accentSuccess,
                bg: palette.accentSuccessSoft
            )
        }
        if !audit.missingKeys.isEmpty {
            let formatted = audit.missingKeys.map { "{{\($0)}}" }.joined(separator: ", ")
            return badgePill(lf("merge_ai.audit.missing_fmt", formatted), fg: palette.accentWarning, bg: palette.accentWarningSoft)
        }
        let formatted = audit.unexpectedKeys.map { "{{\($0)}}" }.joined(separator: ", ")
        return badgePill(lf("merge_ai.audit.unexpected_fmt", formatted), fg: palette.accentWarning, bg: palette.accentWarningSoft)
    }

    func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }

    private var aiDisabledCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            VStack(alignment: .leading, spacing: 2) {
                Text(l("merge_ai.disabled.title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("merge_ai.disabled.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("merge_ai.disabled.open_settings")) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.accentWarningSoft.opacity(0.65)))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.accentDangerSoft)
    }

    private var footerBarContent: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Toggle(isOn: $isMultilingualMergeEnabled) {
                Text(l("merge_ai.studio.enable_toggle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(localizedVariants.isEmpty)

            Text(lf("merge_ai.studio.ready_summary_fmt", Int64(readyTargetsCount), Int64(batchPlan.targetLanguages.count)))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

            Spacer()

            Button(l("merge_ai.studio.apply_enable")) {
                if !localizedVariants.isEmpty {
                    isMultilingualMergeEnabled = true
                }
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
        }
    }
}
