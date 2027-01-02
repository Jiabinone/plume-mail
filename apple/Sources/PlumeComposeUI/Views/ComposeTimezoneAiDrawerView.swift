import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact inline Atelier drawer mounted below `ComposeRecipientTimezoneStripView`.
/// Displays timing verdict, bilingual send strategy, best window scheduling CTA,
/// target-language courtesy note + back-translation verification, Fact-Guard status,
/// and 1-click signature-safe insertion into the compose body.
package struct ComposeTimezoneAiDrawerView: View {
    let advisory: ComposeTimezoneAiAdvisory
    let localeCode: String
    let isRunning: Bool
    @Binding var preferredLanguage: ComposeTimezoneAiLanguage
    @Binding var tone: ComposeTimezoneEtiquetteTone
    @Binding var placement: ComposeTimezonePlacement
    @Binding var showSecondaryBilingual: Bool
    let canInsertToDraft: Bool
    let onRefresh: () -> Void
    let onOpenStudio: () -> Void
    let onScheduleWindow: (ComposeTimezoneWindowOption) -> Void
    let onInsertNote: (String, ComposeTimezonePlacement) -> Void
    let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var insertedFeedback: Bool = false
    @State private var feedbackTask: Task<Void, Never>? = nil

    private func l(_ key: String) -> String {
        ComposeTimezoneAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeTimezoneAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var verdictColor: Color {
        switch advisory.verdict {
        case .sendNowFriendly: palette.accentSuccess
        case .scheduleLocalMorning: palette.accentPrimary
        case .weekendCaution: palette.accentWarning
        case .multiRegionOverlap: palette.accentAi
        }
    }

    private var verdictSoftColor: Color {
        switch advisory.verdict {
        case .sendNowFriendly: palette.accentSuccessSoft
        case .scheduleLocalMorning: palette.accentPrimarySoft
        case .weekendCaution: palette.accentWarningSoft
        case .multiRegionOverlap: palette.accentAiSoft
        }
    }

    private var bestScheduledWindow: ComposeTimezoneWindowOption? {
        advisory.windowOptions.first(where: { $0.isRecommended && !$0.isImmediate })
            ?? advisory.windowOptions.first(where: { !$0.isImmediate })
            ?? advisory.windowOptions.first
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        VStack(alignment: .leading, spacing: 8) {
            headerControlsRow

            strategyAndWindowRow

            courtesyPreviewCard

            bottomActionBar
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.28 : 0.36)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
        .onDisappear {
            feedbackTask?.cancel()
            feedbackTask = nil
        }
    }

    // MARK: - Header Controls (Wrapped cleanly without truncation)

    private var headerControlsRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)

                Text(l("tz_ai.drawer.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                verdictBadge

                if advisory.isUrgentDetected {
                    Text(l("tz_ai.drawer.urgent_badge"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentDanger)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentDangerSoft))
                }

                Spacer(minLength: 4)

                if isRunning {
                    ProgressView()
                        .controlSize(.mini)
                }

                Button {
                    onOpenStudio()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "globe.badge.chevron.backward")
                            .font(.system(size: 10, weight: .semibold))
                        Text(l("tz_ai.drawer.open_studio"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(palette.accentAi)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .fixedSize()

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onCollapse()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 18, height: 18)
                        .contentShape(Circle())
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.92))
                .focusEffectDisabled()
                .help(l("tz_ai.drawer.collapse_help"))
            }

            HStack(spacing: 6) {
                languageMenu
                toneMenu
                bilingualToggleChip
                Spacer(minLength: 4)
                Text(advisory.isOfflineHeuristic ? l("tz_ai.drawer.mode_offline") : l("tz_ai.drawer.mode_live"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
            }
        }
    }

    private var verdictBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: advisory.verdict.systemImage)
                .font(.system(size: 9.5, weight: .semibold))
            Text(advisory.verdict.localizedLabel(localeCode: localeCode))
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(verdictColor)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2)
        .background(Capsule().fill(verdictSoftColor))
    }

    private var languageMenu: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        let labelText = preferredLanguage == .auto
            ? "\(l("tz_ai.lang.auto")) · \(advisory.effectiveTargetLanguage.shortCode)"
            : preferredLanguage.localizedLabel(localeCode: localeCode)

        return Menu {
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
            HStack(spacing: 4) {
                Image(systemName: "character.bubble")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(palette.accentAi)
                Text(labelText)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var toneMenu: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        return Menu {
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
            HStack(spacing: 4) {
                Text(tone.localizedLabel(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var bilingualToggleChip: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showSecondaryBilingual.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: showSecondaryBilingual ? "eye.fill" : "eye.slash")
                    .font(.system(size: 9.5, weight: .medium))
                Text(l("tz_ai.drawer.bilingual_toggle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
            }
            .foregroundStyle(showSecondaryBilingual ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(shape.fill(showSecondaryBilingual ? palette.accentPrimarySoft : palette.surfaceCard))
            .overlay(
                shape.strokeBorder(
                    showSecondaryBilingual ? palette.accentPrimary.opacity(0.32) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
    }

    // MARK: - Strategy & Recommended Window

    private var strategyAndWindowRow: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(advisory.localizedStrategySummary(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if let bestWindow = bestScheduledWindow {
                    HStack(spacing: 5) {
                        Text(l("tz_ai.drawer.recommended_window"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                        Text(bestWindow.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(palette.inkPrimary)
                        Text("·")
                            .foregroundStyle(palette.inkTertiary)
                        Text(
                            lf(
                                "tz_ai.drawer.coverage_fmt",
                                Int64(bestWindow.coveredWorkingCount),
                                Int64(bestWindow.totalRecipientCount)
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    }
                }
            }

            Spacer(minLength: 6)

            if let bestWindow = bestScheduledWindow, !bestWindow.isImmediate {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onScheduleWindow(bestWindow)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 10, weight: .semibold))
                        Text(l("tz_ai.drawer.schedule_now"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 4.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(palette.accentPrimary)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .fixedSize()
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6.5)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Courtesy Preview & Back-Translation

    private var courtesyPreviewCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("\(l("tz_ai.drawer.courtesy_preview")) · \(advisory.effectiveTargetLanguage.nativeName)")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)

                Spacer()

                factGuardInlineBadge
            }

            Text(advisory.courtesyNoteTarget)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if showSecondaryBilingual && advisory.courtesyNoteBackTranslation != advisory.courtesyNoteTarget {
                Divider().overlay(palette.borderSubtle)

                VStack(alignment: .leading, spacing: 2) {
                    Text(l("tz_ai.drawer.back_translation_label"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(advisory.courtesyNoteBackTranslation)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var factGuardInlineBadge: some View {
        let report = advisory.factGuard
        let isEmpty = report.requiredAnchors.isEmpty
        let ok = report.isClean
        let text: String = if isEmpty {
            l("tz_ai.fact_guard.empty")
        } else if ok {
            lf("tz_ai.fact_guard.clean", Int64(report.totalCount))
        } else {
            lf("tz_ai.fact_guard.drift_fmt", report.missingAnchors.joined(separator: ", "))
        }
        let fg: Color = isEmpty ? palette.inkTertiary : (ok ? palette.accentSuccess : palette.accentWarning)

        return HStack(spacing: 3.5) {
            Image(systemName: isEmpty ? "clock" : (ok ? "checkmark.seal.fill" : "exclamationmark.triangle.fill"))
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .font(.system(size: 10, weight: .medium).monospacedDigit())
        }
        .foregroundStyle(fg)
    }

    // MARK: - Bottom Action Bar

    private var bottomActionBar: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        return HStack(spacing: 6) {
            Button {
                onRefresh()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(l("tz_ai.drawer.refresh"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 4)
                .background(shape.fill(palette.surfaceCard))
                .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .disabled(isRunning)

            Spacer(minLength: 4)

            if insertedFeedback {
                Label(l("tz_ai.drawer.inserted_feedback"), systemImage: "checkmark.circle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
            }

            Button {
                triggerInsert(placement: .prependOpening)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "text.insert")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(l("tz_ai.drawer.insert_opening"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(shape.fill(palette.accentPrimarySoft))
                .overlay(shape.strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .disabled(!canInsertToDraft)
            .opacity(canInsertToDraft ? 1 : 0.45)

            Button {
                triggerInsert(placement: .appendClosing)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "text.append")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(l("tz_ai.drawer.insert_closing"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(shape.fill(palette.accentPrimary))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .disabled(!canInsertToDraft)
            .opacity(canInsertToDraft ? 1 : 0.45)
        }
    }

    private func triggerInsert(placement targetPlacement: ComposeTimezonePlacement) {
        self.placement = targetPlacement
        onInsertNote(advisory.courtesyNoteTarget, targetPlacement)
        insertedFeedback = true
        feedbackTask?.cancel()
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            insertedFeedback = false
        }
    }
}
