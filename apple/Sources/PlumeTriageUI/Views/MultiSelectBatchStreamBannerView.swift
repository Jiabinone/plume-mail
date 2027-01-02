import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Plume Atelier live streaming workbench banner for `ai.batch_analyze_stream`.
/// Displays real-time lens badge, TTFT & elapsed telemetry, SQLite glossary lock pill,
/// instant Stop button, collapsible Responses API reasoning disclosure, and streamed
/// bilingual executive synthesis prose before structured cards hydrate.
package struct MultiSelectBatchStreamBannerView: View {
    let hub: BatchAnalyzeStreamHub
    let lens: MultiSelectAiLens
    let hasCompletedReport: Bool
    let localeCode: String
    let onStop: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isReasoningExpanded: Bool = true
    @State private var userToggledReasoning: Bool = false

    package init(
        hub: BatchAnalyzeStreamHub,
        lens: MultiSelectAiLens,
        hasCompletedReport: Bool,
        localeCode: String,
        onStop: @escaping () -> Void
    ) {
        self.hub = hub
        self.lens = lens
        self.hasCompletedReport = hasCompletedReport
        self.localeCode = localeCode
        self.onStop = onStop
    }

    private var hasReasoning: Bool {
        hub.isReasoningActive || !hub.reasoningText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var shouldShowLiveProse: Bool {
        hub.isStreaming || (!hasCompletedReport && !hub.streamedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let fillColor: Color = hub.isStreaming
            ? palette.accentAiSoft.opacity(palette.isDark ? 0.42 : 0.65)
            : palette.surfaceSubtle
        let strokeColor: Color = hub.isStreaming
            ? palette.accentAi.opacity(0.36)
            : palette.borderSubtle

        VStack(alignment: .leading, spacing: 8) {
            telemetryHeaderRow

            if hasReasoning {
                reasoningDisclosureBox
            }

            if shouldShowLiveProse {
                liveProsePreviewBox
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(fillColor))
        .overlay(shape.strokeBorder(strokeColor, lineWidth: 1))
        .onChange(of: hasCompletedReport) { _, completed in
            if completed && !userToggledReasoning {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isReasoningExpanded = false
                }
            }
        }
        .onChange(of: hub.isStreaming) { _, streaming in
            if streaming {
                userToggledReasoning = false
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isReasoningExpanded = true
                }
            }
        }
    }

    // MARK: - Telemetry & Controls Header

    private var telemetryHeaderRow: some View {
        HStack(alignment: .center, spacing: 8) {
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
                statusBadge
                lensPill

                if hub.analyzedCount > 0 {
                    telemetryPill(
                        icon: "envelope.fill",
                        text: lf("batch.stream.analyzed_emails", Int64(hub.analyzedCount)),
                        tint: palette.inkSecondary
                    )
                }

                if let ttft = hub.ttftMs {
                    telemetryPill(
                        icon: "bolt.fill",
                        text: lf("batch.stream.ttft_ms", Int64(ttft)),
                        tint: palette.accentSuccess
                    )
                }

                if hub.elapsedMs > 0 {
                    telemetryPill(
                        icon: "clock",
                        text: lf("batch.stream.elapsed_s", Double(hub.elapsedMs) / 1000.0),
                        tint: palette.inkSecondary,
                        monospaced: true
                    )
                }

                if hub.glossaryInjectedCount > 0 {
                    telemetryPill(
                        icon: "character.book.closed.fill",
                        text: lf("batch.stream.glossary_locked", Int64(hub.glossaryInjectedCount)),
                        tint: palette.accentPrimary
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if hub.isStreaming {
                stopButton
            }
        }
    }

    private var statusBadge: some View {
        let labelKey: String
        let tint: Color
        if hub.isStreaming {
            labelKey = hub.isReasoningActive ? "batch.stream.thinking_badge" : "batch.stream.live_badge"
            tint = palette.accentAi
        } else if hub.wasCanceled {
            labelKey = "batch.stream.stopped_badge"
            tint = palette.accentWarning
        } else {
            labelKey = "batch.stream.completed_badge"
            tint = palette.accentSuccess
        }

        return HStack(spacing: 5) {
            if hub.isStreaming {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.72)
                    .frame(width: 11, height: 11)
            } else {
                Image(systemName: hub.wasCanceled ? "stop.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tint)
            }
            Text(ls(labelKey))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .padding(.horizontal, 7.5)
        .padding(.vertical, 3)
        .background(Capsule().fill(tint.opacity(palette.isDark ? 0.22 : 0.13)))
    }

    private var lensPill: some View {
        HStack(spacing: 4) {
            Image(systemName: lens.systemImage)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(lens.localizedTitle(localeCode: localeCode))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(palette.surfaceCard))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private func telemetryPill(
        icon: String,
        text: String,
        tint: Color,
        monospaced: Bool = false
    ) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(
                    monospaced
                        ? .system(size: 10, weight: .medium, design: .monospaced)
                        : .system(size: 10, weight: .medium)
                )
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(tint.opacity(palette.isDark ? 0.16 : 0.10)))
    }

    private var stopButton: some View {
        Button(action: onStop) {
            HStack(spacing: 4) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 8.5, weight: .bold))
                Text(ls("batch.stream.stop_button"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentDanger)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(palette.accentDangerSoft))
            .overlay(Capsule().strokeBorder(palette.accentDanger.opacity(0.35), lineWidth: 0.85))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(ls("batch.stream.stop_help"))
    }

    // MARK: - Collapsible Responses API Reasoning Trace

    private var reasoningDisclosureBox: some View {
        let boxShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                userToggledReasoning = true
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isReasoningExpanded.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "brain.head.profile")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(ls("batch.stream.reasoning.title"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                    Text(ls(hub.isReasoningActive ? "batch.stream.reasoning.active" : "batch.stream.reasoning.done"))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(hub.isReasoningActive ? palette.accentAi : palette.inkTertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule().fill(
                                hub.isReasoningActive
                                    ? palette.accentAiSoft
                                    : palette.surfaceSubtle
                            )
                        )

                    Spacer(minLength: 4)

                    Image(systemName: isReasoningExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6.5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(ls(isReasoningExpanded ? "batch.stream.reasoning.collapse_help" : "batch.stream.reasoning.expand_help"))

            if isReasoningExpanded {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                ScrollView(.vertical) {
                    Text(
                        hub.reasoningText.isEmpty
                            ? ls("batch.stream.reasoning.active")
                            : hub.reasoningText
                    )
                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                }
                .frame(maxHeight: 118)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
        .background(boxShape.fill(palette.surfaceCard))
        .overlay(boxShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        .clipShape(boxShape)
    }

    // MARK: - Live Bilingual Executive Synthesis Preview

    private var liveProsePreviewBox: some View {
        let boxShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let trimmedText = hub.streamedText.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(ls("batch.stream.preview.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
            }

            if trimmedText.isEmpty {
                Text(ls("batch.stream.preview.waiting"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.vertical) {
                    Text(trimmedText)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxHeight: 160)
            }

            if hub.isStreaming {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(ls("batch.stream.preview.hydrating"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(boxShape.fill(palette.surfaceCard.opacity(palette.isDark ? 0.85 : 0.96)))
        .overlay(boxShape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }

    // MARK: - Localization Helpers

    private func ls(_ key: String) -> String {
        MultiSelectBatchStreamL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ arguments: CVarArg...) -> String {
        let template = MultiSelectBatchStreamL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
