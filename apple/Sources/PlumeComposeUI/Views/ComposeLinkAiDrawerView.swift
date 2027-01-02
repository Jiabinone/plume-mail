import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact collapsible inline preview strip inside Compose showing outbound link AI verdict,
/// hazard counts, top risks, and one-click Clean / Open Link Studio actions.
package struct ComposeLinkAiDrawerView: View {
    package let report: ComposeLinkAiAuditReport
    package let localeCode: String
    package let isDemoMode: Bool
    package let isAuditing: Bool
    package let onApplyCleanLinks: () -> Void
    package let onOpenStudio: () -> Void
    package let onDismiss: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        report: ComposeLinkAiAuditReport,
        localeCode: String,
        isDemoMode: Bool,
        isAuditing: Bool,
        onApplyCleanLinks: @escaping () -> Void,
        onOpenStudio: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.report = report
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self.isAuditing = isAuditing
        self.onApplyCleanLinks = onApplyCleanLinks
        self.onOpenStudio = onOpenStudio
        self.onDismiss = onDismiss
    }

    private func l(_ key: String) -> String {
        ComposeLinkAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    private var verdictColor: Color {
        switch report.verdict {
        case .ready: return palette.accentSuccess
        case .caution: return palette.accentWarning
        case .block: return palette.accentDanger
        }
    }

    private var verdictSoftBg: Color {
        switch report.verdict {
        case .ready: return palette.accentSuccessSoft
        case .caution: return palette.accentWarningSoft
        case .block: return palette.accentDangerSoft
        }
    }

    package var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let riskyItems = report.items.filter { !$0.hazards.isEmpty }

        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            headerRow

            hazardCountsRow

            Text(report.summary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if riskyItems.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentSuccess)
                    Text(l("compose_link_ai.drawer.no_hazards"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(riskyItems.prefix(2)) { item in
                        compactItemRow(item)
                    }
                    if riskyItems.count > 2 {
                        Text(lf("compose_link_ai.drawer.more_items_fmt", Int64(riskyItems.count - 2)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentAi)
                            .padding(.leading, 4)
                    }
                }
            }

            actionRow
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                verdictColor.opacity(palette.isDark ? 0.36 : 0.24),
                lineWidth: 1
            )
        )
        .plumeShadow(palette.shadowContact)
    }

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: report.verdict.sfSymbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(verdictColor)

            Text(l("compose_link_ai.drawer.title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Text(report.verdict.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(verdictColor)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(verdictSoftBg))

            sourceBadge

            if isAuditing {
                ProgressView()
                    .controlSize(.mini)
            }

            Spacer(minLength: PlumeMetrics.space1)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onDismiss()
                }
            } label: {
                Text(l("compose_link_ai.drawer.dismiss"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
    }

    @ViewBuilder
    private var sourceBadge: some View {
        if report.source == .ai {
            pillBadge(l("compose_link_ai.drawer.badge_ai"), fg: palette.accentAi, bg: palette.accentAiSoft)
        } else if isDemoMode {
            pillBadge(l("compose_link_ai.drawer.badge_demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
        } else {
            pillBadge(l("compose_link_ai.drawer.badge_local"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    private var hazardCountsRow: some View {
        HStack(spacing: 6) {
            if report.internalOrSecretCount > 0 {
                pillBadge(
                    lf("compose_link_ai.drawer.count_internal_fmt", Int64(report.internalOrSecretCount)),
                    fg: palette.accentDanger,
                    bg: palette.accentDangerSoft
                )
            }
            if report.accessWallCount > 0 {
                pillBadge(
                    lf("compose_link_ai.drawer.count_access_fmt", Int64(report.accessWallCount)),
                    fg: palette.accentWarning,
                    bg: palette.accentWarningSoft
                )
            }
            if report.shortenerOrTrackingCount > 0 {
                pillBadge(
                    lf("compose_link_ai.drawer.count_hygiene_fmt", Int64(report.shortenerOrTrackingCount)),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            }
            pillBadge(report.targetLanguage.nativeName, fg: palette.accentAi, bg: palette.accentAiSoft)
            Spacer(minLength: 0)
        }
    }

    private func compactItemRow(_ item: ComposeLinkAiItemAssessment) -> some View {
        let sevColor: Color = switch item.severity {
        case .high: palette.accentDanger
        case .medium: palette.accentWarning
        case .low: palette.accentPrimary
        }
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: item.hazards.first?.sfSymbol ?? "link")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(sevColor)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.host)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let primaryHazard = item.hazards.first {
                        pillBadge(
                            primaryHazard.localizedTitle(localeCode: localeCode),
                            fg: sevColor,
                            bg: sevColor.opacity(palette.isDark ? 0.22 : 0.14)
                        )
                    }
                }

                Text(item.recommendation)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(rowShape.fill(palette.surfaceSubtle))
    }

    private var actionRow: some View {
        let btnShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            if report.trackedCount > 0 {
                Button {
                    onApplyCleanLinks()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l("compose_link_ai.drawer.apply_clean"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(btnShape.fill(palette.accentPrimarySoft))
                    .overlay(btnShape.strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
            }

            Spacer(minLength: 0)

            Button {
                onOpenStudio()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "wand.and.sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l("compose_link_ai.drawer.open_studio"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(btnShape.fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()
        }
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize()
    }
}
