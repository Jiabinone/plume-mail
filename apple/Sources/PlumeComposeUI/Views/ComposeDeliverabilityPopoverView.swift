import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

/// Compact toolbar pill displaying live deliverability score & grade when draft has content,
/// opening `ComposeDeliverabilityPopoverView` on click, plus an optional instant Undo pill.
struct ComposeDeliverabilityPillButton: View {
    let report: ComposeDeliverabilityReport
    let localeCode: String
    var compact: Bool = false
    var canUndoSubjectFix: Bool = false
    var isDemoMode: Bool = false
    var onNormalizeSubject: (() -> Void)? = nil
    var onUndoSubjectFix: (() -> Void)? = nil
    var onLoadDemoSample: (() -> Void)? = nil
    var onOpenAiCoach: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPopoverPresented: Bool = false

    private var gradeTint: Color {
        switch report.grade {
        case .empty: palette.inkSecondary
        case .clean: palette.accentSuccess
        case .caution: palette.accentWarning
        case .risky: palette.accentDanger
        }
    }

    private var pillBackground: Color {
        if isPopoverPresented { return palette.accentPrimarySoft }
        switch report.grade {
        case .empty: return palette.surfaceSubtle
        case .clean: return palette.accentSuccessSoft
        case .caution: return palette.accentWarningSoft
        case .risky: return palette.accentDangerSoft
        }
    }

    private var pillBorder: Color {
        if isPopoverPresented {
            return palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.28)
        }
        switch report.grade {
        case .empty: return palette.borderSubtle
        case .clean: return palette.accentSuccess.opacity(palette.isDark ? 0.34 : 0.24)
        case .caution: return palette.accentWarning.opacity(palette.isDark ? 0.36 : 0.26)
        case .risky: return palette.accentDanger.opacity(palette.isDark ? 0.38 : 0.28)
        }
    }

    private var statusIcon: String {
        switch report.grade {
        case .empty: "shield"
        case .clean: "checkmark.shield.fill"
        case .caution: "exclamationmark.shield.fill"
        case .risky: "xmark.shield.fill"
        }
    }

    private var displayLabel: String {
        ComposeDeliverabilityL10n.pillLabel(
            for: report,
            localeCode: localeCode,
            compact: compact
        )
    }

    var body: some View {
        HStack(spacing: PlumeMetrics.space1 + 2) {
            if canUndoSubjectFix, !isPopoverPresented, let onUndoSubjectFix {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onUndoSubjectFix()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 10, weight: .semibold))
                        Text(ComposeDeliverabilityL10n.string("compose.deliverability.action.undo_subject", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                    .overlay(
                        Capsule().strokeBorder(
                            palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.24),
                            lineWidth: 1
                        )
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .fixedSize()
            }

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isPopoverPresented.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: statusIcon)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(isPopoverPresented ? palette.accentPrimary : gradeTint)

                    Text(displayLabel)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .monospacedDigit()
                        .foregroundStyle(
                            isPopoverPresented
                                ? palette.accentPrimary
                                : palette.inkPrimary
                        )
                        .lineLimit(1)

                    if !compact {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(isPopoverPresented ? palette.accentPrimary : palette.inkTertiary)
                    }
                }
                .padding(.horizontal, compact ? 7.5 : 9)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(pillBackground))
                .overlay(Capsule().strokeBorder(pillBorder, lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()
            .fixedSize()
            .help(ComposeDeliverabilityL10n.string("compose.deliverability.pill.help", localeCode: localeCode))
            .accessibilityLabel(
                "\(ComposeDeliverabilityL10n.string("compose.deliverability.pill.accessibility", localeCode: localeCode)): \(displayLabel)"
            )
            .popover(isPresented: $isPopoverPresented, arrowEdge: .bottom) {
                ComposeDeliverabilityPopoverView(
                    report: report,
                    localeCode: localeCode,
                    canUndoSubjectFix: canUndoSubjectFix,
                    isDemoMode: isDemoMode,
                    onNormalizeSubject: onNormalizeSubject,
                    onUndoSubjectFix: onUndoSubjectFix,
                    onLoadDemoSample: onLoadDemoSample,
                    onOpenAiCoach: onOpenAiCoach.map { openAction in
                        {
                            isPopoverPresented = false
                            DispatchQueue.main.async {
                                openAction()
                            }
                        }
                    }
                )
            }
        }
    }
}

