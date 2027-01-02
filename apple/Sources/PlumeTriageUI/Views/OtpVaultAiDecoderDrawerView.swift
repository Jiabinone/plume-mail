import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact Atelier AI security guard strip embedded inside `OtpVaultCommandBarView`.
/// Surfaces the active OTP's authorization classification, burst-anomaly radar badge,
/// and direct entry points into the Bilingual Decode & Security Escalation Studio.
package struct OtpVaultAiDecoderDrawerView: View {
    package let heroPreAssess: OtpVaultAiDecodeResult?
    package let burstReport: OtpBurstAnomalyReport
    package let isDemoMode: Bool
    package let isAiEnabled: Bool
    package let localeCode: String
    package let onOpenDecodeStudio: (String?) -> Void
    package let onOpenEscalationStudio: (String?) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHoveringDecode: Bool = false

    package init(
        heroPreAssess: OtpVaultAiDecodeResult?,
        burstReport: OtpBurstAnomalyReport,
        isDemoMode: Bool,
        isAiEnabled: Bool,
        localeCode: String,
        onOpenDecodeStudio: @escaping (String?) -> Void,
        onOpenEscalationStudio: @escaping (String?) -> Void
    ) {
        self.heroPreAssess = heroPreAssess
        self.burstReport = burstReport
        self.isDemoMode = isDemoMode
        self.isAiEnabled = isAiEnabled
        self.localeCode = localeCode
        self.onOpenDecodeStudio = onOpenDecodeStudio
        self.onOpenEscalationStudio = onOpenEscalationStudio
    }

    private func l(_ key: String) -> String {
        OtpVaultAiDecoderL10n.string(key, localeCode: localeCode)
    }

    private var isElevatedWarning: Bool {
        burstReport.isAnomalous || heroPreAssess?.riskLevel == .highRisk
    }

    private var stripTint: Color {
        if heroPreAssess?.riskLevel == .highRisk {
            return palette.accentDanger
        }
        if burstReport.isAnomalous || heroPreAssess?.riskLevel == .elevated {
            return palette.accentWarning
        }
        return palette.accentAi
    }

    private var stripSoftFill: Color {
        if heroPreAssess?.riskLevel == .highRisk {
            return palette.accentDangerSoft.opacity(palette.isDark ? 0.50 : 0.65)
        }
        if burstReport.isAnomalous || heroPreAssess?.riskLevel == .elevated {
            return palette.accentWarningSoft.opacity(palette.isDark ? 0.45 : 0.58)
        }
        return palette.accentAiSoft.opacity(palette.isDark ? 0.36 : 0.48)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                topRow(compact: false)
                topRow(compact: true)
            }

            if burstReport.isAnomalous {
                HStack(spacing: 5) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(palette.accentWarning)
                    Text(
                        OtpVaultAiDecoderL10n.format(
                            "otp_ai.drawer.burst_alert",
                            localeCode: localeCode,
                            Int64(burstReport.recentBurstCount),
                            Int64(max(1, burstReport.distinctServicesCount))
                        )
                    )
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                }
            } else if let pre = heroPreAssess {
                Text(pre.plainLanguageWarning)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 8.5)
        .padding(.vertical, 6.5)
        .background(shape.fill(stripSoftFill))
        .overlay(
            shape.strokeBorder(
                stripTint.opacity(palette.isDark ? 0.36 : 0.24),
                lineWidth: 1
            )
        )
    }

    private func topRow(compact: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: isElevatedWarning ? "exclamationmark.shield.fill" : "sparkles")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(stripTint)

            if let pre = heroPreAssess {
                Text(OtpVaultAiDecoderEngine.languageShortTag(pre.facts.detectedLanguage))
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(PlumeMetrics.roundedShape(3).fill(palette.surfaceCardElevated))
                    .fixedSize(horizontal: true, vertical: false)

                Text(pre.actionCategory.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            } else {
                Text(l("otp_ai.drawer.eyebrow"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            if !compact && burstReport.isAnomalous {
                Text(
                    OtpVaultAiDecoderL10n.format(
                        "otp_ai.drawer.burst_badge",
                        localeCode: localeCode,
                        Int64(burstReport.recentBurstCount)
                    )
                )
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.accentWarning)
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(palette.surfaceCardElevated))
                .fixedSize(horizontal: true, vertical: false)
            }

            Spacer(minLength: 2)

            if !compact {
                Button {
                    onOpenEscalationStudio(heroPreAssess?.messageId)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "hand.raised.shield.fill")
                            .font(.system(size: 9, weight: .semibold))
                        Text(l("otp_ai.drawer.report_cta"))
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.surfaceCardElevated))
                    .overlay(Capsule().strokeBorder(palette.accentDanger.opacity(0.28), lineWidth: 0.75))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
                .help(l("otp_ai.drawer.report_help"))
                .accessibilityLabel(l("otp_ai.drawer.report_help"))
            }

            Button {
                onOpenDecodeStudio(heroPreAssess?.messageId)
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(l(compact ? "otp_ai.drawer.decode_cta_short" : "otp_ai.drawer.decode_cta"))
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 3.5)
                .background(
                    Capsule().fill(
                        isHoveringDecode
                            ? palette.accentAi.opacity(0.88)
                            : palette.accentAi
                    )
                )
                .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHoveringDecode)
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .onHover { isHoveringDecode = $0 }
            .help(l("otp_ai.drawer.decode_help"))
            .accessibilityLabel(l("otp_ai.drawer.decode_help"))
        }
    }
}
