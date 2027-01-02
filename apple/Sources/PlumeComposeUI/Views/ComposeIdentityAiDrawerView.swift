import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Collapsible inline Audience & Leak Guard card rendered inside `ComposeIdentityBannerView`,
/// surfacing the Audience Safety Score, top leak/mismatch finding, 1-click account switch,
/// and the full AI Audience Guard Studio trigger.
package struct ComposeIdentityAiDrawerView: View {
    let audit: ComposeAudienceAuditReport
    let localeCode: String
    let isDemoActive: Bool
    let onSwitchAccount: (String) -> Void
    let onOpenStudio: () -> Void
    let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func l(_ key: String) -> String {
        ComposeIdentityAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeIdentityAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var scoreTint: Color {
        switch audit.riskLevel {
        case .safe: palette.accentSuccess
        case .caution: palette.accentWarning
        case .highRisk: palette.accentDanger
        }
    }

    private var scoreSoftBg: Color {
        switch audit.riskLevel {
        case .safe: palette.accentSuccessSoft
        case .caution: palette.accentWarningSoft
        case .highRisk: palette.accentDangerSoft
        }
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let topFinding = audit.findings.first

        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)

                Text(l("identity_ai.drawer.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Text(String(
                    format: l("identity_ai.drawer.score_fmt"),
                    locale: Locale(identifier: AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en"),
                    Int64(audit.safetyScore)
                ))
                .font(.system(size: 10, weight: .bold).monospacedDigit())
                .foregroundStyle(scoreTint)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2)
                .background(Capsule().fill(scoreSoftBg))

                if audit.externalDomainCount > 0 {
                    Text(String(
                        format: l("identity_ai.drawer.ext_domains_fmt"),
                        locale: Locale(identifier: AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en"),
                        Int64(audit.externalDomainCount)
                    ))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                }

                Spacer(minLength: 4)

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
                .help(l("identity_ai.drawer.collapse_help"))
            }

            if let topFinding {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: topFinding.kind.systemImage)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(topFinding.severity == .highRisk ? palette.accentDanger : palette.accentWarning)
                        .padding(.top, 1.5)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(topFinding.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Text(topFinding.localizedDetail(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(2)
                    }
                }
            } else {
                Text(l("identity_ai.drawer.no_findings"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }

            HStack(spacing: 6) {
                Text(audit.localizedSummary(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 4)

                if let rec = audit.recommendedSwitchAccount {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            onSwitchAccount(rec.accountId)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.triangle.swap")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(l("identity_ai.drawer.switch_account"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                .fill(palette.accentPrimarySoft)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                .strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    .focusEffectDisabled()
                }

                Button {
                    onOpenStudio()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                            .font(.system(size: 10, weight: .semibold))
                        Text(l("identity_ai.drawer.open_studio"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(palette.accentAi)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .help(l("identity_ai.trigger.help"))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.34 : 0.44)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }
}
