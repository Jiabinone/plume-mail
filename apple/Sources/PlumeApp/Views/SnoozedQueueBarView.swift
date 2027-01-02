import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import PlumeTriageUI
import SwiftUI

/// Atelier Wake-Up Timeline bar shown at the top of `--view snoozed`.
/// Provides time-bucket filter pills with live counts, soonest-wake sort toggle,
/// and one-click Wake Now / +1d / +1w / Reschedule actions for the selected message.
struct SnoozedQueueBarView: View {
    @Bindable var store: AppStore
    let snoozedMessages: [MessageSummary]
    let counts: SnoozedQueueCounts
    @Binding var filter: SnoozedQueueFilter
    @Binding var sort: SnoozedQueueSort
    let selectedMessage: MessageSummary?
    let localeCode: String
    let onWakeNow: (MessageSummary) -> Void
    let onPushDays: (MessageSummary, Int) -> Void
    let onReschedule: (MessageSummary) -> Void
    let onOpenComposeDraft: (MessageSummary, String, String, TranslationTargetLanguage?, Bool) -> Void

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Namespace private var filterNamespace
    @State private var hoveredFilter: SnoozedQueueFilter? = nil
    @State var showAiDrawer: Bool = false
    @State var showAiStudioSheet: Bool = false
    @State var studioInitialMessageId: String? = nil
    @State var queueAuditResult: SnoozedAiQueueAuditResult? = nil
    @State var isAuditingQueue: Bool = false
    @State var queueAuditTask: Task<Void, Never>? = nil

    var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        VStack(alignment: .leading, spacing: 7) {
            filterSegmentedBar
            actionAndSortRow
            if showAiDrawer {
                aiReentryDrawerSection
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.top, PlumeMetrics.space2)
        .padding(.bottom, 2)
        .task(id: aiQueueAuditFingerprint) {
            triggerQueueAudit(forceRefresh: false)
        }
        .onDisappear {
            queueAuditTask?.cancel()
        }
        .sheet(isPresented: $showAiStudioSheet) {
            aiReentryStudioSheet
        }
    }

    // MARK: - Wake Bucket Segmented Pills

