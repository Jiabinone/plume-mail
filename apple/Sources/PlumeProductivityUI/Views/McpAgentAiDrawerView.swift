import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

struct McpAgentAiDrawerView: View {
    let report: McpAgentAiReport
    let localeCode: String
    @Binding var intentText: String
    let isCompiling: Bool
    let appliedFeedback: Bool
    let onCompileIntent: () -> Void
    let onApplyRecommended: (McpPermissionProfile) -> Void
    let onOpenStudio: () -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        McpAgentAiL10n.string(key, localeCode: localeCode)
    }

    private var riskColors: (fg: Color, bg: Color) {
        switch report.overallRisk {
        case .lowReadOnly:
            return (palette.accentSuccess, palette.accentSuccessSoft)
        case .moderateTriage:
            return (palette.accentPrimary, palette.accentPrimarySoft)
        case .elevatedSend:
            return (palette.accentWarning, palette.accentWarningSoft)
        case .criticalTransport:
            return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    var body: some View {
        let accent = riskColors
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat,
            accentBarColor: accent.fg
        ) {
            VStack(alignment: .leading, spacing: 8) {
                headerRow(accent: accent)

                Text(report.headline)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if report.isInsecureRemoteHttp,
                   let transportCheck = report.auditChecks.first(where: { $0.category == "transport" }) {
                    HStack(spacing: 6) {
                        Image(systemName: "xmark.shield.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(transportCheck.recommendation)
                            .plumeFont(PlumeTypography.caption)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
                }

                intentInputRow
                footerActionRow
            }
        }
    }

    private func headerRow(accent: (fg: Color, bg: Color)) -> some View {
        HStack(spacing: 8) {
            Image(systemName: report.overallRisk.systemImage)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(accent.fg)

            Text(t("mcp.ai.drawer.title"))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Text(
                McpAgentAiL10n.format(
                    "mcp.ai.drawer.score_badge",
                    localeCode: localeCode,
                    Int64(report.securityScore),
                    report.overallRisk.localizedTitle(localeCode: localeCode)
                )
            )
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(accent.fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(accent.bg))
            .fixedSize()

            Spacer(minLength: 4)

            HStack(spacing: 4) {
                Image(systemName: report.factCheck.isVerified ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(t(report.factCheck.isVerified ? "mcp.ai.drawer.fact_verified" : "mcp.ai.drawer.fact_mismatch"))
                    .plumeFont(PlumeTypography.keycap)
                    .lineLimit(1)
            }
            .foregroundStyle(report.factCheck.isVerified ? palette.accentSuccess : palette.accentWarning)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(report.factCheck.isVerified ? palette.accentSuccessSoft : palette.accentWarningSoft)
            )
            .fixedSize()
        }
    }

    private var intentInputRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(t("mcp.ai.drawer.intent_label"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)

            HStack(spacing: 6) {
                TextField(
                    t("mcp.ai.drawer.intent_placeholder"),
                    text: $intentText
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
                .onSubmit {
                    if !intentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        onCompileIntent()
                    }
                }

                Button {
                    onCompileIntent()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(isCompiling ? t("mcp.ai.drawer.compiling") : t("mcp.ai.drawer.compile_button"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isCompiling || intentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .fixedSize()
            }
        }
    }

    private var footerActionRow: some View {
        HStack(spacing: 8) {
            Text(report.rationale)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            if appliedFeedback {
                Label(t("mcp.ai.drawer.applied_feedback"), systemImage: "checkmark.circle.fill")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentSuccess)
                    .fixedSize()
            } else if report.hasAnyProfileDifference {
                Button {
                    onApplyRecommended(report.recommendedProfile)
                } label: {
                    Label(t("mcp.ai.drawer.apply_button"), systemImage: "lock.shield")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize()
            }

            Button {
                onOpenStudio()
            } label: {
                Label(t("mcp.ai.drawer.open_studio"), systemImage: "sparkles")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .fixedSize()
        }
    }
}
