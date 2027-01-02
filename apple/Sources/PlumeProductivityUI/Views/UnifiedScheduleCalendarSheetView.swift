import AppKit
import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

package struct UnifiedScheduleCalendarSidebarRow: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var showScheduleHub: Bool = false

    private var localeCode: String { store.effectiveLocaleCode }

    package init(store: AppStore) { self.store = store }

    package var body: some View {
        Button { showScheduleHub = true } label: {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "calendar.day.timeline.left").font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(palette.inkSecondary).frame(width: 20)
                Text(UnifiedScheduleCalendarL10n.string("sched_hub.sidebar.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary.opacity(0.9)).lineLimit(1)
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

    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var viewMode: UnifiedScheduleViewMode = .week
    @State private var anchorDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var selectedDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var selectedKinds: Set<UnifiedScheduleKind> = Set(UnifiedScheduleKind.allCases)
    @State private var attentionOnly: Bool = false
    @State private var searchQuery: String = ""

    @State private var loadedMeetings: [MeetingAgendaItem] = []
    @State private var loadedOutbox: [OutboxItem] = []
    @State private var loadedRecurring: [RecurringSchedule] = []
    @State var loadedMessages: [MessageSummary] = []
    @State var allEvents: [UnifiedScheduleEvent] = []

    @State private var isLoading: Bool = false
    @State private var exportedCopied: Bool = false
    @State private var exportResetTask: Task<Void, Never>? = nil

    @State var showAiStrategist: Bool = false
    @State var aiPlan: UnifiedScheduleAiPlan? = nil
    @State var isRunningAiPlan: Bool = false
    @State var aiPlanError: String? = nil
    @State var aiTargetLanguage: TranslationTargetLanguage = .en
    @State var aiTargetLanguageInitialized: Bool = false
    @State var didCopyAiPlanMarkdown: Bool = false
    @State var aiPlanTask: Task<Void, Never>? = nil
    @State var aiCopyResetTask: Task<Void, Never>? = nil
    @State var rescheduleTargetEvent: UnifiedScheduleEvent? = nil

    var localeCode: String { store.effectiveLocaleCode }
    var calendar: Calendar { Calendar.current }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }

    var filteredEvents: [UnifiedScheduleEvent] {
        UnifiedScheduleCalendarEngine.filter(events: allEvents, kinds: selectedKinds, query: searchQuery, attentionOnly: attentionOnly, localeCode: localeCode)
    }
    private var stats: UnifiedScheduleStats { UnifiedScheduleCalendarEngine.summarizeStats(events: allEvents, now: Date(), calendar: calendar) }
    private var weekDays: [UnifiedScheduleDaySummary] { UnifiedScheduleCalendarEngine.buildWeekDays(anchorDate: anchorDate, events: filteredEvents, calendar: calendar) }
    private var monthCells: [UnifiedScheduleMonthCell] { UnifiedScheduleCalendarEngine.buildMonthGrid(monthAnchor: anchorDate, events: filteredEvents, now: Date(), calendar: calendar) }
    private var selectedDaySummary: UnifiedScheduleDaySummary { UnifiedScheduleCalendarEngine.summarizeDay(selectedDate, events: filteredEvents, calendar: calendar) }
    private var agendaSections: [(section: UnifiedScheduleAgendaSection, events: [UnifiedScheduleEvent])] { UnifiedScheduleCalendarEngine.groupForAgenda(events: filteredEvents, now: Date(), calendar: calendar) }
    var periodTitle: String { UnifiedScheduleToolbarPresentation.periodTitle(viewMode: viewMode, anchorDate: anchorDate, weekDays: weekDays, locale: store.effectiveLocale) }

    var body: some View {
        VStack(spacing: 0) {
            UnifiedScheduleHeaderBar(
                isDemoActive: isDemoActive, isLoading: isLoading, exportedCopied: exportedCopied,
                localeCode: localeCode, isAiDrawerOpen: showAiStrategist, isAiLoading: isRunningAiPlan,
                onToggleAiStrategist: toggleAiStrategistDrawer, onExportMarkdown: copyMarkdownReport,
                onRefresh: { Task { await reloadAll() } }, onClose: { dismiss() }
            )
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            UnifiedScheduleControlsSection(
                viewMode: $viewMode, selectedKinds: $selectedKinds, attentionOnly: $attentionOnly,
                searchQuery: $searchQuery, stats: stats, periodTitle: periodTitle, localeCode: localeCode,
                onStepPeriod: stepPeriod, onJumpToday: jumpToday, onResetFilters: resetFilters
            )
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            if showAiStrategist {
                aiStrategistDrawerSlot
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
            }
            contentBody.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 880, height: 620)
        .background(palette.canvasDetail)
        .task { await reloadAll() }
        .onChange(of: anchorDate) { _, _ in rebuildEvents() }
        .onChange(of: localeCode) { _, _ in rebuildEvents() }
        .onChange(of: isDemoActive) { _, _ in Task { await reloadAll() } }
        .onChange(of: aiTargetLanguage) { _, _ in
            if showAiStrategist { triggerAiScheduleStrategist(forceRefresh: false) }
        }
        .onDisappear {
            exportResetTask?.cancel(); exportResetTask = nil
            aiPlanTask?.cancel(); aiPlanTask = nil
            aiCopyResetTask?.cancel(); aiCopyResetTask = nil
        }
        .sheet(item: $rescheduleTargetEvent) { target in
            UnifiedScheduleAiRescheduleSheetView(store: store, event: target, allEvents: allEvents)
        }
    }

    // MARK: - Content Body

    @ViewBuilder
    private var contentBody: some View {
        if isLoading && allEvents.isEmpty {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.small)
                Text(l("sched_hub.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if allEvents.isEmpty {
            UnifiedScheduleEmptyStateView(
                icon: "calendar.day.timeline.left", title: l("sched_hub.empty.title"),
                subtitle: l("sched_hub.empty.subtitle"), resetTitle: nil, onReset: nil
            )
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
            selectedDayAgendaList(summary: selectedDaySummary, density: .regular)
        }
    }

    private func weekDayCard(_ day: UnifiedScheduleDaySummary) -> some View {
        let isSelected = calendar.isDate(day.dayStart, inSameDayAs: selectedDate)
        let isToday = calendar.isDateInToday(day.dayStart)
        let densityTint = day.densityTier.accentColor(in: palette)

        return Button { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedDate = day.dayStart } } label: {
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
                        if (day.countsByKind[kind] ?? 0) > 0 { Circle().fill(kind.accentColor(in: palette)).frame(width: 6, height: 6) }
                    }
                    Spacer(minLength: 0)
                }.frame(height: 8)
                GeometryReader { geo in
                    let ratio: CGFloat = min(1.0, CGFloat(day.totalCount) / 7.0)
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.surfaceSubtle)
                        if day.totalCount > 0 { Capsule().fill(densityTint).frame(width: max(8, geo.size.width * ratio)) }
                    }
                }.frame(height: 4)
            }
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(UnifiedScheduleRoundedPill(
                radius: PlumeMetrics.radiusMd, fill: isSelected ? palette.surfaceSelection : palette.surfaceCard,
                border: isSelected ? palette.accentPrimary : (isToday ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle)
            ))
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
        }.buttonStyle(PlumePressButtonStyle(pressedScale: 0.98)).focusEffectDisabled()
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
            }.padding(PlumeMetrics.space4).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            Rectangle().fill(palette.borderSubtle).frame(width: 1)
            selectedDayAgendaList(summary: selectedDaySummary, density: .compactSidePane).frame(width: 340)
        }
    }

    private func monthGridCell(_ cell: UnifiedScheduleMonthCell) -> some View {
        let isSelected = calendar.isDate(cell.dayStart, inSameDayAs: selectedDate)
        let summary = cell.summary
        let hasAlert = summary.overdueCount > 0 || summary.conflictCount > 0

        return Button { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedDate = cell.dayStart } } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text("\(cell.dayNumber)").font(.system(size: 12, weight: cell.isToday || isSelected ? .bold : .medium).monospacedDigit())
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
                        if (summary.countsByKind[kind] ?? 0) > 0 { Circle().fill(kind.accentColor(in: palette)).frame(width: 5, height: 5) }
                    }
                    Spacer(minLength: 0)
                }.frame(height: 6)
            }
            .padding(6).frame(maxWidth: .infinity, minHeight: 52, alignment: .topLeading)
            .background(UnifiedScheduleRoundedPill(
                radius: PlumeMetrics.radiusSm,
                fill: isSelected ? palette.surfaceSelection : (cell.isCurrentMonth ? palette.surfaceCard : palette.surfaceSubtle.opacity(0.45)),
                border: isSelected ? palette.accentPrimary : (cell.isToday ? palette.accentPrimary.opacity(0.4) : palette.borderSubtle.opacity(cell.isCurrentMonth ? 1 : 0.45))
            ))
            .opacity(cell.isCurrentMonth ? 1.0 : 0.65).contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
        }.buttonStyle(PlumePressButtonStyle(pressedScale: 0.97)).focusEffectDisabled()
    }

    private func selectedDayAgendaList(summary: UnifiedScheduleDaySummary, density: UnifiedScheduleCardDensity) -> some View {
        let dateText = summary.dayStart.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(store.effectiveLocale))
        let countText = lf("sched_hub.day.count", Int64(summary.totalCount))
        let densityText = summary.densityTier.localizedTitle(localeCode: localeCode)
        let tierColor = summary.densityTier.accentColor(in: palette)

        return VStack(alignment: .leading, spacing: 0) {
            UnifiedScheduleDayHeaderView(dateText: dateText, countText: countText, densityText: densityText, tierColor: tierColor)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            if summary.events.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "calendar").font(.system(size: 20)).foregroundStyle(palette.inkTertiary)
                    Text(l("sched_hub.day.empty")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
                }.padding(PlumeMetrics.space6).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: PlumeMetrics.space2) { ForEach(summary.events) { eventCard($0, density: density, showDate: false) } }
                        .padding(.horizontal, PlumeMetrics.space4).padding(.top, PlumeMetrics.space3).padding(.bottom, PlumeMetrics.space4)
                }.scrollIndicators(.automatic)
            }
        }
    }

    private var agendaViewBody: some View {
        Group {
            if agendaSections.isEmpty {
                UnifiedScheduleEmptyStateView(
                    icon: "line.3.horizontal.decrease.circle", title: l("sched_hub.empty.filtered.title"),
                    subtitle: l("sched_hub.empty.filtered.subtitle"), resetTitle: l("sched_hub.filter.reset"),
                    onReset: { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion, resetFilters) }
                )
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
                                ForEach(group.events) { eventCard($0, density: .regular, showDate: true) }
                            }
                        }
                    }.padding(.horizontal, PlumeMetrics.space4).padding(.top, PlumeMetrics.space3).padding(.bottom, PlumeMetrics.space4)
                }.scrollIndicators(.automatic)
            }
        }
    }

    private func eventCard(_ event: UnifiedScheduleEvent, density: UnifiedScheduleCardDensity, showDate: Bool) -> some View {
        UnifiedScheduleEventCardView(
            event: event, density: density,
            formattedTime: UnifiedScheduleCardPresentation.formattedTime(for: event, includeDate: showDate, locale: store.effectiveLocale),
            accountLabel: event.accountId.flatMap { $0.isEmpty ? nil : accountDisplayLabel(for: $0) },
            localeCode: localeCode,
            onOpenEmail: { msgId, isSample in Task { await openSourceEmail(messageId: msgId, isSample: isSample) } },
            onViewScheduled: { item in
                if item.isSample { store.showActionToast(lf("sched_hub.toast.scheduled_hint", item.title)) }
                else { store.selectSidebar(.smart(.scheduled)); dismiss() }
            },
            onViewRecurring: { item in store.showActionToast(lf("sched_hub.toast.recurring_hint", item.title)) },
            onUnverifiedJoinLink: { store.showActionToast(l("sched_hub.toast.unverified_link")) },
            onOpenAiReschedule: { ev in rescheduleTargetEvent = ev }
        )
    }

    // MARK: - Data Loading & Actions

    private func reloadAll() async {
        isLoading = true; defer { isLoading = false }
        let client = store.client
        async let outboxTask: [OutboxItem]? = try? await client.listOutbox(pendingOnly: false)
        async let recurringTask: [RecurringSchedule]? = try? await client.listRecurringSchedules()
        async let inboxTask: [MessageSummary]? = try? await client.listMessages(smartFolder: .unifiedInbox, unreadOnly: false, categoryFilter: nil, limit: 150)
        async let snoozedTask: [MessageSummary]? = try? await client.listMessages(smartFolder: .snoozed, unreadOnly: false, categoryFilter: nil, limit: 80)
        async let followUpTask: [MessageSummary]? = try? await client.listMessages(smartFolder: .followUp, unreadOnly: false, categoryFilter: nil, limit: 80)

        let outbox = await outboxTask ?? store.outboxItems
        let recurring = await recurringTask ?? []
        let fetched = [await inboxTask ?? store.messages, await snoozedTask ?? [], await followUpTask ?? [], store.messages].flatMap { $0 }
        var msgById: [String: MessageSummary] = [:]
        for msg in fetched where !msg.id.isEmpty { msgById[msg.id] = msgById[msg.id] ?? msg }

        loadedOutbox = outbox; loadedRecurring = recurring; loadedMessages = Array(msgById.values)
        loadedMeetings = MeetingsAgendaEngine.buildAgenda(from: loadedMessages)
        rebuildEvents()
    }

    private func rebuildEvents() {
        let rangeStart = calendar.date(byAdding: .day, value: -14, to: anchorDate) ?? anchorDate
        let rangeEnd = calendar.date(byAdding: .day, value: 45, to: anchorDate) ?? anchorDate
        let liveEvents = UnifiedScheduleCalendarEngine.buildEvents(
            meetings: loadedMeetings, outboxItems: loadedOutbox, recurringSchedules: loadedRecurring,
            messages: loadedMessages, rangeStart: rangeStart, rangeEnd: rangeEnd, now: Date(), localeCode: localeCode, calendar: calendar
        )
        guard isDemoActive else { allEvents = liveEvents; return }
        let demo = UnifiedScheduleCalendarEngine.demoEvents(now: Date(), calendar: calendar, localeCode: localeCode)
        var merged: [String: UnifiedScheduleEvent] = [:]
        for ev in liveEvents { merged[ev.id] = ev }
        for ev in demo where merged[ev.id] == nil { merged[ev.id] = ev }
        allEvents = merged.values.sorted { $0.timestampTs != $1.timestampTs ? $0.timestampTs < $1.timestampTs : $0.id < $1.id }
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
            var exists = store.messages.contains(where: { $0.id == messageId })
            if !exists { exists = (try? await store.client.readMessage(id: messageId, allowRemote: false)) != nil }
            if !exists { store.showActionToast(l("sched_hub.toast.sample_unavailable")); return }
        }
        store.openMessageInInbox(id: messageId); dismiss()
    }

    private func stepPeriod(by delta: Int) {
        let component: Calendar.Component = viewMode == .month ? .month : .weekOfYear
        guard let nextAnchor = calendar.date(byAdding: component, value: delta, to: anchorDate) else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { anchorDate = calendar.startOfDay(for: nextAnchor); selectedDate = anchorDate }
    }

    private func jumpToday() {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            let today = calendar.startOfDay(for: Date()); anchorDate = today; selectedDate = today
        }
    }

    private func resetFilters() { selectedKinds = Set(UnifiedScheduleKind.allCases); attentionOnly = false; searchQuery = "" }
    private func accountDisplayLabel(for accountId: String) -> String { store.accounts.first(where: { $0.id == accountId })?.displayName ?? accountId }
    private func l(_ key: String) -> String { UnifiedScheduleCalendarL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: UnifiedScheduleCalendarL10n.string(key, localeCode: localeCode), locale: store.effectiveLocale, arguments: args)
    }
}
