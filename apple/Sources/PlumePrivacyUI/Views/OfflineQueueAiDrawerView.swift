import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Compact collapsible inline AI Queue Conflict Strategist drawer embedded in `OfflineQueueSectionView`.
package struct OfflineQueueAiDrawerView: View {
    package let report: OfflineQueueAiAuditReport?
    package let isLoading: Bool
    package let isReplayingSafe: Bool
    package let errorMessage: String?
    package let feedbackMessage: String?
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let localeCode: String

    @Binding package var isExpanded: Bool
    package let onRefresh: () -> Void
    package let onReplaySafeOnly: () -> Void
    package let onRetryItem: (String) -> Void
    package let onDiscardItem: (String) -> Void
    package let onOpenStudio: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func l(_ key: String) -> String {
        OfflineQueueAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        OfflineQueueAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package init(
        report: OfflineQueueAiAuditReport?,
        isLoading: Bool,
        isReplayingSafe: Bool,
        errorMessage: String?,
        feedbackMessage: String?,
        isAiEnabled: Bool,
        isDemoActive: Bool,
        localeCode: String,
        isExpanded: Binding<Bool>,
        onRefresh: @escaping () -> Void,
        onReplaySafeOnly: @escaping () -> Void,
        onRetryItem: @escaping (String) -> Void,
        onDiscardItem: @escaping (String) -> Void,
        onOpenStudio: @escaping () -> Void
    ) {
        self.report = report
        self.isLoading = isLoading
        self.isReplayingSafe = isReplayingSafe
        self.errorMessage = errorMessage
        self.feedbackMessage = feedbackMessage
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.localeCode = localeCode
        self._isExpanded = isExpanded
        self.onRefresh = onRefresh
        self.onReplaySafeOnly = onReplaySafeOnly
        self.onRetryItem = onRetryItem
        self.onDiscardItem = onDiscardItem
        self.onOpenStudio = onOpenStudio
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .card,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow
                riskSummaryBar

                if !isAiEnabled && !isDemoActive {
                    bannerRow(
                        icon: "info.circle.fill",
                        text: l("oq_ai.drawer.ai_off_note"),
                        fg: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                }

                if let errorMessage, !errorMessage.isEmpty {
                    bannerRow(
                        icon: "exclamationmark.triangle.fill",
                        text: errorMessage,
                        fg: palette.accentWarning,
                        bg: palette.accentWarningSoft
                    )
                }

                if let feedbackMessage, !feedbackMessage.isEmpty {
                    bannerRow(
                        icon: "checkmark.circle.fill",
                        text: feedbackMessage,
                        fg: palette.accentSuccess,
                        bg: palette.accentSuccessSoft
                    )
                }

                if isExpanded {
                    expandedSection
                }
            }
        }
    }

    // MARK: - Header & Summary Strip

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .frame(width: 24, height: 24)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(l("oq_ai.drawer.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let report {
                        sourceBadge(for: report)
                    }
                }
                Text(l("oq_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 6) {
                PlumeSubtlePillButton(
                    title: l("oq_ai.drawer.action.refresh"),
                    systemImage: "arrow.clockwise",
                    horizontalPadding: 7,
                    isLoading: isLoading
                ) {
                    onRefresh()
                }
                .fixedSize(horizontal: true, vertical: false)

                Button {
                    onOpenStudio()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "macwindow.on.rectangle")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l("oq_ai.drawer.action.open_studio"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)

                PlumeIconButton(
                    systemImage: isExpanded ? "chevron.up" : "chevron.down",
                    size: 22,
                    iconSize: 10.5,
                    helpText: l(isExpanded ? "oq_ai.drawer.action.collapse" : "oq_ai.drawer.action.expand"),
                    accessibilityLabelText: l(isExpanded ? "oq_ai.drawer.action.collapse" : "oq_ai.drawer.action.expand")
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isExpanded.toggle()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var riskSummaryBar: some View {
        if let report, !report.findings.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    riskPills(for: report)
                    Spacer(minLength: 4)
                    factGuardPill(for: report.factCheck)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        riskPills(for: report)
                    }
                    factGuardPill(for: report.factCheck)
                }
            }
        } else if isLoading {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text(l("oq_ai.drawer.loading"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(.vertical, 2)
        } else {
            Text(l("oq_ai.drawer.empty"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .padding(.vertical, 2)
        }
    }

    @ViewBuilder
    private func riskPills(for report: OfflineQueueAiAuditReport) -> some View {
        pill(lf("oq_ai.drawer.pill.safe", Int64(report.safeCount)), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        if report.reviewCount > 0 {
            pill(lf("oq_ai.drawer.pill.review", Int64(report.reviewCount)), fg: palette.accentWarning, bg: palette.accentWarningSoft)
        }
        if report.conflictCount > 0 {
            pill(lf("oq_ai.drawer.pill.conflict", Int64(report.conflictCount)), fg: palette.accentDanger, bg: palette.accentDangerSoft)
        }
        if report.permanentFailureCount > 0 {
            pill(lf("oq_ai.drawer.pill.permanent", Int64(report.permanentFailureCount)), fg: palette.accentDanger, bg: palette.accentDangerSoft)
        }
    }

    private func factGuardPill(for fact: OfflineQueueAiFactCheck) -> some View {
        let label = fact.warnings.isEmpty
            ? lf("oq_ai.drawer.fact_guard.passed", Int64(fact.verifiedItemCount), Int64(max(fact.verifiedItemCount, report?.findings.count ?? 0)))
            : lf("oq_ai.drawer.fact_guard.warn", Int64(fact.warnings.count))
        let fg = fact.warnings.isEmpty ? palette.accentPrimary : palette.accentWarning
        let bg = fact.warnings.isEmpty ? palette.accentPrimarySoft : palette.accentWarningSoft
        return pill(label, fg: fg, bg: bg)
    }

    // MARK: - Expanded Section

    @ViewBuilder
    private var expandedSection: some View {
        if let report, !report.findings.isEmpty {
            Divider().overlay(palette.borderSubtle)

            VStack(alignment: .leading, spacing: 4) {
                Text(report.summaryHeadline)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(report.summaryNarrative)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !report.replayPhases.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text(l("oq_ai.drawer.phases_title"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    ForEach(report.replayPhases) { phase in
                        HStack(alignment: .top, spacing: 8) {
                            pill(lf("oq_ai.drawer.phase_badge", Int64(phase.phaseNumber)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(phase.title) (\(phase.itemIds.count))")
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkPrimary)
                                Text(phase.rationale)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(l("oq_ai.drawer.top_findings_title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)

                ForEach(Array(report.topRiskFindings.prefix(3))) { finding in
                    findingPreviewCard(finding)
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    onReplaySafeOnly()
                } label: {
                    HStack(spacing: 5) {
                        if isReplayingSafe {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "play.fill")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        Text(isReplayingSafe
                             ? l("oq_ai.drawer.action.replaying")
                             : lf("oq_ai.drawer.action.replay_safe", Int64(report.safeItemIds.count)))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(report.safeItemIds.isEmpty || isReplayingSafe || isLoading)

                Button {
                    onOpenStudio()
                } label: {
                    Text(l("oq_ai.drawer.action.open_studio"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Spacer(minLength: 0)
            }
            .padding(.top, 2)
        }
    }

    private func findingPreviewCard(_ finding: OfflineQueueAiItemFinding) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: finding.riskLevel.systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(riskColor(finding.riskLevel))

                Text(OfflineQueueAiL10n.string("oq_ai.kind.\(finding.kind.rawValue)", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                if finding.isDestructive {
                    pill(l("oq_ai.drawer.destructive_tag"), fg: palette.accentDanger, bg: palette.accentDangerSoft)
                }

                pill(finding.riskLevel.localizedTitle(localeCode: localeCode), fg: riskColor(finding.riskLevel), bg: riskSoftBg(finding.riskLevel))

                Spacer(minLength: 4)

                Text(finding.accountName)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("\(l("oq_ai.drawer.original_subject")): \(finding.originalSubject)")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if finding.translatedSubject != finding.originalSubject {
                    Text("\(l("oq_ai.drawer.translated_subject")): \(finding.translatedSubject)")
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Text(finding.bilingualExplanation)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                Text(finding.recommendedAction.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(palette.inkTertiary)
                Spacer(minLength: 4)
                if !finding.isDestructive {
                    Button { onRetryItem(finding.itemId) } label: {
                        Text(l("oq_ai.studio.detail.retry_item"))
                            .plumeFont(PlumeTypography.caption)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                Button { onDiscardItem(finding.itemId) } label: {
                    Text(l("oq_ai.studio.detail.discard_item"))
                        .plumeFont(PlumeTypography.caption)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(finding.isDestructive ? palette.accentDangerSoft.opacity(0.35) : palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(finding.isDestructive ? palette.accentDanger.opacity(0.32) : palette.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Helpers

    private func sourceBadge(for report: OfflineQueueAiAuditReport) -> some View {
        let (label, fg, bg): (String, Color, Color) = if report.isFromCache {
            (l("oq_ai.drawer.badge.cached"), palette.accentPrimary, palette.accentPrimarySoft)
        } else if report.usedLiveAi {
            (l("oq_ai.drawer.badge.live"), palette.accentSuccess, palette.accentSuccessSoft)
        } else if report.isDemoData {
            (l("oq_ai.drawer.badge.demo"), palette.accentAi, palette.accentAiSoft)
        } else {
            (l("oq_ai.drawer.badge.local"), palette.inkSecondary, palette.surfaceSubtle)
        }
        return pill(label, fg: fg, bg: bg)
    }

    private func bannerRow(icon: String, text: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(fg)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg))
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.badgeCount)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(bg))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private func riskColor(_ risk: OfflineQueueAiRiskLevel) -> Color {
        switch risk {
        case .safeToReplay: palette.accentSuccess
        case .reviewBeforeReplay: palette.accentWarning
        case .staleOrConflictRisk, .likelyPermanentFailure: palette.accentDanger
        }
    }

    private func riskSoftBg(_ risk: OfflineQueueAiRiskLevel) -> Color {
        switch risk {
        case .safeToReplay: palette.accentSuccessSoft
        case .reviewBeforeReplay: palette.accentWarningSoft
        case .staleOrConflictRisk, .likelyPermanentFailure: palette.accentDangerSoft
        }
    }
}