    private var filterSegmentedBar: some View {
        let filters = SnoozedQueueFilter.allCases
        let surface = PlumeMetrics.roundedShape(13)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 3) {
                ForEach(filters) { filterPillButton(for: $0) }
            }
            VStack(spacing: 2) {
                ForEach(SnoozedQueueBarPresentation.filterRows(for: filters), id: \.self) { row in
                    HStack(spacing: 3) {
                        ForEach(row) { filterPillButton(for: $0) }
                    }
                }
            }
        }
        .padding(2.5)
        .background(surface.fill(palette.surfaceSubtle))
        .overlay(
            surface.strokeBorder(
                palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .animation(
            PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
            value: filter
        )
    }

    private func filterPillButton(for item: SnoozedQueueFilter) -> some View {
        let isActive = filter == item
        let isHovered = hoveredFilter == item
        let count = counts.count(for: item)
        let tint = filterAccent(for: item)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                filter = item
            }
        } label: {
            HStack(spacing: 3.5) {
                Text(item.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(
                        isActive
                            ? palette.inkPrimary
                            : (isHovered ? palette.inkPrimary : palette.inkSecondary)
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if count > 0 || item == .all {
                    Text(count > 99 ? "99+" : "\(count)")
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(
                            isActive || (item == .wakingToday && count > 0)
                                ? tint
                                : palette.inkTertiary
                        )
                        .padding(.horizontal, 4)
                        .padding(.vertical, 0.5)
                        .background {
                            if isActive || (item == .wakingToday && count > 0) {
                                Capsule().fill(tint.opacity(palette.isDark ? 0.18 : 0.12))
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 22)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background {
                if isActive {
                    Capsule()
                        .fill(palette.surfaceCardElevated)
                        .overlay(
                            Capsule().fill(tint.opacity(palette.isDark ? 0.10 : 0.06))
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                tint.opacity(palette.isDark ? 0.34 : 0.22),
                                lineWidth: 0.75
                            )
                        )
                        .matchedGeometryEffect(id: "snoozedFilterPill", in: filterNamespace)
                } else if isHovered {
                    Capsule().fill(palette.surfaceHover)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .onHover { hovering in
            hoveredFilter = hovering ? item : (hoveredFilter == item ? nil : hoveredFilter)
        }
        .accessibilityLabel(item.localizedTitle(localeCode: localeCode))
        .accessibilityValue(Text("\(count)"))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    // MARK: - Selected Actions & Sort Toggle Row

    @ViewBuilder
    private var actionAndSortRow: some View {
        if let msg = selectedMessage, let snoozeTs = msg.snoozeUntilTs {
            let bucket = SnoozedQueueEngine.classify(snoozeUntilTs: snoozeTs)
            let bucketColor = bucketAccent(for: bucket)
            let bucketSoft = bucketSoftFill(for: bucket)
            let countdownText = SnoozedQueueEngine.wakeCountdownLabel(
                snoozeUntilTs: snoozeTs,
                localeCode: localeCode
            )

            ViewThatFits(in: .horizontal) {
                selectedActionRow(
                    msg: msg,
                    bucketColor: bucketColor,
                    bucketSoft: bucketSoft,
                    countdownText: countdownText,
                    compactReschedule: false
                )
                selectedActionRow(
                    msg: msg,
                    bucketColor: bucketColor,
                    bucketSoft: bucketSoft,
                    countdownText: countdownText,
                    compactReschedule: true
                )
                selectedActionRows(
                    msg: msg,
                    bucketColor: bucketColor,
                    bucketSoft: bucketSoft,
                    countdownText: countdownText
                )
            }
        } else if counts.count(for: filter) > 0 || !snoozedMessages.isEmpty {
            HStack(spacing: 6) {
                Text(SnoozedQueueL10n.string("snoozed.queue.select_hint", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)

                Spacer(minLength: 4)

                aiReentryTriggerPill
                ViewThatFits(in: .horizontal) {
                    sortToggleButton(compact: false)
                    sortToggleButton(compact: true)
                }
            }
        }
    }

    private func selectedActionRows(
        msg: MessageSummary,
        bucketColor: Color,
        bucketSoft: Color,
        countdownText: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                countdownBadge(text: countdownText, color: bucketColor, soft: bucketSoft)
                Spacer(minLength: 4)
                aiReentryTriggerPill
                sortToggleButton(compact: true)
            }
            HStack(spacing: 4) {
                wakeNowButton(msg)
                pushButton(msg, days: 1)
                pushButton(msg, days: 7)
                ViewThatFits(in: .horizontal) {
                    rescheduleButton(for: msg, compact: false)
                    rescheduleButton(for: msg, compact: true)
                }
            }
        }
    }

    private func selectedActionRow(
        msg: MessageSummary,
        bucketColor: Color,
        bucketSoft: Color,
        countdownText: String,
        compactReschedule: Bool
    ) -> some View {
        HStack(spacing: 4) {
            countdownBadge(text: countdownText, color: bucketColor, soft: bucketSoft)

            Spacer(minLength: 2)

            wakeNowButton(msg)
            pushButton(msg, days: 1)
            pushButton(msg, days: 7)

            rescheduleButton(for: msg, compact: compactReschedule)

            aiReentryTriggerPill
            sortToggleButton(compact: true)
        }
    }

    private func countdownBadge(text: String, color: Color, soft: Color) -> some View {
        HStack(spacing: 3.5) {
            Circle().fill(color).frame(width: 5.5, height: 5.5)
            Text(text)
                .font(.system(size: 10.5, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(soft))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func wakeNowButton(_ msg: MessageSummary) -> some View {
        compactActionPill(
            title: SnoozedQueueL10n.string("snoozed.queue.action.wake_now", localeCode: localeCode),
            help: SnoozedQueueL10n.string("snoozed.queue.action.wake_now_help", localeCode: localeCode),
            foreground: palette.accentPrimary,
            background: palette.accentPrimarySoft,
            border: palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24)
        ) { onWakeNow(msg) }
    }

    private func pushButton(_ msg: MessageSummary, days: Int) -> some View {
        let isDay = days == 1
        return compactActionPill(
            title: SnoozedQueueL10n.string(isDay ? "snoozed.queue.action.push_1d" : "snoozed.queue.action.push_1w", localeCode: localeCode),
            help: SnoozedQueueL10n.string(isDay ? "snoozed.queue.action.push_1d_full" : "snoozed.queue.action.push_1w_full", localeCode: localeCode),
            foreground: palette.inkPrimary,
            background: palette.surfaceSubtle,
            border: palette.borderSubtle
        ) { onPushDays(msg, days) }
    }

    private func rescheduleButton(for msg: MessageSummary, compact: Bool) -> some View {
        let title = SnoozedQueueL10n.string("snoozed.queue.action.reschedule", localeCode: localeCode)
        let helpText = SnoozedQueueL10n.string("snoozed.queue.action.reschedule_help", localeCode: localeCode)
        return Button {
            onReschedule(msg)
        } label: {
            HStack(spacing: 3) {
                if compact {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 10, weight: .semibold))
                } else {
                    Text(title)
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(palette.accentAiSoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentAi.opacity(palette.isDark ? 0.34 : 0.24),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help("\(title) — \(helpText)")
        .accessibilityLabel(title)
    }

    private func compactActionPill(
        title: String,
        help: String,
        foreground: Color,
        background: Color,
        border: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(foreground)
                .lineLimit(1)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(background))
                .overlay(Capsule().strokeBorder(border, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(help)
        .accessibilityLabel(help)
    }

    private func sortToggleButton(compact: Bool) -> some View {
        let isSoonest = sort == .soonestWake
        let title = sort.localizedTitle(localeCode: localeCode)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                sort = isSoonest ? .newestReceived : .soonestWake
            }
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 9.5, weight: .semibold))
                if !compact {
                    Text(title)
                        .font(.system(size: 10.5, weight: .medium))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isSoonest ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, compact ? 6.5 : 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(isSoonest ? palette.accentAiSoft : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    isSoonest ? palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help("\(SnoozedQueueL10n.string("snoozed.queue.sort.tooltip", localeCode: localeCode)): \(title)")
        .accessibilityLabel("\(SnoozedQueueL10n.string("snoozed.queue.sort.tooltip", localeCode: localeCode)): \(title)")
    }

    private func filterAccent(for filter: SnoozedQueueFilter) -> Color {
        switch filter {
        case .all: palette.inkPrimary
        case .wakingToday: palette.accentWarning
        case .tomorrow: palette.accentAi
        case .thisWeek: palette.accentPrimary
        case .later: palette.inkSecondary
        }
    }

    private func bucketAccent(for bucket: SnoozedQueueBucket) -> Color {
        switch bucket {
        case .wakingToday: palette.accentWarning
        case .tomorrow: palette.accentAi
        case .thisWeek: palette.accentPrimary
        case .later: palette.inkSecondary
        }
    }

    private func bucketSoftFill(for bucket: SnoozedQueueBucket) -> Color {
        switch bucket {
        case .wakingToday: palette.accentWarningSoft
        case .tomorrow: palette.accentAiSoft
        case .thisWeek: palette.accentPrimarySoft
        case .later: palette.surfaceSubtle
        }
    }
}

// MARK: - MessageListView Snoozed Queue Bar Wiring

extension MessageListView {
    var snoozedQueueBar: some View {
        let snoozed = store.messages.filter { $0.snoozeUntilTs != nil }
        return SnoozedQueueBarView(
            store: store,
            snoozedMessages: snoozed,
            counts: SnoozedQueueEngine.counts(store.messages),
            filter: $snoozedFilter,
            sort: $snoozedSort,
            selectedMessage: store.selectedMessages.first(where: { $0.snoozeUntilTs != nil }),
            localeCode: store.effectiveLocaleCode,
            onWakeNow: { msg in
                Task { await store.unsnoozeMessage(msg) }
            },
            onPushDays: { msg, days in
                pushSnooze(msg, days: days)
            },
            onReschedule: { msg in
                SmartSnoozeController.shared.open(for: [msg])
            },
            onOpenComposeDraft: { msg, subject, body, targetLanguage, wakeAfterOpen in
                openSnoozedAiCompose(
                    msg,
                    subject: subject,
                    body: body,
                    targetLanguage: targetLanguage,
                    wakeAfterOpen: wakeAfterOpen
                )
            }
        )
    }

    func pushSnooze(_ msg: MessageSummary, days: Int) {
        let nextTs = SnoozedQueueEngine.nextPushTimestamp(from: msg.snoozeUntilTs, days: days)
        let targetDate = Date(timeIntervalSince1970: TimeInterval(nextTs))
        Task { await store.snoozeMessage(msg, until: targetDate) }
    }
}
