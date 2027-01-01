import AppKit
import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

package struct ComposeMeetingTimesButton: View {
    @Bindable package var store: AppStore
    package let isMarkdown: Bool
    package let onInserted: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showPopover: Bool = false

    private var localeCode: String {
        store.effectiveLocaleCode
    }


    package init(
        store: AppStore,
        isMarkdown: Bool,
        onInserted: @escaping () -> Void
    ) {
        self.store = store
        self.isMarkdown = isMarkdown
        self.onInserted = onInserted
    }
    package var body: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let helpText = ComposeMeetingTimesL10n.string("meeting.toolbar.help", localeCode: localeCode)

        Button {
            showPopover.toggle()
        } label: {
            Image(systemName: "calendar.badge.plus")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(showPopover ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    pillShape.fill(showPopover ? palette.accentPrimarySoft : palette.surfaceSubtle)
                )
                .overlay(
                    pillShape.strokeBorder(
                        showPopover
                            ? palette.accentPrimary.opacity(0.32)
                            : palette.borderStrong.opacity(0.72),
                        lineWidth: 1
                    )
                )
                .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize()
        .help(helpText)
        .accessibilityLabel(helpText)
        .popover(isPresented: $showPopover, arrowEdge: .top) {
            ComposeMeetingTimesPopoverView(
                store: store,
                isMarkdown: isMarkdown,
                onInsert: { block in
                    store.composeState.body = ComposeMeetingTimesEngine.insertProposalBlock(
                        block,
                        into: store.composeState.body
                    )
                    onInserted()
                    showPopover = false
                }
            )
        }
    }
}

struct ComposeMeetingTimesPopoverView: View {
    @Bindable var store: AppStore
    let isMarkdown: Bool
    let onInsert: (String) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var calendarService = CalendarAvailabilityService()
    @State private var prefsStore: ComposeMeetingTimesPreferencesStore
    @State private var config: MeetingAvailabilityConfig
    @State private var anchorDate: Date = Date()
    @State private var openSlots: [MeetingCandidateSlot] = []
    @State private var selectedSlotIds: Set<String> = []
    @State private var copiedFeedback: Bool = false
    @State private var copyFeedbackTask: Task<Void, Never>? = nil

    init(
        store: AppStore,
        isMarkdown: Bool,
        onInsert: @escaping (String) -> Void
    ) {
        self.store = store
        self.isMarkdown = isMarkdown
        self.onInsert = onInsert
        let demoActive = store.isDemoMode || CommandLine.arguments.contains("--demo")
        let prefStore = ComposeMeetingTimesPreferencesStore(isDemoMode: demoActive)
        _prefsStore = State(initialValue: prefStore)
        _config = State(initialValue: prefStore.loadConfig())
    }

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    private var isZh: Bool {
        AppLanguage.from(code: localeCode) == .zhHans
    }

