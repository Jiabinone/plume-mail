import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Full 760×580 Atelier studio for cross-timezone send-window comparison,
/// regional business etiquette briefs, live AI bilingual courtesy rewriting,
/// native back-translation verification, Fact-Guard checking, and signature-safe insertion.
package struct ComposeTimezoneAiStudioSheetView: View {
    let store: AppStore?
    let evaluation: RecipientTimezoneEvaluation
    let advisory: ComposeTimezoneAiAdvisory
    let localeCode: String
    let isDemoActive: Bool
    let isRunning: Bool
    @Binding var preferredLanguage: ComposeTimezoneAiLanguage
    @Binding var tone: ComposeTimezoneEtiquetteTone
    @Binding var placement: ComposeTimezonePlacement
    let onRefreshAi: () -> Void
    let onApplyDemoRegions: () -> Void
    let onScheduleWindow: (ComposeTimezoneWindowOption) -> Void
    let onInsertDraft: (String, ComposeTimezonePlacement) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var editedCourtesyText: String
    @State private var selectedWindowId: String?
    @State private var copiedFeedback: Bool = false
    @State private var copyTask: Task<Void, Never>? = nil

    package init(
        store: AppStore?,
        evaluation: RecipientTimezoneEvaluation,
        advisory: ComposeTimezoneAiAdvisory,
        localeCode: String,
        isDemoActive: Bool,
        isRunning: Bool,
        preferredLanguage: Binding<ComposeTimezoneAiLanguage>,
        tone: Binding<ComposeTimezoneEtiquetteTone>,
        placement: Binding<ComposeTimezonePlacement>,
        onRefreshAi: @escaping () -> Void,
        onApplyDemoRegions: @escaping () -> Void,
        onScheduleWindow: @escaping (ComposeTimezoneWindowOption) -> Void,
        onInsertDraft: @escaping (String, ComposeTimezonePlacement) -> Void
    ) {
        self.store = store
        self.evaluation = evaluation
        self.advisory = advisory
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self.isRunning = isRunning
        self._preferredLanguage = preferredLanguage
        self._tone = tone
        self._placement = placement
        self.onRefreshAi = onRefreshAi
        self.onApplyDemoRegions = onApplyDemoRegions
        self.onScheduleWindow = onScheduleWindow
        self.onInsertDraft = onInsertDraft
        _editedCourtesyText = State(initialValue: advisory.courtesyNoteTarget)
        let preferredWin = advisory.windowOptions.first(where: { $0.isRecommended && !$0.isImmediate })
            ?? advisory.windowOptions.first(where: { !$0.isImmediate })
            ?? advisory.windowOptions.first
        _selectedWindowId = State(initialValue: preferredWin?.id)
    }

    private var isAiEnabled: Bool { store?.settings.ai.enabled ?? false }
    private var isLocalEndpoint: Bool { store?.settings.ai.isLocalEndpoint ?? false }
    private var isCloudBlockedByPrivacy: Bool {
        (store?.composeTranslateLocalOnly ?? false) && isAiEnabled && !isLocalEndpoint
    }

    private var liveFactGuard: ComposeTimezoneFactGuardReport {
        ComposeTimezoneAiEngine.evaluateFactGuard(
            anchors: advisory.factGuard.requiredAnchors,
            against: [editedCourtesyText, advisory.courtesyNoteBackTranslation]
        )
    }

    private var selectedWindowOption: ComposeTimezoneWindowOption? {
        if let id = selectedWindowId,
           let matched = advisory.windowOptions.first(where: { $0.id == id }) {
            return matched
        }
        return advisory.windowOptions.first(where: { $0.isRecommended && !$0.isImmediate })
            ?? advisory.windowOptions.first(where: { !$0.isImmediate })
            ?? advisory.windowOptions.first
    }

    private func l(_ key: String) -> String {
        ComposeTimezoneAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeTimezoneAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            controlsBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            if evaluation.entries.isEmpty {
                emptyStateContent
            } else {
                HStack(spacing: 0) {
                    leftStrategyPane
                        .frame(width: 316)
                    Rectangle().fill(palette.borderSubtle).frame(width: 1)
                    rightBilingualEditorPane
                        .frame(maxWidth: .infinity)
                }
                .frame(maxHeight: .infinity)
            }

            SettingsFooterBar { footerContent }
        }
        .frame(width: 760, height: 580)
        .background(palette.canvasDetail)
        .onChange(of: advisory.courtesyNoteTarget) { _, newValue in
            editedCourtesyText = newValue
        }
        .onChange(of: advisory.windowOptions) { _, newOptions in
            if selectedWindowId == nil || !newOptions.contains(where: { $0.id == selectedWindowId }) {
                let best = newOptions.first(where: { $0.isRecommended && !$0.isImmediate })
                    ?? newOptions.first(where: { !$0.isImmediate })
                    ?? newOptions.first
                selectedWindowId = best?.id
            }
        }
        .onDisappear {
            copyTask?.cancel()
            copyTask = nil
        }
    }

    // MARK: - Top Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "globe.asia.australia.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("tz_ai.studio.title"))
                        .plumeFont(PlumeTypography.windowTitle)
                        .foregroundStyle(palette.inkPrimary)

                    if !evaluation.entries.isEmpty {
                        Text(
                            lf(
                                "tz_ai.studio.audience_summary_fmt",
                                Int64(advisory.culturalNotes.count),
                                advisory.inferredPrimaryLanguage.nativeName
                            )
                        )
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentAiSoft))
                    }
                }

                Text(l("tz_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }

            Spacer(minLength: 8)

            if isDemoActive {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onApplyDemoRegions()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles.rectangle.stack")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l("tz_ai.studio.demo_pill"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .help(l("tz_ai.studio.demo_pill_help"))
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 5) {
                Text(l("tz_ai.studio.controls.language"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                Menu {
                    ForEach(ComposeTimezoneAiLanguage.selectableLanguages) { lang in
                        Button {
                            preferredLanguage = lang
                        } label: {
                            if preferredLanguage == lang {
                                Label(lang.localizedLabel(localeCode: localeCode), systemImage: "checkmark")
                            } else {
                                Text(lang.localizedLabel(localeCode: localeCode))
                            }
                        }
                    }
                } label: {
                    let currentLabel = preferredLanguage == .auto
                        ? "\(l("tz_ai.lang.auto")) · \(advisory.effectiveTargetLanguage.shortCode)"
                        : preferredLanguage.localizedLabel(localeCode: localeCode)
                    compactDropdownLabel(currentLabel)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            HStack(spacing: 5) {
                Text(l("tz_ai.studio.controls.tone"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                Menu {
                    ForEach(ComposeTimezoneEtiquetteTone.allCases) { item in
                        Button {
                            tone = item
                        } label: {
                            if tone == item {
                                Label(item.localizedLabel(localeCode: localeCode), systemImage: "checkmark")
                            } else {
                                Text(item.localizedLabel(localeCode: localeCode))
                            }
                        }
                    }
                } label: {
                    compactDropdownLabel(tone.localizedLabel(localeCode: localeCode))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            HStack(spacing: 5) {
                Text(l("tz_ai.studio.controls.placement"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $placement) {
                    ForEach(ComposeTimezonePlacement.allCases) { item in
                        Text(item.localizedLabel(localeCode: localeCode)).tag(item)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
                .frame(width: 170)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 8)
        .background(palette.surfaceSubtle)
    }

    private func compactDropdownLabel(_ text: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        return HStack(spacing: 4) {
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
            Image(systemName: "chevron.down")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Empty State

    private var emptyStateContent: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer()
            Image(systemName: "globe.badge.chevron.backward")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(palette.inkTertiary)
            Text(l("tz_ai.studio.empty_title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(l("tz_ai.studio.empty_hint"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            if isDemoActive {
                Button(l("tz_ai.studio.demo_pill")) {
                    onApplyDemoRegions()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space5)
    }

    // MARK: - Left Pane: Recommended Windows + Regional Cultural Briefs

    private var leftStrategyPane: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                Text(l("tz_ai.studio.windows_header"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)

                VStack(spacing: 7) {
                    ForEach(advisory.windowOptions) { option in
                        windowOptionCard(option)
                    }
                }

                Divider().overlay(palette.borderSubtle)

                Text(l("tz_ai.studio.culture_header"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)

                VStack(spacing: 7) {
                    ForEach(advisory.culturalNotes) { note in
                        culturalBriefCard(note)
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
        .background(palette.canvasList.opacity(0.65))
    }

    private func windowOptionCard(_ option: ComposeTimezoneWindowOption) -> some View {
        let isSelected = (selectedWindowOption?.id == option.id)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(option.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .monospacedDigit()
                    .lineLimit(2)

                Spacer(minLength: 4)

                if option.isRecommended {
                    Text(l("tz_ai.studio.badge.recommended"))
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentPrimary))
                } else if option.isImmediate {
                    Text(l("tz_ai.studio.badge.immediate"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.surfaceSubtle))
                }
            }

            Text(option.localizedRationale(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Text(
                    lf(
                        "tz_ai.drawer.coverage_fmt",
                        Int64(option.coveredWorkingCount),
                        Int64(option.totalRecipientCount)
                    )
                )
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .foregroundStyle(option.coveredWorkingCount == option.totalRecipientCount ? palette.accentSuccess : palette.accentWarning)

                Spacer()

                if !option.isImmediate {
                    Button {
                        onScheduleWindow(option)
                        dismiss()
                    } label: {
                        Text(l("tz_ai.studio.apply_window"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    .focusEffectDisabled()
                }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(isSelected ? palette.accentPrimarySoft : palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                isSelected ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .contentShape(shape)
        .onTapGesture {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedWindowId = option.id
            }
        }
    }

    private func culturalBriefCard(_ note: ComposeTimezoneCulturalNote) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let dotColor: Color = switch note.courtesyStatus {
        case .workingHours: palette.accentSuccess
        case .earlyEvening: palette.accentWarning
        case .quietHours: palette.accentPrimary
        case .weekend: palette.inkTertiary
        }

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6.5, height: 6.5)
                Text(note.localizedRegionLabel(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(note.localTimeFormatted)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(dotColor)
                Spacer()
                Text(note.inferredLanguage.shortCode)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(palette.accentAiSoft))
            }

            Text(lf("tz_ai.studio.typical_window_fmt", note.typicalWorkWindow))
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(palette.inkTertiary)

            Text(note.localizedAdvice(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Right Pane: Bilingual Courtesy Editor + Back-Translation + Fact-Guard

    private var rightBilingualEditorPane: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                aiStatusNoticeIfNeeded

                factGuardCard

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("\(l("tz_ai.studio.target_pane")) · \(advisory.effectiveTargetLanguage.nativeName)")
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                        Button {
                            onRefreshAi()
                        } label: {
                            HStack(spacing: 4) {
                                if isRunning {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: "wand.and.stars")
                                        .font(.system(size: 10.5, weight: .semibold))
                                }
                                Text(isRunning ? l("tz_ai.studio.rewriting") : l("tz_ai.studio.rewrite_ai"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .disabled(isRunning)
                    }

                    TextEditor(text: $editedCourtesyText)
                        .font(.system(size: 13))
                        .scrollContentBackground(.hidden)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(9)
                        .frame(minHeight: 112, maxHeight: 148)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderStrong.opacity(0.65), lineWidth: 1)
                        )
                }

                backTranslationPaneCard
            }
            .padding(PlumeMetrics.space4)
        }
        .background(palette.canvasDetail)
    }

    @ViewBuilder
    private var aiStatusNoticeIfNeeded: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        if isCloudBlockedByPrivacy {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .foregroundStyle(palette.accentWarning)
                Text(l("tz_ai.studio.privacy_blocked"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
            }
            .padding(9)
            .background(shape.fill(palette.accentWarningSoft))
            .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 1))
        } else if !isAiEnabled {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(palette.accentAi)
                Text(l("tz_ai.studio.ai_off_hint"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                if let store {
                    Button(l("tz_ai.studio.open_ai_settings")) {
                        store.selectedSettingsTab = .ai
                        dismiss()
                        openSettings()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            .padding(9)
            .background(shape.fill(palette.surfaceSubtle))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private var factGuardCard: some View {
        let report = liveFactGuard
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let isEmpty = report.requiredAnchors.isEmpty
        let ok = report.isClean

        return HStack(spacing: 8) {
            Image(systemName: isEmpty ? "clock" : (ok ? "checkmark.seal.fill" : "exclamationmark.triangle.fill"))
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(isEmpty ? palette.inkTertiary : (ok ? palette.accentSuccess : palette.accentWarning))

            VStack(alignment: .leading, spacing: 2) {
                Text(
                    isEmpty
                        ? l("tz_ai.fact_guard.empty")
                        : (
                            ok
                                ? lf("tz_ai.fact_guard.clean", Int64(report.totalCount))
                                : lf("tz_ai.fact_guard.drift_fmt", report.missingAnchors.joined(separator: ", "))
                        )
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(isEmpty ? palette.inkSecondary : (ok ? palette.accentSuccess : palette.accentWarning))

                if !report.requiredAnchors.isEmpty {
                    Text(report.requiredAnchors.joined(separator: " · "))
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(palette.inkTertiary)
                }
            }

            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            shape.fill(
                isEmpty ? palette.surfaceSubtle : (ok ? palette.accentSuccessSoft.opacity(0.6) : palette.accentWarningSoft.opacity(0.65))
            )
        )
        .overlay(
            shape.strokeBorder(
                (isEmpty ? palette.borderSubtle : (ok ? palette.accentSuccess : palette.accentWarning)).opacity(0.32),
                lineWidth: 1
            )
        )
    }

    private var backTranslationPaneCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(l("tz_ai.studio.back_pane"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                Text(advisory.isOfflineHeuristic ? l("tz_ai.drawer.mode_offline") : l("tz_ai.drawer.mode_live"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
            }

            Text(advisory.courtesyNoteBackTranslation)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer

    private var footerContent: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(l("tz_ai.studio.close")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))

            Spacer()

            Button {
                copyBilingualBundle()
            } label: {
                Label(
                    copiedFeedback ? l("tz_ai.studio.copied") : l("tz_ai.studio.copy_bilingual"),
                    systemImage: copiedFeedback ? "checkmark" : "doc.on.doc"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            .disabled(editedCourtesyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            if let win = selectedWindowOption, !win.isImmediate {
                Button {
                    onScheduleWindow(win)
                    dismiss()
                } label: {
                    Label(l("tz_ai.studio.apply_window"), systemImage: "calendar.badge.clock")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            }

            Button {
                let text = editedCourtesyText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { return }
                onInsertDraft(text, placement)
                dismiss()
            } label: {
                Label(l("tz_ai.studio.insert_draft"), systemImage: "text.insert")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
            .disabled(editedCourtesyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func copyBilingualBundle() {
        let target = editedCourtesyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return }
        let combined = """
        [\(advisory.effectiveTargetLanguage.nativeName)]
        \(target)

        [\(l("tz_ai.studio.back_pane"))]
        \(advisory.courtesyNoteBackTranslation)
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(combined, forType: .string)
        copiedFeedback = true
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            copiedFeedback = false
        }
    }
}
