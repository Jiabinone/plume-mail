import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

package struct SmartSnoozePaletteView: View {
    @Bindable package var store: AppStore
    @Bindable package var controller: SmartSnoozeController

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedIndex: Int = 0
    @State private var hoveredPresetId: String? = nil
    @State private var shouldScrollToSelection: Bool = false
    @State private var showPresetHoursEditor: Bool = false
    @State var aiSmartWakeHint: SnoozedAiSmartWakeHint? = nil
    @State var isLoadingSmartWakeHint: Bool = false
    @State var smartWakeHintTask: Task<Void, Never>? = nil
    @FocusState private var inputFocused: Bool


    package init(
        store: AppStore,
        controller: SmartSnoozeController
    ) {
        self.store = store
        self.controller = controller
    }
    func l(_ key: String) -> String {
        SmartSnoozeL10n.string(key, localeCode: localeCode)
    }

    var localeCode: String {
        store.effectiveLocaleCode
    }

    private var trimmedQuery: String {
        controller.query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    package var body: some View {
        let now = Date()
        let presets = controller.presets(now: now, localeCode: localeCode)
        let resolution = trimmedQuery.isEmpty ? nil : controller.parseQuery(now: now)

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(),
            elevation: .floating
        ) {
            VStack(spacing: 0) {
                headerContextStrip

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                naturalLanguageInputBar(resolution: resolution, presets: presets)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                aiSmartWakeChipSection

                if !trimmedQuery.isEmpty {
                    Rectangle()
                        .fill(palette.borderSubtle)
                        .frame(height: 1)
                    livePreviewSection(resolution: resolution, now: now)
                }

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                presetsSection(presets: presets)

                if showPresetHoursEditor {
                    Rectangle()
                        .fill(palette.borderSubtle)
                        .frame(height: 1)
                    presetHoursDrawer
                }

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                footerBar
            }
        }
        .frame(width: 500)
        .onAppear {
            shouldScrollToSelection = false
            selectedIndex = 0
            inputFocused = true
        }
        .task {
            try? await Task.sleep(for: .milliseconds(30))
            guard !Task.isCancelled else { return }
            inputFocused = true
        }
        .task(id: smartWakeTargetKey) {
            triggerSmartWakeHint(forceRefresh: false)
        }
        .onDisappear {
            smartWakeHintTask?.cancel()
        }
        .onChange(of: controller.query) { _, _ in
            shouldScrollToSelection = false
            selectedIndex = 0
        }
        .onKeyPress(.downArrow) {
            guard !presets.isEmpty else { return .ignored }
            shouldScrollToSelection = true
            selectedIndex = (selectedIndex + 1) % presets.count
            return .handled
        }
        .onKeyPress(.upArrow) {
            guard !presets.isEmpty else { return .ignored }
            shouldScrollToSelection = true
            selectedIndex = (selectedIndex - 1 + presets.count) % presets.count
            return .handled
        }
        .onKeyPress(.return) {
            handleSubmit(resolution: resolution, presets: presets)
            return .handled
        }
        .onKeyPress(.escape) {
            closePalette()
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "123456")) { press in
            guard press.modifiers.contains(.command),
                  let digit = Int(press.characters),
                  (1...presets.count).contains(digit) else {
                return .ignored
            }
            controller.applySnooze(until: presets[digit - 1].targetDate, store: store)
            return .handled
        }
    }

    // MARK: - Header Context Strip

    private var headerContextStrip: some View {
        let count = controller.targetMessages.count
        let titleText = count > 1
            ? SmartSnoozeL10n.format("snooze.palette.batch_title", localeCode: localeCode, Int64(count))
            : l("snooze.palette.title")
        let subjectPreview: String? = count == 1
            ? {
                let s = controller.targetMessages[0].subject.trimmingCharacters(in: .whitespacesAndNewlines)
                return s.isEmpty ? store.l("common.no_subject") : s
            }()
            : nil

        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "clock.badge.checkmark")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(titleText)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)

            if let subjectPreview {
                Text("·")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                Text(subjectPreview)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if controller.canUnsnoozeSingleTarget {
                PlumeSubtlePillButton(
                    title: l("snooze.palette.unsnooze"),
                    systemImage: "bell.slash",
                    prominentTint: palette.accentDanger
                ) {
                    controller.unsnoozeSingleTarget(store: store)
                }
            }

            PlumeKeycapBadge(text: "H")
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceSubtle.opacity(0.6))
    }

    // MARK: - Natural-Language Input Bar

    private func naturalLanguageInputBar(
        resolution: SmartSnoozeResolution?,
        presets: [SmartSnoozePreset]
    ) -> some View {
        let iconColor: Color = {
            if trimmedQuery.isEmpty { return palette.inkSecondary }
            return resolution != nil ? palette.accentAi : palette.accentWarning
        }()

        return HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: resolution != nil ? "sparkles" : "clock")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(iconColor)

            TextField(l("snooze.palette.placeholder"), text: $controller.query)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.windowTitle)
                .foregroundStyle(palette.inkPrimary)
                .focused($inputFocused)
                .onSubmit {
                    handleSubmit(resolution: resolution, presets: presets)
                }

            if !controller.query.isEmpty {
                Button {
                    controller.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l("snooze.palette.clear_input"))
            }

            Button {
                closePalette()
            } label: {
                PlumeKeycapBadge(text: "ESC")
            }
            .buttonStyle(PlumePressButtonStyle())
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3 + 1)
    }

    // MARK: - Live Parsed Timestamp Preview Pill

    @ViewBuilder
    private func livePreviewSection(resolution: SmartSnoozeResolution?, now: Date) -> some View {
        if let resolution {
            let compact = ReminderTimeFormatter.compactLabel(
                until: resolution.targetDate,
                now: now,
                localeCode: localeCode
            )
            let fullDate = resolution.targetDate.formatted(
                Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
                    .weekday(.abbreviated)
            )
            let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)

            Button {
                controller.applySnooze(until: resolution.targetDate, store: store)
            } label: {
                HStack(spacing: PlumeMetrics.space2 + 2) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(palette.accentAi)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(l("snooze.palette.parsed_badge"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.accentAi)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(palette.accentAiSoft))

                            Text(compact)
                                .plumeFont(PlumeTypography.rowSenderUnread)
                                .foregroundStyle(palette.inkPrimary)

                            Text("· \(l(resolution.kind.l10nKey))")
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                        }

                        Text(fullDate)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    HStack(spacing: 6) {
                        Text(l("snooze.palette.apply_hint"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentAi)
                        PlumeKeycapBadge(text: "↩", prominent: true)
                    }
                }
                .padding(.horizontal, PlumeMetrics.space3)
                .padding(.vertical, PlumeMetrics.space2 + 2)
                .background(pillShape.fill(palette.accentAiSoft))
                .overlay(
                    pillShape.strokeBorder(
                        palette.accentAi.opacity(palette.isDark ? 0.38 : 0.26),
                        lineWidth: 1
                    )
                )
                .contentShape(pillShape)
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99, pressedOpacity: 0.94))
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, PlumeMetrics.space2 + 2)
        } else {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.accentWarning)
                VStack(alignment: .leading, spacing: 1) {
                    Text(l("snooze.palette.unrecognized"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("snooze.palette.invalid_hint"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space2 + 2)
            .background(palette.surfaceSubtle.opacity(0.4))
        }
    }

    // MARK: - Quick Presets List

    private func presetsSection(presets: [SmartSnoozePreset]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    Text(l("snooze.palette.presets_header"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, PlumeMetrics.space3)
                        .padding(.top, PlumeMetrics.space1)
                        .padding(.bottom, 2)

                    ForEach(Array(presets.enumerated()), id: \.element.id) { index, preset in
                        presetRow(preset: preset, index: index)
                    }
                }
                .padding(.horizontal, PlumeMetrics.space2)
            }
            .contentMargins(.vertical, PlumeMetrics.space2 - 2, for: .scrollContent)
            .frame(height: 274)
            .onChange(of: selectedIndex) { _, newIdx in
                guard shouldScrollToSelection, presets.indices.contains(newIdx) else { return }
                shouldScrollToSelection = false
                proxy.scrollTo(presets[newIdx].id, anchor: .center)
            }
        }
    }

    @ViewBuilder
    private func presetRow(preset: SmartSnoozePreset, index: Int) -> some View {
        let isSelected = trimmedQuery.isEmpty && index == selectedIndex
        let isHovered = hoveredPresetId == preset.id
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        Button {
            controller.applySnooze(until: preset.targetDate, store: store)
        } label: {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(
                            isSelected
                                ? palette.accentAi.opacity(palette.isDark ? 0.34 : 0.24)
                                : palette.borderSubtle,
                            lineWidth: 1
                        )
                    Image(systemName: preset.icon)
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                }
                .frame(width: 26, height: 26)

                Text(preset.title)
                    .plumeFont(isSelected ? PlumeTypography.rowSenderUnread : PlumeTypography.rowSenderRead)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Spacer(minLength: PlumeMetrics.space2)

                Text(preset.subtitle)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .monospacedDigit()

                HStack(spacing: 4) {
                    PlumeKeycapBadge(text: "⌘\(preset.quickIndex)", prominent: isSelected)
                    if isSelected {
                        PlumeKeycapBadge(text: "⏎", prominent: true)
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, 6.5)
            .background(
                rowShape.fill(
                    isSelected
                        ? palette.surfaceSelection
                        : (isHovered ? palette.surfaceHover : Color.clear)
                )
            )
            .overlay(
                rowShape.strokeBorder(
                    isSelected ? palette.surfaceSelectionBorder : Color.clear,
                    lineWidth: 1
                )
            )
            .contentShape(rowShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99, pressedOpacity: 0.94))
        .id(preset.id)
        .onHover { hovering in
            hoveredPresetId = hovering ? preset.id : (hoveredPresetId == preset.id ? nil : hoveredPresetId)
            if hovering {
                shouldScrollToSelection = false
                selectedIndex = index
            }
        }
    }

    // MARK: - Inline Preset Hours Drawer

    private var presetHoursDrawer: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: PlumeMetrics.space3),
                    GridItem(.flexible(), spacing: PlumeMetrics.space3),
                ],
                spacing: PlumeMetrics.space2
            ) {
                laterOffsetControl
                timeSlotPicker(
                    label: l("snooze.prefs.morning"),
                    minuteOfDay: Binding(
                        get: { controller.schedulePrefs.morningMinuteOfDay },
                        set: { controller.schedulePrefs.morningMinuteOfDay = $0 }
                    ),
                    rangeMinutes: (5 * 60)...(11 * 60 + 30)
                )
                timeSlotPicker(
                    label: l("snooze.prefs.afternoon"),
                    minuteOfDay: Binding(
                        get: { controller.schedulePrefs.afternoonMinuteOfDay },
                        set: { controller.schedulePrefs.afternoonMinuteOfDay = $0 }
                    ),
                    rangeMinutes: (12 * 60)...(17 * 60 + 30)
                )
                timeSlotPicker(
                    label: l("snooze.prefs.evening"),
                    minuteOfDay: Binding(
                        get: { controller.schedulePrefs.eveningMinuteOfDay },
                        set: { controller.schedulePrefs.eveningMinuteOfDay = $0 }
                    ),
                    rangeMinutes: (17 * 60)...(23 * 60 + 30)
                )
                timeSlotPicker(
                    label: l("snooze.prefs.weekend"),
                    minuteOfDay: Binding(
                        get: { controller.schedulePrefs.weekendMinuteOfDay },
                        set: { controller.schedulePrefs.weekendMinuteOfDay = $0 }
                    ),
                    rangeMinutes: (6 * 60)...(18 * 60)
                )
                timeSlotPicker(
                    label: l("snooze.prefs.next_week"),
                    minuteOfDay: Binding(
                        get: { controller.schedulePrefs.nextWeekMinuteOfDay },
                        set: { controller.schedulePrefs.nextWeekMinuteOfDay = $0 }
                    ),
                    rangeMinutes: (6 * 60)...(12 * 60)
                )
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceSubtle.opacity(0.45))
    }

    private var laterOffsetControl: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(l("snooze.prefs.later_offset"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Picker(
                "",
                selection: Binding(
                    get: { controller.schedulePrefs.laterTodayOffsetHours },
                    set: { controller.schedulePrefs.laterTodayOffsetHours = $0 }
                )
            ) {
                ForEach(1...8, id: \.self) { hours in
                    Text(SmartSnoozeL10n.format("snooze.prefs.later_offset_value", localeCode: localeCode, Int64(hours)))
                        .tag(hours)
                }
            }
            .labelsHidden()
            .frame(width: 92)
        }
    }

    private func timeSlotPicker(
        label: String,
        minuteOfDay: Binding<Int>,
        rangeMinutes: ClosedRange<Int>
    ) -> some View {
        let options: [Int] = {
            var values = stride(from: rangeMinutes.lowerBound, through: rangeMinutes.upperBound, by: 30).map { $0 }
            let current = SmartSnoozeSchedulePrefs.clampMinuteOfDay(minuteOfDay.wrappedValue)
            if !values.contains(current) {
                values.append(current)
                values.sort()
            }
            return values
        }()

        return HStack(spacing: PlumeMetrics.space2) {
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Picker("", selection: minuteOfDay) {
                ForEach(options, id: \.self) { minute in
                    Text(SmartSnoozeSchedulePrefs.formatMinuteOfDay(minute))
                        .monospacedDigit()
                        .tag(minute)
                }
            }
            .labelsHidden()
            .frame(width: 92)
        }
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showPresetHoursEditor.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11, weight: .semibold))
                    Text(l("snooze.palette.preset_hours"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                    Image(systemName: showPresetHoursEditor ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(showPresetHoursEditor ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                        .fill(showPresetHoursEditor ? palette.accentAiSoft : Color.clear)
                )
            }
            .buttonStyle(PlumePressButtonStyle())

            Spacer(minLength: PlumeMetrics.space2)

            if showPresetHoursEditor {
                Button {
                    controller.resetSchedulePrefs()
                } label: {
                    Text(l("snooze.palette.reset_hours"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentPrimary)
                }
                .buttonStyle(PlumePressButtonStyle())
            } else {
                Text(l("snooze.palette.footer_hint"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceSubtle.opacity(0.6))
    }

    // MARK: - Actions

    private func closePalette() {
        PlumeMotion.perform(PlumeMotion.keyboard, reduceMotion: reduceMotion) {
            controller.dismiss()
        }
    }

    private func handleSubmit(resolution: SmartSnoozeResolution?, presets: [SmartSnoozePreset]) {
        if !trimmedQuery.isEmpty {
            if let resolution {
                controller.applySnooze(until: resolution.targetDate, store: store)
            }
            return
        }
        guard presets.indices.contains(selectedIndex) else { return }
        controller.applySnooze(until: presets[selectedIndex].targetDate, store: store)
    }
}
