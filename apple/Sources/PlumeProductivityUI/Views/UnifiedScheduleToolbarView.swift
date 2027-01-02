import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

struct UnifiedScheduleHeaderBar: View {
    let isDemoActive: Bool
    let isLoading: Bool
    let exportedCopied: Bool
    let localeCode: String
    var isAiDrawerOpen: Bool = false
    var isAiLoading: Bool = false
    var onToggleAiStrategist: (() -> Void)? = nil
    let onExportMarkdown: () -> Void
    let onRefresh: () -> Void
    let onClose: () -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "calendar.day.timeline.left")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("sched_hub.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if isDemoActive {
                        UnifiedSchedulePillBadge(
                            text: l("sched_hub.sheet.demo_badge"),
                            fg: palette.accentOtp,
                            bg: palette.accentOtpSoft
                        )
                    }
                }
                Text(l("sched_hub.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
            .layoutPriority(1)

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: PlumeMetrics.space2) {
                if let onToggleAiStrategist {
                    Button(action: onToggleAiStrategist) {
                        HStack(spacing: 5) {
                            if isAiLoading {
                                ProgressView()
                                    .controlSize(.mini)
                                    .scaleEffect(0.72)
                                    .frame(width: 11, height: 11)
                            } else {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(isAiDrawerOpen ? palette.inkOnAccent : palette.accentAi)
                            }
                            Text(UnifiedScheduleAiL10n.string("sched_ai.trigger.title", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(isAiDrawerOpen ? palette.inkOnAccent : palette.inkPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            UnifiedScheduleRoundedPill(
                                radius: PlumeMetrics.radiusSm,
                                fill: isAiDrawerOpen ? palette.accentAi : palette.accentAiSoft,
                                border: isAiDrawerOpen ? palette.accentAi : palette.accentAi.opacity(0.32)
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .help(UnifiedScheduleAiL10n.string("sched_ai.trigger.help", localeCode: localeCode))
                }

                Button(action: onExportMarkdown) {
                    HStack(spacing: 5) {
                        Image(systemName: exportedCopied ? "checkmark" : "doc.text")
                            .font(.system(size: 11, weight: .semibold))
                        Text(exportedCopied ? l("sched_hub.sheet.exported_md") : l("sched_hub.sheet.export_md"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(exportedCopied ? palette.inkOnAccent : palette.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        UnifiedScheduleRoundedPill(
                            radius: PlumeMetrics.radiusSm,
                            fill: exportedCopied ? palette.accentSuccess : palette.surfaceCard,
                            border: exportedCopied ? palette.accentSuccess : palette.borderSubtle
                        )
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()

                PlumeIconButton(
                    systemImage: "arrow.clockwise",
                    isDisabled: isLoading,
                    size: 28,
                    iconSize: 12,
                    helpText: l("sched_hub.sheet.refresh"),
                    accessibilityLabelText: l("sched_hub.sheet.refresh"),
                    action: onRefresh
                )

                Button(action: onClose) {
                    Text(l("sched_hub.sheet.close"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(
                            UnifiedScheduleRoundedPill(
                                radius: PlumeMetrics.radiusSm,
                                fill: palette.surfaceCard,
                                border: palette.borderSubtle
                            )
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .keyboardShortcut(.escape, modifiers: [])
                .accessibilityLabel(l("sched_hub.a11y.close"))
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    private func l(_ key: String) -> String {
        UnifiedScheduleCalendarL10n.string(key, localeCode: localeCode)
    }
}

struct UnifiedScheduleControlsSection: View {
    @Binding var viewMode: UnifiedScheduleViewMode
    @Binding var selectedKinds: Set<UnifiedScheduleKind>
    @Binding var attentionOnly: Bool
    @Binding var searchQuery: String

    let stats: UnifiedScheduleStats
    let periodTitle: String
    let localeCode: String
    let onStepPeriod: (Int) -> Void
    let onJumpToday: () -> Void
    let onResetFilters: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var presentation: UnifiedScheduleToolbarPresentation {
        UnifiedScheduleToolbarPresentation(
            stats: stats,
            selectedKinds: selectedKinds,
            attentionOnly: attentionOnly,
            searchQuery: searchQuery,
            localeCode: localeCode
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            navigationAndSearchRow
            kindFilterStrip
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.top, PlumeMetrics.space3)
        .padding(.bottom, PlumeMetrics.space3)
    }

    private var navigationAndSearchRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PlumeMetrics.space2) {
                modeSegmentedPicker
                    .fixedSize(horizontal: true, vertical: false)
                if viewMode != .agenda {
                    periodNavigationCluster
                        .fixedSize(horizontal: true, vertical: false)
                }
                statsCluster
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: PlumeMetrics.space2)
                searchField
                    .frame(minWidth: 190, idealWidth: 220, maxWidth: 230)
            }

            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    modeSegmentedPicker
                        .fixedSize(horizontal: true, vertical: false)
                    if viewMode != .agenda {
                        periodNavigationCluster
                    }
                    Spacer(minLength: PlumeMetrics.space2)
                    searchField
                        .frame(minWidth: 180, idealWidth: 235, maxWidth: 250)
                }
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(presentation.stats) { statPillView(for: $0) }
                }
            }
        }
    }

    private var modeSegmentedPicker: some View {
        HStack(spacing: 2) {
            ForEach(UnifiedScheduleViewMode.allCases) { mode in
                let isSelected = viewMode == mode
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { viewMode = mode }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: mode.systemImage)
                            .font(.system(size: 10.5, weight: .medium))
                        Text(mode.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(Capsule().fill(isSelected ? palette.surfaceCardElevated : Color.clear))
                    .overlay(Capsule().strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 0.75))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
            }
        }
        .padding(2.5)
        .background(Capsule().fill(palette.surfaceSubtle))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
        .accessibilityLabel(l("sched_hub.a11y.mode_picker"))
    }

    private var periodNavigationCluster: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 2) {
                navButton("chevron.left", help: l("sched_hub.nav.prev")) { onStepPeriod(-1) }
                Button(action: onJumpToday) {
                    Text(l("sched_hub.nav.today"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                navButton("chevron.right", help: l("sched_hub.nav.next")) { onStepPeriod(1) }
            }
            .padding(2)
            .background(
                UnifiedScheduleRoundedPill(
                    radius: PlumeMetrics.radiusSm,
                    fill: palette.surfaceCard,
                    border: palette.borderSubtle
                )
            )

            Text(periodTitle)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private var statsCluster: some View {
        HStack(spacing: 6) {
            ForEach(presentation.stats) { statPillView(for: $0) }
        }
    }

    @ViewBuilder
    private func statPillView(for stat: UnifiedScheduleStatDescriptor) -> some View {
        let fg = statForegroundColor(for: stat)
        let bg = statBackgroundColor(for: stat)
        let border = statBorderColor(for: stat)

        let label = HStack(spacing: 4) {
            Image(systemName: stat.systemImage)
                .font(.system(size: 10, weight: .semibold))
            Text(stat.text)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 8.5)
        .padding(.vertical, 4)
        .background(Capsule().fill(bg))
        .overlay(Capsule().strokeBorder(border, lineWidth: stat.isFilterSelected ? 1.25 : 0.75))

        if stat.isInteractiveFilter {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    attentionOnly.toggle()
                }
            } label: {
                label
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()
            .help(l("sched_hub.a11y.filter_attention_hint"))
            .accessibilityHint(l("sched_hub.a11y.filter_attention_hint"))
        } else {
            label
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            TextField(l("sched_hub.search.placeholder"), text: $searchQuery)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
            if !searchQuery.isEmpty {
                Button { searchQuery = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .help(l("sched_hub.search.clear"))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5.5)
        .background(
            UnifiedScheduleRoundedPill(
                radius: PlumeMetrics.radiusSm,
                fill: palette.surfaceCard,
                border: palette.borderSubtle
            )
        )
    }

    private var kindFilterStrip: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            let allSelected = presentation.isDefaultKindSelection && !attentionOnly
            filterCapsule(
                title: l("sched_hub.kind.all"),
                count: stats.totalCount,
                dotColor: nil,
                isActive: allSelected,
                activeTint: palette.accentPrimary
            ) {
                selectedKinds = Set(UnifiedScheduleKind.allCases)
                attentionOnly = false
            }

            ForEach(UnifiedScheduleKind.allCases) { kind in
                let isOnlyThis = selectedKinds == [kind]
                let isIncluded = selectedKinds.contains(kind)
                let tint = kind.accentColor(in: palette)
                filterCapsule(
                    title: kind.localizedTitle(localeCode: localeCode),
                    count: stats.count(for: kind),
                    dotColor: tint,
                    isActive: isOnlyThis || (isIncluded && !presentation.isDefaultKindSelection),
                    activeTint: tint
                ) {
                    selectedKinds = isOnlyThis ? Set(UnifiedScheduleKind.allCases) : [kind]
                }
            }

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { attentionOnly.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10, weight: .semibold))
                    Text(l("sched_hub.filter.attention_only"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(attentionOnly ? .semibold : .medium)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .foregroundStyle(attentionOnly ? palette.accentDanger : palette.inkSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(Capsule().fill(attentionOnly ? palette.accentDangerSoft : palette.surfaceCard))
                .overlay(
                    Capsule().strokeBorder(
                        attentionOnly ? palette.accentDanger.opacity(0.45) : palette.borderSubtle,
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()

            if presentation.shouldShowResetButton {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion, onResetFilters)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10, weight: .semibold))
                        Text(l("sched_hub.filter.reset"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                    .overlay(Capsule().strokeBorder(palette.accentPrimary.opacity(0.32), lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
            }
        }
    }

    private func filterCapsule(
        title: String,
        count: Int,
        dotColor: Color?,
        isActive: Bool,
        activeTint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion, action)
        } label: {
            HStack(spacing: 5) {
                if let dotColor { Circle().fill(dotColor).frame(width: 7, height: 7) }
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isActive ? .semibold : .medium)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Text("\(count)")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(isActive ? activeTint : palette.inkTertiary)
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(isActive ? activeTint.opacity(0.14) : palette.surfaceSubtle))
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(Capsule().fill(isActive ? activeTint.opacity(palette.isDark ? 0.16 : 0.10) : palette.surfaceCard))
            .overlay(Capsule().strokeBorder(isActive ? activeTint.opacity(0.38) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
    }

    private func navButton(_ systemImage: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.inkSecondary)
                .frame(width: 24, height: 22)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
        .focusEffectDisabled()
        .help(help)
    }

    private func statForegroundColor(for stat: UnifiedScheduleStatDescriptor) -> Color {
        switch stat.kind {
        case .today:
            return palette.accentPrimary
        case .overdue:
            return (stat.isAlertActive || stat.isFilterSelected) ? palette.accentDanger : palette.inkSecondary
        case .conflicts:
            return (stat.isAlertActive || stat.isFilterSelected) ? palette.accentWarning : palette.inkSecondary
        }
    }

    private func statBackgroundColor(for stat: UnifiedScheduleStatDescriptor) -> Color {
        switch stat.kind {
        case .today:
            return palette.accentPrimarySoft
        case .overdue:
            return (stat.isAlertActive || stat.isFilterSelected) ? palette.accentDangerSoft : palette.surfaceSubtle
        case .conflicts:
            return (stat.isAlertActive || stat.isFilterSelected) ? palette.accentWarningSoft : palette.surfaceSubtle
        }
    }

    private func statBorderColor(for stat: UnifiedScheduleStatDescriptor) -> Color {
        guard stat.isFilterSelected else { return Color.clear }
        switch stat.kind {
        case .today:
            return palette.accentPrimary.opacity(0.42)
        case .overdue:
            return palette.accentDanger.opacity(0.55)
        case .conflicts:
            return palette.accentWarning.opacity(0.55)
        }
    }

    private func l(_ key: String) -> String {
        UnifiedScheduleCalendarL10n.string(key, localeCode: localeCode)
    }
}
