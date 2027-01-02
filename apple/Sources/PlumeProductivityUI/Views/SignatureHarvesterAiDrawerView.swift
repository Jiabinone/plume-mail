import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Compact collapsible inline AI intelligence drawer mounted inside `SignatureHarvesterSheetView`
/// between `kpiStrip` and `controlsBar`.
struct SignatureHarvesterAiDrawerView: View {
    let audit: SignatureAiPortfolioAudit
    let topCard: HarvestedContactCard?
    let isExpanded: Bool
    let isBatchParsing: Bool
    let batchProgress: Int
    let batchTotal: Int
    let enrichedCount: Int
    let localeCode: String
    let onToggleExpanded: () -> Void
    let onRefreshAudit: () -> Void
    let onDeepParseTop: () -> Void
    let onOpenStudio: (HarvestedContactCard?) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func s(_ key: String) -> String {
        SignatureHarvesterAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: SignatureHarvesterAiL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerRow
            if isExpanded {
                expandedContent
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.accentAiSoft.opacity(palette.isDark ? 0.28 : 0.45))
        .animation(reduceMotion ? PlumeMotion.reducedMotionCrossfade : PlumeMotion.standard, value: isExpanded)
    }

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(action: onToggleExpanded) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(s("sig_ai.drawer.title"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            kpiPill(
                sf("sig_ai.drawer.kpi.multilingual", Int64(audit.multilingualCount)),
                fg: palette.accentAi,
                bg: palette.accentAiSoft
            )
            kpiPill(
                sf("sig_ai.drawer.kpi.enrichable", Int64(audit.enrichableCount)),
                fg: palette.accentWarning,
                bg: palette.accentWarningSoft
            )
            let execDir = (audit.seniorityCounts[.executive] ?? 0) + (audit.seniorityCounts[.director] ?? 0)
            if execDir > 0 {
                kpiPill(
                    sf("sig_ai.drawer.kpi.exec", Int64(execDir)),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            }

            Spacer(minLength: PlumeMetrics.space2)

            if isBatchParsing {
                HStack(spacing: 5) {
                    ProgressView().controlSize(.mini)
                    Text(sf("sig_ai.drawer.parsing", Int64(batchProgress), Int64(max(1, batchTotal))))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
            } else {
                PlumeIconButton(
                    systemImage: "arrow.clockwise",
                    size: 22,
                    iconSize: 10.5,
                    helpText: s("sig_ai.drawer.refresh"),
                    action: onRefreshAudit
                )
            }

            Button {
                onOpenStudio(topCard)
            } label: {
                Label(s("sig_ai.drawer.open_studio"), systemImage: "globe.badge.chevron.backward")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(audit.totalCards == 0)
        }
    }

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(audit.summaryText)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 5)

            HStack(spacing: PlumeMetrics.space2) {
                if !audit.detectedLanguages.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(audit.detectedLanguages.prefix(5)) { lang in
                            Text(lang.nativeName)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.surfaceCard))
                                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                        }
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                if let topCard {
                    HStack(spacing: 5) {
                        Text(sf("sig_ai.drawer.top_candidate", topCard.effectiveName))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Button(s("sig_ai.drawer.inspect_top")) {
                            onOpenStudio(topCard)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    }
                }

                let topBatchCount = min(3, max(1, audit.topPriorityEmails.count))
                Button {
                    onDeepParseTop()
                } label: {
                    Label(
                        enrichedCount > 0
                            ? sf("sig_ai.drawer.deep_parse", Int64(topBatchCount))
                            : sf("sig_ai.drawer.deep_parse", Int64(topBatchCount)),
                        systemImage: "sparkles"
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isBatchParsing || audit.totalCards == 0)
            }
        }
    }

    private func kpiPill(_ title: String, fg: Color, bg: Color) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}
