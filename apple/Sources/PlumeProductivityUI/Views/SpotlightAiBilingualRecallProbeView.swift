import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Interactive Before vs. After CoreSpotlight cross-language recall lab.
struct SpotlightAiBilingualRecallProbeView: View {
    let messages: [MessageSummary]
    let enrichmentsById: [String: SpotlightBilingualEnrichmentEntry]
    let preferences: SpotlightIndexingPreferences
    let localeCode: String
    @Binding var probeQuery: String

    @Environment(\.plumePalette) private var palette

    private func sb(_ key: String) -> String {
        SpotlightAiBilingualL10n.string(key, localeCode: localeCode)
    }

    private var report: SpotlightAiRecallProbeReport {
        SpotlightAiBilingualEngine.simulateRecall(
            query: probeQuery,
            messages: messages,
            enrichments: enrichmentsById,
            preferences: preferences,
            localeCode: localeCode
        )
    }

    private var chips: [SpotlightAiProbeChip] {
        SpotlightAiBilingualEngine.sampleProbeChips(localeCode: localeCode)
    }

    var body: some View {
        VStack(spacing: 0) {
            queryHeaderBar
            Divider().overlay(palette.borderSubtle)
            resultsArea
        }
    }

    private var queryHeaderBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    TextField(sb("spotlight_ai.recall.search_placeholder"), text: $probeQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                    if !probeQuery.isEmpty {
                        Button {
                            probeQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceCard)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
            }

            HStack(spacing: 6) {
                Text(sb("spotlight_ai.recall.quick_probes"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(chips) { chip in
                            let isSelected = probeQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                                .caseInsensitiveCompare(chip.query) == .orderedSame
                            Button {
                                probeQuery = chip.query
                            } label: {
                                HStack(spacing: 4) {
                                    Text(chip.query)
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(.semibold)
                                    Text("(\(chip.hint))")
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkTertiary)
                                }
                                .foregroundStyle(isSelected ? palette.accentAi : palette.inkPrimary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle)
                                )
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(
                                            isSelected ? palette.accentAi.opacity(0.35) : palette.borderSubtle,
                                            lineWidth: 1
                                        )
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle())
                        }
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList.opacity(0.55))
    }

    @ViewBuilder
    private var resultsArea: some View {
        let current = report
        if current.query.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "text.magnifyingglass")
                    .font(.system(size: 28))
                    .foregroundStyle(palette.accentAi.opacity(0.75))
                Text(sb("spotlight_ai.recall.empty_prompt"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(PlumeMetrics.space6)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    comparisonMetricsRow(report: current)

                    if current.hits.isEmpty {
                        PlumeGlassCard(elevation: .flat) {
                            HStack(spacing: 8) {
                                Image(systemName: "tray")
                                    .foregroundStyle(palette.inkTertiary)
                                Text(sb("spotlight_ai.recall.no_hits"))
                                    .plumeFont(PlumeTypography.callout)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                        ForEach(current.hits) { hit in
                            hitCard(hit)
                        }
                    }
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    private func comparisonMetricsRow(report: SpotlightAiRecallProbeReport) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            metricCard(
                title: sb("spotlight_ai.recall.raw_hits"),
                value: "\(report.rawHitCount)",
                accent: palette.inkSecondary,
                softBg: palette.surfaceSubtle
            )
            metricCard(
                title: sb("spotlight_ai.recall.ai_hits"),
                value: "\(report.enrichedHitCount)",
                accent: palette.accentPrimary,
                softBg: palette.accentPrimarySoft
            )
            metricCard(
                title: sb("spotlight_ai.recall.net_gain"),
                value: report.netGainCount > 0 ? "+\(report.netGainCount)" : "0",
                accent: report.netGainCount > 0 ? palette.accentSuccess : palette.inkTertiary,
                softBg: report.netGainCount > 0 ? palette.accentSuccessSoft : palette.surfaceSubtle
            )
        }
    }

    private func metricCard(title: String, value: String, accent: Color, softBg: Color) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(2)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(softBg.opacity(0.45))
                    .padding(-4)
            )
        }
    }

    private func hitCard(_ hit: SpotlightAiRecallHit) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            elevation: .card,
            accentBarColor: hit.isRescuedByAi ? palette.accentAi : palette.accentSuccess
        ) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 8) {
                    Text(hit.subject)
                        .plumeFont(PlumeTypography.rowSubjectUnread)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    if hit.isRescuedByAi {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10, weight: .semibold))
                            Text(sb("spotlight_ai.recall.rescued_badge"))
                                .plumeFont(PlumeTypography.badgeCount)
                        }
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule(style: .continuous).fill(palette.accentAiSoft))
                    } else {
                        Text(sb("spotlight_ai.recall.direct_badge"))
                            .plumeFont(PlumeTypography.badgeCount)
                            .foregroundStyle(palette.accentSuccess)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule(style: .continuous).fill(palette.accentSuccessSoft))
                    }
                }

                Text(hit.senderDisplay)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)

                if !hit.matchedRawFields.isEmpty {
                    HStack(spacing: 6) {
                        Text(sb("spotlight_ai.recall.raw_fields_label"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                        ForEach(hit.matchedRawFields, id: \.self) { field in
                            Text(field)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule(style: .continuous).fill(palette.surfaceSubtle))
                        }
                    }
                }

                if !hit.matchedAiKeywords.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Text(sb("spotlight_ai.recall.ai_keywords_label"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .padding(.top, 2)

                        PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                            ForEach(hit.matchedAiKeywords, id: \.self) { kw in
                                HStack(spacing: 3) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 9))
                                    Text(kw)
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(.medium)
                                }
                                .foregroundStyle(palette.accentAi)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Capsule(style: .continuous).fill(palette.accentAiSoft))
                            }
                        }
                    }
                }
            }
        }
    }
}
