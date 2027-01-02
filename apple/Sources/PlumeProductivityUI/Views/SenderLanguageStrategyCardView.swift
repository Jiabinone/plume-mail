import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Collapsible per-sender cross-language translation, tone, reply language,
/// and cultural etiquette studio card rendered inside `SenderDossierPopover`.
struct SenderLanguageStrategyCardView: View {
    @Bindable var store: AppStore
    let senderAddr: String
    let adoptionVersion: Int

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var profile: SenderLanguageProfile
    @State private var isExpanded: Bool = false
    @State private var etiquetteDraft: String = ""
    @FocusState private var isEtiquetteFocused: Bool

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    private var normalizedAddr: String {
        SenderRelationshipEngine.normalizeEmail(senderAddr)
    }

    private var matchingSelectedDetail: MessageDetail? {
        guard let detail = store.selectedDetail else { return nil }
        let fromNorm = SenderRelationshipEngine.normalizeEmail(detail.summary.from.address)
        return fromNorm == normalizedAddr ? detail : nil
    }

    init(store: AppStore, senderAddr: String, adoptionVersion: Int) {
        self.store = store
        self.senderAddr = senderAddr
        self.adoptionVersion = adoptionVersion
        let initial = SenderLanguageProfileStore.shared.profile(for: senderAddr)
        _profile = State(initialValue: initial)
        _etiquetteDraft = State(initialValue: initial.culturalEtiquetteNote)
        _isExpanded = State(initialValue: initial.isCustomized)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        VStack(alignment: .leading, spacing: 8) {
            headerRow

            if isExpanded {
                controlsBody
            } else if !profile.isCustomized {
                Text(l("strategy.summary.global"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(
            shape.strokeBorder(
                profile.isCustomized
                    ? palette.accentPrimary.opacity(palette.isDark ? 0.30 : 0.22)
                    : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .onAppear {
            syncFromStore(expandIfCustomized: true)
        }
        .onChange(of: normalizedAddr) { _, _ in
            syncFromStore(expandIfCustomized: true)
        }
        .onChange(of: adoptionVersion) { _, _ in
            syncFromStore(expandIfCustomized: true)
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isExpanded = true
            }
        }
        .onChange(of: isEtiquetteFocused) { wasFocused, nowFocused in
            if wasFocused && !nowFocused {
                commitEtiquetteDraftIfNeeded()
            }
        }
        .onDisappear {
            commitEtiquetteDraftIfNeeded()
        }
    }

    // MARK: - Header

    private var headerRow: some View {
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "character.book.closed.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(profile.isCustomized ? palette.accentPrimary : palette.inkTertiary)

                Text(l("strategy.card.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(l(profile.isCustomized ? "strategy.badge.customized" : "strategy.badge.global"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(profile.isCustomized ? palette.accentPrimary : palette.inkTertiary)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill(profile.isCustomized ? palette.accentPrimarySoft : palette.surfaceCard)
                    )
                    .fixedSize()

                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    // MARK: - Controls

    private var controlsBody: some View {
        VStack(alignment: .leading, spacing: 9) {
            labeledPicker(
                title: l("strategy.field.translate_target"),
                selection: Binding(
                    get: { profile.preferredTranslationTarget ?? "" },
                    set: { newCode in
                        profile.preferredTranslationTarget = newCode.isEmpty ? nil : newCode
                        persistProfile()
                    }
                )
            ) {
                Text(l("lang.follow_global")).tag("")
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(lang.rawValue)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                labeledPicker(
                    title: l("strategy.field.tone"),
                    selection: Binding(
                        get: { profile.translationTone },
                        set: { newTone in
                            profile.translationTone = newTone
                            persistProfile()
                        }
                    )
                ) {
                    ForEach(SenderTranslationTonePreference.allCases) { tone in
                        Text(tone.localizedTitle(localeCode: localeCode)).tag(tone)
                    }
                }

                Text(profile.translationTone.localizedSubtitle(localeCode: localeCode))
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(2)
            }

            labeledPicker(
                title: l("strategy.field.reply_lang"),
                selection: Binding(
                    get: { profile.preferredReplyLanguage ?? "" },
                    set: { newCode in
                        profile.preferredReplyLanguage = newCode.isEmpty ? nil : newCode
                        persistProfile()
                    }
                )
            ) {
                Text(l("lang.auto_match")).tag("")
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(lang.rawValue)
                }
            }

            Toggle(
                isOn: Binding(
                    get: { profile.autoTranslateForeign },
                    set: { enabled in
                        profile.autoTranslateForeign = enabled
                        persistProfile()
                    }
                )
            ) {
                Text(l("strategy.field.auto_translate"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            etiquetteMemoSection

            bottomActionRow
        }
    }

    private func labeledPicker<SelectionValue: Hashable, Content: View>(
        title: String,
        selection: Binding<SelectionValue>,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
            Picker("", selection: selection) {
                content()
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var etiquetteMemoSection: some View {
        let boxShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            Text(l("strategy.field.etiquette_note"))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)

            TextField(
                l("strategy.field.etiquette_placeholder"),
                text: $etiquetteDraft,
                axis: .vertical
            )
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkPrimary)
            .lineLimit(2...3)
            .focused($isEtiquetteFocused)
            .onSubmit {
                commitEtiquetteDraftIfNeeded()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(boxShape.fill(palette.surfaceCard))
            .overlay(
                boxShape.strokeBorder(
                    isEtiquetteFocused ? palette.accentPrimary.opacity(0.55) : palette.borderSubtle,
                    lineWidth: isEtiquetteFocused ? 1.25 : 0.75
                )
            )
        }
    }

    private var bottomActionRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                let canApplyTranslate = matchingSelectedDetail != nil
                Button {
                    Task { await applyStrategyToCurrentEmail() }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "translate")
                            .font(.system(size: 10, weight: .semibold))
                        Text(l("strategy.action.apply_translate"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                    }
                    .foregroundStyle(canApplyTranslate ? palette.accentPrimary : palette.inkTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(canApplyTranslate ? palette.accentPrimarySoft : palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(
                                canApplyTranslate ? palette.accentPrimary.opacity(0.30) : palette.borderSubtle,
                                lineWidth: 0.75
                            )
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .disabled(!canApplyTranslate)
                .help(l("strategy.action.apply_translate_help"))
                .fixedSize()

                if profile.isCustomized {
                    Button {
                        resetToDefault()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 10, weight: .medium))
                            Text(l("strategy.action.reset"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceCard)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    .focusEffectDisabled()
                    .fixedSize()
                }
            }

            if matchingSelectedDetail == nil {
                Text(l("strategy.hint.select_sender_email"))
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Store & Translation Actions

    private func syncFromStore(expandIfCustomized: Bool) {
        SenderLanguageProfileStore.shared.configureDemoModeIfNeeded(
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let loaded = SenderLanguageProfileStore.shared.profile(for: senderAddr)
        profile = loaded
        etiquetteDraft = loaded.culturalEtiquetteNote
        if expandIfCustomized && loaded.isCustomized {
            isExpanded = true
        }
    }

    private func commitEtiquetteDraftIfNeeded() {
        let trimmedDraft = etiquetteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSaved = profile.culturalEtiquetteNote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedDraft != trimmedSaved else { return }
        profile.culturalEtiquetteNote = trimmedDraft
        persistProfile()
    }

    private func persistProfile() {
        SenderLanguageProfileStore.shared.save(profile)
        profile = SenderLanguageProfileStore.shared.profile(for: senderAddr)
    }

    private func resetToDefault() {
        SenderLanguageProfileStore.shared.reset(for: senderAddr)
        let defaults = SenderLanguageProfileStore.shared.profile(for: senderAddr)
        profile = defaults
        etiquetteDraft = ""
        store.showActionToast(l("strategy.toast.reset"))
    }

    private func applyStrategyToCurrentEmail() async {
        commitEtiquetteDraftIfNeeded()
        guard let detail = matchingSelectedDetail else { return }

        if let mappedTone = profile.translationTone.mappedTranslationTone {
            store.activeTranslationTone = mappedTone
            if !isDemoActive {
                UserDefaults.standard.set(mappedTone.rawValue, forKey: "plume.translationTone")
            }
        }

        let targetEngine: TranslationEngine? = {
            if store.settings.ai.enabled && profile.translationTone.mappedTranslationTone != nil {
                return .ai
            }
            return nil
        }()

        await store.requestTranslation(
            for: detail,
            target: profile.resolvedTargetLanguage,
            engine: targetEngine,
            forceRefresh: true
        )
        store.showActionToast(l("strategy.toast.applied_translate"))
    }

    private func l(_ key: String) -> String {
        SenderAiProfileL10n.string(key, localeCode: localeCode)
    }
}
