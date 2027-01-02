import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Collapsible Plume Atelier drawer presenting the AI Schedule Strategist congestion tier,
/// executive game plan, protected focus blocks, and one-click conflict resolution cards.
struct UnifiedScheduleAiStrategistDrawerView: View {
    let plan: UnifiedScheduleAiPlan?
    let isLoading: Bool
    let errorMessage: String?
    let hasVisibleEvents: Bool
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let localeCode: String
    @Binding var targetLanguage: TranslationTargetLanguage
    let didCopyMarkdown: Bool
    let onRefresh: () -> Void
    let onCopyMarkdown: () -> Void
    let onCollapse: () -> Void
    let onOpenReschedule: (UnifiedScheduleAiConflictAdvice) -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette

    private func s(_ key: String) -> String {
        UnifiedScheduleAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: UnifiedScheduleAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            drawerHeader
            Divider().overlay(palette.borderSubtle)
            drawerBody
                .frame(maxWidth: .infinity)
                .frame(maxHeight: 256)
        }
        .background(palette.surfaceCard.opacity(0.72))
    }

    // MARK: - Header

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(s("sched_ai.drawer.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let plan {
                        tierBadge(plan.overloadTier)
                        if plan.isDemoFallback {
                            pill(s("sched_ai.drawer.badge_demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                        } else if plan.isHeuristicOnly {
                            pill(s("sched_ai.drawer.badge_heuristic"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        } else if plan.fromCache {
                            pill(s("sched_ai.drawer.badge_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        }
                    }
                }
                Text(s("sched_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            languageMenu

            Button(action: onRefresh) {
                Label(s("sched_ai.drawer.refresh"), systemImage: "arrow.clockwise")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isLoading || !hasVisibleEvents)
            .help(s("sched_ai.drawer.refresh.help"))

            Button(action: onCopyMarkdown) {
                Label(
                    s(didCopyMarkdown ? "sched_ai.drawer.copied_md" : "sched_ai.drawer.copy_md"),
                    systemImage: didCopyMarkdown ? "checkmark" : "doc.on.clipboard"
                )
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(plan == nil)

            Button(action: onCollapse) {
                Image(systemName: "chevron.up")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
            .focusEffectDisabled()
            .help(s("sched_ai.drawer.collapse"))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 9)
        .background(palette.surfaceCard)
    }

    private var languageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    targetLanguage = lang
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == targetLanguage {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                    .font(.system(size: 10.5, weight: .medium))
                Text(targetLanguage.nativeName)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(s("sched_ai.drawer.lang_label"))
    }

    // MARK: - Body

    @ViewBuilder
    private var drawerBody: some View {
        if !hasVisibleEvents {
            emptyState(
                icon: "calendar.badge.exclamationmark",
                title: s("sched_ai.drawer.empty_title"),
                subtitle: s("sched_ai.drawer.empty_subtitle")
            )
        } else if isLoading && plan == nil {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.small)
                Text(s("sched_ai.drawer.loading"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 132)
        } else if let errorMessage, plan == nil {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
                Button(s("sched_ai.drawer.error_retry"), action: onRefresh)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, minHeight: 132)
        } else if let plan {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    if !isAiEnabled && !isDemoActive {
                        disabledAiBanner
                    }

                    summaryBanner(plan)

                    if !plan.focusBlocks.isEmpty || !plan.topPriorities.isEmpty {
                        focusAndPrioritiesRow(plan)
                    }

                    if !plan.conflictAdvices.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(s("sched_ai.drawer.conflicts_title"))
                                .plumeFont(PlumeTypography.sectionHeader)
                                .foregroundStyle(palette.inkTertiary)

                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(), spacing: PlumeMetrics.space2),
                                    GridItem(.flexible(), spacing: PlumeMetrics.space2),
                                ],
                                spacing: PlumeMetrics.space2
                            ) {
                                ForEach(plan.conflictAdvices.prefix(4)) { advice in
                                    conflictAdviceCard(advice)
                                }
                            }
                        }
                    }

                    if !plan.deadlineAlerts.isEmpty {
                        deadlineAlertsStrip(plan.deadlineAlerts)
                    }
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, PlumeMetrics.space3)
            }
        } else {
            emptyState(
                icon: "sparkles",
                title: s("sched_ai.drawer.empty_title"),
                subtitle: s("sched_ai.drawer.empty_subtitle"),
                ctaTitle: s("sched_ai.drawer.run"),
                ctaAction: onRefresh
            )
        }
    }

    private var disabledAiBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("sched_ai.drawer.ai_disabled_banner"))
                .font(.system(size: 11))
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            Button(s("sched_ai.drawer.open_ai_settings"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .fixedSize()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.6)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 0.75))
    }

    private func summaryBanner(_ plan: UnifiedScheduleAiPlan) -> some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Image(systemName: "quote.opening")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(plan.headline)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(plan.summary)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 4)
            if isLoading {
                ProgressView().controlSize(.mini)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private func focusAndPrioritiesRow(_ plan: UnifiedScheduleAiPlan) -> some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            if !plan.focusBlocks.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text(s("sched_ai.drawer.focus_blocks_title"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                    ForEach(plan.focusBlocks.prefix(2)) { block in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "shield.lefthalf.filled")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(palette.accentSuccess)
                                .padding(.top, 2)
                            VStack(alignment: .leading, spacing: 1.5) {
                                HStack(spacing: 5) {
                                    Text(block.timeRange)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(palette.inkPrimary)
                                    pill(
                                        sf("sched_ai.drawer.protected_mins", Int64(block.protectedMinutes)),
                                        fg: palette.accentSuccess,
                                        bg: palette.accentSuccessSoft
                                    )
                                }
                                Text(block.purpose)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(2)
                            }
                        }
                    }
                }
                .padding(PlumeMetrics.space2 + 2)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }

            if !plan.topPriorities.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s("sched_ai.drawer.priorities_title"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                    ForEach(Array(plan.topPriorities.prefix(4).enumerated()), id: \.offset) { idx, item in
                        HStack(alignment: .top, spacing: 5) {
                            Text("\(idx + 1).")
                                .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                                .foregroundStyle(palette.accentPrimary)
                            Text(item)
                                .font(.system(size: 11))
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(PlumeMetrics.space2 + 2)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }
        }
    }

    private func conflictAdviceCard(_ advice: UnifiedScheduleAiConflictAdvice) -> some View {
        let tint = actionTint(advice.action)
        let softBg = actionSoftBg(advice.action)

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                HStack(spacing: 3) {
                    Image(systemName: advice.action.systemImage)
                        .font(.system(size: 9, weight: .semibold))
                    Text(advice.action.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(tint)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(softBg))

                Spacer(minLength: 4)

                if !advice.suggestedWindow.isEmpty {
                    Text(sf("sched_ai.drawer.suggested_window", advice.suggestedWindow))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
            }

            HStack(alignment: .center, spacing: 6) {
                Text(advice.eventTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    onOpenReschedule(advice)
                } label: {
                    Label(s("sched_ai.drawer.draft_reschedule"), systemImage: "sparkles")
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }

            if !advice.rationale.isEmpty {
                Text(advice.rationale)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func deadlineAlertsStrip(_ alerts: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(s("sched_ai.drawer.alerts_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
            ForEach(alerts, id: \.self) { alert in
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.accentWarning)
                        .padding(.top, 2)
                    Text(alert)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft.opacity(0.35)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentWarning.opacity(0.24), lineWidth: 0.75))
    }

    private func emptyState(
        icon: String,
        title: String,
        subtitle: String,
        ctaTitle: String? = nil,
        ctaAction: (() -> Void)? = nil
    ) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(palette.accentAi)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(subtitle)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: PlumeMetrics.space2)
            if let ctaTitle, let ctaAction {
                Button(ctaTitle, action: ctaAction)
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .fixedSize()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private func tierBadge(_ tier: UnifiedScheduleOverloadTier) -> some View {
        let colors: (fg: Color, bg: Color) = switch tier {
        case .balanced: (palette.accentSuccess, palette.accentSuccessSoft)
        case .tight: (palette.accentPrimary, palette.accentPrimarySoft)
        case .overloaded: (palette.accentWarning, palette.accentWarningSoft)
        case .critical: (palette.accentDanger, palette.accentDangerSoft)
        }
        return HStack(spacing: 4) {
            Image(systemName: tier.systemImage).font(.system(size: 9, weight: .semibold))
            Text(tier.localizedTitle(localeCode: localeCode)).font(.system(size: 9.5, weight: .semibold))
        }
        .foregroundStyle(colors.fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Capsule().fill(colors.bg))
        .fixedSize()
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    private func actionTint(_ action: UnifiedScheduleAiActionKind) -> Color {
        switch action {
        case .keep: return palette.accentSuccess
        case .reschedule: return palette.accentWarning
        case .switchAsync: return palette.accentAi
        case .batchFollowUp: return palette.accentPrimary
        case .delegate: return palette.inkSecondary
        }
    }

    private func actionSoftBg(_ action: UnifiedScheduleAiActionKind) -> Color {
        switch action {
        case .keep: return palette.accentSuccessSoft
        case .reschedule: return palette.accentWarningSoft
        case .switchAsync: return palette.accentAiSoft
        case .batchFollowUp: return palette.accentPrimarySoft
        case .delegate: return palette.surfaceSubtle
        }
    }
}
