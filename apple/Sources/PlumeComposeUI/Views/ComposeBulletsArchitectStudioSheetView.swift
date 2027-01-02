import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Atelier 880x640 Split Studio converting rough native bullet notes into culturally calibrated
/// foreign-language emails with paragraph-by-paragraph back-translation, bullet coverage verification,
/// bidirectional numeric fact guard, and glossary lock integration.
package struct ComposeBulletsArchitectStudioSheetView: View {
    package let store: AppStore
    package let initialNotes: String
    package let initialPresetId: String?
    package let onApplyResult: (ComposeBulletsArchitectResult, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var notesText: String
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var relationship: ComposeAudienceRelationship = .client
    @State private var culturalStyle: ComposeCulturalStyle
    @State private var brevity: ComposeDraftBrevity = .warmConsultative
    @State private var applySubject: Bool = true
    @State private var hasCustomCulturalOverride: Bool = false

    @State private var result: ComposeBulletsArchitectResult? = nil
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copiedParagraphIndex: Int? = nil
    @State private var copiedAllFeedback: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        initialNotes: String = "",
        initialPresetId: String? = nil,
        onApplyResult: @escaping (ComposeBulletsArchitectResult, Bool) -> Void
    ) {
        self.store = store
        self.initialNotes = initialNotes
        self.initialPresetId = initialPresetId
        self.onApplyResult = onApplyResult

        let locale = store.effectiveLocaleCode
        let presets = ComposeBulletsArchitectEngine.demoPresets(localeCode: locale)
        if let presetId = initialPresetId, let matched = presets.first(where: { $0.id == presetId }) {
            _notesText = State(initialValue: matched.bulletsText)
            _targetLanguage = State(initialValue: matched.targetLanguage)
            _relationship = State(initialValue: matched.relationship)
            _culturalStyle = State(initialValue: matched.culturalStyle)
            _brevity = State(initialValue: matched.brevity)
            _hasCustomCulturalOverride = State(initialValue: true)
        } else {
            let defaultTarget: TranslationTargetLanguage = store.composeState.suggestedTranslateLanguage
                ?? (locale.hasPrefix("zh") ? .en : .ja)
            _notesText = State(initialValue: initialNotes)
            _targetLanguage = State(initialValue: defaultTarget)
            _culturalStyle = State(initialValue: ComposeCulturalStyle.recommendedDefault(for: defaultTarget))
        }
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool { store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint }
    private var parsedBullets: [String] { ComposeBulletsArchitectEngine.parseUserBullets(from: notesText) }
    private var currentEditableDraft: String {
        ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body, signature: store.activeComposeSignature
        ).editableBody.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var glossaryCount: Int { TranslationGlossaryStore.shared.enabledCount }

    private func l(_ key: String) -> String { ComposeBulletsArchitectL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeBulletsArchitectL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            statusBanners
            HStack(spacing: 0) {
                leftInputColumn.frame(width: 348)
                Rectangle().fill(palette.borderSubtle).frame(width: 1).accessibilityHidden(true)
                rightOutputColumn.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxHeight: .infinity)
            SettingsFooterBar { footerContent }
        }
        .frame(width: 880, height: 640)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if notesText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, isDemoActive,
               let firstPreset = ComposeBulletsArchitectEngine.demoPresets(localeCode: localeCode).first {
                applyPreset(firstPreset, triggerRun: true)
            } else if !parsedBullets.isEmpty {
                triggerGeneration()
            }
        }
        .onChange(of: targetLanguage) { _, newTarget in
            if !hasCustomCulturalOverride { culturalStyle = ComposeCulturalStyle.recommendedDefault(for: newTarget) }
        }
        .onDisappear {
            generationTask?.cancel(); generationTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    // MARK: - Header & Status Banners

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("bullets_arch.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("bullets_arch.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)

            badgePill(
                glossaryCount > 0 ? lf("bullets_arch.badge.glossary_locked_fmt", Int64(glossaryCount)) : l("bullets_arch.badge.glossary_none"),
                icon: glossaryCount > 0 ? "lock.doc" : "doc.text",
                fg: glossaryCount > 0 ? palette.accentPrimary : palette.inkSecondary,
                bg: glossaryCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle
            )
            sourceBadge

            Button(l("bullets_arch.sheet.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private var sourceBadge: some View {
        if let res = result {
            switch res.source {
            case .liveAi:
                let host = endpointHost.isEmpty ? (isLocalEndpoint ? "Local" : "Cloud") : endpointHost
                badgePill(
                    lf(isLocalEndpoint ? "bullets_arch.badge.local_ai_fmt" : "bullets_arch.badge.cloud_ai_fmt", host),
                    icon: isLocalEndpoint ? "desktopcomputer" : "cloud",
                    fg: isLocalEndpoint ? palette.accentSuccess : palette.accentWarning,
                    bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentWarningSoft
                )
            case .demo:
                badgePill(l("bullets_arch.badge.demo"), icon: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
            case .localFallback:
                badgePill(l("bullets_arch.badge.local_fallback"), icon: "bolt.horizontal", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }
        } else if isDemoActive && !isAiEnabled {
            badgePill(l("bullets_arch.badge.demo"), icon: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
        }
    }

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            bannerStrip(
                title: l("bullets_arch.banner.privacy_title"), subtitle: l("bullets_arch.banner.privacy_subtitle"),
                tint: palette.accentWarning, bg: palette.accentWarningSoft, icon: "lock.shield", showSettingsButton: true
            )
        } else if !isAiEnabled && !isDemoActive {
            bannerStrip(
                title: l("bullets_arch.banner.disabled_title"), subtitle: l("bullets_arch.banner.disabled_subtitle"),
                tint: palette.accentPrimary, bg: palette.accentPrimarySoft, icon: "cpu", showSettingsButton: true
            )
        }
        if let errorMessage {
            bannerStrip(
                title: lf("bullets_arch.banner.error_fmt", errorMessage), subtitle: nil,
                tint: palette.accentDanger, bg: palette.accentDangerSoft, icon: "exclamationmark.triangle.fill", showSettingsButton: false
            )
        }
    }

    private func bannerStrip(
        title: String, subtitle: String?, tint: Color, bg: Color, icon: String, showSettingsButton: Bool
    ) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                if let subtitle {
                    Text(subtitle).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if showSettingsButton {
                Button(l("bullets_arch.banner.open_settings")) {
                    store.selectedSettingsTab = .ai
                    openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(bg.opacity(palette.isDark ? 0.45 : 0.72))
        .overlay(Rectangle().fill(palette.borderSubtle).frame(height: 1), alignment: .bottom)
    }

    // MARK: - Left Input & Calibration Column

    private var leftInputColumn: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                presetsSection
                bulletsEditorSection
                controlsSection
                if glossaryCount > 0 {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 10.5)).foregroundStyle(palette.accentPrimary)
                        Text(lf("bullets_arch.controls.glossary_hint_fmt", Int64(glossaryCount)))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    }
                }
                Button { triggerGeneration() } label: {
                    HStack(spacing: 6) {
                        if isLoading { ProgressView().controlSize(.small) }
                        else { Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)) }
                        Text(isLoading ? l("bullets_arch.action.architecting") : l("bullets_arch.action.architect")).fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
                .disabled(parsedBullets.isEmpty || isLoading)
            }
            .padding(PlumeMetrics.space3 + 2)
        }
        .background(palette.canvasList.opacity(palette.isDark ? 0.65 : 0.55))
    }

    private var presetsSection: some View {
        let presets = ComposeBulletsArchitectEngine.demoPresets(localeCode: localeCode)
        return VStack(alignment: .leading, spacing: 6) {
            Text(l("bullets_arch.presets.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(presets) { preset in
                    let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    Button { applyPreset(preset, triggerRun: true) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: preset.systemImage).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                            Text(preset.title).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(shape.fill(palette.surfaceCard))
                        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                        .contentShape(shape)
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                    .focusEffectDisabled()
                    .help(preset.subtitle)
                }
            }
        }
    }

    private var bulletsEditorSection: some View {
        let editorShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(l("bullets_arch.input.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                badgePill(
                    parsedBullets.isEmpty ? l("bullets_arch.input.empty_count") : lf("bullets_arch.input.count_fmt", Int64(parsedBullets.count)),
                    icon: "list.bullet",
                    fg: parsedBullets.isEmpty ? palette.inkTertiary : palette.accentPrimary,
                    bg: parsedBullets.isEmpty ? palette.surfaceSubtle : palette.accentPrimarySoft
                )
                Spacer(minLength: 0)
                if !currentEditableDraft.isEmpty {
                    Button(l("bullets_arch.input.import_draft")) { notesText = currentEditableDraft }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .focusEffectDisabled()
                }
                if !notesText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button(l("bullets_arch.input.clear")) { notesText = "" }
                        .buttonStyle(.plain).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).focusEffectDisabled()
                }
            }

            ZStack(alignment: .topLeading) {
                if notesText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(l("bullets_arch.input.placeholder"))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 10).padding(.vertical, 9).allowsHitTesting(false)
                }
                TextEditor(text: $notesText)
                    .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                    .scrollContentBackground(.hidden).padding(.horizontal, 5).padding(.vertical, 5)
            }
            .frame(minHeight: 156, maxHeight: 192)
            .background(editorShape.fill(palette.surfaceCard))
            .overlay(editorShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            menuRow(label: l("bullets_arch.controls.target_lang")) {
                Menu {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Button { targetLanguage = lang } label: {
                            if targetLanguage == lang { Label(lang.nativeName, systemImage: "checkmark") }
                            else { Text(lang.nativeName) }
                        }
                    }
                } label: { menuLabel(title: targetLanguage.nativeName, systemImage: "globe") }
                .menuStyle(.borderlessButton)
            }

            menuRow(label: l("bullets_arch.controls.relationship")) {
                Menu {
                    ForEach(ComposeAudienceRelationship.allCases) { item in
                        Button { relationship = item } label: {
                            let text = "\(item.localizedTitle(localeCode: localeCode)) — \(item.localizedSubtitle(localeCode: localeCode))"
                            if relationship == item { Label(text, systemImage: "checkmark") } else { Text(text) }
                        }
                    }
                } label: { menuLabel(title: relationship.localizedTitle(localeCode: localeCode), systemImage: relationship.systemImage) }
                .menuStyle(.borderlessButton)
            }

            menuRow(label: l("bullets_arch.controls.cultural_style")) {
                Menu {
                    ForEach(ComposeCulturalStyle.allCases) { item in
                        Button { hasCustomCulturalOverride = true; culturalStyle = item } label: {
                            let text = "\(item.localizedTitle(localeCode: localeCode)) — \(item.localizedSubtitle(localeCode: localeCode))"
                            if culturalStyle == item { Label(text, systemImage: "checkmark") } else { Text(text) }
                        }
                    }
                } label: { menuLabel(title: culturalStyle.localizedTitle(localeCode: localeCode), systemImage: culturalStyle.systemImage) }
                .menuStyle(.borderlessButton)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(l("bullets_arch.controls.brevity")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                HStack(spacing: 5) {
                    ForEach(ComposeDraftBrevity.allCases) { item in
                        let selected = brevity == item
                        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        Button { brevity = item } label: {
                            Text(item.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp).fontWeight(selected ? .semibold : .medium)
                                .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary).lineLimit(1)
                                .frame(maxWidth: .infinity).padding(.vertical, 5).padding(.horizontal, 6)
                                .background(shape.fill(selected ? palette.accentAiSoft : palette.surfaceCard))
                                .overlay(shape.strokeBorder(selected ? palette.accentAi.opacity(0.42) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(.plain).focusEffectDisabled().help(item.localizedSubtitle(localeCode: localeCode))
                    }
                }
            }
        }
    }

    private func menuRow<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 8) {
            Text(label).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).frame(width: 82, alignment: .leading)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func menuLabel(title: String, systemImage: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: systemImage).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            Text(title).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary).lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
        }
        .padding(.horizontal, 9).padding(.vertical, 5.5)
        .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Right Output & Verification Column

    private var rightOutputColumn: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if isLoading && result == nil {
                    loadingStateCard
                } else if let res = result {
                    subjectCard(res)
                    etiquetteCard(res)
                    paragraphsSection(res)
                    coverageSection(res)
                    factGuardSection(res)
                } else {
                    emptyStateCard
                }
            }
            .padding(PlumeMetrics.space4)
        }
        .background(palette.canvasDetail)
    }

    private var emptyStateCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "text.bubble").font(.system(size: 26, weight: .medium)).foregroundStyle(palette.accentAi)
            Text(l("bullets_arch.output.empty_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(l("bullets_arch.output.empty_subtitle")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity).padding(.vertical, PlumeMetrics.space8).padding(.horizontal, PlumeMetrics.space4)
        .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var loadingStateCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            ProgressView().controlSize(.regular)
            Text(l("bullets_arch.output.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
            Spacer(minLength: 0)
        }
        .padding(PlumeMetrics.space4).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func subjectCard(_ res: ComposeBulletsArchitectResult) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(l("bullets_arch.subject.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 0)
                Toggle(l("bullets_arch.subject.apply_toggle"), isOn: $applySubject)
                    .toggleStyle(.checkbox).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }
            Text(res.generatedSubject).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
            HStack(spacing: 5) {
                Text(l("bullets_arch.subject.back_prefix")).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                Text(res.subjectBackTranslation).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
            }
            .plumeFont(PlumeTypography.caption)
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func etiquetteCard(_ res: ComposeBulletsArchitectResult) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "globe.americas.fill").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text(l("bullets_arch.etiquette.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 0)
                if res.latencyMs > 0 {
                    Text(lf("bullets_arch.badge.latency_fmt", Int64(res.latencyMs)))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
            }
            Text(res.localizedEtiquetteNote(localeCode: localeCode))
                .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
            if !res.appliedGlossaryTerms.isEmpty {
                Text(lf("bullets_arch.etiquette.glossary_applied_fmt", res.appliedGlossaryTerms.joined(separator: " · ")))
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.35 : 0.48)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private func paragraphsSection(_ res: ComposeBulletsArchitectResult) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(l("bullets_arch.paragraphs.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            ForEach(res.paragraphs) { pair in paragraphPairCard(pair) }
        }
    }

    private func paragraphPairCard(_ pair: ComposeBilingualParagraphPair) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let isCopied = copiedParagraphIndex == pair.index
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(lf("bullets_arch.paragraphs.badge_fmt", Int64(pair.index)))
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(palette.accentPrimarySoft))
                Text(l("bullets_arch.paragraphs.target_col")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                Spacer(minLength: 0)
                Button { copyToPasteboard(pair.targetLanguageText, paragraphIndex: pair.index) } label: {
                    Label(isCopied ? l("bullets_arch.paragraphs.copied") : l("bullets_arch.paragraphs.copy"), systemImage: isCopied ? "checkmark" : "doc.on.doc")
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                }
                .buttonStyle(.plain).focusEffectDisabled()
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
                Text(pair.targetLanguageText)
                    .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("bullets_arch.paragraphs.back_col"))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                    Text(pair.backTranslationText)
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                }
                .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func coverageSection(_ res: ComposeBulletsArchitectResult) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let coveredCount = res.bulletCoverage.filter(\.covered).count
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(l("bullets_arch.coverage.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 0)
                badgePill(
                    lf("bullets_arch.coverage.summary_fmt", Int64(coveredCount), Int64(res.bulletCoverage.count)),
                    icon: coveredCount == res.bulletCoverage.count ? "checkmark.circle.fill" : "exclamationmark.circle.fill",
                    fg: coveredCount == res.bulletCoverage.count ? palette.accentSuccess : palette.accentWarning,
                    bg: coveredCount == res.bulletCoverage.count ? palette.accentSuccessSoft : palette.accentWarningSoft
                )
            }

            ForEach(res.bulletCoverage) { item in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: item.covered ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 12)).foregroundStyle(item.covered ? palette.accentSuccess : palette.accentWarning).padding(.top, 1)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(item.bulletIndex). \(item.originalBullet)")
                            .plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
                        Text(item.localizedNote(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    }
                    Spacer(minLength: 0)
                    let statusText = item.covered
                        ? (item.mappedParagraphIndex.map { lf("bullets_arch.coverage.covered_para_fmt", Int64($0)) } ?? l("bullets_arch.coverage.covered"))
                        : l("bullets_arch.coverage.needs_review")
                    Text(statusText)
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                        .foregroundStyle(item.covered ? palette.accentSuccess : palette.accentWarning)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(item.covered ? palette.accentSuccessSoft : palette.accentWarningSoft))
                }
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func factGuardSection(_ res: ComposeBulletsArchitectResult) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let alerts = res.factChecks.filter { !$0.presentInGenerated || $0.isHallucinatedInGenerated }
        let isClean = alerts.isEmpty
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(l("bullets_arch.facts.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 0)
                badgePill(
                    res.factChecks.isEmpty ? l("bullets_arch.facts.clean_none")
                        : (isClean ? lf("bullets_arch.facts.clean_all_fmt", Int64(res.factChecks.count))
                            : lf("bullets_arch.facts.warning_fmt", Int64(alerts.count))),
                    icon: isClean ? "checkmark.shield.fill" : "exclamationmark.shield.fill",
                    fg: isClean ? palette.accentSuccess : palette.accentWarning,
                    bg: isClean ? palette.accentSuccessSoft : palette.accentWarningSoft
                )
            }
            if !res.factChecks.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(res.factChecks) { fact in
                        let alert = !fact.presentInGenerated || fact.isHallucinatedInGenerated
                        let fg = alert ? palette.accentWarning : palette.accentSuccess
                        let bg = alert ? palette.accentWarningSoft : palette.accentSuccessSoft
                        let tag = !fact.presentInGenerated ? l("bullets_arch.facts.missing_badge")
                            : (fact.isHallucinatedInGenerated ? l("bullets_arch.facts.hallucinated_badge") : l("bullets_arch.facts.preserved_badge"))
                        HStack(spacing: 4) {
                            Text(fact.token).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                            Text("· \(tag)").foregroundStyle(fg)
                        }
                        .plumeFont(PlumeTypography.timestamp).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(bg)).overlay(Capsule().strokeBorder(fg.opacity(0.28), lineWidth: 1))
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer Bar

    @ViewBuilder
    private var footerContent: some View {
        HStack(spacing: 6) {
            Text(l("bullets_arch.footer.retry_style")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            ForEach(ComposeDraftBrevity.allCases) { item in
                Button(item.localizedTitle(localeCode: localeCode)) {
                    brevity = item
                    if !parsedBullets.isEmpty { triggerGeneration() }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: brevity == item ? .primary : .secondary, compact: true))
                .disabled(parsedBullets.isEmpty || isLoading)
            }
        }
        Spacer(minLength: PlumeMetrics.space2)
        Text(l("bullets_arch.footer.signature_hint")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)

        Button(copiedAllFeedback ? l("bullets_arch.footer.copied_all") : l("bullets_arch.footer.copy_all")) {
            guard let res = result else { return }
            let assembled = ComposeBulletsArchitectEngine.assembleTargetBody(from: res)
            copyToPasteboard("\(res.generatedSubject)\n\n\(assembled)", paragraphIndex: nil)
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
        .disabled(result == nil)

        Button {
            guard let res = result else { return }
            onApplyResult(res, applySubject)
            dismiss()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5, weight: .semibold))
                Text(l("bullets_arch.footer.insert_body"))
            }
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
        .disabled(result == nil)
    }

    // MARK: - Actions & AI Orchestration

    private func applyPreset(_ preset: ComposeBulletPreset, triggerRun: Bool) {
        notesText = preset.bulletsText
        targetLanguage = preset.targetLanguage
        relationship = preset.relationship
        culturalStyle = preset.culturalStyle
        brevity = preset.brevity
        hasCustomCulturalOverride = true
        if triggerRun { triggerGeneration() }
    }

    private func triggerGeneration() {
        generationTask?.cancel()
        generationTask = Task { await runArchitect() }
    }

    @MainActor
    private func runArchitect() async {
        let bullets = parsedBullets
        guard !bullets.isEmpty else { return }
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let (target, rel, style, tone) = (targetLanguage, relationship, culturalStyle, brevity)
        let (toAddr, subj, startTime) = (store.composeState.to, store.composeState.subject, Date())

        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        guard isAiEnabled, !isCloudBlockedByPrivacy else {
            let demoOut = ComposeBulletsArchitectEngine.fallbackResult(
                bullets: bullets, targetLanguage: target, relationship: rel, culturalStyle: style,
                brevity: tone, recipientTo: toAddr, existingSubject: subj, glossaryEntries: glossaryEntries,
                source: isDemoActive ? .demo : .localFallback, uiLocale: localeCode, latencyMs: 120
            )
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { result = demoOut }
            return
        }

        do {
            let prompt = ComposeBulletsArchitectEngine.buildPrompt(
                bullets: bullets, targetLanguage: target, relationship: rel, culturalStyle: style,
                brevity: tone, recipientTo: toAddr, existingSubject: subj, uiLocale: localeCode, glossaryEntries: glossaryEntries
            )
            let res = try await store.client.aiCompleteText(
                system: ComposeBulletsArchitectEngine.buildSystemPrompt(), prompt: prompt, scenario: "draft",
                outputLanguage: target.aiLanguageCode, responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            guard !Task.isCancelled else { return }
            let elapsedMs = max(1, Int(Date().timeIntervalSince(startTime) * 1000))
            let parsed = ComposeBulletsArchitectEngine.parseResponse(
                rawText: res.text, bullets: bullets, targetLanguage: target, relationship: rel,
                culturalStyle: style, brevity: tone, glossaryEntries: glossaryEntries,
                source: .liveAi, latencyMs: elapsedMs
            )
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { result = parsed }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                result = ComposeBulletsArchitectEngine.fallbackResult(
                    bullets: bullets, targetLanguage: target, relationship: rel, culturalStyle: style,
                    brevity: tone, recipientTo: toAddr, existingSubject: subj, glossaryEntries: glossaryEntries,
                    source: .demo, uiLocale: localeCode, latencyMs: 140
                )
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func copyToPasteboard(_ text: String, paragraphIndex: Int?) {
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(text, forType: .string)
        if let paragraphIndex { copiedParagraphIndex = paragraphIndex } else { copiedAllFeedback = true }
        copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            if let paragraphIndex, copiedParagraphIndex == paragraphIndex { copiedParagraphIndex = nil }
            else if paragraphIndex == nil { copiedAllFeedback = false }
        }
    }

    private func badgePill(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        Label(text, systemImage: icon)
            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(bg)).lineLimit(1)
    }
}
