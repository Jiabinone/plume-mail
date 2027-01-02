import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Compact inline Atelier security & localization card embedded inside the Webhook Rule Editor,
/// displaying live Privacy Posture score (0-100), top leak risks, 1-click Auto-Harden,
/// and the trigger for the full AI Bilingual Architect studio sheet.
struct WebhookAiAuditorDrawerView: View {
    let report: WebhookAiRuleAuditReport
    let localeCode: String
    let onAutoHarden: () -> Void
    let onOpenStudio: () -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        WebhookAiArchitectL10n.string(key, localeCode: localeCode)
    }

    private var scoreColors: (fg: Color, bg: Color) {
        switch report.overallSeverity {
        case .low:
            return (palette.accentSuccess, palette.accentSuccessSoft)
        case .medium:
            return (palette.accentWarning, palette.accentWarningSoft)
        case .high, .critical:
            return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func pillColors(for severity: WebhookAiRiskSeverity) -> (fg: Color, bg: Color) {
        switch severity {
        case .low:
            return (palette.accentSuccess, palette.accentSuccessSoft)
        case .medium:
            return (palette.accentWarning, palette.accentWarningSoft)
        case .high, .critical:
            return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    var body: some View {
        let accent = scoreColors
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat,
            accentBarColor: accent.fg
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(t("webhook.ai.drawer.title"))
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)

                            Text(
                                String(
                                    format: t("webhook.ai.drawer.score_badge"),
                                    locale: Locale(identifier: WebhookAiArchitectL10n.resolvedLocaleCode(from: localeCode)),
                                    Int64(report.score),
                                    report.overallSeverity.localizedTitle(localeCode: localeCode)
                                )
                            )
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(accent.fg)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(accent.bg))
                        }

                        Text(t("webhook.ai.drawer.subtitle"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    if report.hasAutoFixableFindings {
                        Button(action: onAutoHarden) {
                            Label(t("webhook.ai.drawer.auto_harden"), systemImage: "wand.and.stars")
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    }

                    Button(action: onOpenStudio) {
                        Label(t("webhook.ai.drawer.open_studio"), systemImage: "sparkles")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }

                if report.findings.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.accentSuccess)
                        Text(t("webhook.ai.drawer.no_findings"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                        if report.redactedPiiCount > 0 {
                            Text("·")
                                .foregroundStyle(palette.inkTertiary)
                            Text(
                                WebhookAiArchitectL10n.format(
                                    "webhook.ai.drawer.pii_scrubbed",
                                    localeCode: localeCode,
                                    Int64(report.redactedPiiCount)
                                )
                            )
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentAi)
                        }
                    }
                } else {
                    HStack(spacing: 6) {
                        ForEach(report.findings.prefix(2)) { finding in
                            let colors = pillColors(for: finding.severity)
                            HStack(spacing: 4) {
                                Image(systemName: finding.severity.systemImage)
                                    .font(.system(size: 10, weight: .semibold))
                                Text(finding.title)
                                    .plumeFont(PlumeTypography.timestamp)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(colors.fg)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(colors.bg))
                        }

                        if report.findings.count > 2 {
                            Text(
                                WebhookAiArchitectL10n.format(
                                    "webhook.ai.drawer.more_findings",
                                    localeCode: localeCode,
                                    Int64(report.findings.count - 2)
                                )
                            )
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                        }

                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }
}
