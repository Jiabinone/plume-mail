import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact Atelier card embedded inside `ComposeWatermarkPopoverView` for one-click
/// AI sensitivity classification, bilingual stamp recommendation, and NDA studio launch.
struct ComposeWatermarkAiDrawerView: View {
    let localeCode: String
    let report: ComposeWatermarkAiReport?
    let isAnalyzing: Bool
    let errorMessage: String?
    let onAnalyze: () -> Void
    let onApplyRecommendation: (WatermarkAiRecommendation) -> Void
    let onOpenStudio: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var didApplyFeedback: Bool = false
    @State private var feedbackTask: Task<Void, Never>? = nil

    private func l(_ key: String) -> String {
        ComposeWatermarkAiL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            headerRow

            if let report {
                reportSummaryView(report)
            } else {
                Text(l("wm_ai.drawer.subtitle_prompt"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let errorMessage, !errorMessage.isEmpty {
                Text(errorMessage)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.accentWarning)
                    .lineLimit(2)
            }

            actionButtonsRow(report: report)
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                palette.accentAi.opacity(palette.isDark ? 0.34 : 0.24),
                lineWidth: 1
            )
        )
        .onDisappear {
            feedbackTask?.cancel()
            feedbackTask = nil
        }
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(l("wm_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Text(l("wm_ai.drawer.badge"))
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(palette.accentAiSoft))

            Spacer(minLength: 4)

            if let report {
                HStack(spacing: 3.5) {
                    Image(systemName: report.tier.sfSymbol)
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(report.tier.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 9.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(tierTint(for: report))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(tierSoftTint(for: report)))
                .fixedSize()
            }
        }
    }

    private func reportSummaryView(_ report: ComposeWatermarkAiReport) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(
                    ComposeWatermarkAiL10n.format(
                        "wm_ai.drawer.risk_fmt",
                        localeCode: localeCode,
                        Int64(report.riskScore)
                    )
                )
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(report.riskScore >= 80 ? palette.accentDanger : palette.accentWarning)

                if report.externalAudienceWarning != nil {
                    HStack(spacing: 3) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 8.5, weight: .semibold))
                        Text(l("wm_ai.drawer.external_badge"))
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(palette.accentWarningSoft))
                }

                Spacer(minLength: 0)

                Text(report.targetLanguage.nativeName)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)
            }

            Text(report.rationale)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Text(
                ComposeWatermarkAiL10n.format(
                    "wm_ai.drawer.stamp_preview_fmt",
                    localeCode: localeCode,
                    report.recommendation.stampText
                )
            )
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(palette.inkPrimary)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )
        }
    }

    private func actionButtonsRow(report: ComposeWatermarkAiReport?) -> some View {
        HStack(spacing: 6) {
            if let report {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onApplyRecommendation(report.recommendation)
                        triggerAppliedFeedback()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: didApplyFeedback ? "checkmark.circle.fill" : "wand.and.stars")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(l(didApplyFeedback ? "wm_ai.drawer.applied" : "wm_ai.drawer.apply_rec"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(didApplyFeedback ? palette.accentSuccess : palette.accentAi)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(didApplyFeedback ? palette.accentSuccessSoft : palette.accentAiSoft)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(
                                (didApplyFeedback ? palette.accentSuccess : palette.accentAi).opacity(0.28),
                                lineWidth: 0.75
                            )
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
            } else {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onAnalyze()
                    }
                } label: {
                    HStack(spacing: 4) {
                        if isAnalyzing {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.68)
                        } else {
                            Image(systemName: "sparkles")
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                        Text(l(isAnalyzing ? "wm_ai.drawer.analyzing" : "wm_ai.drawer.analyze"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentAiSoft)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 0.75)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .disabled(isAnalyzing)
            }

            Spacer(minLength: 2)

            Button {
                onOpenStudio()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "rectangle.expand.vertical")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(l("wm_ai.drawer.open_studio"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4.5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentPrimarySoft)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 0.75)
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
        }
    }

    private func tierTint(for report: ComposeWatermarkAiReport) -> Color {
        report.riskScore >= 80 ? palette.accentDanger : palette.accentPrimary
    }

    private func tierSoftTint(for report: ComposeWatermarkAiReport) -> Color {
        report.riskScore >= 80 ? palette.accentDangerSoft : palette.accentPrimarySoft
    }

    private func triggerAppliedFeedback() {
        didApplyFeedback = true
        feedbackTask?.cancel()
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled {
                didApplyFeedback = false
            }
        }
    }
}
