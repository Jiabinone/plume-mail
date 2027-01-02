import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

struct ScreenerAiGatekeeperStripView: View {
    let pendingCount: Int
    let decodedCount: Int
    let summaryCounts: ScreenerAiSummaryCounts
    let batchTargets: ScreenerAiBatchTargets
    @Binding var activeFilter: ScreenerAiVerdictFilter
    let isDecoding: Bool
    let isBulkBusy: Bool
    let isAiEnabled: Bool
    let isDemoMode: Bool
    let showEnableHint: Bool
    let errorMessage: String?
    let hasCachedOnlyVerdicts: Bool
    let hasHeuristicOnlyVerdicts: Bool
    let localeCode: String
    let onDecode: (_ forceRefresh: Bool) -> Void
    let onConfirmApplyBatch: () -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showBatchConfirmPopover: Bool = false

    private func l(_ key: String) -> String {
        ScreenerAiGatekeeperL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    private var hasVerdicts: Bool {
        summaryCounts.totalCount > 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                        .frame(width: 20, height: 20)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentAiSoft)
                        )

                    Text(l("screener_ai.strip.title"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if hasVerdicts {
                        sourceStatusPill
                        Text(
                            lf(
                                "screener_ai.strip.summary",
                                Int64(summaryCounts.inboxCount),
                                Int64(summaryCounts.feedCount),
                                Int64(summaryCounts.blockCount)
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                if !batchTargets.isEmpty {
                    Button {
                        showBatchConfirmPopover = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 10, weight: .semibold))
                            Text(lf("screener_ai.strip.apply_batch", Int64(batchTargets.totalCount)))
                                .plumeFont(PlumeTypography.badgeCount)
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 9)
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
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(isBulkBusy || isDecoding)
                    .popover(isPresented: $showBatchConfirmPopover, arrowEdge: .bottom) {
                        batchConfirmPopover
                    }
                }

                decodeActionButton
            }

            if hasVerdicts {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ScreenerAiVerdictFilter.allCases) { filter in
                            verdictFilterChip(filter)
                        }
                    }
                }
            }

            if let errorMessage, !errorMessage.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentDanger)
                    Text(errorMessage)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentDanger)
                        .lineLimit(2)
                    Spacer()
                    Button(l("screener_ai.strip.retry")) {
                        onDecode(true)
                    }
                    .buttonStyle(.plain)
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(palette.accentPrimary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentDangerSoft)
                )
            } else if showEnableHint || (!isAiEnabled && !isDemoMode && !hasVerdicts) {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(l("screener_ai.strip.ai_disabled_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Spacer()
                    Button(action: onOpenAiSettings) {
                        Text(l("screener_ai.strip.open_settings"))
                            .plumeFont(PlumeTypography.badgeCount)
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentAiSoft.opacity(0.65))
                )
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasList.opacity(0.32))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
    }

    @ViewBuilder
    private var sourceStatusPill: some View {
        let labelKey: String = if isDemoMode {
            "screener_ai.strip.badge.demo"
        } else if hasHeuristicOnlyVerdicts {
            "screener_ai.strip.badge.heuristic"
        } else if hasCachedOnlyVerdicts {
            "screener_ai.strip.badge.cached"
        } else {
            "screener_ai.strip.badge.live"
        }
        let fg = isDemoMode ? palette.accentAi : (hasHeuristicOnlyVerdicts ? palette.accentWarning : palette.accentSuccess)
        let bg = isDemoMode ? palette.accentAiSoft : (hasHeuristicOnlyVerdicts ? palette.accentWarningSoft : palette.accentSuccessSoft)

        Text(l(labelKey))
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private var decodeActionButton: some View {
        let allDecoded = pendingCount > 0 && decodedCount >= min(pendingCount, ScreenerAiGatekeeperEngine.maxBatchCandidates)
        return HStack(spacing: 4) {
            Button {
                onDecode(allDecoded)
            } label: {
                HStack(spacing: 5) {
                    if isDecoding {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.72)
                            .frame(width: 11, height: 11)
                    } else {
                        Image(systemName: allDecoded ? "arrow.clockwise" : "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    Text(
                        isDecoding
                            ? l("screener_ai.strip.decoding")
                            : l(allDecoded ? "screener_ai.strip.refresh" : "screener_ai.strip.decode")
                    )
                    .plumeFont(PlumeTypography.badgeCount)
                    .lineLimit(1)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(Capsule().fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .disabled(isDecoding || pendingCount == 0)
        }
    }

    private func verdictFilterChip(_ filter: ScreenerAiVerdictFilter) -> some View {
        let isSelected = activeFilter == filter
        return Button {
            withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                activeFilter = filter
            }
        } label: {
            Text(filter.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(isSelected ? .semibold : .medium)
                .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                    Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle)
                )
                .overlay(
                    Capsule().strokeBorder(
                        isSelected
                            ? palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24)
                            : palette.borderSubtle,
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    private var batchConfirmPopover: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 4) {
                Text(l("screener_ai.batch_confirm.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("screener_ai.batch_confirm.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !batchTargets.feedTargets.isEmpty {
                confirmTargetGroup(
                    title: lf("screener_ai.batch_confirm.feed_section", Int64(batchTargets.feedTargets.count)),
                    icon: "newspaper.fill",
                    tint: palette.accentWarning,
                    candidates: batchTargets.feedTargets
                )
            }

            if !batchTargets.blockTargets.isEmpty {
                confirmTargetGroup(
                    title: lf("screener_ai.batch_confirm.block_section", Int64(batchTargets.blockTargets.count)),
                    icon: "hand.raised.slash.fill",
                    tint: palette.accentDanger,
                    candidates: batchTargets.blockTargets
                )
            }

            HStack(spacing: PlumeMetrics.space2) {
                Spacer()
                Button(l("screener_ai.batch_confirm.cancel")) {
                    showBatchConfirmPopover = false
                }
                .buttonStyle(PlumePressButtonStyle())
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceSubtle)
                )

                Button {
                    showBatchConfirmPopover = false
                    onConfirmApplyBatch()
                } label: {
                    Text(lf("screener_ai.batch_confirm.confirm", Int64(batchTargets.totalCount)))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentPrimary)
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(width: 320)
        .background(palette.surfaceCard)
    }

    private func confirmTargetGroup(
        title: String,
        icon: String,
        tint: Color,
        candidates: [ScreenerCandidate]
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(palette.inkPrimary)
            }
            ForEach(candidates.prefix(5)) { c in
                Text("• \(c.resolvedDisplayName) (\(c.senderAddress))")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
            if candidates.count > 5 {
                Text("… +\(candidates.count - 5)")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
    }
}
