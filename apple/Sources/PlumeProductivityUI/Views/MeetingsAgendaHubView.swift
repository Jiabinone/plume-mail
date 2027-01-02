import AppKit
import EventKit
import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI
import UniformTypeIdentifiers

package struct MeetingsAgendaSidebarRow: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var showMeetingsHub: Bool = false

    private var localeCode: String { store.effectiveLocaleCode }

    package init(store: AppStore) { self.store = store }

    package var body: some View {
        Button { showMeetingsHub = true } label: {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 20)
                Text(MeetingsAgendaL10n.string("meetings.sidebar.title", localeCode: localeCode))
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
        .help(MeetingsAgendaL10n.string("meetings.sidebar.help", localeCode: localeCode))
        .onHover { isHovered = $0 }
        .sheet(isPresented: $showMeetingsHub) { MeetingsAgendaHubView(store: store) }
    }
}

struct MeetingsAgendaHubView: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings

    @State var allItems: [MeetingAgendaItem] = []
    @State var cachedDetails: [String: MessageDetail] = [:]
    @State private var externalDayEvents: [CalendarDayEventSlot] = []
    @State private var selectedBucket: MeetingAgendaBucket = .all
    @State private var conflictsOnly: Bool = false
    @State private var searchQuery: String = ""
    @State private var showHidden: Bool = false
    @State var isLoading: Bool = false
    @State private var stateStore: MeetingsAgendaStateStore
    @State private var copiedTokenId: String? = nil
    @State private var copiedResetTask: Task<Void, Never>? = nil
    @State private var aiPrepTarget: MeetingsAiPrepTarget? = nil

    @State var aiScope: MeetingsAgendaAiFocusScope = .visibleSlate
    @State var aiTargetLanguage: TranslationTargetLanguage = .en
    @State var aiTargetLanguageInitialized: Bool = false
    @State var showAiDrawer: Bool = false
    @State var showAiBriefingStudio: Bool = false
    @State var aiBriefing: MeetingsAgendaAiBriefing? = nil
    @State var isRunningAiBriefing: Bool = false
    @State var aiBriefingError: String? = nil
    @State var aiDraftIntent: MeetingsAgendaAiDraftIntent = .preReadReminder
    @State var aiDraftTargetLanguage: TranslationTargetLanguage = .en
    @State var aiDraft: MeetingsAgendaAiDraft? = nil
    @State var aiDraftSubject: String = ""
    @State var aiDraftBody: String = ""
    @State var aiCustomGuidance: String = ""
    @State var isGeneratingAiDraft: Bool = false
    @State var isTranslatingSecondary: Bool = false
    @State var aiPrepChecklistChecked: Set<String> = []
    @State var didCopyAiHandover: Bool = false
    @State var aiBriefingTask: Task<Void, Never>? = nil
    @State var aiCopyHandoverResetTask: Task<Void, Never>? = nil

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    init(store: AppStore) {
        self.store = store
        let demo = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        _stateStore = State(initialValue: MeetingsAgendaStateStore(isDemo: demo))
    }

    var summary: MeetingsAgendaSummary { MeetingsAgendaEngine.summarize(items: allItems) }

    var visibleItems: [MeetingAgendaItem] {
        MeetingsAgendaEngine.filter(
            items: allItems, bucket: selectedBucket, query: searchQuery,
            showHidden: showHidden, conflictsOnly: conflictsOnly, localeCode: localeCode
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            kpiStrip.padding(.horizontal, PlumeMetrics.space4).padding(.top, PlumeMetrics.space3).padding(.bottom, PlumeMetrics.space2)
            MeetingsAgendaControlsBarView(
                selectedBucket: $selectedBucket, conflictsOnly: $conflictsOnly,
                searchQuery: $searchQuery, showHidden: $showHidden, summary: summary, localeCode: localeCode
            )
            .padding(.horizontal, PlumeMetrics.space4).padding(.bottom, PlumeMetrics.space3)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            contentBody.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 780, height: 590)
        .background(palette.canvasDetail)
        .task { await reloadAgenda() }
        .onChange(of: isDemoActive) { _, demo in
            stateStore = MeetingsAgendaStateStore(isDemo: demo)
            Task { await reloadAgenda() }
        }
        .onChange(of: localeCode) { _, _ in
            if isDemoActive {
                aiBriefing = nil
                aiDraft = nil
                Task { await reloadAgenda() }
            }
        }
        .onDisappear {
            copiedResetTask?.cancel(); copiedResetTask = nil
            aiBriefingTask?.cancel(); aiBriefingTask = nil
            aiCopyHandoverResetTask?.cancel(); aiCopyHandoverResetTask = nil
        }
        .sheet(isPresented: $showAiBriefingStudio) { aiBriefingStudioSheet }
        .sheet(item: $aiPrepTarget) { target in
            AiMeetingPrepSheetView(
                store: store,
                input: AiMeetingPrepInput(
                    item: target.item,
                    detail: target.detail,
                    localeCode: localeCode
                ),
                sourceDetail: target.detail
            )
        }
    }

    // MARK: - Header & KPI Strip

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("meetings.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if isDemoActive {
                        Text(l("meetings.sheet.demo_badge"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(palette.accentOtp)
                            .padding(.horizontal, 7.5).padding(.vertical, 2.5)
                            .background(Capsule().fill(palette.accentOtpSoft))
                    }
                }
                Text(l("meetings.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiHeaderTriggerButton

            PlumeIconButton(
                systemImage: "arrow.clockwise", isDisabled: isLoading, size: 28, iconSize: 12,
                helpText: l("meetings.sheet.refresh"), accessibilityLabelText: l("meetings.sheet.refresh")
            ) { Task { await reloadAgenda() } }

            Button { dismiss() } label: {
                Text(l("meetings.sheet.close"))
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
            }
            .buttonStyle(PlumePressButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
            .accessibilityLabel(l("meetings.a11y.close"))
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    private var kpiStrip: some View {
        let conflictAccent = summary.conflictCount > 0 ? palette.accentDanger : palette.accentSuccess
        let conflictSub = summary.conflictCount > 0 ? l("meetings.kpi.conflicts_sub") : l("meetings.kpi.conflicts_clear_sub")
        return HStack(spacing: PlumeMetrics.space2 + 2) {
            kpiCard(l("meetings.kpi.needs_rsvp"), "\(summary.pendingRsvpCount)", lf("meetings.kpi.needs_rsvp_sub", Int64(summary.totalActive)), "envelope.badge", palette.accentPrimary, selectedBucket == .needsRsvp && !conflictsOnly) {
                selectedBucket = .needsRsvp; conflictsOnly = false
            }
            kpiCard(l("meetings.kpi.today"), "\(summary.todayCount)", l("meetings.kpi.today_sub"), "sun.max.fill", palette.accentOtp, selectedBucket == .today && !conflictsOnly) {
                selectedBucket = .today; conflictsOnly = false
            }
            kpiCard(l("meetings.kpi.conflicts"), "\(summary.conflictCount)", conflictSub, "exclamationmark.triangle.fill", conflictAccent, conflictsOnly) {
                conflictsOnly.toggle()
                if conflictsOnly { selectedBucket = .all }
            }
            kpiCard(l("meetings.kpi.upcoming"), "\(summary.upcomingCount)", lf("meetings.kpi.upcoming_sub", Int64(summary.hiddenCount)), "calendar.badge.clock", palette.accentAi, selectedBucket == .upcoming && !conflictsOnly) {
                selectedBucket = .upcoming; conflictsOnly = false
            }
        }
    }

    private func kpiCard(
        _ title: String,
        _ value: String,
        _ subtitle: String,
        _ icon: String,
        _ accent: Color,
        _ isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let fill = isActive ? accent.opacity(palette.isDark ? 0.14 : 0.08) : palette.surfaceCard
        let border = isActive ? accent.opacity(palette.isDark ? 0.55 : 0.35) : palette.borderSubtle
        return Button { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion, action) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: icon).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(accent)
                    Text(title).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
                    Spacer(minLength: 0)
                }
                Text(value).font(.system(size: 19, weight: .bold).monospacedDigit()).foregroundStyle(palette.inkPrimary)
                Text(subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1)
            }
            .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(roundedPill(radius: PlumeMetrics.radiusMd, fill: fill, border: border))
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985)).focusEffectDisabled()
    }

    // MARK: - Content Body & Empty States

    @ViewBuilder
    private var contentBody: some View {
        if isLoading && allItems.isEmpty {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.small)
                Text(l("meetings.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if allItems.isEmpty {
            emptyStateView("calendar.badge.clock", l("meetings.empty.title"), l("meetings.empty.subtitle"), showReset: false)
        } else if visibleItems.isEmpty {
            VStack(spacing: 0) {
                if showAiDrawer {
                    aiBriefingDrawerSlot
                        .padding(.horizontal, PlumeMetrics.space4)
                        .padding(.top, PlumeMetrics.space3)
                }
                emptyStateView("line.3.horizontal.decrease.circle", l("meetings.empty.filtered.title"), l("meetings.empty.filtered.subtitle"), showReset: true)
            }
        } else {
            ScrollView(.vertical) {
                LazyVStack(spacing: PlumeMetrics.space2 + 2) {
                    if showAiDrawer {
                        aiBriefingDrawerSlot
                            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                    }
                    ForEach(visibleItems) { item in
                        MeetingsAgendaCardView(
                            item: item,
                            accountLabel: accountDisplayLabel(for: item.accountId),
                            timeRangeText: formattedTimeRange(for: item),
                            localeCode: localeCode,
                            copiedTokenId: copiedTokenId,
                            onJoin: { openVerifiedJoinUrl($0) },
                            onCopyCredentials: { value, tokenId in copyValue(value, tokenId: tokenId) },
                            onRsvp: { applyRsvp($0, to: item) },
                            onExportIcs: { exportICS(for: item) },
                            onOpenEmail: { Task { await openSourceEmail(for: item) } },
                            onToggleDismissal: { toggleDismissal(for: item) },
                            onAiPrep: { Task { await openAiPrep(for: item) } }
                        )
                    }
                }
                .padding(.horizontal, PlumeMetrics.space4).padding(.top, PlumeMetrics.space3).padding(.bottom, PlumeMetrics.space4)
            }
            .scrollIndicators(.automatic)
        }
    }

    private func emptyStateView(_ icon: String, _ title: String, _ subtitle: String, showReset: Bool) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                Circle().fill(palette.surfaceSubtle).frame(width: 48, height: 48)
                Image(systemName: icon).font(.system(size: 20, weight: .medium)).foregroundStyle(palette.inkTertiary)
            }
            Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(subtitle).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: 420)
            if showReset {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        selectedBucket = .all; conflictsOnly = false; searchQuery = ""; showHidden = true
                    }
                } label: {
                    Text(l("meetings.empty.filtered.reset"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
        .padding(PlumeMetrics.space6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Data Loading & Actions

    private func reloadAgenda() async {
        isLoading = true
        defer { isLoading = false }

        let candidates: [MessageSummary] = (try? await store.client.listMessages(
            smartFolder: .unifiedInbox, unreadOnly: false, categoryFilter: nil, limit: 120
        )) ?? store.messages

        var detailMap: [String: MessageDetail] = [:]
        if let selected = store.selectedDetail { detailMap[selected.summary.id] = selected }
        let idsToHydrate = candidates.filter { shouldHydrateMessage($0) && detailMap[$0.id] == nil }.prefix(24).map(\.id)
        if !idsToHydrate.isEmpty {
            let client = store.client
            let fetched = await withTaskGroup(of: (String, MessageDetail?).self) { group in
                for msgId in idsToHydrate {
                    group.addTask { (msgId, try? await client.readMessage(id: msgId, allowRemote: false)) }
                }
                var out: [String: MessageDetail] = [:]
                for await (msgId, detail) in group { if let detail { out[msgId] = detail } }
                return out
            }
            for (k, v) in fetched { detailMap[k] = v }
        }
        cachedDetails = detailMap

        let ekEvents = loadAuthorizedEventKitSlots()
        externalDayEvents = ekEvents
        let rsvpOverrides = stateStore.loadRsvpOverrides()
        let dismissedIds = stateStore.loadDismissedIds()

        let extracted = MeetingsAgendaEngine.buildAgenda(
            from: candidates, details: detailMap, rsvpOverrides: rsvpOverrides, dismissedIds: dismissedIds, externalDayEvents: ekEvents
        )
        allItems = isDemoActive
            ? MeetingsAgendaEngine.mergeDemoShowcase(
                extracted: extracted, localeCode: localeCode, rsvpOverrides: rsvpOverrides, dismissedIds: dismissedIds, externalDayEvents: ekEvents
            )
            : extracted
        if showAiDrawer || showAiBriefingStudio {
            triggerAiAgendaBriefing(forceRefresh: false)
        }
    }

    private func shouldHydrateMessage(_ msg: MessageSummary) -> Bool {
        if msg.hasAttachments { return true }
        let combined = "\(msg.subject) \(msg.snippet)".lowercased()
        return ["zoom", "meet.google", "teams", "webex", "tencent", "腾讯会议", "feishu", "飞书", "dingtalk", "钉钉", "invite", "邀请", "会议", "calendar", "rsvp"]
            .contains { combined.contains($0) }
    }

    private func loadAuthorizedEventKitSlots() -> [CalendarDayEventSlot] {
        guard !isDemoActive, EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        let eventStore = EKEventStore()
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .day, value: 14, to: start) ?? start.addingTimeInterval(14 * 86_400)
        return eventStore.events(matching: eventStore.predicateForEvents(withStart: start, end: end, calendars: nil)).enumerated().map { idx, ev in
            let title = ev.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return CalendarDayEventSlot(
                id: ev.eventIdentifier ?? "ek-hub-\(idx)", title: title.isEmpty ? "Busy" : title,
                startDate: ev.startDate, endDate: ev.endDate, isAllDay: ev.isAllDay,
                calendarName: ev.calendar?.title ?? "", isBusy: ev.availability != .free
            )
        }
    }

    private func openVerifiedJoinUrl(_ url: URL) {
        guard let safeUrl = MeetingURLValidator.validate(url.absoluteString) else {
            store.showActionToast(l("meetings.toast.unverified_link")); return
        }
        NSWorkspace.shared.open(safeUrl)
    }

    private func copyValue(_ value: String, tokenId: String) {
        store.copyWithToast(value: value, label: lf("meetings.toast.copied", value))
        copiedResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { copiedTokenId = tokenId }
        copiedResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if copiedTokenId == tokenId { copiedTokenId = nil }
            }
        }
    }

    private func applyRsvp(_ newState: MeetingRsvpState, to item: MeetingAgendaItem) {
        stateStore.setRsvpState(newState, for: item.id)
        let updated = allItems.map { $0.id == item.id ? $0.withRsvpState(newState) : $0 }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            allItems = MeetingsAgendaEngine.detectConflicts(items: updated, externalDayEvents: externalDayEvents)
        }
        if let calStatus = newState.calendarRsvpStatus, let invite = item.calendarInvite, !item.isSample,
           let detail = cachedDetails[item.sourceMessageId] {
            store.prepareCalendarRsvpReply(detail: detail, invite: invite, status: calStatus)
            openWindow(id: "compose")
        }
        store.showActionToast(lf("meetings.toast.rsvp_updated", newState.localizedTitle(localeCode: localeCode)))
    }

    private func exportICS(for item: MeetingAgendaItem) {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = CalendarInviteHelper.safeFilename(summary: item.title)
        if let icsType = UTType(filenameExtension: "ics") { panel.allowedContentTypes = [icsType] }
        guard panel.runModal() == .OK, let destURL = panel.url else { return }
        do {
            try Data(MeetingICSGenerator.generateICS(for: item).utf8).write(to: destURL, options: .atomic)
            store.showActionToast(lf("meetings.toast.exported", destURL.lastPathComponent))
        } catch {
            store.showActionToast(l("meetings.toast.export_failed"))
        }
    }

    func openAiPrep(for item: MeetingAgendaItem) async {
        var detail = cachedDetails[item.sourceMessageId]
        if detail == nil && !item.isSample {
            detail = try? await store.client.readMessage(id: item.sourceMessageId, allowRemote: false)
            if let detail {
                cachedDetails[item.sourceMessageId] = detail
            }
        }
        aiPrepTarget = MeetingsAiPrepTarget(item: item, detail: detail)
    }

    func openSourceEmail(for item: MeetingAgendaItem) async {
        if item.isSample {
            var exists = store.messages.contains(where: { $0.id == item.sourceMessageId })
            if !exists { exists = (try? await store.client.readMessage(id: item.sourceMessageId, allowRemote: false)) != nil }
            if !exists { store.showActionToast(l("meetings.toast.sample_unavailable")); return }
        }
        await store.openMessageById(item.sourceMessageId)
        dismiss()
    }

    private func toggleDismissal(for item: MeetingAgendaItem) {
        let willDismiss = !item.isDismissed
        if willDismiss { stateStore.dismiss(item.id) } else { stateStore.restore(item.id) }
        store.showActionToast(l(willDismiss ? "meetings.toast.hidden" : "meetings.toast.restored"))
        let updated = allItems.map { $0.id == item.id ? $0.withDismissed(willDismiss) : $0 }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            allItems = MeetingsAgendaEngine.detectConflicts(items: updated, externalDayEvents: externalDayEvents)
        }
    }

    // MARK: - Formatting & Styling Helpers

    private func roundedPill(radius: CGFloat, fill: Color, border: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(radius)
        return shape.fill(fill).overlay(shape.strokeBorder(border, lineWidth: 1))
    }

    private func accountDisplayLabel(for accountId: String) -> String {
        store.accounts.first(where: { $0.id == accountId })?.displayName ?? accountId
    }

    private func formattedTimeRange(for item: MeetingAgendaItem) -> String {
        if let invite = item.calendarInvite, !invite.startRaw.isEmpty {
            return CalendarInviteHelper.formattedTimeRange(for: invite, locale: store.effectiveLocale)
        }
        guard let start = item.startDate else { return l("meetings.meta.time_tbd") }
        let datePart = start.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(store.effectiveLocale))
        if let end = item.endDate, end > start {
            return "\(datePart) – \(end.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(store.effectiveLocale)))"
        }
        return datePart
    }

    private func l(_ key: String) -> String { MeetingsAgendaL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: MeetingsAgendaL10n.string(key, localeCode: localeCode), locale: store.effectiveLocale, arguments: args)
    }
}

private struct MeetingsAiPrepTarget: Identifiable {
    var id: String { item.id }
    let item: MeetingAgendaItem
    let detail: MessageDetail?
}
