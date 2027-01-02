import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact collapsible AI Bilingual Query Strategist drawer embedded inside `SearchHistoryPopoverView`.
struct SearchHistoryAiDrawerView: View {
    let localeCode: String
    let focusQuery: String
    let currentHitCount: Int
    let report: SearchHistoryAiReport?
    let isLoading: Bool
    let isDemoActive: Bool
    let isAiEnabled: Bool
    let onApplyQuery: (String) -> Void
    let onRefresh: () -> Void
    let onOpenStudio: (SearchHistoryAiMode) -> Void
    let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        SearchHistoryAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let pattern = t(key)
        let resolved = SearchHistoryAiL10n.resolvedLocaleCode(from: localeCode)
        return String(format: pattern, locale: Locale(identifier: resolved), arguments: args)
    }

    private var trimmedFocusQuery: String {
        focusQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var showZeroOrNarrowBanner: Bool {
        !trimmedFocusQuery.isEmpty && currentHitCount <= 2
    }

    private var previewSuggestions: [SearchHistoryAiRewriteSuggestion] {
        guard let report else { return [] }
        if showZeroOrNarrowBanner,
           let recovery = report.zeroHitDiagnosis?.recoveryQueries,
           !recovery.isEmpty {
            return Array(recovery.prefix(2))
        }
        return Array(report.rewrites.prefix(2))
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: 8) {
            headerRow

            if showZeroOrNarrowBanner {
                zeroHitRescueBanner
            }

            if !isAiEnabled && !isDemoActive {
                infoHintRow(t("search_ai.drawer.ai_off_hint"))
            }

            if isLoading && report == nil {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                    Text(t("search_ai.drawer.loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, 4)
            } else if previewSuggestions.isEmpty {
                Text(t("search_ai.drawer.empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    Text(t("search_ai.drawer.suggestions_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)

                    ForEach(previewSuggestions) { suggestion in
                        suggestionRow(suggestion)
                    }
                }
            }

            studioButton
        }
        .padding(9)
        .background(
            shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.34 : 0.50))
        )
        .overlay(
            shape.strokeBorder(
                palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                lineWidth: 1
            )
        )
    }

    private var headerRow: some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(t("search_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let report {
                let badgeText: String = if report.usedLiveAi {
                    t("search_ai.badge.live")
                } else if report.isDemo || isDemoActive {
                    t("search_ai.badge.demo")
                } else {
                    t("search_ai.badge.local")
                }
                pill(badgeText, fg: palette.accentAi, bg: palette.surfaceCardElevated)

                if report.fromCache {
                    pill(t("search_ai.badge.cached"), fg: palette.inkSecondary, bg: palette.surfaceCardElevated)
                }
            }

            Spacer(minLength: 4)

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 20,
                iconSize: 9.5,
                helpText: t("search_ai.drawer.refresh"),
                accessibilityLabelText: t("search_ai.drawer.refresh"),
                action: onRefresh
            )

            PlumeIconButton(
                systemImage: "chevron.up",
                size: 20,
                iconSize: 9.5,
                helpText: t("search_ai.drawer.collapse"),
                accessibilityLabelText: t("search_ai.drawer.collapse"),
                action: onCollapse
            )
        }
    }

    private var zeroHitRescueBanner: some View {
        let bannerText = currentHitCount == 0
            ? tf("search_ai.drawer.zero_hit_banner", trimmedFocusQuery)
            : tf("search_ai.drawer.narrow_hit_banner", trimmedFocusQuery, Int64(currentHitCount))
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(spacing: 6) {
            Image(systemName: "stethoscope")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentWarning)

            Text(bannerText)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            Button {
                onOpenStudio(.zeroHitDoctor)
            } label: {
                Text(t("search_ai.drawer.rescue_pill"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accentWarning))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(shape.fill(palette.accentWarningSoft))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 0.75))
    }

    private func infoHintRow(_ message: String) -> some View {
        Text(message)
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func suggestionRow(_ item: SearchHistoryAiRewriteSuggestion) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            onApplyQuery(item.query)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(item.title)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    pill(item.languageBadge, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    pill(item.expectedRecallLabel, fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                }

                Text(item.query)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.accentAi)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985, pressedOpacity: 0.94))
        .focusEffectDisabled()
        .help(t("search_ai.drawer.apply_help"))
    }

    private var studioButton: some View {
        let defaultMode: SearchHistoryAiMode = showZeroOrNarrowBanner ? .zeroHitDoctor : .bilingualRewrite
        return Button {
            onOpenStudio(defaultMode)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 11, weight: .semibold))
                Text(t("search_ai.drawer.open_studio"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9.5, weight: .semibold))
            }
            .foregroundStyle(palette.inkOnAccent)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAi)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }
}
