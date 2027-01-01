import AppKit
import EventKit
import PlumeModels
import PlumeAppCore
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


    package init(
        store: AppStore
    ) {
        self.store = store
    }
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
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 6)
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
    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow

    @State private var allItems: [MeetingAgendaItem] = []
    @State private var cachedDetails: [String: MessageDetail] = [:]
    @State private var externalDayEvents: [CalendarDayEventSlot] = []
    @State private var selectedBucket: MeetingAgendaBucket = .all
    @State private var conflictsOnly: Bool = false
    @State private var searchQuery: String = ""
    @State private var showHidden: Bool = false
    @State private var isLoading: Bool = false
    @State private var stateStore: MeetingsAgendaStateStore
    @State private var copiedTokenId: String? = nil
    @State private var copiedResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    init(store: AppStore) {
        self.store = store
        let demo = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        _stateStore = State(initialValue: MeetingsAgendaStateStore(isDemo: demo))
    }

    private var summary: MeetingsAgendaSummary {
        MeetingsAgendaEngine.summarize(items: allItems)
    }

    private var visibleItems: [MeetingAgendaItem] {
        MeetingsAgendaEngine.filter(
            items: allItems,
            bucket: selectedBucket,
            query: searchQuery,
            showHidden: showHidden,
            conflictsOnly: conflictsOnly,
            localeCode: localeCode
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            kpiStrip
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.top, PlumeMetrics.space3)
                .padding(.bottom, PlumeMetrics.space2)
            controlsBar
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.bottom, PlumeMetrics.space3)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            contentBody.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 760, height: 580)
        .background(palette.canvasDetail)
        .task { await reloadAgenda() }
        .onChange(of: isDemoActive) { _, demo in
            stateStore = MeetingsAgendaStateStore(isDemo: demo)
            Task { await reloadAgenda() }
        }
        .onChange(of: localeCode) { _, _ in
            if isDemoActive { Task { await reloadAgenda() } }
        }
        .onDisappear {
            copiedResetTask?.cancel()
            copiedResetTask = nil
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
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("meetings.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if isDemoActive {
                        pillBadge(l("meetings.sheet.demo_badge"), fg: palette.accentOtp, bg: palette.accentOtpSoft)
                    }
                }
                Text(l("meetings.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 28,
                iconSize: 12,
                helpText: l("meetings.sheet.refresh"),
                accessibilityLabelText: l("meetings.sheet.refresh")
            ) { Task { await reloadAgenda() } }

            Button { dismiss() } label: {
                Text(l("meetings.sheet.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
            }
            .buttonStyle(PlumePressButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
            .accessibilityLabel(l("meetings.a11y.close"))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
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
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(roundedPill(radius: PlumeMetrics.radiusMd, fill: fill, border: border))
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
        .focusEffectDisabled()
    }

    // MARK: - Controls

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            bucketTabs
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
                TextField(l("meetings.search.placeholder"), text: $searchQuery)
                    .textFieldStyle(.plain).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                if !searchQuery.isEmpty {
                    Button { searchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .help(l("meetings.search.clear"))
                    .accessibilityLabel(l("meetings.search.clear"))
                }
            }
            .padding(.horizontal, 9).padding(.vertical, 5.5).frame(maxWidth: .infinity)
            .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
            showHiddenToggle
        }
    }

    private var bucketTabs: some View {
        HStack(spacing: 2) {
            ForEach(MeetingAgendaBucket.allCases) { bucket in
                let isSelected = selectedBucket == bucket && !conflictsOnly
                let count = summary.count(for: bucket)
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        conflictsOnly = false; selectedBucket = bucket
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(bucket.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium).lineLimit(1)
                        Text("\(count)")
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                            .padding(.horizontal, 4.5).padding(.vertical, 1)
                            .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
                    }
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, 8).padding(.vertical, 4.5)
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
        .accessibilityLabel(l("meetings.a11y.bucket_picker"))
    }

    private var showHiddenToggle: some View {
        let labelText = summary.hiddenCount > 0 ? lf("meetings.toggle.show_hidden", Int64(summary.hiddenCount)) : l("meetings.toggle.show_hidden_none")
        let fill = showHidden ? palette.accentPrimarySoft : palette.surfaceCard
        let border = showHidden ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showHidden.toggle() }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: showHidden ? "eye.fill" : "eye.slash").font(.system(size: 11, weight: .medium))
                Text(labelText).plumeFont(PlumeTypography.caption).fontWeight(showHidden ? .semibold : .medium).lineLimit(1)
            }
            .foregroundStyle(showHidden ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 9).padding(.vertical, 5.5)
            .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: fill, border: border))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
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
            emptyStateView("line.3.horizontal.decrease.circle", l("meetings.empty.filtered.title"), l("meetings.empty.filtered.subtitle"), showReset: true)
        } else {
            ScrollView(.vertical) {
                LazyVStack(spacing: PlumeMetrics.space2 + 2) {
                    ForEach(visibleItems) { meetingCard($0) }
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, PlumeMetrics.space3)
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

    // MARK: - Meeting Cards

    private func meetingCard(_ item: MeetingAgendaItem) -> some View {
        let accent = cardAccentColor(for: item)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
            elevation: .card,
            accentBarColor: accent,
            tint: item.isDismissed ? nil : accent
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                cardHeaderRow(item: item)
                cardMainDetails(item: item)
                cardActionBar(item: item)
            }
            .opacity(item.isDismissed ? 0.68 : 1.0)
        }
    }

    private func cardHeaderRow(item: MeetingAgendaItem) -> some View {
        let rsvpPill = rsvpBadgeColors(for: item.rsvpState)
        return HStack(spacing: 6) {
            pillBadge(item.platform.displayName(localeCode: localeCode), icon: item.platform.systemImage, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            pillBadge(item.rsvpState.localizedTitle(localeCode: localeCode), fg: rsvpPill.tint, bg: rsvpPill.fill)
            if item.hasConflict {
                let conflictText = item.conflictingTitles.count == 1
                    ? lf("meetings.badge.conflict", item.conflictingTitles[0])
                    : lf("meetings.badge.conflict_multi", Int64(item.conflictingTitles.count), item.conflictingTitles.joined(separator: ", "))
                pillBadge(conflictText, icon: "exclamationmark.triangle.fill", fg: palette.accentDanger, bg: palette.accentDangerSoft)
            }
            if item.hasIcsInvite {
                pillBadge(l("meetings.badge.ics"), fg: palette.inkSecondary, bg: palette.surfaceSubtle, monospaced: true)
            }
            if item.isDismissed || item.isSample {
                pillBadge(l(item.isDismissed ? "meetings.badge.hidden" : "meetings.badge.sample"), fg: item.isDismissed ? palette.inkSecondary : palette.inkTertiary, bg: palette.surfaceSubtle)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Text(accountDisplayLabel(for: item.accountId)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
        }
    }

    private func cardMainDetails(item: MeetingAgendaItem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space3) {
                Text(item.title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(item.rsvpState == .cancelled ? palette.inkSecondary : palette.inkPrimary)
                    .strikethrough(item.rsvpState == .cancelled, color: palette.inkTertiary)
                    .lineLimit(1)
                Spacer(minLength: PlumeMetrics.space2)
                HStack(spacing: 4) {
                    Image(systemName: "clock").font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
                    Text(formattedTimeRange(for: item)).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkSecondary).lineLimit(1)
                }
            }
            HStack(spacing: PlumeMetrics.space3) {
                if let organizer = item.organizer, !organizer.isEmpty {
                    metaChip(icon: "person.crop.circle", text: lf("meetings.meta.organizer", organizer), color: palette.inkSecondary)
                }
                if let location = item.location, !location.isEmpty {
                    metaChip(icon: "mappin.and.ellipse", text: location, color: palette.inkTertiary)
                }
                Spacer(minLength: 0)
                if let code = item.meetingCode, !code.isEmpty {
                    Text(lf("meetings.meta.meeting_id", code)).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                }
                if let pass = item.passcode, !pass.isEmpty {
                    Text(lf("meetings.meta.passcode", pass)).font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                }
            }
        }
    }

    private func cardActionBar(item: MeetingAgendaItem) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let joinUrl = item.verifiedJoinUrl {
                Button { openVerifiedJoinUrl(joinUrl) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "video.fill").font(.system(size: 10.5, weight: .semibold))
                        Text(l("meetings.action.join")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).lineLimit(1)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 10).padding(.vertical, 4.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimary))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96)).focusEffectDisabled().help(joinUrl.host ?? joinUrl.absoluteString)
            }
            if let credentials = item.copyableCredentials {
                let label = (item.passcode?.isEmpty == false) ? l("meetings.action.copy_id_passcode") : l("meetings.action.copy_credentials")
                copyButton(tokenId: "\(item.id):creds", value: credentials, label: label)
            }
            if item.rsvpState != .cancelled { rsvpMenu(for: item) }
            Spacer(minLength: PlumeMetrics.space1)
            secondaryPillButton(l("meetings.action.export_ics"), "square.and.arrow.up") { exportICS(for: item) }
            secondaryPillButton(l("meetings.action.open_email"), "arrow.up.right.square") { Task { await openSourceEmail(for: item) } }
            PlumeIconButton(
                systemImage: item.isDismissed ? "arrow.uturn.backward" : "eye.slash",
                size: 24,
                iconSize: 10.5,
                helpText: l(item.isDismissed ? "meetings.action.restore" : "meetings.action.hide"),
                accessibilityLabelText: l(item.isDismissed ? "meetings.action.restore" : "meetings.action.hide")
            ) { toggleDismissal(for: item) }
        }
        .padding(.top, 2)
    }

    private func rsvpMenu(for item: MeetingAgendaItem) -> some View {
        Menu {
            Button { applyRsvp(.accepted, to: item) } label: { Label(l("meetings.action.rsvp.accept"), systemImage: "checkmark.circle") }
            Button { applyRsvp(.tentative, to: item) } label: { Label(l("meetings.action.rsvp.tentative"), systemImage: "questionmark.circle") }
            Button(role: .destructive) { applyRsvp(.declined, to: item) } label: { Label(l("meetings.action.rsvp.decline"), systemImage: "xmark.circle") }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "envelope.badge").font(.system(size: 10.5, weight: .medium))
                Text(l("meetings.action.rsvp")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8.5).padding(.vertical, 4.5)
            .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceSubtle, border: palette.borderSubtle))
        }
        .menuStyle(.borderlessButton).fixedSize()
    }

    private func copyButton(tokenId: String, value: String, label: String) -> some View {
        let isCopied = copiedTokenId == tokenId
        let displayLabel = isCopied ? l("meetings.action.copied") : label
        return Button { copyValue(value, tokenId: tokenId) } label: {
            HStack(spacing: 4) {
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc").font(.system(size: 10, weight: .semibold))
                Text(displayLabel).plumeFont(PlumeTypography.caption).fontWeight(.semibold).lineLimit(1)
            }
            .foregroundStyle(isCopied ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 8).padding(.vertical, 4.5)
            .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: isCopied ? palette.accentSuccess : palette.surfaceSubtle, border: isCopied ? palette.accentSuccess : palette.borderSubtle))
            .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: isCopied)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96)).focusEffectDisabled().help("\(displayLabel): \(value)")
    }

    private func secondaryPillButton(_ title: String, _ systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemImage).font(.system(size: 10.5, weight: .medium))
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.medium).lineLimit(1)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8).padding(.vertical, 4.5)
            .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceSubtle, border: palette.borderSubtle))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96)).focusEffectDisabled()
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
                id: ev.eventIdentifier ?? "ek-hub-\(idx)",
                title: title.isEmpty ? "Busy" : title,
                startDate: ev.startDate,
                endDate: ev.endDate,
                isAllDay: ev.isAllDay,
                calendarName: ev.calendar?.title ?? "",
                isBusy: ev.availability != .free
            )
        }
    }

    private func openVerifiedJoinUrl(_ url: URL) {
        guard let safeUrl = MeetingURLValidator.validate(url.absoluteString) else {
            store.showActionToast(l("meetings.toast.unverified_link"))
            return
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
        if let calStatus = newState.calendarRsvpStatus,
           let invite = item.calendarInvite,
           !item.isSample,
           let detail = cachedDetails[item.sourceMessageId] {
            store.prepareCalendarRsvpReply(detail: detail, invite: invite, status: calStatus)
            openWindow(id: "compose")
        }
        store.showActionToast(lf("meetings.toast.rsvp_updated", newState.localizedTitle(localeCode: localeCode)))
    }

    private func exportICS(for item: MeetingAgendaItem) {
        let payload = MeetingICSGenerator.generateICS(for: item)
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = CalendarInviteHelper.safeFilename(summary: item.title)
        if let icsType = UTType(filenameExtension: "ics") { panel.allowedContentTypes = [icsType] }
        guard panel.runModal() == .OK, let destURL = panel.url else { return }
        do {
            try Data(payload.utf8).write(to: destURL, options: .atomic)
            store.showActionToast(lf("meetings.toast.exported", destURL.lastPathComponent))
        } catch {
            store.showActionToast(l("meetings.toast.export_failed"))
        }
    }

    private func openSourceEmail(for item: MeetingAgendaItem) async {
        if item.isSample {
            var exists = store.messages.contains(where: { $0.id == item.sourceMessageId })
            if !exists { exists = (try? await store.client.readMessage(id: item.sourceMessageId, allowRemote: false)) != nil }
            if !exists {
                store.showActionToast(l("meetings.toast.sample_unavailable"))
                return
            }
        }
        await store.openMessageById(item.sourceMessageId)
        dismiss()
    }

    private func toggleDismissal(for item: MeetingAgendaItem) {
        let willDismiss = !item.isDismissed
        if willDismiss {
            stateStore.dismiss(item.id)
            store.showActionToast(l("meetings.toast.hidden"))
        } else {
            stateStore.restore(item.id)
            store.showActionToast(l("meetings.toast.restored"))
        }
        let updated = allItems.map { $0.id == item.id ? $0.withDismissed(willDismiss) : $0 }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            allItems = MeetingsAgendaEngine.detectConflicts(items: updated, externalDayEvents: externalDayEvents)
        }
    }

    // MARK: - Formatting & Styling Helpers

    private func pillBadge(_ text: String, icon: String? = nil, fg: Color, bg: Color, monospaced: Bool = false) -> some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 9.5, weight: .semibold)) }
            Text(text).font(.system(size: 10.5, weight: .semibold, design: monospaced ? .monospaced : .default)).lineLimit(1)
        }
        .foregroundStyle(fg).padding(.horizontal, 7.5).padding(.vertical, 2.5).background(Capsule().fill(bg))
    }

    private func metaChip(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(color).lineLimit(1)
        }
    }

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

    private func cardAccentColor(for item: MeetingAgendaItem) -> Color {
        if item.hasConflict { return palette.accentDanger }
        switch item.rsvpState {
        case .pending: return palette.accentWarning
        case .accepted, .tentative: return palette.accentPrimary
        case .declined, .cancelled: return palette.inkTertiary
        }
    }

    private func rsvpBadgeColors(for state: MeetingRsvpState) -> (tint: Color, fill: Color) {
        switch state {
        case .pending: return (palette.accentWarning, palette.accentWarningSoft)
        case .accepted: return (palette.accentSuccess, palette.accentSuccessSoft)
        case .tentative: return (palette.accentPrimary, palette.accentPrimarySoft)
        case .declined, .cancelled: return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func l(_ key: String) -> String { MeetingsAgendaL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: MeetingsAgendaL10n.string(key, localeCode: localeCode), locale: store.effectiveLocale, arguments: args)
    }
}
