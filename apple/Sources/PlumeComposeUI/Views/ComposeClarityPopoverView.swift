import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

/// Compact toolbar pill displaying live reading time and clarity grade, opening
/// `ComposeClarityPopoverView` on click, plus an optional instant Undo Split pill.
struct ComposeClarityPillButton: View {
    let report: ComposeClarityReport
    let localeCode: String
    var compact: Bool = false
    var canUndoAutoBreak: Bool = false
    var onAutoBreakParagraphs: (() -> Void)? = nil
    var onUndoAutoBreak: (() -> Void)? = nil
    var onOpenAiClarityStudio: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPopoverPresented: Bool = false

    private var gradeTint: Color {
        switch report.grade {
        case .empty: palette.inkSecondary
        case .crisp: palette.accentSuccess
        case .attention: palette.accentWarning
        case .blocker: palette.accentDanger
        }
    }

    private var pillForeground: Color {
        if isPopoverPresented { return palette.accentPrimary }
        return gradeTint
    }

    private var pillBackground: Color {
        if isPopoverPresented { return palette.accentPrimarySoft }
        switch report.grade {
        case .empty: return palette.surfaceSubtle
        case .crisp: return palette.accentSuccessSoft
        case .attention: return palette.accentWarningSoft
        case .blocker: return palette.accentDangerSoft
        }
    }

