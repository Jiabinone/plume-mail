import AppKit
import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI
import UniformTypeIdentifiers

package struct CalendarInviteCardView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let invite: CalendarInvite
    package let onRsvpReply: (CalendarRsvpStatus) -> Void

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow

    @State private var showAttendees: Bool = false
    @State private var selectedRsvp: CalendarRsvpStatus? = nil
    @State private var pendingSuspiciousConferenceURL: SuspiciousLinkWarning? = nil
    @State private var scheduleResult: CalendarScheduleLoadResult? = nil
    @State var conflictAssessment: CalendarConflictAssessment? = nil
    @State var showAiMeetingPrep: Bool = false

    private var locale: Locale {
        Locale(identifier: store.effectiveLocaleCode)
    }

    private var normalizedStatus: String {
        invite.status?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased() ?? ""
    }

    private var isCancelled: Bool {
        normalizedStatus == "CANCELLED"
    }

    private var cardAccentColor: Color {
        switch normalizedStatus {
        case "CANCELLED":
            return palette.accentDanger
        case "TENTATIVE":
            return palette.accentWarning
        default:
            return palette.accentPrimary
        }
    }

    private var statusBadge: (label: String, tint: Color, fill: Color)? {
        switch normalizedStatus {
        case "CANCELLED":
            return (store.l("calendar.badge.cancelled"), palette.accentDanger, palette.accentDangerSoft)
        case "TENTATIVE":
            return (store.l("calendar.badge.tentative"), palette.accentWarning, palette.accentWarningSoft)
        case "CONFIRMED":
            return (store.l("calendar.badge.confirmed"), palette.accentSuccess, palette.accentSuccessSoft)
        default:
            return nil
        }
    }

    private var dateParts: (month: String, day: String) {
        CalendarInviteHelper.dateTileParts(for: invite, locale: locale)
    }

    private var formattedTimeRange: String {
        CalendarInviteHelper.formattedTimeRange(for: invite, locale: locale)
    }

    private var recurrenceLabel: String? {
        guard let key = CalendarInviteHelper.recurrenceSummaryKey(for: invite.rrule) else {
            return nil
        }
        return store.l("calendar.recurrence.\(key)")
    }

    private var timezoneBadgeText: String? {
        guard !invite.isAllDay,
              let rawTz = invite.timezone?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawTz.isEmpty else {
            return nil
        }
        if formattedTimeRange.localizedCaseInsensitiveContains(rawTz) {
            return nil
        }
        return rawTz
    }

    private var locationText: String? {
        guard let raw = invite.location?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        return raw
    }

    private var organizerDisplay: String? {
        let name = invite.organizerName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let email = invite.organizerEmail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !name.isEmpty {
            return name
        }
        if !email.isEmpty {
            return email
        }
        return nil
    }

    private var conferenceURL: URL? {
        CalendarInviteHelper.safeConferenceURL(from: invite)
    }


    package init(
        store: AppStore,
        detail: MessageDetail,
        invite: CalendarInvite,
        onRsvpReply: @escaping (CalendarRsvpStatus) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.invite = invite
        self.onRsvpReply = onRsvpReply
    }
    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: cardAccentColor
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    dateTile

                    VStack(alignment: .leading, spacing: 6) {
                        headerBadgesRow

                        Text(invite.summary)
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(isCancelled ? palette.inkSecondary : palette.inkPrimary)
                            .strikethrough(isCancelled, color: palette.inkTertiary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        timeRangeRow

                        if let locationText {
                            locationRow(locationText)
                        }

                        if organizerDisplay != nil || !invite.attendees.isEmpty {
                            organizerAndAttendeesRow
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if showAttendees && !invite.attendees.isEmpty {
                    attendeesListPanel
                        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                }

                if let scheduleResult {
                    CalendarConflictStripView(
                        invite: invite,
                        assessment: conflictAssessment,
                        scheduleResult: scheduleResult,
                        localeCode: store.effectiveLocaleCode,
                        displayCalendar: conflictDisplayCalendar,
                        isDemo: isDemoActive,
                        onRequestPermission: {
                            Task { await requestCalendarPermissionAndEvaluate() }
                        },
                        onConflictReply: openConflictRescheduleReply
                    )
                }

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                actionBar
            }
        }
        .task(id: conflictReloadKey) {
            await loadScheduleAndEvaluate()
        }
        .sheet(isPresented: $showAiMeetingPrep) {
            aiMeetingPrepSheetContent()
        }
        .alert(
            store.l("security.link_guard.title"),
            isPresented: Binding(
                get: { pendingSuspiciousConferenceURL != nil },
                set: { isPresented in
                    if !isPresented {
                        pendingSuspiciousConferenceURL = nil
                    }
                }
            ),
            presenting: pendingSuspiciousConferenceURL
        ) { warning in
            Button(store.l("action.cancel"), role: .cancel) {
                pendingSuspiciousConferenceURL = nil
            }
            Button(store.l("security.link_guard.open_anyway"), role: .destructive) {
                let targetUrl = warning.url
                pendingSuspiciousConferenceURL = nil
                NSWorkspace.shared.open(targetUrl)
            }
        } message: { warning in
            switch warning.reason {
            case .mismatchedLink(let displayText, let displayHost):
                Text(store.lf("security.link_guard.mismatch_message", displayText, displayHost, warning.targetHost))
            case .punycodeHost:
                Text(store.lf("security.link_guard.punycode_message", warning.targetHost, warning.url.absoluteString))
            }
        }
    }

    // MARK: - Date Tile

    private var dateTile: some View {
        let tileShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        return VStack(spacing: 0) {
            Text(dateParts.month.uppercased(with: locale))
                .font(.system(size: 9.5, weight: .bold, design: .default))
                .tracking(0.5)
                .foregroundStyle(palette.inkOnAccent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .frame(height: 18)
                .background(cardAccentColor)

            Text(dateParts.day)
                .font(.system(size: 19, weight: .bold, design: .default).monospacedDigit())
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.isDark ? palette.surfaceCardElevated : palette.surfaceCardElevated)
        }
        .frame(width: 50, height: 54)
        .clipShape(tileShape)
        .overlay(
            tileShape.strokeBorder(
                cardAccentColor.opacity(palette.isDark ? 0.36 : 0.26),
                lineWidth: 1
            )
        )
        .accessibilityHidden(true)
    }

    // MARK: - Header & Metadata Rows

    private var headerBadgesRow: some View {
        CalendarActionFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "calendar")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(store.l("calendar.badge.invite"))
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .foregroundStyle(palette.accentPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(palette.accentPrimarySoft))

            if let statusBadge {
                Text(statusBadge.label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(statusBadge.tint)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(statusBadge.fill))
            }

            if invite.isAllDay {
                Text(store.l("calendar.all_day"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.surfaceSubtle))
            }
        }
    }

    private var timeRangeRow: some View {
        CalendarActionFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: "clock")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                Text(formattedTimeRange)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let timezoneBadgeText {
                Text(timezoneBadgeText)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .fill(palette.surfaceSubtle)
                    )
            }

            if let recurrenceLabel {
                HStack(spacing: 3.5) {
                    Image(systemName: "repeat")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(recurrenceLabel)
                        .font(.system(size: 10.5, weight: .medium))
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentPrimarySoft))
            }
        }
    }

    private func locationRow(_ location: String) -> some View {
        HStack(alignment: .top, spacing: 5) {
            Image(systemName: "mappin.and.ellipse")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
                .padding(.top, 1.5)
            Text(location)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var organizerAndAttendeesRow: some View {
        CalendarActionFlowLayout(horizontalSpacing: 8, verticalSpacing: 4) {
            if let organizerDisplay {
                HStack(spacing: 4) {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(store.lf("calendar.organizer", organizerDisplay))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
            }

            if !invite.attendees.isEmpty {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showAttendees.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "person.2")
                            .font(.system(size: 10, weight: .medium))
                        Text(store.lf("calendar.attendees_count", Int64(invite.attendees.count)))
                            .font(.system(size: 11, weight: .medium))
                        Image(systemName: showAttendees ? "chevron.up" : "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                    }
                    .foregroundStyle(showAttendees ? palette.accentPrimary : palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule().fill(showAttendees ? palette.accentPrimarySoft : palette.surfaceSubtle)
                    )
                    .overlay(
                        Capsule().strokeBorder(
                            showAttendees ? palette.accentPrimary.opacity(0.28) : palette.borderSubtle,
                            lineWidth: 1
                        )
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
            }
        }
    }

    // MARK: - Attendees List

    private var attendeesListPanel: some View {
        let panelShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(invite.attendees.enumerated()), id: \.offset) { _, attendee in
                HStack(spacing: 7) {
                    Circle()
                        .fill(rsvpDotColor(for: attendee.status))
                        .frame(width: 6.5, height: 6.5)

                    if let name = attendee.name?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !name.isEmpty {
                        Text(name)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        if !attendee.email.isEmpty && name.caseInsensitiveCompare(attendee.email) != .orderedSame {
                            Text(attendee.email)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    } else {
                        Text(attendee.email)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(panelShape.fill(palette.surfaceSubtle))
        .overlay(panelShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func rsvpDotColor(for status: CalendarRsvpStatus) -> Color {
        switch status {
        case .accepted:
            return palette.accentSuccess
        case .tentative:
            return palette.accentWarning
        case .declined:
            return palette.accentDanger
        case .needsAction, .delegated, .unknown:
            return palette.inkTertiary
        }
    }

    // MARK: - Action Bar

    private var actionBar: some View {
        CalendarActionFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
            if let conferenceURL {
                Button {
                    if let warning = SuspiciousLinkInterceptor.evaluate(
                        url: conferenceURL,
                        mismatchedLinks: detail.security.mismatchedLinks
                    ) {
                        pendingSuspiciousConferenceURL = warning
                    } else {
                        NSWorkspace.shared.open(conferenceURL)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "video.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(store.l("calendar.join_meeting"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimary)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .fixedSize()
                .help(conferenceURL.host ?? conferenceURL.absoluteString)
            }

            rsvpSegmentControl

            aiMeetingPrepButton

            secondaryActionButton(
                title: store.l("calendar.add_to_calendar"),
                systemImage: "calendar.badge.plus",
                action: addToCalendar
            )

            secondaryActionButton(
                title: store.l("calendar.export_ics"),
                systemImage: "square.and.arrow.up",
                action: exportIcs
            )
        }
    }

    private var rsvpSegmentControl: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 0) {
            rsvpPillButton(
                status: .accepted,
                label: store.l("calendar.rsvp.accept"),
                tint: palette.accentSuccess,
                softFill: palette.accentSuccessSoft
            )

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1, height: 14)

            rsvpPillButton(
                status: .tentative,
                label: store.l("calendar.rsvp.tentative"),
                tint: palette.accentWarning,
                softFill: palette.accentWarningSoft
            )

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1, height: 14)

            rsvpPillButton(
                status: .declined,
                label: store.l("calendar.rsvp.decline"),
                tint: palette.accentDanger,
                softFill: palette.accentDangerSoft
            )
        }
        .background(shape.fill(palette.surfaceSubtle))
        .clipShape(shape)
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        .fixedSize()
    }

    private func rsvpPillButton(
        status: CalendarRsvpStatus,
        label: String,
        tint: Color,
        softFill: Color
    ) -> some View {
        let isSelected = selectedRsvp == status
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedRsvp = status
            }
            onRsvpReply(status)
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(tint)
                    .frame(width: 6, height: 6)
                Text(label)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .foregroundStyle(isSelected ? tint : palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .background(isSelected ? softFill : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
    }

    private func secondaryActionButton(
        title: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .background(shape.fill(palette.surfaceSubtle))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
    }

    // MARK: - ICS Actions

    private func addToCalendar() {
        guard !invite.rawIcs.isEmpty else {
            store.showActionToast(store.l("calendar.toast.export_failed"))
            return
        }
        let filename = CalendarInviteHelper.safeFilename(summary: invite.summary)
        let dirURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("plume-ics-\(UUID().uuidString)", isDirectory: true)
        let fileURL = dirURL.appendingPathComponent(filename)

        do {
            try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
            try Data(invite.rawIcs.utf8).write(to: fileURL, options: .atomic)
            if NSWorkspace.shared.open(fileURL) {
                store.showActionToast(store.l("calendar.toast.opened"))
            } else {
                store.showActionToast(store.l("calendar.toast.export_failed"))
            }
        } catch {
            store.showActionToast(store.l("calendar.toast.export_failed"))
        }
    }

    private func exportIcs() {
        guard !invite.rawIcs.isEmpty else {
            store.showActionToast(store.l("calendar.toast.export_failed"))
            return
        }
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = CalendarInviteHelper.safeFilename(summary: invite.summary)
        if let icsType = UTType(filenameExtension: "ics") {
            panel.allowedContentTypes = [icsType]
        }

        let response = panel.runModal()
        guard response == .OK, let destURL = panel.url else {
            return
        }

        do {
            try Data(invite.rawIcs.utf8).write(to: destURL, options: .atomic)
            store.showActionToast(store.lf("calendar.toast.exported", destURL.lastPathComponent))
        } catch {
            store.showActionToast(store.l("calendar.toast.export_failed"))
        }
    }

    // MARK: - Conflict Radar Integration

    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var conflictDisplayCalendar: Calendar {
        CalendarConflictEngine.preferredDisplayCalendar(for: invite, fallback: .current)
    }

    private var conflictReloadKey: String {
        "\(invite.id)|\(isDemoActive)|\(store.effectiveLocaleCode)"
    }

    @MainActor
    private func loadScheduleAndEvaluate() async {
        let cal = conflictDisplayCalendar
        let result = await CalendarScheduleService.shared.loadDaySchedule(
            for: invite,
            calendar: cal,
            isDemoMode: isDemoActive,
            localeCode: store.effectiveLocaleCode
        )
        applyScheduleResult(result, calendar: cal)
    }

    @MainActor
    private func requestCalendarPermissionAndEvaluate() async {
        let cal = conflictDisplayCalendar
        let result = await CalendarScheduleService.shared.requestAccessAndLoad(
            for: invite,
            calendar: cal,
            isDemoMode: isDemoActive,
            localeCode: store.effectiveLocaleCode
        )
        applyScheduleResult(result, calendar: cal)
    }

    private func applyScheduleResult(_ result: CalendarScheduleLoadResult, calendar: Calendar) {
        scheduleResult = result
        if case .loaded(let events) = result {
            conflictAssessment = CalendarConflictEngine.evaluate(
                invite: invite,
                dayEvents: events,
                calendar: calendar
            )
        } else {
            conflictAssessment = nil
        }
    }

    private func openConflictRescheduleReply(_ draftBody: String) {
        store.prepareReply(detail: detail, replyAll: false)
        if let safeOrganizer = CalendarInviteHelper.singleSafeEmail(invite.organizerEmail) {
            store.composeState.to = safeOrganizer
        }
        store.composeState.body = draftBody + store.composeState.body
        openWindow(id: "compose")
    }
}

// MARK: - Wrapping Flow Layout

private struct CalendarActionFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 8
    var verticalSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            if currentX > 0 && currentX + size.width > maxWidth {
                currentY += rowHeight + verticalSpacing
                currentX = 0
                rowHeight = 0
            }
            usedWidth = max(usedWidth, currentX + size.width)
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }

        return CGSize(width: proposal.width ?? usedWidth, height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            if currentX > bounds.minX && (currentX - bounds.minX) + size.width > maxWidth {
                currentY += rowHeight + verticalSpacing
                currentX = bounds.minX
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: min(size.width, maxWidth), height: size.height)
            )
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }
    }
}
