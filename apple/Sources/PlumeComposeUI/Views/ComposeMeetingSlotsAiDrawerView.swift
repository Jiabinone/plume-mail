import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact Atelier fairness summary & launch strip mounted inside `ComposeMeetingTimesPopoverView`
/// highlighting cross-timezone Golden Overlap slots, one-click selection, and the AI Proposal Studio trigger.
struct ComposeMeetingSlotsAiDrawerView: View {
    let rankedSlots: [RankedMeetingSlot]
    let selectedSlotIds: Set<String>
    let comparisonTimeZoneLabel: String?
    let localeCode: String
    let onPickGolden: () -> Void
    let onOpenStudio: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var goldenCount: Int {
        rankedSlots.filter { $0.grade == .goldenOverlap }.count
    }

    private var topScore: Int? {
        rankedSlots.first?.fairnessScore
    }

    private func l(_ key: String) -> String {
        ComposeMeetingSlotsAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        return String(format: l(key), locale: locale, arguments: args)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)

                Text(l("meeting_slots_ai.drawer.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                if let tzLabel = comparisonTimeZoneLabel, !tzLabel.isEmpty {
                    Text(lf("meeting_slots_ai.drawer.remote_tz_fmt", tzLabel))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if let topScore {
                    let scoreColor = scoreTint(topScore)
                    let scoreBg = scoreSoftBg(topScore)
                    Text(lf("meeting_slots_ai.drawer.top_score_fmt", Int64(topScore)))
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(scoreColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(scoreBg))
                }
            }

            HStack(spacing: 6) {
                if rankedSlots.isEmpty {
                    Text(l("meeting_slots_ai.drawer.no_slots"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(2)
                } else {
                    HStack(spacing: 5) {
                        Image(systemName: goldenCount > 0 ? "sun.max.fill" : "clock.badge.checkmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(goldenCount > 0 ? palette.accentSuccess : palette.accentPrimary)
                        Text(lf("meeting_slots_ai.drawer.golden_count_fmt", Int64(goldenCount)))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            onPickGolden()
                        }
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(l("meeting_slots_ai.drawer.pick_golden"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.accentSuccess)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                .fill(palette.accentSuccessSoft)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                .strokeBorder(palette.accentSuccess.opacity(0.28), lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    .focusEffectDisabled()
                    .help(l("meeting_slots_ai.drawer.pick_golden_help"))
                }

                Button {
                    onOpenStudio()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "globe.badge.chevron.backward")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(l("meeting_slots_ai.drawer.open_studio"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(palette.accentAiSoft)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .disabled(rankedSlots.isEmpty)
                .opacity(rankedSlots.isEmpty ? 0.45 : 1)
                .help(l("meeting_slots_ai.drawer.open_studio_help"))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.34 : 0.42)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }

    private func scoreTint(_ score: Int) -> Color {
        switch score {
        case 85...100: palette.accentSuccess
        case 65..<85: palette.accentPrimary
        case 40..<65: palette.accentWarning
        default: palette.accentDanger
        }
    }

    private func scoreSoftBg(_ score: Int) -> Color {
        switch score {
        case 85...100: palette.accentSuccessSoft
        case 65..<85: palette.accentPrimarySoft
        case 40..<65: palette.accentWarningSoft
        default: palette.accentDangerSoft
        }
    }
}
