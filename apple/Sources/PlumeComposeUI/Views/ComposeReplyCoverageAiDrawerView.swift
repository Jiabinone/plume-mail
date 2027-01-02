import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact 440pt popover drawer for the Compose Bilingual Reply-Coverage & Q&A Auditor.
/// Displays a Coverage Score ring, language pair badges, filter pills, per-question bilingual cards,
/// quick missing-answer insertion, deferral toggles, and one-click expansion into the full Studio sheet.
package struct ComposeReplyCoverageAiDrawerView: View {
    package let report: ReplyCoverageAuditReport?
    package let isAuditing: Bool
    package let errorMessage: String?
    @Binding package var selectedFilter: ReplyCoverageFilter
    package let localeCode: String
    package let isDemoActive: Bool
    package let isAiEnabled: Bool
    package let isLocalEndpoint: Bool
    package let isCloudBlockedByPrivacy: Bool
    package let endpointHost: String
    package let onReaudit: () -> Void
    package let onInsertSingleItem: (ReplyCoverageItem) -> Void
    package let onToggleDefer: (String) -> Void
    package let onInsertAllMissing: () -> Void
    package let onLoadDemoAudit: () -> Void
    package let onOpenStudio: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        report: ReplyCoverageAuditReport?,
        isAuditing: Bool,
        errorMessage: String?,
        selectedFilter: Binding<ReplyCoverageFilter>,
        localeCode: String,
        isDemoActive: Bool,
        isAiEnabled: Bool,
        isLocalEndpoint: Bool,
        isCloudBlockedByPrivacy: Bool,
        endpointHost: String,
        onReaudit: @escaping () -> Void,
        onInsertSingleItem: @escaping (ReplyCoverageItem) -> Void,
        onToggleDefer: @escaping (String) -> Void,
        onInsertAllMissing: @escaping () -> Void,
        onLoadDemoAudit: @escaping () -> Void,
        onOpenStudio: @escaping () -> Void
    ) {
        self.report = report
        self.isAuditing = isAuditing
        self.errorMessage = errorMessage
        self._selectedFilter = selectedFilter
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self.isAiEnabled = isAiEnabled
        self.isLocalEndpoint = isLocalEndpoint
        self.isCloudBlockedByPrivacy = isCloudBlockedByPrivacy
        self.endpointHost = endpointHost
        self.onReaudit = onReaudit
        self.onInsertSingleItem = onInsertSingleItem
        self.onToggleDefer = onToggleDefer
        self.onInsertAllMissing = onInsertAllMissing
        self.onLoadDemoAudit = onLoadDemoAudit
        self.onOpenStudio = onOpenStudio
    }

    private func l(_ key: String) -> String {
        ComposeReplyCoverageAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeReplyCoverageAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headerSection

            if let errorMessage, !errorMessage.isEmpty {
                errorBanner(errorMessage)
            }

            if isAuditing && report == nil {
                loadingSection
            } else if let report {
                summaryRingCard(report)
                filterBar(report)
                itemsList(report)
            } else {
                emptyStateCard
            }

            footerSection
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 440)
        .background(palette.surfaceCard)
        .presentationBackground(palette.surfaceCard)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "checklist.checked")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(l("reply_cov.drawer.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            sourceBadge

            Button {
                onReaudit()
            } label: {
                HStack(spacing: 4) {
                    if isAuditing {
                        ProgressView().controlSize(.mini).scaleEffect(0.75)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    Text(isAuditing ? l("reply_cov.drawer.reauditing") : l("reply_cov.drawer.reaudit"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).fill(palette.accentPrimarySoft))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .disabled(isAuditing)
        }
    }

    @ViewBuilder
    private var sourceBadge: some View {
        if let report {
            switch report.source {
            case .ai:
                let label = isLocalEndpoint
                    ? lf("reply_cov.badge.live_local_fmt", endpointHost)
                    : lf("reply_cov.badge.live_cloud_fmt", endpointHost)
                pillTag(
                    label,
                    fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                    bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft
                )
            case .demo:
                pillTag(l("reply_cov.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
            case .localHeuristic:
                let tag = isCloudBlockedByPrivacy
                    ? l("reply_cov.banner.privacy_title")
                    : l("reply_cov.badge.local_heuristic")
                pillTag(
                    tag,
                    fg: isCloudBlockedByPrivacy ? palette.accentWarning : palette.inkSecondary,
                    bg: isCloudBlockedByPrivacy ? palette.accentWarningSoft : palette.surfaceSubtle
                )
            }
        } else if isDemoActive {
            pillTag(l("reply_cov.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
        }
    }

    // MARK: - Summary Score Ring Card

    private func summaryRingCard(_ report: ReplyCoverageAuditReport) -> some View {
        let score = report.liveCoverageScore
        let ringColor = scoreAccentColor(score: score, hasConflicts: report.conflictCount > 0)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        return HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            ZStack {
                Circle()
                    .stroke(palette.borderSubtle, lineWidth: 5)
                Circle()
                    .trim(from: 0, to: CGFloat(score) / 100.0)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : PlumeMotion.snappy, value: score)
                VStack(spacing: 0) {
                    Text("\(score)%")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("reply_cov.drawer.score_label"))
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                }
            }
            .frame(width: 54, height: 54)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    pillTag(
                        lf("reply_cov.drawer.lang_pair_fmt", report.parentLanguage, report.draftLanguage),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                    if report.totalMismatchCount > 0 {
                        pillTag(
                            lf("reply_cov.badge.conflicts_fmt", Int64(report.totalMismatchCount)),
                            fg: palette.accentDanger,
                            bg: palette.accentDangerSoft
                        )
                    }
                    if report.cached {
                        pillTag(l("reply_cov.badge.cached"), fg: palette.inkSecondary, bg: palette.surfaceCard)
                    }
                }

                Text(report.executiveVerdict)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Text(lf(
                    "reply_cov.drawer.stats_fmt",
                    Int64(report.coveredCount + report.deferredCount),
                    Int64(report.missingCount + report.partialCount),
                    Int64(report.conflictCount)
                ))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Filter Bar & Ask Cards

    private func filterBar(_ report: ReplyCoverageAuditReport) -> some View {
        HStack(spacing: 6) {
            ForEach(ReplyCoverageFilter.allCases) { filter in
                let count = report.items.filter { $0.matches(filter: filter) }.count
                let isSelected = selectedFilter == filter
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        selectedFilter = filter
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(filter.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(isSelected ? .semibold : .medium)
                        Text("\(count)")
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                    }
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(shape.fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
                    .overlay(shape.strokeBorder(isSelected ? palette.accentPrimary.opacity(0.32) : palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func itemsList(_ report: ReplyCoverageAuditReport) -> some View {
        let filtered = report.items.filter { $0.matches(filter: selectedFilter) }
        if filtered.isEmpty {
            Text(l("reply_cov.drawer.no_items_filter"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, PlumeMetrics.space4)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(filtered) { item in
                        askCard(item)
                    }
                }
            }
            .frame(maxHeight: 280)
        }
    }

    private func askCard(_ item: ReplyCoverageItem) -> some View {
        let statusTint = statusColor(item.status)
        let statusBg = statusSoftColor(item.status)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        return VStack(alignment: .leading, spacing: 5.5) {
            HStack(spacing: 6) {
                Text("Q\(item.index)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))

                Label(item.category.localizedTitle(localeCode: localeCode), systemImage: item.category.sfSymbol)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                HStack(spacing: 3.5) {
                    Image(systemName: item.status.sfSymbol)
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(item.status.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(statusTint)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(statusBg))
            }

            Text(item.parentTranslatedAsk)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if item.parentOriginalQuote != item.parentTranslatedAsk {
                Text("“\(item.parentOriginalQuote)”")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !item.factMismatches.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(item.factMismatches) { mismatch in
                        HStack(spacing: 5) {
                            Image(systemName: mismatch.kind.sfSymbol)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(palette.accentDanger)
                            Text("\(mismatch.parentValue) ≠ \(mismatch.draftValue)")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.accentDanger)
                            Text("· \(mismatch.explanation)")
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.accentDangerSoft.opacity(0.65)))
            } else if !item.gapExplanation.isEmpty && item.status != .covered {
                Text(item.gapExplanation)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if item.status.isActionable || item.status == .deferred {
                HStack(spacing: 6) {
                    if item.status.isActionable {
                        Button {
                            onInsertSingleItem(item)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "text.badge.plus")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(l("reply_cov.drawer.insert_answer"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.semibold)
                            }
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 3.5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).fill(palette.accentPrimarySoft))
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                        .focusEffectDisabled()
                    }

                    Button {
                        onToggleDefer(item.id)
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: item.status == .deferred ? "arrow.uturn.backward" : "clock")
                                .font(.system(size: 9.5, weight: .medium))
                            Text(item.status == .deferred ? l("reply_cov.drawer.reopen_ask") : l("reply_cov.drawer.mark_deferred"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                        }
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    .focusEffectDisabled()

                    Spacer(minLength: 0)
                }
                .padding(.top, 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9.5)
        .padding(.vertical, 8)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(
            shape.strokeBorder(
                item.status == .conflict ? palette.accentDanger.opacity(0.32) : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }

    // MARK: - Loading, Error, Empty & Footer

    private var loadingSection: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(l("reply_cov.drawer.loading"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private var emptyStateCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                Image(systemName: "text.magnifyingglass")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("reply_cov.drawer.empty_title"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("reply_cov.drawer.empty_hint"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if isDemoActive {
                Button {
                    onLoadDemoAudit()
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l("reply_cov.drawer.load_demo"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentAi)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var footerSection: some View {
        let hasActionable = (report?.unresolvedCount ?? 0) > 0
        return HStack(spacing: PlumeMetrics.space2) {
            if hasActionable {
                Button {
                    onInsertAllMissing()
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: "text.append")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l("reply_cov.drawer.insert_all_missing"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
            }

            Spacer(minLength: 4)

            Button {
                onOpenStudio()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "wand.and.sparkles")
                        .font(.system(size: 11, weight: .semibold))
                    Text(l("reply_cov.drawer.open_studio"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()
        }
    }

    // MARK: - Styling Helpers

    private func pillTag(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }

    private func scoreAccentColor(score: Int, hasConflicts: Bool) -> Color {
        if hasConflicts || score < 50 { return palette.accentDanger }
        if score < 85 { return palette.accentWarning }
        return palette.accentSuccess
    }

    private func statusColor(_ status: ReplyCoverageStatus) -> Color {
        switch status {
        case .covered: palette.accentSuccess
        case .partial: palette.accentWarning
        case .missing: palette.accentDanger
        case .conflict: palette.accentDanger
        case .deferred: palette.inkSecondary
        }
    }

    private func statusSoftColor(_ status: ReplyCoverageStatus) -> Color {
        switch status {
        case .covered: palette.accentSuccessSoft
        case .partial: palette.accentWarningSoft
        case .missing: palette.accentDangerSoft
        case .conflict: palette.accentDangerSoft
        case .deferred: palette.surfaceCard
        }
    }
}