    private var isDemoActive: Bool {
        store.isDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var primaryTimeZone: TimeZone {
        .current
    }

    private var secondaryTimeZone: TimeZone? {
        MeetingTimezonePreset.resolveTimeZone(id: config.secondaryTimeZoneId)
    }

    private var selectedSlots: [MeetingCandidateSlot] {
        openSlots.filter { selectedSlotIds.contains($0.id) }
    }

    private var formattedPreview: String {
        ComposeMeetingTimesEngine.formatProposalBlock(
            slots: selectedSlots,
            primaryTimeZone: primaryTimeZone,
            secondaryTimeZone: secondaryTimeZone,
            localeCode: localeCode,
            isMarkdown: isMarkdown
        )
    }

    private var groupedSlots: [(dayStart: Date, title: String, slots: [MeetingCandidateSlot])] {
        var cal = Calendar.current
        cal.timeZone = primaryTimeZone

        var order: [Date] = []
        var buckets: [Date: [MeetingCandidateSlot]] = [:]
        for slot in openSlots {
            let day = cal.startOfDay(for: slot.start)
            if buckets[day] == nil {
                order.append(day)
                buckets[day] = []
            }
            buckets[day]?.append(slot)
        }

        return order.compactMap { day in
            guard let items = buckets[day], !items.isEmpty else { return nil }
            let title = ComposeMeetingTimesEngine.formatDayLabel(day, timeZone: primaryTimeZone, isZh: isZh)
            return (dayStart: day, title: title, slots: items)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headerBar
            calendarStatusStrip
            controlsSection
            slotPickerSection
            previewSection
            footerActions
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 420)
        .background(palette.surfaceCard)
        .task {
            await reloadCalendarAndSlots()
        }
        .onChange(of: config) { _, newConfig in
            prefsStore.saveConfig(newConfig)
            recomputeOpenSlots()
        }
        .onDisappear {
            copyFeedbackTask?.cancel()
            copyFeedbackTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "calendar.badge.plus")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            Text(ComposeMeetingTimesL10n.string("meeting.popover.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)

            Spacer()

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    let picked = ComposeMeetingTimesEngine.autoPickSlots(
                        from: openSlots,
                        maxCount: 3,
                        timeZone: primaryTimeZone
                    )
                    selectedSlotIds = Set(picked.map(\.id))
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(ComposeMeetingTimesL10n.string("meeting.popover.auto_pick", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentPrimarySoft)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1)
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .disabled(openSlots.isEmpty)
            .opacity(openSlots.isEmpty ? 0.45 : 1)
            .help(ComposeMeetingTimesL10n.string("meeting.popover.auto_pick_help", localeCode: localeCode))

            Button {
                Task {
                    await reloadCalendarAndSlots()
                }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 24, height: 24)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
            .focusEffectDisabled()
            .help(ComposeMeetingTimesL10n.string("meeting.popover.refresh_help", localeCode: localeCode))
            .accessibilityLabel(ComposeMeetingTimesL10n.string("meeting.popover.refresh_help", localeCode: localeCode))
        }
    }

    // MARK: - Calendar Status Strip

    @ViewBuilder
    private var calendarStatusStrip: some View {
        let stripShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        HStack(spacing: PlumeMetrics.space2) {
            Circle()
                .fill(statusDotColor)
                .frame(width: 6, height: 6)

            Text(statusText)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)

            Spacer(minLength: 4)

            if calendarService.status == .notDetermined {
                Button {
                    Task {
                        await calendarService.requestAccessAndReload(
                            anchorDate: anchorDate,
                            daysAhead: config.daysAhead,
                            isDemoMode: isDemoActive
                        )
                        recomputeOpenSlots()
                    }
                } label: {
                    Text(ComposeMeetingTimesL10n.string("meeting.calendar.request_access", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            } else if calendarService.status == .denied {
                Button {
                    calendarService.openSystemCalendarPrivacySettings()
                } label: {
                    Text(ComposeMeetingTimesL10n.string("meeting.calendar.open_settings", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, 5)
        .background(stripShape.fill(palette.surfaceSubtle))
        .overlay(stripShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var statusDotColor: Color {
        switch calendarService.status {
        case .loading:
            return palette.inkTertiary
        case .demo:
            return palette.accentPrimary
        case .authorized:
            return palette.accentSuccess
        case .notDetermined, .denied:
            return palette.accentWarning
        case .unavailable:
            return palette.inkTertiary
        }
    }

    private var statusText: String {
        switch calendarService.status {
        case .loading:
            return ComposeMeetingTimesL10n.string("meeting.calendar.unavailable", localeCode: localeCode)
        case .demo(let count):
            return ComposeMeetingTimesL10n.format("meeting.calendar.demo_badge", localeCode: localeCode, Int64(count))
        case .authorized(let count):
            return ComposeMeetingTimesL10n.format("meeting.calendar.synced_fmt", localeCode: localeCode, Int64(count))
        case .notDetermined:
            return ComposeMeetingTimesL10n.string("meeting.calendar.not_determined", localeCode: localeCode)
        case .denied:
            return ComposeMeetingTimesL10n.string("meeting.calendar.denied", localeCode: localeCode)
        case .unavailable:
            return ComposeMeetingTimesL10n.string("meeting.calendar.unavailable", localeCode: localeCode)
        }
    }

    // MARK: - Controls

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(ComposeMeetingTimesL10n.string("meeting.controls.duration", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                HStack(spacing: 4) {
                    ForEach(MeetingSlotDuration.allCases) { dur in
                        let selected = config.duration == dur
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                config.duration = dur
                            }
                        } label: {
                            Text(dur.shortLabel(localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(selected ? .semibold : .medium)
                                .foregroundStyle(selected ? palette.accentPrimary : palette.inkSecondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3.5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                        .fill(selected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                        .strokeBorder(
                                            selected ? palette.accentPrimary.opacity(0.36) : palette.borderSubtle,
                                            lineWidth: 1
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                    }
                }

                Spacer(minLength: 4)

                // Buffer toggle (0m vs +15m)
                let bufferActive = config.bufferMinutes > 0
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        config.bufferMinutes = bufferActive ? 0 : 15
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(ComposeMeetingTimesL10n.string("meeting.controls.buffer", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(bufferActive ? palette.accentPrimary : palette.inkSecondary)
                        Text(
                            bufferActive
                                ? ComposeMeetingTimesL10n.format("meeting.controls.buffer_min_fmt", localeCode: localeCode, Int64(15))
                                : ComposeMeetingTimesL10n.string("meeting.controls.buffer_none", localeCode: localeCode)
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(bufferActive ? palette.accentPrimary : palette.inkTertiary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(bufferActive ? palette.accentPrimarySoft : palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .strokeBorder(
                                bufferActive ? palette.accentPrimary.opacity(0.34) : palette.borderSubtle,
                                lineWidth: 1
                            )
                    )
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }

            HStack(spacing: PlumeMetrics.space2) {
                Text(ComposeMeetingTimesL10n.string("meeting.controls.secondary_tz", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                Menu {
                    ForEach(MeetingTimezonePreset.allCases) { preset in
                        Button {
                            config.secondaryTimeZoneId = preset.timeZoneId
                        } label: {
                            let current = MeetingTimezonePreset.from(timeZoneId: config.secondaryTimeZoneId)
                            if current == preset {
                                Label(preset.displayLabel(localeCode: localeCode, referenceDate: anchorDate), systemImage: "checkmark")
                            } else {
                                Text(preset.displayLabel(localeCode: localeCode, referenceDate: anchorDate))
                            }
                        }
                    }
                } label: {
                    let currentPreset = MeetingTimezonePreset.from(timeZoneId: config.secondaryTimeZoneId)
                    HStack(spacing: 4) {
                        Image(systemName: "globe")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(currentPreset == .none ? palette.inkTertiary : palette.accentPrimary)
                        Text(currentPreset.displayLabel(localeCode: localeCode, referenceDate: anchorDate))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(currentPreset == .none ? palette.inkSecondary : palette.inkPrimary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(currentPreset == .none ? palette.surfaceSubtle : palette.accentPrimarySoft.opacity(0.65))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(
                                currentPreset == .none ? palette.borderSubtle : palette.accentPrimary.opacity(0.28),
                                lineWidth: 1
                            )
                    )
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .focusEffectDisabled()

                Spacer(minLength: 4)

                Toggle(
                    ComposeMeetingTimesL10n.string("meeting.controls.skip_weekends", localeCode: localeCode),
                    isOn: $config.skipWeekends
                )
                .toggleStyle(.checkbox)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
            }
        }
    }

    // MARK: - Slot Picker

    private var slotPickerSection: some View {
        Group {
            if groupedSlots.isEmpty {
                VStack(spacing: 4) {
                    Text(ComposeMeetingTimesL10n.string("meeting.slots.empty_title", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                    Text(ComposeMeetingTimesL10n.string("meeting.slots.empty_hint", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, PlumeMetrics.space5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceSubtle.opacity(0.65))
                )
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ForEach(groupedSlots, id: \.dayStart) { group in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(group.title)
                                    .plumeFont(PlumeTypography.sectionHeader)
                                    .foregroundStyle(palette.inkSecondary)

                                LazyVGrid(
                                    columns: [GridItem(.adaptive(minimum: 112, maximum: 140), spacing: 6)],
                                    alignment: .leading,
                                    spacing: 6
                                ) {
                                    ForEach(group.slots) { slot in
                                        slotChip(slot)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 196)
            }
        }
    }

    private func slotChip(_ slot: MeetingCandidateSlot) -> some View {
        let isSelected = selectedSlotIds.contains(slot.id)
        let atMax = !isSelected && selectedSlotIds.count >= MeetingAvailabilityConfig.maxSelectedSlots
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if isSelected {
                    selectedSlotIds.remove(slot.id)
                } else if selectedSlotIds.count < MeetingAvailabilityConfig.maxSelectedSlots {
                    selectedSlotIds.insert(slot.id)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 1.5) {
                Text(ComposeMeetingTimesEngine.formatTimeRange(slot, timeZone: primaryTimeZone))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkPrimary)
                    .lineLimit(1)

                if let secTz = secondaryTimeZone, secTz != primaryTimeZone {
                    Text(
                        ComposeMeetingTimesEngine.formatCompactSlotSecondaryHint(
                            slot,
                            primaryTimeZone: primaryTimeZone,
                            secondaryTimeZone: secTz,
                            isZh: isZh
                        )
                    )
                    .font(.system(size: 10, weight: .regular, design: .default).monospacedDigit())
                    .foregroundStyle(isSelected ? palette.accentPrimary.opacity(0.85) : palette.inkTertiary)
                    .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                shape.fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
            )
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.accentPrimary.opacity(0.42) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .disabled(atMax)
        .opacity(atMax ? 0.45 : 1)
    }

    // MARK: - Live Preview

    private var previewSection: some View {
        let boxShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(ComposeMeetingTimesL10n.string("meeting.preview.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                Text(
                    ComposeMeetingTimesL10n.string(
                        isMarkdown ? "meeting.preview.mode_markdown" : "meeting.preview.mode_plain",
                        localeCode: localeCode
                    )
                )
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .fill(palette.surfaceSubtle)
                )

                Spacer()

                if !selectedSlotIds.isEmpty {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            selectedSlotIds.removeAll()
                        }
                    } label: {
                        Text(ComposeMeetingTimesL10n.string("meeting.popover.clear", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()

                    Button {
                        copyPreviewToPasteboard()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(
                                ComposeMeetingTimesL10n.string(
                                    copiedFeedback ? "meeting.action.copied" : "meeting.action.copy",
                                    localeCode: localeCode
                                )
                            )
                            .plumeFont(PlumeTypography.timestamp)
                        }
                        .foregroundStyle(copiedFeedback ? palette.accentSuccess : palette.accentPrimary)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
            }

            ScrollView(.vertical, showsIndicators: true) {
                if formattedPreview.isEmpty {
                    Text(ComposeMeetingTimesL10n.string("meeting.preview.empty", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(formattedPreview)
                        .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxHeight: 92)
            .padding(8)
            .background(boxShape.fill(palette.surfaceSubtle.opacity(0.75)))
            .overlay(boxShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    // MARK: - Footer

    private var footerActions: some View {
        let count = selectedSlots.count
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        return HStack(spacing: PlumeMetrics.space2) {
            Text(
                count > 0
                    ? ComposeMeetingTimesL10n.format(
                        "meeting.slots.selected_count_fmt",
                        localeCode: localeCode,
                        Int64(count),
                        Int64(MeetingAvailabilityConfig.maxSelectedSlots)
                    )
                    : ComposeMeetingTimesL10n.format(
                        "meeting.slots.limit_hint_fmt",
                        localeCode: localeCode,
                        Int64(MeetingAvailabilityConfig.maxSelectedSlots)
                    )
            )
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkTertiary)

            Spacer()

            Button {
                guard !formattedPreview.isEmpty else { return }
                onInsert(formattedPreview)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "text.insert")
                        .font(.system(size: 11, weight: .semibold))
                    Text(
                        count > 0
                            ? ComposeMeetingTimesL10n.format(
                                "meeting.action.insert_count_fmt",
                                localeCode: localeCode,
                                Int64(count)
                            )
                            : ComposeMeetingTimesL10n.string("meeting.action.insert", localeCode: localeCode)
                    )
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    pillShape.fill(
                        count > 0
                            ? palette.accentPrimary
                            : palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.45)
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(count == 0)
        }
    }

    // MARK: - Actions

    private func reloadCalendarAndSlots() async {
        anchorDate = Date()
        await calendarService.loadAvailability(
            anchorDate: anchorDate,
            daysAhead: config.daysAhead,
            isDemoMode: isDemoActive
        )
        recomputeOpenSlots()
    }

    private func recomputeOpenSlots() {
        let computed = ComposeMeetingTimesEngine.generateOpenSlots(
            from: anchorDate,
            busyIntervals: calendarService.busyIntervals,
            config: config,
            timeZone: primaryTimeZone
        )
        openSlots = computed
        let validIds = Set(computed.map(\.id))
        selectedSlotIds = selectedSlotIds.intersection(validIds)
    }

    private func copyPreviewToPasteboard() {
        guard !formattedPreview.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(formattedPreview, forType: .string)

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedFeedback = true
        }
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                copiedFeedback = false
            }
        }
    }
}
