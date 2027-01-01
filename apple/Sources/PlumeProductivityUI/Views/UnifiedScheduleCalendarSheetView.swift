import AppKit
import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

package struct UnifiedScheduleCalendarSidebarRow: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var showScheduleHub: Bool = false

    private var localeCode: String { store.effectiveLocaleCode }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        Button { showScheduleHub = true } label: {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "calendar.day.timeline.left")
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 20)
                Text(UnifiedScheduleCalendarL10n.string("sched_hub.sidebar.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary.opacity(0.9))
                    .lineLimit(1)
                Spacer(minLength: PlumeMetrics.space1)
            }
            .padding(.horizontal, PlumeMetrics.space2).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius).fill(isHovered ? palette.surfaceHover : .clear))
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius))
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985, pressedOpacity: 0.94))
        .focusEffectDisabled()
        .help(UnifiedScheduleCalendarL10n.string("sched_hub.sidebar.help", localeCode: localeCode))
        .onHover { isHovered = $0 }
        .sheet(isPresented: $showScheduleHub) { UnifiedScheduleCalendarSheetView(store: store) }
    }
}

struct UnifiedScheduleCalendarSheetView: View {
    @Bindable var store: AppStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var viewMode: UnifiedScheduleViewMode = .week
    @State private var anchorDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var selectedDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var selectedKinds: Set<UnifiedScheduleKind> = Set(UnifiedScheduleKind.allCases)
    @State private var attentionOnly: Bool = false
    @State private var searchQuery: String = ""

    @State private var loadedMeetings: [MeetingAgendaItem] = []
    @State private var loadedOutbox: [OutboxItem] = []
    @State private var loadedRecurring: [RecurringSchedule] = []
    @State private var loadedMessages: [MessageSummary] = []
    @State private var allEvents: [UnifiedScheduleEvent] = []

    @State private var isLoading: Bool = false
    @State private var exportedCopied: Bool = false
    @State private var exportResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var calendar: Calendar { Calendar.current }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var filteredEvents: [UnifiedScheduleEvent] {
        UnifiedScheduleCalendarEngine.filter(
            events: allEvents, kinds: selectedKinds, query: searchQuery, attentionOnly: attentionOnly, localeCode: localeCode
        )
    }

    private var stats: UnifiedScheduleStats {
        UnifiedScheduleCalendarEngine.summarizeStats(events: allEvents, now: Date(), calendar: calendar)
    }

    private var weekDays: [UnifiedScheduleDaySummary] {
        UnifiedScheduleCalendarEngine.buildWeekDays(anchorDate: anchorDate, events: filteredEvents, calendar: calendar)
    }

    private var monthCells: [UnifiedScheduleMonthCell] {
        UnifiedScheduleCalendarEngine.buildMonthGrid(monthAnchor: anchorDate, events: filteredEvents, now: Date(), calendar: calendar)
    }

    private var selectedDaySummary: UnifiedScheduleDaySummary {
        UnifiedScheduleCalendarEngine.summarizeDay(selectedDate, events: filteredEvents, calendar: calendar)
    }

