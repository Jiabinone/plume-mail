import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Plume Atelier 980×680 Studio Sheet for Cross-Cultural Diplomatic Tone Calibration,
/// Cultural Landmine Detection, 4-Rung Firmness Stepping, Native Back-Translation & Fact-Guard.
package struct ComposeDiplomaticLadderStudioSheetView: View {
    @Bindable package var store: AppStore
    package let onDraftMutated: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedScenario: DiplomaticScenario
    @State private var selectedProfile: DiplomaticCulturalProfile
    @State private var userIntent: String = ""
    @State private var selectedRung: DiplomaticFirmnessRung = .balancedDiplomatic
    @State private var report: DiplomaticLadderReport? = nil
    @State private var editedRungSubject: String = ""
    @State private var editedRungBody: String = ""
    @State private var isGenerating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copiedFeedback: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil

    package init(store: AppStore, onDraftMutated: @escaping () -> Void) {
        self.store = store
        self.onDraftMutated = onDraftMutated
        let scenario = ComposeDiplomaticLadderEngine.inferDefaultScenario(
            subject: store.composeState.subject, body: store.composeState.body
        )
        let profile = ComposeDiplomaticLadderEngine.inferDefaultProfile(
            suggestedLanguage: store.composeState.suggestedTranslateLanguage,
            recipientAddresses: [store.composeState.to, store.composeState.cc],
            fallbackLocale: store.effectiveLocaleCode
        )
        _selectedScenario = State(initialValue: scenario)
        _selectedProfile = State(initialValue: profile)
        _selectedRung = State(initialValue: scenario.defaultRecommendedRung)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool { store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint }

    private var displayedLandmines: [CulturalLandmineFinding] {
        report?.landmines ?? ComposeDiplomaticLadderEngine.detectDeterministicLandmines(
            subject: store.composeState.subject, body: store.composeState.body,
            profile: selectedProfile, localeCode: localeCode
        )
    }

    private var activeRungDraft: DiplomaticLadderRungDraft? { report?.draft(for: selectedRung) }
    private func l(_ key: String) -> String { ComposeDiplomaticLadderL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String { ComposeDiplomaticLadderL10n.formatArgs(key, localeCode: localeCode, arguments: args) }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                statusBannerStack
                controlsPanel
                landmineStrip
                if let currentReport = report {
                    ladderSelectorRow(currentReport)
                    splitWorkspace(currentReport).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    emptyWorkspace
                }
            }
            .padding(PlumeMetrics.space4)
            .background(palette.canvasDetail)
            SettingsFooterBar { footerContent }
        }
        .frame(width: 980, height: 680)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if isDemoActive && report == nil {
                if store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                    store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   let firstPreset = ComposeDiplomaticLadderEngine.demoPresets(localeCode: localeCode).first {
                    applyPreset(firstPreset)
                } else {
                    triggerCalibration()
                }
            }
        }
        .onChange(of: selectedRung) { _, newRung in
            if let rungDraft = report?.draft(for: newRung) {
                editedRungSubject = rungDraft.subject
                editedRungBody = rungDraft.body
            }
        }
        .onDisappear {
            generationTask?.cancel(); generationTask = nil
            feedbackTask?.cancel(); feedbackTask = nil
        }
    }

    // MARK: - Header & Status Banners

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "scale.3d").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("diplomatic.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("diplomatic.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)

            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            pillBadge(
                glossaryCount > 0 ? lf("diplomatic.badge.glossary_locked_fmt", Int64(glossaryCount)) : l("diplomatic.badge.glossary_none"),
                icon: glossaryCount > 0 ? "lock.doc" : "doc.text",
                fg: glossaryCount > 0 ? palette.accentPrimary : palette.inkSecondary,
                bg: glossaryCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle
            )
            modePill

            Menu {
                ForEach(ComposeDiplomaticLadderEngine.demoPresets(localeCode: localeCode)) { preset in
                    Button(preset.title) { applyPreset(preset) }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles.rectangle.stack").font(.system(size: 10.5, weight: .semibold))
                    Text(l("diplomatic.controls.presets")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()

            Button(l("diplomatic.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private var modePill: some View {
        if isAiEnabled && !isCloudBlockedByPrivacy && (report?.isDemoFallback != true || !isDemoActive) {
            let text = isLocalEndpoint ? lf("diplomatic.badge.live_local_fmt", endpointHost) : lf("diplomatic.badge.live_cloud_fmt", endpointHost)
            pillBadge(text, icon: "sparkles", fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary, bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft)
        } else if isDemoActive {
            pillBadge(l("diplomatic.badge.demo"), icon: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
        } else {
            pillBadge(l("diplomatic.badge.ai_off"), icon: "bolt.slash", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    @ViewBuilder
    private var statusBannerStack: some View {
        if isCloudBlockedByPrivacy {
            alertBanner(icon: "lock.shield", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                        title: l("diplomatic.banner.privacy_title"), subtitle: l("diplomatic.banner.privacy_subtitle"))
        } else if !isAiEnabled && !isDemoActive {
            alertBanner(icon: "sparkles.rectangle.stack", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                        title: l("diplomatic.banner.ai_disabled_title"), subtitle: l("diplomatic.banner.ai_disabled_subtitle"))
        }
        if let errorMessage, !errorMessage.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
                Text(errorMessage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(2)
                Spacer()
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
        }
    }

    private func alertBanner(icon: String, tint: Color, bg: Color, title: String, subtitle: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(subtitle).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("diplomatic.banner.open_settings")) { openAiSettings() }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(10).background(shape.fill(bg.opacity(0.65))).overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    // MARK: - Controls & Landmine Radar

    private var controlsPanel: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("diplomatic.controls.scenario")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $selectedScenario) {
                        ForEach(DiplomaticScenario.allCases) { scenario in
                            Label(scenario.localizedTitle(localeCode: localeCode), systemImage: scenario.sfSymbol).tag(scenario)
                        }
                    }
                    .labelsHidden().controlSize(.small).frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: 240, alignment: .leading)

                VStack(alignment: .leading, spacing: 3) {
                    Text(l("diplomatic.controls.profile")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $selectedProfile) {
                        ForEach(DiplomaticCulturalProfile.allCases) { profile in
                            Text(profile.localizedTitle(localeCode: localeCode)).tag(profile)
                        }
                    }
                    .labelsHidden().controlSize(.small).frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: 260, alignment: .leading)

                VStack(alignment: .leading, spacing: 3) {
                    Text(l("diplomatic.controls.intent_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    TextField(l("diplomatic.controls.intent_placeholder"), text: $userIntent)
                        .textFieldStyle(.roundedBorder).controlSize(.small)
                }

                VStack(alignment: .trailing, spacing: 3) {
                    Text(" ").plumeFont(PlumeTypography.timestamp)
                    Button { triggerCalibration() } label: {
                        HStack(spacing: 5) {
                            if isGenerating { ProgressView().controlSize(.mini) }
                            else { Image(systemName: "wand.and.stars").font(.system(size: 11, weight: .semibold)) }
                            Text(isGenerating ? l("diplomatic.controls.generating") : l("diplomatic.controls.generate"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(isGenerating)
                }
                .fixedSize()
            }

            HStack(spacing: 6) {
                Image(systemName: "sparkles").font(.system(size: 10)).foregroundStyle(palette.accentAi)
                Text("\(selectedProfile.shortTag) · \(selectedProfile.etiquetteHallmark(localeCode: localeCode))")
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
                Spacer()
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var landmineStrip: some View {
        let mines = displayedLandmines
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: mines.isEmpty ? "checkmark.shield" : "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(mines.isEmpty ? palette.accentSuccess : palette.accentWarning)
                Text(l("diplomatic.landmine.heading")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Text(mines.isEmpty ? l("diplomatic.landmine.clear") : lf("diplomatic.landmine.found_fmt", Int64(mines.count)))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(mines.isEmpty ? palette.accentSuccess : palette.inkPrimary)
                Spacer()
            }
            if !mines.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) { ForEach(mines) { landmineCard($0) } }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.canvasList))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func landmineCard(_ mine: CulturalLandmineFinding) -> some View {
        let tint: Color = switch mine.severity { case .high: palette.accentDanger; case .medium: palette.accentWarning; case .advisory: palette.accentPrimary }
        let bg: Color = switch mine.severity { case .high: palette.accentDangerSoft; case .medium: palette.accentWarningSoft; case .advisory: palette.accentPrimarySoft }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("\"\(mine.sourcePhrase)\"").plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(mine.severity.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(tint)
                    .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(bg))
                Text(mine.isDeterministic ? l("diplomatic.landmine.source_tag_deterministic") : l("diplomatic.landmine.source_tag_ai"))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            }
            Text(mine.culturalRisk).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(2)
            Text(lf("diplomatic.landmine.softener_fmt", mine.suggestedSoftener)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentSuccess).lineLimit(1)
        }
        .frame(width: 280, alignment: .leading).padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }

    // MARK: - 4-Rung Ladder Selector & Split Workspace

    private func ladderSelectorRow(_ currentReport: DiplomaticLadderReport) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(DiplomaticFirmnessRung.allCases) { rung in
                let isSelected = selectedRung == rung
                let isRecommended = currentReport.recommendedRung == rung
                let guardPass = currentReport.draft(for: rung)?.factGuard.isAllPreserved ?? true
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedRung = rung }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Text(rung.stepLabel).plumeFont(PlumeTypography.badgeCount)
                                .foregroundStyle(isSelected ? palette.inkOnAccent : palette.accentPrimary)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(isSelected ? palette.accentPrimary : palette.accentPrimarySoft))
                            Text(rung.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                            Spacer(minLength: 2)
                            if isRecommended {
                                Text(l("diplomatic.rung.recommended_tag"))
                                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                                    .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(palette.accentAiSoft))
                            }
                            Circle().fill(guardPass ? palette.accentSuccess : palette.accentDanger).frame(width: 7, height: 7)
                        }
                        Text(rung.localizedSubtitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(shape.fill(isSelected ? palette.surfaceSelection : palette.surfaceCard))
                    .overlay(shape.strokeBorder(isSelected ? palette.accentPrimary : palette.borderSubtle, lineWidth: isSelected ? 1.5 : 1))
                    .contentShape(shape)
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99)).focusEffectDisabled()
            }
        }
    }

    @ViewBuilder
    private func splitWorkspace(_ currentReport: DiplomaticLadderReport) -> some View {
        if let rungDraft = activeRungDraft {
            HStack(spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: 6) {
                        Text(lf("diplomatic.pane.target_heading_fmt", currentReport.profile.nativeLabel))
                            .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        Spacer()
                        ForEach(rungDraft.etiquetteMarkers.prefix(3), id: \.self) { marker in
                            pillBadge(marker, icon: "checkmark.circle", fg: palette.accentAi, bg: palette.accentAiSoft)
                        }
                    }

                    HStack(spacing: 6) {
                        Text(l("diplomatic.pane.subject_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                        TextField("", text: $editedRungSubject).textFieldStyle(.plain).plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                    TextEditor(text: $editedRungBody)
                        .font(.system(size: 12.5)).scrollContentBackground(.hidden).padding(8)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("diplomatic.pane.rationale_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                        Text(rungDraft.culturalRationale).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.6)))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                        Text(lf("diplomatic.pane.backtrans_heading_fmt", currentReport.backTranslationLanguage.nativeName))
                            .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        Spacer()
                        Text(l("diplomatic.pane.backtrans_hint")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    }
                    ScrollView {
                        Text(rungDraft.backTranslation).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(10)
                    }
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    factGuardCard(rungDraft.factGuard)
                }
                .frame(width: 360).frame(maxHeight: .infinity)
            }
        }
    }

    private func factGuardCard(_ guardSummary: DiplomaticFactGuardSummary) -> some View {
        let passed = guardSummary.isAllPreserved
        let statusText = passed
            ? (guardSummary.checkedTokens.isEmpty ? l("diplomatic.pane.factguard_pass_empty") : lf("diplomatic.pane.factguard_pass_fmt", Int64(guardSummary.checkedTokens.count)))
            : lf("diplomatic.pane.factguard_warn_fmt", Int64(guardSummary.missingTokens.count), Int64(guardSummary.checkedTokens.count), guardSummary.missingTokens.joined(separator: ", "))

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: passed ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(passed ? palette.accentSuccess : palette.accentDanger)
                Text(l("diplomatic.pane.factguard_heading")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Spacer()
            }
            Text(statusText).plumeFont(PlumeTypography.timestamp).foregroundStyle(passed ? palette.accentSuccess : palette.accentDanger).fixedSize(horizontal: false, vertical: true)
            if !guardSummary.checkedTokens.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(guardSummary.checkedTokens, id: \.self) { token in
                            let isMissing = guardSummary.missingTokens.contains(token)
                            Text(token).plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(isMissing ? palette.accentDanger : palette.accentSuccess)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Capsule().fill(isMissing ? palette.accentDangerSoft : palette.accentSuccessSoft))
                        }
                    }
                }
            }
        }
        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder((passed ? palette.accentSuccess : palette.accentDanger).opacity(0.30), lineWidth: 1))
    }

    private var emptyWorkspace: some View {
        VStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: "scale.3d").font(.system(size: 28)).foregroundStyle(palette.accentAi)
            Text(l("diplomatic.empty.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(l("diplomatic.empty.desc")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 520)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer & Actions

    private var footerContent: some View {
        let hasBody = !editedRungBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: PlumeMetrics.space2) {
            if isDemoActive { Text(l("diplomatic.footer.demo_note")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1) }
            Spacer(minLength: PlumeMetrics.space2)
            Button { copyText(editedRungBody) } label: { Text(copiedFeedback ? l("diplomatic.footer.copied") : l("diplomatic.footer.copy")) }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(!hasBody)
            Button(l("diplomatic.footer.append_bilingual")) { appendBilingualReference() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(activeRungDraft == nil)
            Button(l("diplomatic.footer.apply_body")) { applyToDraft(body: editedRungBody, subject: nil) }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(!hasBody)
            Button(l("diplomatic.footer.apply_subject_body")) { applyToDraft(body: editedRungBody, subject: editedRungSubject) }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).disabled(!hasBody)
        }
    }

    private func openAiSettings() { store.selectedSettingsTab = .ai; dismiss(); openSettings() }

    private func applyPreset(_ preset: DiplomaticLadderDemoPreset) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.to = preset.to; store.composeState.subject = preset.subject; store.composeState.body = preset.body
            userIntent = preset.userIntent; selectedScenario = preset.scenario; selectedProfile = preset.profile
            selectedRung = preset.scenario.defaultRecommendedRung; onDraftMutated()
        }
        triggerCalibration()
    }

    private func triggerCalibration() {
        generationTask?.cancel()
        generationTask = Task { await runCalibration() }
    }

    @MainActor
    private func runCalibration() async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let rawSubject = store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawBody = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
        if rawSubject.isEmpty && rawBody.isEmpty && !isDemoActive { errorMessage = l("diplomatic.banner.empty_draft"); return }

        errorMessage = nil; isGenerating = true; defer { isGenerating = false }
        if !isAiEnabled || isCloudBlockedByPrivacy {
            if isDemoActive { applyReport(makeDemoFallback(rawSubject: rawSubject, rawBody: rawBody, glossaryCount: glossaryEntries.count)) }
            else { errorMessage = isCloudBlockedByPrivacy ? l("diplomatic.banner.privacy_title") : l("diplomatic.banner.ai_disabled_title") }
            return
        }

        do {
            let prompt = ComposeDiplomaticLadderEngine.buildPrompt(
                subject: rawSubject, body: rawBody, userIntent: userIntent, scenario: selectedScenario,
                profile: selectedProfile, backTranslationLocale: localeCode, uiLocale: localeCode, glossaryEntries: glossaryEntries
            )
            let res = try await store.client.aiCompleteText(
                system: prompt.system, prompt: prompt.user, scenario: "compose",
                outputLanguage: selectedProfile.aiLanguageCode, responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            guard !Task.isCancelled else { return }
            applyReport(ComposeDiplomaticLadderEngine.parseReport(
                rawResponse: res.text, sourceSubject: rawSubject, sourceBody: rawBody, scenario: selectedScenario,
                profile: selectedProfile, backTranslationLocale: localeCode, glossaryCount: glossaryEntries.count, uiLocale: localeCode
            ))
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                applyReport(makeDemoFallback(rawSubject: rawSubject, rawBody: rawBody, glossaryCount: glossaryEntries.count))
            } else {
                errorMessage = lf("diplomatic.error.prefix_fmt", error.localizedDescription)
            }
        }
    }

    private func makeDemoFallback(rawSubject: String, rawBody: String, glossaryCount: Int) -> DiplomaticLadderReport {
        ComposeDiplomaticLadderEngine.demoReport(
            subject: rawSubject, body: rawBody, userIntent: userIntent, scenario: selectedScenario,
            profile: selectedProfile, backTranslationLocale: localeCode, glossaryCount: glossaryCount, uiLocale: localeCode
        )
    }

    private func applyReport(_ newReport: DiplomaticLadderReport) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            report = newReport; selectedRung = newReport.recommendedRung
            if let draft = newReport.draft(for: newReport.recommendedRung) {
                editedRungSubject = draft.subject; editedRungBody = draft.body
            }
        }
    }

    private func applyToDraft(body: String, subject: String?) {
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBody.isEmpty else { return }
        let split = ComposeSignatureHelper.splitBodyAndSignature(store.composeState.body, signature: store.activeComposeSignature)
        let rebuilt = ComposeSignatureHelper.rejoin(editableBody: trimmedBody, trailingSignatureBlock: split.trailingSignatureBlock)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.body = rebuilt
            if let subject, !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                store.composeState.subject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            onDraftMutated()
        }
        dismiss()
    }

    private func appendBilingualReference() {
        guard let currentReport = report, let rungDraft = activeRungDraft else { return }
        let editedRung = DiplomaticLadderRungDraft(
            rung: rungDraft.rung, subject: editedRungSubject, body: editedRungBody,
            backTranslation: rungDraft.backTranslation, culturalRationale: rungDraft.culturalRationale,
            etiquetteMarkers: rungDraft.etiquetteMarkers, factGuard: rungDraft.factGuard
        )
        let refBlock = ComposeDiplomaticLadderEngine.formatBilingualReference(
            rung: editedRung, profile: currentReport.profile,
            backTranslationLanguage: currentReport.backTranslationLanguage, localeCode: localeCode
        )
        let split = ComposeSignatureHelper.splitBodyAndSignature(store.composeState.body, signature: store.activeComposeSignature)
        let baseBody = split.editableBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let rebuilt = ComposeSignatureHelper.rejoin(
            editableBody: baseBody.isEmpty ? refBlock : "\(baseBody)\n\n\(refBlock)",
            trailingSignatureBlock: split.trailingSignatureBlock
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.body = rebuilt; onDraftMutated()
        }
        dismiss()
    }

    private func copyText(_ text: String) {
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(text, forType: .string)
        copiedFeedback = true; feedbackTask?.cancel()
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copiedFeedback = false }
        }
    }

    private func pillBadge(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).lineLimit(1)
        }
        .foregroundStyle(fg).padding(.horizontal, 7).padding(.vertical, 2.5)
        .background(Capsule(style: .continuous).fill(bg))
    }
}
