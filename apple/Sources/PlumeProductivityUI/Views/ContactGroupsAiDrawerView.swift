import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Collapsible inline Cross-Language Audience & BCC Privacy Radar drawer
/// mounted inside `ContactsGroupsSectionView` between `controlsBar` and the group list.
struct ContactGroupsAiDrawerView: View {
    let audit: ContactGroupAiPortfolioAudit
    let localeCode: String
    let onSwitchToBcc: (UUID) -> Void
    let onOpenBroadcast: (UUID) -> Void
    let onOpenStudio: () -> Void
    let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette

    private func s(_ key: String) -> String {
        ContactGroupsAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: s(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    private var scoreColors: (fg: Color, bg: Color) {
        if audit.hygieneScore >= 85 {
            return (palette.accentSuccess, palette.accentSuccessSoft)
        } else if audit.hygieneScore >= 60 {
            return (palette.accentWarning, palette.accentWarningSoft)
        }
        return (palette.accentDanger, palette.accentDangerSoft)
    }

    private func severityColors(_ severity: ContactGroupAiAuditSeverity) -> (fg: Color, bg: Color) {
        switch severity {
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        case .medium: (palette.accentWarning, palette.accentWarningSoft)
        case .info: (palette.accentAi, palette.accentAiSoft)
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
                headerRow(accent: accent)

                if !audit.languageBuckets.isEmpty {
                    languageMixStrip
                }

                if audit.findings.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.accentSuccess)
                        Text(s("groups_ai.drawer.healthy"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                } else {
                    findingsList
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasList.opacity(0.45))
    }

    private func headerRow(accent: (fg: Color, bg: Color)) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 6) {
                    Text(s("groups_ai.drawer.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    pill(sf("groups_ai.drawer.score_badge", Int64(audit.hygieneScore)), fg: accent.fg, bg: accent.bg)

                    if audit.externalExposedCount > 0 {
                        pill(sf("groups_ai.drawer.kpi.exposed", Int64(audit.externalExposedCount)), fg: palette.accentDanger, bg: palette.accentDangerSoft)
                    }
                    if audit.mixedLanguageGroupCount > 0 {
                        pill(sf("groups_ai.drawer.kpi.mixed", Int64(audit.mixedLanguageGroupCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                }

                Text(audit.summaryText)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button(action: onOpenStudio) {
                Label(s("groups_ai.drawer.open_studio"), systemImage: "sparkles")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: s("groups_ai.drawer.collapse"),
                action: onCollapse
            )
        }
    }

    private var languageMixStrip: some View {
        PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
            ForEach(audit.languageBuckets) { bucket in
                HStack(spacing: 4) {
                    Text(bucket.languageCode.uppercased())
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.accentAi)
                    Text("\(bucket.displayName) · \(bucket.memberCount)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }
        }
    }

    private var findingsList: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(audit.findings.prefix(3)) { finding in
                let colors = severityColors(finding.severity)
                HStack(spacing: 8) {
                    pill(finding.severity.localizedTitle(localeCode: localeCode), fg: colors.fg, bg: colors.bg)

                    Text("@\(finding.groupHandle)")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.accentPrimary)
                        .lineLimit(1)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(finding.title)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Text(finding.detail)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    if finding.canAutoSwitchToBcc {
                        Button {
                            onSwitchToBcc(finding.groupId)
                        } label: {
                            Label(s("groups_ai.drawer.fix_bcc"), systemImage: "lock.shield.fill")
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    } else if finding.kind == .mixedLanguageAudience {
                        Button {
                            onOpenBroadcast(finding.groupId)
                        } label: {
                            Label(s("groups_ai.drawer.broadcast_cta"), systemImage: "globe")
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }

            if audit.findings.count > 3 {
                Text(sf("groups_ai.drawer.more_findings", Int64(audit.findings.count - 3)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }
        }
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize()
    }
}