    private var agendaSections: [(section: UnifiedScheduleAgendaSection, events: [UnifiedScheduleEvent])] {
        UnifiedScheduleCalendarEngine.groupForAgenda(events: filteredEvents, now: Date(), calendar: calendar)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            navigationAndSearchBar
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.top, PlumeMetrics.space3)
                .padding(.bottom, PlumeMetrics.space2)
            kindFilterStrip
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.bottom, PlumeMetrics.space3)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            contentBody.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 880, height: 620)
        .background(palette.canvasDetail)
        .task { await reloadAll() }
        .onChange(of: anchorDate) { _, _ in rebuildEvents() }
        .onChange(of: localeCode) { _, _ in rebuildEvents() }
        .onChange(of: isDemoActive) { _, _ in Task { await reloadAll() } }
        .onDisappear { exportResetTask?.cancel(); exportResetTask = nil }
    }

    // MARK: - Header & Toolbar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "calendar.day.timeline.left")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("sched_hub.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if isDemoActive {
                        pillBadge(l("sched_hub.sheet.demo_badge"), fg: palette.accentOtp, bg: palette.accentOtpSoft)
                    }
                }
                Text(l("sched_hub.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 6) {
                statPill(lf("sched_hub.stats.today", Int64(stats.todayCount)), icon: "sun.max.fill", fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                statPill(
                    lf("sched_hub.stats.overdue", Int64(stats.overdueCount)), icon: "exclamationmark.circle.fill",
                    fg: stats.overdueCount > 0 ? palette.accentDanger : palette.inkSecondary,
                    bg: stats.overdueCount > 0 ? palette.accentDangerSoft : palette.surfaceSubtle
                )
                statPill(
                    lf("sched_hub.stats.conflict", Int64(stats.conflictCount)), icon: "exclamationmark.triangle.fill",
                    fg: stats.conflictCount > 0 ? palette.accentWarning : palette.inkSecondary,
                    bg: stats.conflictCount > 0 ? palette.accentWarningSoft : palette.surfaceSubtle
                )
            }

            Button { copyMarkdownReport() } label: {
                HStack(spacing: 5) {
                    Image(systemName: exportedCopied ? "checkmark" : "doc.text").font(.system(size: 11, weight: .semibold))
                    Text(exportedCopied ? l("sched_hub.sheet.exported_md") : l("sched_hub.sheet.export_md"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.medium).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                }
                .foregroundStyle(exportedCopied ? palette.inkOnAccent : palette.inkPrimary)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: exportedCopied ? palette.accentSuccess : palette.surfaceCard, border: exportedCopied ? palette.accentSuccess : palette.borderSubtle))
            }
            .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()

            PlumeIconButton(
                systemImage: "arrow.clockwise", isDisabled: isLoading, size: 28, iconSize: 12,
                helpText: l("sched_hub.sheet.refresh"), accessibilityLabelText: l("sched_hub.sheet.refresh")
            ) { Task { await reloadAll() } }

            Button { dismiss() } label: {
                Text(l("sched_hub.sheet.close"))
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
            }
            .buttonStyle(PlumePressButtonStyle()).keyboardShortcut(.escape, modifiers: []).accessibilityLabel(l("sched_hub.a11y.close"))
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasDetail)
    }

    private var navigationAndSearchBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            modeSegmentedPicker

            if viewMode != .agenda {
                HStack(spacing: 2) {
                    navButton("chevron.left", help: l("sched_hub.nav.prev")) { stepPeriod(by: -1) }
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            let today = calendar.startOfDay(for: Date())
                            anchorDate = today; selectedDate = today
                        }
                    } label: {
                        Text(l("sched_hub.nav.today"))
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                            .lineLimit(1).fixedSize(horizontal: true, vertical: false).padding(.horizontal, 9).padding(.vertical, 4)
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96)).focusEffectDisabled()
                    navButton("chevron.right", help: l("sched_hub.nav.next")) { stepPeriod(by: 1) }
                }
                .padding(2).background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))

                Text(periodTitle).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
                TextField(l("sched_hub.search.placeholder"), text: $searchQuery)
                    .textFieldStyle(.plain).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                if !searchQuery.isEmpty {
                    Button { searchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain).help(l("sched_hub.search.clear"))
                }
            }
            .padding(.horizontal, 9).padding(.vertical, 5.5).frame(maxWidth: 270)
            .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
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
                        Image(systemName: mode.systemImage).font(.system(size: 10.5, weight: .medium))
                        Text(mode.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, 10).padding(.vertical, 4.5)
                    .background(Capsule().fill(isSelected ? palette.surfaceCardElevated : Color.clear))
                    .overlay(Capsule().strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 0.75))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97)).focusEffectDisabled()
            }
        }
        .padding(2.5).background(Capsule().fill(palette.surfaceSubtle))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
        .accessibilityLabel(l("sched_hub.a11y.mode_picker"))
    }

    private var kindFilterStrip: some View {
        HStack(spacing: 6) {
            let allSelected = selectedKinds.count == UnifiedScheduleKind.allCases.count && !attentionOnly
            filterCapsule(title: l("sched_hub.kind.all"), count: stats.totalCount, dotColor: nil, isActive: allSelected, activeTint: palette.accentPrimary) {
                selectedKinds = Set(UnifiedScheduleKind.allCases); attentionOnly = false
            }

            ForEach(UnifiedScheduleKind.allCases) { kind in
                let isOnlyThis = selectedKinds == [kind]
                let isIncluded = selectedKinds.contains(kind)
                let tint = kindColor(kind)
                filterCapsule(
                    title: kind.localizedTitle(localeCode: localeCode), count: stats.count(for: kind), dotColor: tint,
                    isActive: isOnlyThis || (isIncluded && selectedKinds.count < UnifiedScheduleKind.allCases.count), activeTint: tint
                ) { selectedKinds = isOnlyThis ? Set(UnifiedScheduleKind.allCases) : [kind] }
            }

            Spacer(minLength: PlumeMetrics.space1)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { attentionOnly.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10, weight: .semibold))
                    Text(l("sched_hub.filter.attention_only"))
                        .plumeFont(PlumeTypography.caption).fontWeight(attentionOnly ? .semibold : .medium)
                        .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                }
                .foregroundStyle(attentionOnly ? palette.accentDanger : palette.inkSecondary)
                .padding(.horizontal, 9).padding(.vertical, 4.5)
                .background(Capsule().fill(attentionOnly ? palette.accentDangerSoft : palette.surfaceCard))
                .overlay(Capsule().strokeBorder(attentionOnly ? palette.accentDanger.opacity(0.42) : palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97)).focusEffectDisabled()
        }
    }

    private func filterCapsule(
        title: String, count: Int, dotColor: Color?, isActive: Bool, activeTint: Color, action: @escaping () -> Void
    ) -> some View {
        Button { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion, action) } label: {
            HStack(spacing: 5) {
                if let dotColor { Circle().fill(dotColor).frame(width: 7, height: 7) }
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(isActive ? .semibold : .medium)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                Text("\(count)").font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(isActive ? activeTint : palette.inkTertiary)
                    .padding(.horizontal, 4.5).padding(.vertical, 1)
                    .background(Capsule().fill(isActive ? activeTint.opacity(0.14) : palette.surfaceSubtle))
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
            .padding(.horizontal, 9).padding(.vertical, 4.5)
            .background(Capsule().fill(isActive ? activeTint.opacity(palette.isDark ? 0.16 : 0.10) : palette.surfaceCard))
            .overlay(Capsule().strokeBorder(isActive ? activeTint.opacity(0.38) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97)).focusEffectDisabled()
    }

    // MARK: - Content Body

    @ViewBuilder
    private var contentBody: some View {
        if isLoading && allEvents.isEmpty {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.small)
                Text(l("sched_hub.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if allEvents.isEmpty {
            emptyStateView("calendar.day.timeline.left", l("sched_hub.empty.title"), l("sched_hub.empty.subtitle"), showReset: false)
        } else {
            switch viewMode {
            case .week: weekViewBody
            case .month: monthViewBody
            case .agenda: agendaViewBody
            }
        }
    }

    private var weekViewBody: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) { ForEach(weekDays) { weekDayCard($0) } }
                .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            selectedDayAgendaList(summary: selectedDaySummary)
        }
    }

    private func weekDayCard(_ day: UnifiedScheduleDaySummary) -> some View {
        let isSelected = calendar.isDate(day.dayStart, inSameDayAs: selectedDate)
        let isToday = calendar.isDateInToday(day.dayStart)
        let densityColor = densityColor(for: day.densityTier)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedDate = day.dayStart }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(day.dayStart.formatted(Date.FormatStyle().weekday(.abbreviated).locale(store.effectiveLocale)))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(isToday ? palette.accentPrimary : palette.inkSecondary).lineLimit(1)
                    Spacer(minLength: 0)
                    if day.overdueCount > 0 || day.conflictCount > 0 {
                        Circle().fill(day.overdueCount > 0 ? palette.accentDanger : palette.accentWarning).frame(width: 6, height: 6)
                    }
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(day.dayStart.formatted(Date.FormatStyle().day(.defaultDigits).locale(store.effectiveLocale)))
                        .font(.system(size: 18, weight: .bold).monospacedDigit()).foregroundStyle(isToday ? palette.accentPrimary : palette.inkPrimary)
                    Spacer(minLength: 0)
                    Text("\(day.totalCount)").font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(day.totalCount > 0 ? palette.inkPrimary : palette.inkTertiary)
                        .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(palette.surfaceSubtle))
                }
                HStack(spacing: 4) {
                    ForEach(UnifiedScheduleKind.allCases) { kind in
                        if (day.countsByKind[kind] ?? 0) > 0 { Circle().fill(kindColor(kind)).frame(width: 6, height: 6) }
                    }
                    Spacer(minLength: 0)
                }.frame(height: 8)
                GeometryReader { geo in
                    let ratio: CGFloat = min(1.0, CGFloat(day.totalCount) / 7.0)
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.surfaceSubtle)
                        if day.totalCount > 0 { Capsule().fill(densityColor).frame(width: max(8, geo.size.width * ratio)) }
                    }
                }.frame(height: 4)
            }
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(roundedPill(
                radius: PlumeMetrics.radiusMd,
                fill: isSelected ? palette.surfaceSelection : palette.surfaceCard,
                border: isSelected ? palette.accentPrimary : (isToday ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle)
            ))
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98)).focusEffectDisabled()
    }

    private var monthViewBody: some View {
        HStack(spacing: 0) {
            VStack(spacing: 8) {
                let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(Array(weekDays.enumerated()), id: \.offset) { _, day in
                        Text(day.dayStart.formatted(Date.FormatStyle().weekday(.abbreviated).locale(store.effectiveLocale)))
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                            .frame(maxWidth: .infinity).lineLimit(1)
                    }
                    ForEach(monthCells) { monthGridCell($0) }
                }
            }
            .padding(PlumeMetrics.space4).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            Rectangle().fill(palette.borderSubtle).frame(width: 1)
            selectedDayAgendaList(summary: selectedDaySummary).frame(width: 340)
        }
    }

    private func monthGridCell(_ cell: UnifiedScheduleMonthCell) -> some View {
        let isSelected = calendar.isDate(cell.dayStart, inSameDayAs: selectedDate)
        let summary = cell.summary
        let hasAlert = summary.overdueCount > 0 || summary.conflictCount > 0

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedDate = cell.dayStart }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text("\(cell.dayNumber)")
                        .font(.system(size: 12, weight: cell.isToday || isSelected ? .bold : .medium).monospacedDigit())
                        .foregroundStyle(cell.isToday ? palette.accentPrimary : (cell.isCurrentMonth ? palette.inkPrimary : palette.inkTertiary))
                    Spacer(minLength: 0)
                    if summary.totalCount > 0 {
                        Text("\(summary.totalCount)").font(.system(size: 9.5, weight: .bold).monospacedDigit())
                            .foregroundStyle(hasAlert ? palette.accentDanger : palette.inkPrimary)
                            .padding(.horizontal, 4).padding(.vertical, 0.5)
                            .background(Capsule().fill(hasAlert ? palette.accentDangerSoft : palette.surfaceSubtle))
                    }
                }
                HStack(spacing: 3) {
                    ForEach(UnifiedScheduleKind.allCases) { kind in
                        if (summary.countsByKind[kind] ?? 0) > 0 { Circle().fill(kindColor(kind)).frame(width: 5, height: 5) }
                    }
                    Spacer(minLength: 0)
                }.frame(height: 6)
            }
            .padding(6).frame(maxWidth: .infinity, minHeight: 52, alignment: .topLeading)
            .background(roundedPill(
                radius: PlumeMetrics.radiusSm,
                fill: isSelected ? palette.surfaceSelection : (cell.isCurrentMonth ? palette.surfaceCard : palette.surfaceSubtle.opacity(0.45)),
                border: isSelected ? palette.accentPrimary : (cell.isToday ? palette.accentPrimary.opacity(0.4) : palette.borderSubtle.opacity(cell.isCurrentMonth ? 1 : 0.45))
            ))
            .opacity(cell.isCurrentMonth ? 1.0 : 0.65).contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97)).focusEffectDisabled()
    }

    private func selectedDayAgendaList(summary: UnifiedScheduleDaySummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(summary.dayStart.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(store.effectiveLocale)))
                    .plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                pillBadge(lf("sched_hub.day.count", Int64(summary.totalCount)), fg: densityColor(for: summary.densityTier), bg: densityColor(for: summary.densityTier).opacity(0.14))
                pillBadge(summary.densityTier.localizedTitle(localeCode: localeCode), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            if summary.events.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "calendar").font(.system(size: 20)).foregroundStyle(palette.inkTertiary)
                    Text(l("sched_hub.day.empty")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
                }
                .padding(PlumeMetrics.space6).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: PlumeMetrics.space2) {
                        ForEach(summary.events) { eventCard($0, showDate: false) }
                    }
                    .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
                }.scrollIndicators(.automatic)
            }
        }
    }

    private var agendaViewBody: some View {
        Group {
            if agendaSections.isEmpty {
                emptyStateView("line.3.horizontal.decrease.circle", l("sched_hub.empty.filtered.title"), l("sched_hub.empty.filtered.subtitle"), showReset: true)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                        ForEach(agendaSections, id: \.section) { group in
                            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                                HStack(spacing: PlumeMetrics.space2) {
                                    Text(group.section.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.sectionHeader)
                                        .foregroundStyle(group.section == .overdue ? palette.accentDanger : palette.inkSecondary)
                                    Text("\(group.events.count)").font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                        .foregroundStyle(palette.inkTertiary).padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(palette.surfaceSubtle))
                                }
                                ForEach(group.events) { eventCard($0, showDate: true) }
                            }
                        }
                    }
                    .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
                }.scrollIndicators(.automatic)
            }
        }
    }

    // MARK: - Event Card

    private func eventCard(_ event: UnifiedScheduleEvent, showDate: Bool) -> some View {
        let tint = event.isOverdue || event.isConflict ? palette.accentDanger : kindColor(event.kind)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 10, leading: 13, bottom: 10, trailing: 13),
            elevation: .card, accentBarColor: tint, tint: tint
        ) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    pillBadge(event.kind.localizedTitle(localeCode: localeCode), icon: event.kind.systemImage, fg: kindColor(event.kind), bg: kindSoftColor(event.kind))
                    if event.isOverdue { pillBadge(l("sched_hub.badge.overdue"), icon: "exclamationmark.circle.fill", fg: palette.accentDanger, bg: palette.accentDangerSoft) }
                    if event.isConflict { pillBadge(l("sched_hub.badge.conflict"), icon: "exclamationmark.triangle.fill", fg: palette.accentWarning, bg: palette.accentWarningSoft) }
                    if let badge = event.badgeText, !badge.isEmpty { pillBadge(badge, fg: palette.inkSecondary, bg: palette.surfaceSubtle) }
                    if event.isSample { pillBadge(l("sched_hub.badge.sample"), fg: palette.inkTertiary, bg: palette.surfaceSubtle) }
                    Spacer(minLength: PlumeMetrics.space1)
                    if let accountId = event.accountId, !accountId.isEmpty {
                        Text(accountDisplayLabel(for: accountId)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
                    Text(event.title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    Spacer(minLength: PlumeMetrics.space2)
                    HStack(spacing: 4) {
                        Image(systemName: "clock").font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
                        Text(formattedTime(for: event, includeDate: showDate)).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                            .foregroundStyle(event.isOverdue ? palette.accentDanger : palette.inkSecondary).lineLimit(1)
                    }
                }
                HStack(spacing: PlumeMetrics.space2) {
                    if !event.subtitle.isEmpty { Text(event.subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1) }
                    Spacer(minLength: PlumeMetrics.space2)
                    eventActions(for: event)
                }
            }
        }
    }

    @ViewBuilder
    private func eventActions(for event: UnifiedScheduleEvent) -> some View {
        if event.kind == .meeting, let safeUrl = UnifiedScheduleCalendarEngine.validateJoinURL(event.joinUrl) {
            Button { NSWorkspace.shared.open(safeUrl) } label: {
                HStack(spacing: 4) {
                    Image(systemName: "video.fill").font(.system(size: 10, weight: .semibold))
                    Text(l("sched_hub.action.join_meeting")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                }
                .foregroundStyle(palette.inkOnAccent).padding(.horizontal, 9).padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimary))
            }.buttonStyle(PlumePressButtonStyle(pressedScale: 0.96)).focusEffectDisabled()
        } else if event.kind == .meeting, let raw = event.joinUrl, !raw.isEmpty {
            Button { store.showActionToast(l("sched_hub.toast.unverified_link")) } label: {
                Text(l("sched_hub.action.join_meeting")).plumeFont(PlumeTypography.caption).lineLimit(1).fixedSize(horizontal: true, vertical: false)
            }.buttonStyle(.plain).foregroundStyle(palette.inkTertiary)
        }

        if let msgId = event.messageId, !msgId.isEmpty {
            actionPill(l("sched_hub.action.open_email"), icon: "arrow.up.right.square") {
                Task { await openSourceEmail(messageId: msgId, isSample: event.isSample) }
            }
        } else if event.kind == .scheduledSend {
            actionPill(l("sched_hub.action.view_scheduled"), icon: "paperplane") {
                if event.isSample { store.showActionToast(lf("sched_hub.toast.scheduled_hint", event.title)) }
                else { store.selectSidebar(.smart(.scheduled)); dismiss() }
            }
        } else if event.kind == .recurringSend {
            actionPill(l("sched_hub.action.view_recurring"), icon: "repeat") {
                store.showActionToast(lf("sched_hub.toast.recurring_hint", event.title))
            }
        }
    }

    private func emptyStateView(_ icon: String, _ title: String, _ subtitle: String, showReset: Bool) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                Circle().fill(palette.surfaceSubtle).frame(width: 48, height: 48)
                Image(systemName: icon).font(.system(size: 20, weight: .medium)).foregroundStyle(palette.inkTertiary)
            }
            Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(subtitle).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 420)
            if showReset {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        selectedKinds = Set(UnifiedScheduleKind.allCases); attentionOnly = false; searchQuery = ""
                    }
                } label: {
                    Text(l("sched_hub.filter.reset")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                }.buttonStyle(PlumePressButtonStyle())
            }
        }.padding(PlumeMetrics.space6).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Data Loading & Actions

    private func reloadAll() async {
        isLoading = true
        defer { isLoading = false }

        let client = store.client
        async let outboxTask: [OutboxItem]? = try? await client.listOutbox(pendingOnly: false)
        async let recurringTask: [RecurringSchedule]? = try? await client.listRecurringSchedules()
        async let inboxTask: [MessageSummary]? = try? await client.listMessages(smartFolder: .unifiedInbox, unreadOnly: false, categoryFilter: nil, limit: 150)
        async let snoozedTask: [MessageSummary]? = try? await client.listMessages(smartFolder: .snoozed, unreadOnly: false, categoryFilter: nil, limit: 80)
        async let followUpTask: [MessageSummary]? = try? await client.listMessages(smartFolder: .followUp, unreadOnly: false, categoryFilter: nil, limit: 80)

        let outbox = await outboxTask ?? store.outboxItems
        let recurring = await recurringTask ?? []
        let fetchedMessages = [await inboxTask ?? store.messages, await snoozedTask ?? [], await followUpTask ?? [], store.messages].flatMap { $0 }

        var msgById: [String: MessageSummary] = [:]
        for msg in fetchedMessages where !msg.id.isEmpty { msgById[msg.id] = msgById[msg.id] ?? msg }
        let dedupedMessages = Array(msgById.values)

        loadedOutbox = outbox
        loadedRecurring = recurring
        loadedMessages = dedupedMessages
        loadedMeetings = MeetingsAgendaEngine.buildAgenda(from: dedupedMessages)
        rebuildEvents()
    }

    private func rebuildEvents() {
        let rangeStart = calendar.date(byAdding: .day, value: -14, to: anchorDate) ?? anchorDate
        let rangeEnd = calendar.date(byAdding: .day, value: 45, to: anchorDate) ?? anchorDate
        let liveEvents = UnifiedScheduleCalendarEngine.buildEvents(
            meetings: loadedMeetings, outboxItems: loadedOutbox, recurringSchedules: loadedRecurring,
            messages: loadedMessages, rangeStart: rangeStart, rangeEnd: rangeEnd, now: Date(), localeCode: localeCode, calendar: calendar
        )

        if isDemoActive {
            let demo = UnifiedScheduleCalendarEngine.demoEvents(now: Date(), calendar: calendar, localeCode: localeCode)
            var mergedById: [String: UnifiedScheduleEvent] = [:]
            for ev in liveEvents { mergedById[ev.id] = ev }
            for ev in demo where mergedById[ev.id] == nil { mergedById[ev.id] = ev }
            allEvents = mergedById.values.sorted { lhs, rhs in
                if lhs.timestampTs != rhs.timestampTs { return lhs.timestampTs < rhs.timestampTs }
                return lhs.id < rhs.id
            }
        } else {
            allEvents = liveEvents
        }
    }

    private func copyMarkdownReport() {
        let md = UnifiedScheduleCalendarEngine.exportMarkdown(
            events: filteredEvents, title: l("sched_hub.sheet.title"), localeCode: localeCode, timeZone: calendar.timeZone
        )
        store.copyWithToast(value: md, label: l("sched_hub.toast.exported_md"))
        exportResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { exportedCopied = true }
        exportResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { exportedCopied = false }
        }
    }

    private func openSourceEmail(messageId: String, isSample: Bool) async {
        if isSample {
            var existsLocally = store.messages.contains(where: { $0.id == messageId })
            if !existsLocally {
                existsLocally = (try? await store.client.readMessage(id: messageId, allowRemote: false)) != nil
            }
            if !existsLocally {
                store.showActionToast(l("sched_hub.toast.sample_unavailable"))
                return
            }
        }
        store.openMessageInInbox(id: messageId)
        dismiss()
    }

    private func stepPeriod(by delta: Int) {
        let component: Calendar.Component = viewMode == .month ? .month : .weekOfYear
        guard let nextAnchor = calendar.date(byAdding: component, value: delta, to: anchorDate) else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            anchorDate = calendar.startOfDay(for: nextAnchor); selectedDate = anchorDate
        }
    }

    // MARK: - Helpers & Styling

    private var periodTitle: String {
        if viewMode == .month {
            return anchorDate.formatted(Date.FormatStyle().year().month(.wide).locale(store.effectiveLocale))
        }
        guard let first = weekDays.first?.dayStart, let last = weekDays.last?.dayStart else {
            return anchorDate.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(store.effectiveLocale))
        }
        let startFmt = first.formatted(Date.FormatStyle().month(.abbreviated).day().locale(store.effectiveLocale))
        let endFmt = last.formatted(Date.FormatStyle().month(.abbreviated).day().year().locale(store.effectiveLocale))
        return "\(startFmt) – \(endFmt)"
    }

    private func formattedTime(for event: UnifiedScheduleEvent, includeDate: Bool) -> String {
        let startStyle = includeDate
            ? Date.FormatStyle(date: .abbreviated, time: .shortened).locale(store.effectiveLocale)
            : Date.FormatStyle(date: .omitted, time: .shortened).locale(store.effectiveLocale)
        let startStr = event.date.formatted(startStyle)
        if let end = event.endDate, end > event.date {
            return "\(startStr) – \(end.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(store.effectiveLocale)))"
        }
        return startStr
    }

    private func navButton(_ systemImage: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkSecondary).frame(width: 24, height: 22)
        }.buttonStyle(PlumePressButtonStyle(pressedScale: 0.94)).focusEffectDisabled().help(help)
    }

    private func actionPill(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10, weight: .medium))
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.medium).lineLimit(1).fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(palette.inkPrimary).padding(.horizontal, 8).padding(.vertical, 4)
            .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceSubtle, border: palette.borderSubtle))
        }.buttonStyle(PlumePressButtonStyle(pressedScale: 0.96)).focusEffectDisabled()
    }

    private func statPill(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.caption).fontWeight(.semibold).lineLimit(1).fixedSize(horizontal: true, vertical: false)
        }.foregroundStyle(fg).padding(.horizontal, 8).padding(.vertical, 4).background(Capsule().fill(bg))
    }

    private func pillBadge(_ text: String, icon: String? = nil, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 9.5, weight: .semibold)) }
            Text(text).font(.system(size: 10.5, weight: .semibold)).lineLimit(1).fixedSize(horizontal: true, vertical: false)
        }.foregroundStyle(fg).padding(.horizontal, 7.5).padding(.vertical, 2.5).background(Capsule().fill(bg))
    }

    private func roundedPill(radius: CGFloat, fill: Color, border: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(radius)
        return shape.fill(fill).overlay(shape.strokeBorder(border, lineWidth: 1))
    }

    private func accountDisplayLabel(for accountId: String) -> String {
        store.accounts.first(where: { $0.id == accountId })?.displayName ?? accountId
    }

    private func kindColor(_ kind: UnifiedScheduleKind) -> Color {
        switch kind {
        case .meeting: return palette.accentPrimary
        case .scheduledSend: return palette.accentAi
        case .recurringSend: return palette.accentOtp
        case .snoozeWake: return palette.accentStar
        case .followUpDue: return palette.accentWarning
        }
    }

    private func kindSoftColor(_ kind: UnifiedScheduleKind) -> Color {
        switch kind {
        case .meeting: return palette.accentPrimarySoft
        case .scheduledSend: return palette.accentAiSoft
        case .recurringSend: return palette.accentOtpSoft
        case .snoozeWake: return palette.accentStarSoft
        case .followUpDue: return palette.accentWarningSoft
        }
    }

    private func densityColor(for tier: UnifiedScheduleDensityTier) -> Color {
        switch tier {
        case .free: return palette.inkTertiary
        case .light: return palette.accentPrimary
        case .busy: return palette.accentWarning
        case .heavy: return palette.accentDanger
        }
    }

    private func l(_ key: String) -> String { UnifiedScheduleCalendarL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: UnifiedScheduleCalendarL10n.string(key, localeCode: localeCode), locale: store.effectiveLocale, arguments: args)
    }
}