/// Plume Atelier 340pt popover displaying local heuristic deliverability score,
/// categorized spam-risk signals with evidence chips, and one-click subject normalization.
struct ComposeDeliverabilityPopoverView: View {
    let report: ComposeDeliverabilityReport
    let localeCode: String
    var canUndoSubjectFix: Bool = false
    var isDemoMode: Bool = false
    var onNormalizeSubject: (() -> Void)? = nil
    var onUndoSubjectFix: (() -> Void)? = nil
    var onLoadDemoSample: (() -> Void)? = nil
    var onOpenAiCoach: (() -> Void)? = nil

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    private var gradeColor: Color {
        switch report.grade {
        case .empty: palette.inkSecondary
        case .clean: palette.accentSuccess
        case .caution: palette.accentWarning
        case .risky: palette.accentDanger
        }
    }

    private var gradeSoftBackground: Color {
        switch report.grade {
        case .empty: palette.surfaceSubtle
        case .clean: palette.accentSuccessSoft
        case .caution: palette.accentWarningSoft
        case .risky: palette.accentDangerSoft
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headerSection
            scoreSummaryCard

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            signalsSection

            if (report.canFixSubject && onNormalizeSubject != nil)
                || (canUndoSubjectFix && onUndoSubjectFix != nil) {
                actionSection
            }

            if let onOpenAiCoach {
                aiCoachStripSection(onOpenAiCoach: onOpenAiCoach)
            }

            footerSection
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 340)
        .background(palette.surfaceCard)
        .presentationBackground(palette.surfaceCard)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            Text(ComposeDeliverabilityL10n.string("compose.deliverability.popover.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)

            Spacer(minLength: 0)

            HStack(spacing: 5) {
                Circle()
                    .fill(gradeColor)
                    .frame(width: 5.5, height: 5.5)
                Text(ComposeDeliverabilityL10n.gradeLabel(for: report.grade, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(gradeColor)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(gradeSoftBackground))
        }
    }

    // MARK: - Score Ring & Progress Bar Card

    private var scoreSummaryCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let progress = Double(report.score) / 100.0
        let signalCountLabel = report.signals.isEmpty
            ? ComposeDeliverabilityL10n.string("compose.deliverability.popover.zero_signals", localeCode: localeCode)
            : ComposeDeliverabilityL10n.format(
                "compose.deliverability.popover.signals_count",
                localeCode: localeCode,
                Int64(report.signals.count)
            )

        return HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                Circle()
                    .stroke(palette.borderSubtle, lineWidth: 4.5)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        gradeColor,
                        style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(
                        reduceMotion ? nil : PlumeMotion.snappy,
                        value: report.score
                    )
                Text("\(report.score)")
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.bold)
                    .monospacedDigit()
                    .foregroundStyle(palette.inkPrimary)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(
                        ComposeDeliverabilityL10n.format(
                            "compose.deliverability.popover.score_summary",
                            localeCode: localeCode,
                            Int64(report.score)
                        )
                    )
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(palette.inkPrimary)

                    Spacer(minLength: 0)

                    Text(signalCountLabel)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(report.signals.isEmpty ? palette.accentSuccess : palette.inkSecondary)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.borderSubtle)
                        Capsule()
                            .fill(gradeColor)
                            .frame(width: max(0, geo.size.width * progress))
                    }
                }
                .frame(height: 4)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Signals List

    @ViewBuilder
    private var signalsSection: some View {
        if report.signals.isEmpty {
            let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 2) {
                    Text(ComposeDeliverabilityL10n.string("compose.deliverability.clean.title", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(ComposeDeliverabilityL10n.string("compose.deliverability.clean.subtitle", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(shape.fill(palette.accentSuccessSoft))
            .overlay(
                shape.strokeBorder(
                    palette.accentSuccess.opacity(palette.isDark ? 0.30 : 0.22),
                    lineWidth: 1
                )
            )
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
                    ForEach(report.signals) { signal in
                        signalRow(signal)
                    }
                }
            }
            .frame(maxHeight: 260)
        }
    }

    private func signalRow(_ signal: ComposeDeliverabilitySignal) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let accent = signalAccent(signal.severity)
        let softBg = signalSoftBackground(signal.severity)

        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                Circle()
                    .fill(accent)
                    .frame(width: 6, height: 6)

                Text(ComposeDeliverabilityL10n.signalTitle(for: signal, localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                Spacer(minLength: 0)

                Text("-\(signal.deduction)")
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(accent)
            }

            Text(ComposeDeliverabilityL10n.signalExplanation(for: signal, localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(ComposeDeliverabilityL10n.signalSuggestion(for: signal, localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)

            if !signal.evidence.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                    ForEach(signal.evidence, id: \.self) { token in
                        evidenceChip(token, accent: accent)
                    }
                }
                .padding(.top, 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(shape.fill(softBg))
        .overlay(
            shape.strokeBorder(
                accent.opacity(palette.isDark ? 0.28 : 0.20),
                lineWidth: 1
            )
        )
    }

    private func evidenceChip(_ token: String, accent: Color) -> some View {
        let chipShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        return Text(token)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .lineLimit(1)
            .truncationMode(.middle)
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(chipShape.fill(palette.surfaceCardElevated.opacity(palette.isDark ? 0.72 : 0.88)))
            .overlay(
                chipShape.strokeBorder(accent.opacity(palette.isDark ? 0.30 : 0.22), lineWidth: 0.75)
            )
    }

    private func signalAccent(_ severity: ComposeDeliverabilitySeverity) -> Color {
        switch severity {
        case .info: palette.accentPrimary
        case .warning: palette.accentWarning
        case .critical: palette.accentDanger
        }
    }

    private func signalSoftBackground(_ severity: ComposeDeliverabilitySeverity) -> Color {
        switch severity {
        case .info: palette.accentPrimarySoft
        case .warning: palette.accentWarningSoft
        case .critical: palette.accentDangerSoft
        }
    }

    // MARK: - Actions & Footer

    private var actionSection: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return HStack(spacing: PlumeMetrics.space2) {
            if report.canFixSubject, let onNormalizeSubject {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onNormalizeSubject()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 11, weight: .semibold))
                        Text(ComposeDeliverabilityL10n.string("compose.deliverability.action.fix_subject", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6.5)
                    .background(shape.fill(palette.accentPrimary))
                    .contentShape(shape)
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
                .focusEffectDisabled()
                .help(ComposeDeliverabilityL10n.string("compose.deliverability.action.fix_subject_help", localeCode: localeCode))
            }

            if canUndoSubjectFix, let onUndoSubjectFix {
                if !report.canFixSubject {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.accentSuccess)
                        Text(ComposeDeliverabilityL10n.string("compose.deliverability.action.subject_fixed", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onUndoSubjectFix()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(ComposeDeliverabilityL10n.string("compose.deliverability.action.undo_subject", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(shape.fill(palette.accentPrimarySoft))
                    .overlay(
                        shape.strokeBorder(
                            palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.24),
                            lineWidth: 1
                        )
                    )
                    .contentShape(shape)
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
            }
        }
    }

    private var footerSection: some View {
        HStack(spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 10, weight: .medium))
                Text(ComposeDeliverabilityL10n.string("compose.deliverability.footer.local_badge", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
            }
            .foregroundStyle(palette.inkTertiary)

            Spacer(minLength: 0)

            if isDemoMode, let onLoadDemoSample {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onLoadDemoSample()
                    }
                } label: {
                    Text(ComposeDeliverabilityL10n.string("compose.deliverability.action.demo_sample", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentPrimary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help(ComposeDeliverabilityL10n.string("compose.deliverability.action.demo_sample_help", localeCode: localeCode))
            }
        }
    }
}
