import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeMeetingTimesPopoverView {
    // MARK: - AI Cross-Timezone Strategist Computed Helpers

    var inferredRecipientTimeZones: [TimeZone] {
        let overrides = timezoneStore.overridesMap()
        return ComposeMeetingSlotsAiEngine.inferRecipientTimeZones(
            to: store.composeState.to,
            cc: store.composeState.cc,
            bcc: store.composeState.bcc,
            overrides: overrides,
            localTimeZone: primaryTimeZone
        )
    }

    var effectiveComparisonTimeZone: TimeZone? {
        secondaryTimeZone ?? inferredRecipientTimeZones.first
    }

    var comparisonTimeZoneLabel: String? {
        guard let tz = effectiveComparisonTimeZone, tz != primaryTimeZone else { return nil }
        return ComposeMeetingTimesEngine.shortTimeZoneLabel(for: tz, at: anchorDate)
    }

    var rankedSlots: [RankedMeetingSlot] {
        ComposeMeetingSlotsAiEngine.rankSlots(
            slots: openSlots,
            primaryTimeZone: primaryTimeZone,
            secondaryTimeZone: secondaryTimeZone,
            inferredRecipientTimeZones: inferredRecipientTimeZones,
            localeCode: localeCode
        )
    }

    // MARK: - AI Strategist Strip & Sheet Host

    var aiStrategistDrawerStrip: some View {
        ComposeMeetingSlotsAiDrawerView(
            rankedSlots: rankedSlots,
            selectedSlotIds: selectedSlotIds,
            comparisonTimeZoneLabel: comparisonTimeZoneLabel,
            localeCode: localeCode,
            onPickGolden: { pickGoldenSlots() },
            onOpenStudio: { showAiProposalStudio = true }
        )
    }

    var aiStrategistSheetContent: some View {
        ComposeMeetingSlotsAiSheetView(
            store: store,
            openSlots: openSlots,
            selectedSlotIds: $selectedSlotIds,
            primaryTimeZone: primaryTimeZone,
            secondaryTimeZoneId: $config.secondaryTimeZoneId,
            inferredRecipientTimeZones: inferredRecipientTimeZones,
            anchorDate: anchorDate,
            isDemoActive: isDemoActive,
            onInsertProposal: { text in
                onInsert(text)
            }
        )
        .plumeThemeScope()
    }

    // MARK: - Extracted Footer Actions

    var footerActions: some View {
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
                showAiProposalStudio = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(ComposeMeetingSlotsAiL10n.string("meeting_slots_ai.action.open_studio", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(pillShape.fill(palette.accentAiSoft))
                .overlay(pillShape.strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()
            .disabled(openSlots.isEmpty)
            .opacity(openSlots.isEmpty ? 0.45 : 1)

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

    // MARK: - Actions & Pasteboard

    func pickGoldenSlots() {
        let picked = ComposeMeetingSlotsAiEngine.pickGoldenSlots(
            from: rankedSlots,
            maxCount: 3,
            primaryTimeZone: primaryTimeZone
        )
        selectedSlotIds = Set(picked.map(\.slotId))
    }

    func reloadCalendarAndSlots() async {
        anchorDate = Date()
        await calendarService.loadAvailability(
            anchorDate: anchorDate,
            daysAhead: config.daysAhead,
            isDemoMode: isDemoActive
        )
        recomputeOpenSlots()
    }

    func recomputeOpenSlots() {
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

    func copyPreviewToPasteboard() {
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
