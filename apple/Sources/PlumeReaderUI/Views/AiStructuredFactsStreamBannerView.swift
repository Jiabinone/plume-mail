import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact Atelier banner displaying live Responses API streaming status, Stop control,
/// TTFT / throughput / glossary telemetry pills, progressive category counts, and a
/// collapsible Reasoning Trace disclosure shared between the inline Reader card and Studio sheet.
package struct AiStructuredFactsStreamBannerView: View {
    package let liveState: AiStructuredFactsLiveState
    package let localeCode: String
    package var compact: Bool = false
    package let onStop: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isReasoningExpanded: Bool = false

    package init(
        liveState: AiStructuredFactsLiveState,
        localeCode: String,
        compact: Bool = false,
        onStop: @escaping () -> Void
    ) {
        self.liveState = liveState
        self.localeCode = localeCode
        self.compact = compact
        self.onStop = onStop
    }

    private func s(_ key: String) -> String {
        AiStructuredFactsStreamL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: s(key),
            locale: Locale(identifier: AiStructuredFactsStreamL10n.resolvedLocaleCode(from: localeCode)),
            arguments: args
        )
    }

    private var trimmedReasoning: String {
        liveState.reasoningText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            topStatusRow

            if liveState.isStreaming {
                progressiveCountersRow
                if !liveState.progress.partialExecutiveBrief.isEmpty {
                    partialBriefPreview(liveState.progress.partialExecutiveBrief)
                }
            } else if liveState.wasCanceled {
                Text(s("facts.stream.canceled_partial"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentWarning)
            }

            if liveState.isStreaming || !trimmedReasoning.isEmpty {
                reasoningDisclosureSection
            }
        }
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.vertical, compact ? 8 : 9)
        .background(
            shape.fill(
                liveState.isStreaming
                    ? palette.accentAiSoft.opacity(palette.isDark ? 0.36 : 0.50)
                    : palette.surfaceSubtle
            )
        )
        .overlay(
            shape.strokeBorder(
                liveState.isStreaming ? palette.accentAi.opacity(0.28) : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .onChange(of: liveState.isReasoningActive) { _, active in
            if active && !isReasoningExpanded {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isReasoningExpanded = true
                }
            }
        }
    }

    // MARK: - Status & Telemetry

    private var topStatusRow: some View {
        HStack(alignment: .center, spacing: 8) {
            statusIcon
            Text(statusTitle)
                .plumeFont(compact ? PlumeTypography.timestamp : PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            telemetryBadges

            if liveState.isStreaming {
                Button(action: onStop) {
                    HStack(spacing: 4) {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 8.5, weight: .bold))
                        Text(s("facts.stream.stop"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accentDangerSoft))
                    .overlay(Capsule().strokeBorder(palette.accentDanger.opacity(0.30), lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .help(s("facts.stream.stop_help"))
            }
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        if liveState.isStreaming {
            if reduceMotion {
                Circle()
                    .fill(palette.accentAi)
                    .frame(width: 6, height: 6)
            } else {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.72)
                    .frame(width: 12, height: 12)
            }
        } else if liveState.wasCanceled {
            Image(systemName: "stop.circle")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
        } else {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
        }
    }

    private var statusTitle: String {
        if liveState.isStreaming {
            return s(liveState.isReasoningActive ? "facts.stream.status.thinking" : "facts.stream.status.extracting")
        }
        if liveState.wasCanceled {
            return s("facts.stream.status.canceled")
        }
        return s("facts.stream.status.complete")
    }

    private var telemetryBadges: some View {
        HStack(spacing: 5) {
            if liveState.telemetry.isDemo {
                metricPill(s("facts.stream.demo_badge"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
            }
            if liveState.telemetry.glossaryInjectedCount > 0 {
                metricPill(
                    sf("facts.stream.glossary", Int64(liveState.telemetry.glossaryInjectedCount)),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            }
            if let ttft = liveState.telemetry.ttftMs, ttft > 0 {
                metricPill(
                    sf("facts.stream.ttft", Int64(ttft)),
                    fg: palette.inkSecondary,
                    bg: palette.surfaceCard
                )
            }
            if liveState.telemetry.charsPerSecond > 1 {
                metricPill(
                    sf("facts.stream.speed", liveState.telemetry.charsPerSecond),
                    fg: palette.inkSecondary,
                    bg: palette.surfaceCard
                )
            }
            if liveState.telemetry.elapsedMs > 0 {
                metricPill(
                    sf("facts.stream.elapsed", Double(liveState.telemetry.elapsedMs) / 1000.0),
                    fg: palette.inkTertiary,
                    bg: palette.surfaceCard
                )
            }
        }
    }

    // MARK: - Progressive Counters & Brief

    private var progressiveCountersRow: some View {
        let p = liveState.progress
        return PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
            if p.commitmentsCount > 0 {
                counterPill(
                    sf("facts.stream.count.commitments", Int64(p.commitmentsCount)),
                    icon: AiFactCategory.commitments.systemImage,
                    fg: palette.accentAi,
                    bg: palette.accentAiSoft
                )
            }
            if p.deadlinesCount > 0 {
                counterPill(
                    sf("facts.stream.count.deadlines", Int64(p.deadlinesCount)),
                    icon: AiFactCategory.deadlines.systemImage,
                    fg: palette.accentWarning,
                    bg: palette.accentWarningSoft
                )
            }
            if p.amountsCount > 0 {
                counterPill(
                    sf("facts.stream.count.costs", Int64(p.amountsCount)),
                    icon: AiFactCategory.costs.systemImage,
                    fg: palette.accentSuccess,
                    bg: palette.accentSuccessSoft
                )
            }
            if p.clausesCount > 0 {
                counterPill(
                    sf("facts.stream.count.clauses", Int64(p.clausesCount)),
                    icon: AiFactCategory.clauses.systemImage,
                    fg: palette.accentDanger,
                    bg: palette.accentDangerSoft
                )
            }
            if p.trackingCount > 0 {
                counterPill(
                    sf("facts.stream.count.tracking", Int64(p.trackingCount)),
                    icon: AiFactCategory.tracking.systemImage,
                    fg: palette.accentOtp,
                    bg: palette.accentOtpSoft
                )
            }
            if p.totalDetectedCount == 0 {
                counterPill(
                    p.receivedChars > 0
                        ? sf("facts.stream.received_chars", Int64(p.receivedChars))
                        : sf("facts.stream.detected_total", Int64(0)),
                    icon: "waveform.path.ecg",
                    fg: palette.inkSecondary,
                    bg: palette.surfaceCard
                )
            }
        }
    }

    private func partialBriefPreview(_ brief: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(s("facts.stream.partial_brief"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentAi)
            Text(brief)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(compact ? 2 : 3)
                .textSelection(.enabled)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
    }

    // MARK: - Reasoning Trace Disclosure

    private var reasoningDisclosureSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isReasoningExpanded.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: isReasoningExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(palette.accentAi)
                    Text(s(liveState.isReasoningActive ? "facts.stream.reasoning_live" : "facts.stream.reasoning_title"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                    if !trimmedReasoning.isEmpty {
                        Text(sf("facts.stream.reasoning_chars", Int64(trimmedReasoning.count)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }
                    Spacer(minLength: 4)
                }
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if isReasoningExpanded {
                ScrollView(.vertical, showsIndicators: true) {
                    Text(trimmedReasoning.isEmpty ? s("facts.stream.reasoning_waiting") : trimmedReasoning)
                        .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(trimmedReasoning.isEmpty ? palette.inkTertiary : palette.inkSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxHeight: compact ? 86 : 112)
                .padding(7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            }
        }
    }

    // MARK: - Helpers

    private func metricPill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    private func counterPill(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(bg))
        .fixedSize()
    }
}