    private var pillBorder: Color {
        if isPopoverPresented {
            return palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.28)
        }
        switch report.grade {
        case .empty: return palette.borderSubtle
        case .crisp: return palette.accentSuccess.opacity(palette.isDark ? 0.34 : 0.24)
        case .attention: return palette.accentWarning.opacity(palette.isDark ? 0.36 : 0.26)
        case .blocker: return palette.accentDanger.opacity(palette.isDark ? 0.38 : 0.28)
        }
    }

    private var displayLabel: String {
        if compact {
            if report.grade == .empty {
                return ComposeClarityL10n.string("compose.clarity.pill.empty", localeCode: localeCode)
            }
            return ComposeClarityL10n.formattedDuration(
                seconds: report.estimatedReadSeconds,
                localeCode: localeCode
            )
        }
        return ComposeClarityL10n.pillLabel(for: report, localeCode: localeCode)
    }

    var body: some View {
        HStack(spacing: PlumeMetrics.space1 + 2) {
            if canUndoAutoBreak, !isPopoverPresented, let onUndoAutoBreak {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onUndoAutoBreak()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 10, weight: .semibold))
                        Text(ComposeClarityL10n.string("compose.clarity.action.undo_break", localeCode: localeCode))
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
                    if report.grade == .empty {
                        Image(systemName: "text.alignleft")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(pillForeground)
                    } else {
                        Circle()
                            .fill(isPopoverPresented ? palette.accentPrimary : gradeTint)
                            .frame(width: 6, height: 6)
                    }

                    Text(displayLabel)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .monospacedDigit()
                        .foregroundStyle(
                            isPopoverPresented
                                ? palette.accentPrimary
                                : (report.grade == .empty ? palette.inkSecondary : palette.inkPrimary)
                        )
                        .lineLimit(1)

                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(isPopoverPresented ? palette.accentPrimary : palette.inkTertiary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(pillBackground))
                .overlay(Capsule().strokeBorder(pillBorder, lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()
            .fixedSize()
            .help(ComposeClarityL10n.string("compose.clarity.pill.help", localeCode: localeCode))
            .accessibilityLabel(
                "\(ComposeClarityL10n.string("compose.clarity.pill.accessibility", localeCode: localeCode)): \(displayLabel)"
            )
            .popover(isPresented: $isPopoverPresented, arrowEdge: .bottom) {
                ComposeClarityPopoverView(
                    report: report,
                    localeCode: localeCode,
                    canUndoAutoBreak: canUndoAutoBreak,
                    onAutoBreakParagraphs: onAutoBreakParagraphs,
                    onUndoAutoBreak: onUndoAutoBreak,
                    onOpenAiClarityStudio: onOpenAiClarityStudio.map { openAction in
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

/// Plume Atelier popover showing bilingual reading metrics, mobile subject-line preview,
/// actionable clarity findings, and one-click safe paragraph splitting with Undo.
struct ComposeClarityPopoverView: View {
    let report: ComposeClarityReport
    let localeCode: String
    var canUndoAutoBreak: Bool = false
    var onAutoBreakParagraphs: (() -> Void)? = nil
    var onUndoAutoBreak: (() -> Void)? = nil
    var onOpenAiClarityStudio: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var gradeColor: Color {
        switch report.grade {
        case .empty: palette.inkSecondary
        case .crisp: palette.accentSuccess
        case .attention: palette.accentWarning
        case .blocker: palette.accentDanger
        }
    }

    private var gradeSoftBackground: Color {
        switch report.grade {
        case .empty: palette.surfaceSubtle
        case .crisp: palette.accentSuccessSoft
        case .attention: palette.accentWarningSoft
        case .blocker: palette.accentDangerSoft
        }
    }

    private var subjectFitColor: Color {
        switch report.subjectFit {
        case .empty: palette.inkTertiary
        case .concise: palette.accentSuccess
        case .moderate: palette.accentWarning
        case .tooLong: palette.accentDanger
        }
    }

    private var subjectFitSoftBackground: Color {
        switch report.subjectFit {
        case .empty: palette.surfaceSubtle
        case .concise: palette.accentSuccessSoft
        case .moderate: palette.accentWarningSoft
        case .tooLong: palette.accentDangerSoft
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headerSection
            metricsStrip
            mobileSubjectPreviewCard

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            findingsSection

            if (report.hasDenseParagraph && onAutoBreakParagraphs != nil)
                || (canUndoAutoBreak && onUndoAutoBreak != nil) {
                actionSection
            }

            if let onOpenAiClarityStudio {
                aiRewriterCtaSection(onOpenAiClarityStudio: onOpenAiClarityStudio)
            }

            footerSection
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 320)
        .background(palette.surfaceCard)
        .presentationBackground(palette.surfaceCard)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Image(systemName: "gauge.with.dots.needle.33percent")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            Text(ComposeClarityL10n.string("compose.clarity.popover.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)

            Spacer(minLength: 0)

            HStack(spacing: 5) {
                Circle()
                    .fill(gradeColor)
                    .frame(width: 5.5, height: 5.5)
                Text(ComposeClarityL10n.gradeLabel(for: report.grade, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(gradeColor)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(gradeSoftBackground))
        }
    }

    // MARK: - Metrics Strip

    private var metricsStrip: some View {
        let durationText = report.estimatedReadSeconds == 0
            ? ComposeClarityL10n.formattedDuration(seconds: 0, localeCode: localeCode)
            : ComposeClarityL10n.formattedDuration(seconds: report.estimatedReadSeconds, localeCode: localeCode)

        return HStack(spacing: PlumeMetrics.space1 + 2) {
            metricTile(
                value: durationText,
                label: ComposeClarityL10n.string("compose.clarity.metric.read_time", localeCode: localeCode)
            )
            metricTile(
                value: "\(report.wordCount)",
                label: ComposeClarityL10n.string("compose.clarity.metric.words", localeCode: localeCode)
            )
            metricTile(
                value: "\(report.cjkCharCount)",
                label: ComposeClarityL10n.string("compose.clarity.metric.cjk", localeCode: localeCode)
            )
            metricTile(
                value: "\(report.paragraphCount)",
                label: ComposeClarityL10n.string("compose.clarity.metric.paragraphs", localeCode: localeCode)
            )
        }
    }

    private func metricTile(value: String, label: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text(label)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Mobile Subject Preview

    private var mobileSubjectPreviewCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let ratio = min(1.0, Double(report.subjectLength) / Double(ComposeClarityEngine.conciseSubjectLimit))

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: PlumeMetrics.space1 + 2) {
                Image(systemName: "iphone")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)

                Text(ComposeClarityL10n.string("compose.clarity.subject.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)

                Spacer(minLength: 0)

                Text(
                    ComposeClarityL10n.format(
                        "compose.clarity.subject.counter",
                        localeCode: localeCode,
                        Int64(report.subjectLength)
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .monospacedDigit()
                .foregroundStyle(subjectFitColor)

                Text(ComposeClarityL10n.subjectFitLabel(for: report.subjectFit, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(subjectFitColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(subjectFitSoftBackground))
            }

            Text(
                report.mobileSubjectPreview.isEmpty
                    ? ComposeClarityL10n.string("compose.clarity.subject.empty_placeholder", localeCode: localeCode)
                    : report.mobileSubjectPreview
            )
            .plumeFont(PlumeTypography.caption)
            .fontWeight(report.mobileSubjectPreview.isEmpty ? .regular : .medium)
            .foregroundStyle(report.mobileSubjectPreview.isEmpty ? palette.inkTertiary : palette.inkPrimary)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.borderSubtle)
                    Capsule()
                        .fill(subjectFitColor)
                        .frame(width: max(0, geo.size.width * ratio))
                }
            }
            .frame(height: 3)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Findings

    @ViewBuilder
    private var findingsSection: some View {
        if report.findings.isEmpty {
            if report.grade == .empty {
                Text(ComposeClarityL10n.string("compose.clarity.empty.hint", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 2)
            } else {
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.accentSuccess)
                        .padding(.top, 1)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(ComposeClarityL10n.string("compose.clarity.crisp.title", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        Text(ComposeClarityL10n.string("compose.clarity.crisp.subtitle", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .background(shape.fill(palette.accentSuccessSoft))
                .overlay(
                    shape.strokeBorder(
                        palette.accentSuccess.opacity(palette.isDark ? 0.30 : 0.22),
                        lineWidth: 1
                    )
                )
            }
        } else {
            VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
                ForEach(report.findings) { finding in
                    findingRow(finding)
                }
            }
        }
    }

    private func findingRow(_ finding: ComposeClarityFinding) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let accent: Color = {
            switch finding.kind {
            case .unresolvedPlaceholder: palette.accentDanger
            case .denseParagraph, .longSubject: palette.accentWarning
            case .excessiveEmphasis: palette.accentWarning
            }
        }()
        let softBg: Color = {
            switch finding.kind {
            case .unresolvedPlaceholder: palette.accentDangerSoft
            case .denseParagraph, .longSubject, .excessiveEmphasis: palette.accentWarningSoft
            }
        }()
        let symbol: String = {
            switch finding.kind {
            case .unresolvedPlaceholder: "exclamationmark.triangle.fill"
            case .denseParagraph: "text.alignleft"
            case .longSubject: "text.line.first.and.arrowtriangle.forward"
            case .excessiveEmphasis: "megaphone.fill"
            }
        }()

        return HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(accent)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(ComposeClarityL10n.findingTitle(for: finding, localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                Text(ComposeClarityL10n.findingHint(for: finding, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(shape.fill(softBg))
        .overlay(
            shape.strokeBorder(
                accent.opacity(palette.isDark ? 0.30 : 0.22),
                lineWidth: 1
            )
        )
    }

    // MARK: - Actions & Footer

    private var actionSection: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if report.hasDenseParagraph, let onAutoBreakParagraphs {
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onAutoBreakParagraphs()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "rectangle.split.1x2")
                            .font(.system(size: 11, weight: .semibold))
                        Text(ComposeClarityL10n.string("compose.clarity.action.break_paragraphs", localeCode: localeCode))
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
                .help(ComposeClarityL10n.string("compose.clarity.action.break_paragraphs_help", localeCode: localeCode))
            }

            if canUndoAutoBreak, let onUndoAutoBreak {
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                if !report.hasDenseParagraph {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.accentSuccess)
                        Text(ComposeClarityL10n.string("compose.clarity.action.undo_applied", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onUndoAutoBreak()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(ComposeClarityL10n.string("compose.clarity.action.undo_break", localeCode: localeCode))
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

    private func aiRewriterCtaSection(onOpenAiClarityStudio: @escaping () -> Void) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let isHighlighted = report.grade != .crisp && report.grade != .empty

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(ComposeClarityAiL10n.string("clarity_ai.popover.cta_title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 0)
            }

            Text(ComposeClarityAiL10n.string("clarity_ai.popover.cta_subtitle", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onOpenAiClarityStudio()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "wand.and.sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(ComposeClarityAiL10n.string("clarity_ai.popover.cta_button", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(isHighlighted ? palette.inkOnAccent : palette.accentAi)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(shape.fill(isHighlighted ? palette.accentAi : palette.accentAiSoft))
                .overlay(
                    shape.strokeBorder(
                        isHighlighted ? Color.clear : palette.accentAi.opacity(palette.isDark ? 0.34 : 0.24),
                        lineWidth: 1
                    )
                )
                .contentShape(shape)
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
            .focusEffectDisabled()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8.5)
        .background(shape.fill(isHighlighted ? palette.accentAiSoft : palette.surfaceSubtle))
        .overlay(
            shape.strokeBorder(
                isHighlighted
                    ? palette.accentAi.opacity(palette.isDark ? 0.34 : 0.24)
                    : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }

    private var footerSection: some View {
        HStack(spacing: 5) {
            Image(systemName: "lock.shield")
                .font(.system(size: 10, weight: .medium))
            Text(ComposeClarityL10n.string("compose.clarity.footer.local_badge", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
        }
        .foregroundStyle(palette.inkTertiary)
    }
}
