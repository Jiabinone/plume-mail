import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Collapsible Atelier card inside `ServiceFootprintAtlasSheetView` displaying AI privacy
/// exposure scoring, bilingual executive brief, risk filter pills, and explicit-confirmation
/// batch status application.
struct ServiceFootprintAiRiskCardView: View {
    let report: ServiceFootprintAiAuditReport?
    let records: [ServiceAccountRecord]
    @Binding var riskFilter: FootprintAiRiskFilter
    let isLoading: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoMode: Bool
    let localeCode: String
    let onRefresh: () -> Void
    let onCopyMarkdown: () -> Void
    let onApplyBatch: (_ closeDomains: [String], _ migrateDomains: [String]) -> Void
    let onCollapse: () -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showBatchConfirmPopover: Bool = false

    private func l(_ key: String) -> String {
        ServiceFootprintAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ServiceFootprintAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var closeDomains: [String] {
        report?.recommendedCloseDomains(among: records) ?? []
    }

    private var migrateDomains: [String] {
        report?.recommendedMigrateDomains(among: records) ?? []
    }

    private var batchTotalCount: Int {
        closeDomains.count + migrateDomains.count
    }

    var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 13, bottom: 11, trailing: 13),
            elevation: .card,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: 9) {
                headerRow

                if !isAiEnabled && !isDemoMode {
                    aiOffBanner
                }

                if isLoading && report == nil {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(l("footprint_ai.card.loading"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.vertical, 4)
                } else if let errorMessage, !errorMessage.isEmpty {
                    errorBanner(errorMessage)
                }

                if let report {
                    Text(report.executiveBrief)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    footerActionsRow(report)
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .frame(width: 22, height: 22)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))

            Text(l("footprint_ai.card.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let report {
                scoreBadge(report.overallScore)
                sourceBadge(report)
            }

            Spacer(minLength: 6)

            if report != nil {
                Button(action: onCopyMarkdown) {
                    Label(l("footprint_ai.card.copy_markdown"), systemImage: "doc.on.doc")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
            }

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 26,
                iconSize: 11.5,
                helpText: l("footprint_ai.card.refresh_help"),
                accessibilityLabelText: l("footprint_ai.card.refresh_help"),
                action: onRefresh
            )

            PlumeIconButton(
                systemImage: "chevron.up",
                size: 26,
                iconSize: 11.5,
                helpText: l("footprint_ai.card.collapse_help"),
                accessibilityLabelText: l("footprint_ai.card.collapse_help"),
                action: onCollapse
            )
        }
    }

    private func footerActionsRow(_ report: ServiceFootprintAiAuditReport) -> some View {
        HStack(spacing: 8) {
            ForEach(FootprintAiRiskFilter.allCases) { filter in
                let isSelected = riskFilter == filter
                let title = filter == .all
                    ? l("footprint_ai.filter.all")
                    : lf("footprint_ai.filter.critical_high", Int64(report.criticalHighCount))
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        riskFilter = filter
                    }
                } label: {
                    Text(title)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(
                            Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle)
                                .overlay(
                                    Capsule().strokeBorder(
                                        isSelected ? palette.accentAi.opacity(0.35) : palette.borderSubtle,
                                        lineWidth: 1
                                    )
                                )
                        )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .fixedSize(horizontal: true, vertical: false)
            }

            Spacer(minLength: 8)

            if batchTotalCount > 0 {
                Button {
                    showBatchConfirmPopover = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(lf("footprint_ai.card.batch_button", Int64(batchTotalCount)))
                            .plumeFont(PlumeTypography.badgeCount)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                    .overlay(
                        Capsule().strokeBorder(
                            palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24),
                            lineWidth: 1
                        )
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .fixedSize(horizontal: true, vertical: false)
                .popover(isPresented: $showBatchConfirmPopover, arrowEdge: .bottom) {
                    batchConfirmPopover
                }
            }
        }
    }

    private var batchConfirmPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(l("footprint_ai.card.batch_title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)

            Text(lf("footprint_ai.card.batch_desc", Int64(closeDomains.count), Int64(migrateDomains.count)))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Spacer()
                Button(l("footprint_ai.card.batch_cancel")) {
                    showBatchConfirmPopover = false
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Button(l("footprint_ai.card.batch_confirm")) {
                    let closes = closeDomains
                    let migrates = migrateDomains
                    showBatchConfirmPopover = false
                    onApplyBatch(closes, migrates)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
        .padding(14)
        .frame(width: 300)
        .background(palette.surfaceFloating)
    }

    private var aiOffBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            VStack(alignment: .leading, spacing: 1) {
                Text(l("footprint_ai.card.ai_off_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("footprint_ai.card.ai_off_desc"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            Button(l("footprint_ai.card.open_settings"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.65)))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer()
            Button(l("footprint_ai.card.retry"), action: onRefresh)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func scoreBadge(_ score: Int) -> some View {
        let colors: (fg: Color, bg: Color) = if score >= 75 {
            (palette.accentDanger, palette.accentDangerSoft)
        } else if score >= 45 {
            (palette.accentWarning, palette.accentWarningSoft)
        } else {
            (palette.accentSuccess, palette.accentSuccessSoft)
        }
        return pill(lf("footprint_ai.card.score_badge", Int64(score)), fg: colors.fg, bg: colors.bg)
    }

    private func sourceBadge(_ report: ServiceFootprintAiAuditReport) -> some View {
        if report.fromCache {
            return pill(l("footprint_ai.card.badge_cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        } else if report.isDemo {
            return pill(l("footprint_ai.card.badge_demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
        } else if report.isHeuristicFallback || !isAiEnabled {
            return pill(
                l(isAiEnabled ? "footprint_ai.card.badge_heuristic" : "footprint_ai.card.badge_ai_off"),
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            )
        } else {
            return pill(l("footprint_ai.card.badge_live"), fg: palette.accentAi, bg: palette.accentAiSoft)
        }
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }
}
