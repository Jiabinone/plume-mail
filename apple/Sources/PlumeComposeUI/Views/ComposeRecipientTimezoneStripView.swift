import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

/// Compact, zero-intrusion recipient timezone & polite-send radar mounted under the compose identity banner.
/// Collapses to zero height when no cross-timezone recipients are detected (unless in `--demo` mode).
package struct ComposeRecipientTimezoneStripView: View {
    package let to: String
    package let cc: String
    package let bcc: String
    package let localeCode: String
    package let isDemoMode: Bool
    package let onScheduleAt: (Date) -> Void
    package let onApplyDemoRecipients: ((String) -> Void)?
    package let store: AppStore?
    package let composeSubject: String
    package let composeBody: String
    package let onInsertCourtesyNote: ((String, ComposeTimezonePlacement) -> Void)?

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var tzStore: RecipientTimezoneStore
    @State var storeRevision: Int = 0
    @State private var showAdvisorPopover: Bool = false
    @State private var selectedDomainScopeByEmail: [String: Bool] = [:]
    @State var nowTick: Date = Date()
    @State var showAiEtiquetteDrawer: Bool = false
    @State var showAiEtiquetteStudio: Bool = false
    @State var aiState = ComposeTimezoneAiSessionState()

    package init(
        to: String, cc: String, bcc: String, localeCode: String, isDemoMode: Bool,
        onScheduleAt: @escaping (Date) -> Void,
        onApplyDemoRecipients: ((String) -> Void)? = nil,
        store: AppStore? = nil, composeSubject: String = "", composeBody: String = "",
        onInsertCourtesyNote: ((String, ComposeTimezonePlacement) -> Void)? = nil
    ) {
        self.to = to; self.cc = cc; self.bcc = bcc; self.localeCode = localeCode; self.isDemoMode = isDemoMode
        self.onScheduleAt = onScheduleAt; self.onApplyDemoRecipients = onApplyDemoRecipients
        self.store = store; self.composeSubject = composeSubject; self.composeBody = composeBody
        self.onInsertCourtesyNote = onInsertCourtesyNote
        _tzStore = State(initialValue: RecipientTimezoneStore(isDemoMode: isDemoMode))
    }

    var evaluation: RecipientTimezoneEvaluation {
        _ = storeRevision
        return RecipientTimezoneEngine.evaluate(
            to: to,
            cc: cc,
            bcc: bcc,
            overrides: tzStore.overridesMap(),
            now: nowTick
        )
    }

    package var body: some View {
        let eval = evaluation
        Group {
            if !eval.groups.isEmpty || showAdvisorPopover || showAiEtiquetteDrawer {
                VStack(alignment: .leading, spacing: 6) {
                    activeStrip(eval)
                    aiEtiquetteDrawerContainer(eval)
                }
                .padding(.bottom, 6)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
        .popover(isPresented: $showAdvisorPopover, arrowEdge: .bottom) {
            advisorPopoverContent(eval)
        }
        .sheet(isPresented: $showAiEtiquetteStudio) {
            aiEtiquetteStudioSheet(eval)
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled else { break }
                nowTick = Date()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: RecipientTimezoneStore.didChangeNotification)) { _ in
            storeRevision += 1
        }
    }

    // MARK: - Active Single-Line Capsule Strip

    @ViewBuilder
    private func activeStrip(_ eval: RecipientTimezoneEvaluation) -> some View {
        HStack(spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    ForEach(eval.groups) { group in
                        groupCapsule(group, compact: false)
                    }
                }
                .padding(.vertical, 1)

                HStack(spacing: 4) {
                    ForEach(eval.groups) { group in
                        groupCapsule(group, compact: true)
                    }
                }
                .padding(.vertical, 1)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(eval.groups) { group in
                            groupCapsule(group, compact: true)
                        }
                    }
                    .padding(.vertical, 1)
                    .padding(.trailing, 14)
                }
                .mask(
                    HStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(
                            colors: [.black, .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 18)
                    }
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let suggestion = eval.suggestion {
                scheduleSuggestionCapsule(suggestion)
                    .layoutPriority(1)
            }
            aiEtiquetteTriggerButton(eval).layoutPriority(1)
        }
    }

    private func stripDayOffsetLabel(_ offset: RecipientDayOffset) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        switch offset {
        case .yesterday: return isZh ? "昨" : "-1d"
        case .today: return ""
        case .tomorrow: return isZh ? "明" : "+1d"
        }
    }

    private func compactCityName(for timeZone: TimeZone) -> String {
        let full = RecipientTimezoneEngine.shortCityName(for: timeZone, localeCode: localeCode)
        switch timeZone.identifier {
        case "America/Los_Angeles": return AppLanguage.from(code: localeCode) == .zhHans ? full : "SF"
        case "America/New_York": return AppLanguage.from(code: localeCode) == .zhHans ? full : "NYC"
        case "Asia/Singapore": return AppLanguage.from(code: localeCode) == .zhHans ? full : "SG"
        case "Asia/Hong_Kong": return AppLanguage.from(code: localeCode) == .zhHans ? full : "HK"
        default: return full
        }
    }

    @ViewBuilder
    private func groupCapsule(_ group: RecipientTimezoneStripGroup, compact: Bool = false) -> some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
        let city = compact
            ? compactCityName(for: group.timeZone)
            : RecipientTimezoneEngine.shortCityName(for: group.timeZone, localeCode: localeCode)
        let dotColor = statusColor(group.courtesyStatus)
        let statusText = RecipientTimezoneL10n.statusLabel(group.courtesyStatus, localeCode: localeCode)
        let isEstimated = group.confidence == .estimated
        let strokeColor = group.courtesyStatus.needsCourtesyHint
            ? dotColor.opacity(palette.isDark ? 0.42 : 0.32)
            : palette.borderStrong.opacity(palette.isDark ? 0.68 : 0.55)

        Button {
            showAdvisorPopover.toggle()
        } label: {
            HStack(spacing: compact ? 3.5 : 4.5) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6, height: 6)

                Text(city)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Text(group.localTimeFormatted)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(group.courtesyStatus.needsCourtesyHint ? dotColor : palette.inkSecondary)

                if group.dayOffset != .today {
                    Text(stripDayOffsetLabel(group.dayOffset))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                }

                if group.count > 1 {
                    Text(RecipientTimezoneL10n.format("tz.strip.count_fmt", localeCode: localeCode, Int64(group.count)))
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
                                .fill(palette.surfaceCard)
                        )
                }

                if isEstimated && !compact {
                    Text(RecipientTimezoneL10n.string("tz.strip.estimated_badge", localeCode: localeCode))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                }
            }
            .padding(.horizontal, compact ? 6.5 : 7.5)
            .padding(.vertical, 3)
            .background(
                pillShape.fill(
                    group.courtesyStatus.needsCourtesyHint
                        ? dotColor.opacity(palette.isDark ? 0.14 : 0.08)
                        : palette.surfaceSubtle
                )
            )
            .overlay(
                pillShape.stroke(
                    strokeColor,
                    style: isEstimated
                        ? StrokeStyle(lineWidth: 1, dash: [3, 2])
                        : StrokeStyle(lineWidth: 1)
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .fixedSize()
        .help(RecipientTimezoneL10n.string("tz.strip.pill_help", localeCode: localeCode))
        .accessibilityLabel(
            RecipientTimezoneL10n.format(
                "tz.a11y.pill_fmt",
                localeCode: localeCode,
                city,
                group.localTimeFormatted,
                statusText
            )
        )
    }

    @ViewBuilder
    private func scheduleSuggestionCapsule(_ suggestion: PoliteSendSuggestion) -> some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
        let formattedDate = RecipientTimezoneL10n.formatSuggestedDate(suggestion.targetDate, localeCode: localeCode)
        let labelText = RecipientTimezoneL10n.format("tz.strip.schedule_cta_fmt", localeCode: localeCode, formattedDate)

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                onScheduleAt(suggestion.targetDate)
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 11, weight: .semibold))
                Text(labelText)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkOnAccent)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(pillShape.fill(palette.accentPrimary))
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(RecipientTimezoneL10n.string("tz.strip.schedule_help", localeCode: localeCode))
        .accessibilityLabel(
            RecipientTimezoneL10n.format("tz.a11y.schedule_fmt", localeCode: localeCode, formattedDate)
        )
    }

    // MARK: - 360pt Atelier Advisor Popover

    @ViewBuilder
    private func advisorPopoverContent(_ eval: RecipientTimezoneEvaluation) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            popoverHeader

            if eval.entries.isEmpty {
                emptyPopoverState
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        ForEach(eval.entries) { entry in
                            entryCard(entry)
                        }
                    }
                }
                .frame(maxHeight: 280)

                popoverFooter(eval)
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 360)
        .background(palette.surfaceCard)
    }

    private var popoverHeader: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Image(systemName: "globe.asia.australia.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(RecipientTimezoneL10n.string("tz.popover.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                Text(RecipientTimezoneL10n.string("tz.popover.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if isDemoMode {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        applyDemoSample()
                    }
                } label: {
                    Text(RecipientTimezoneL10n.string("tz.popover.load_demo", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentPrimarySoft)
                        )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .fixedSize()
            }
        }
    }

    private var emptyPopoverState: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(RecipientTimezoneL10n.string("tz.popover.empty_title", localeCode: localeCode))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)

            Text(RecipientTimezoneL10n.string("tz.popover.empty_hint", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
    }

    @ViewBuilder
    private func entryCard(_ entry: RecipientTimezoneEntry) -> some View {
        let dotColor = statusColor(entry.courtesyStatus)
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let isDomainScope = selectedDomainScopeByEmail[entry.email] ?? true
        let city = RecipientTimezoneEngine.shortCityName(for: entry.timeZone, localeCode: localeCode)
        let offsetText = RecipientTimezoneEngine.formatRelativeOffset(
            minutes: entry.offsetMinutesFromLocal,
            localeCode: localeCode
        )

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 7, height: 7)

                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.displayLabel)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        Text(entry.email)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Text("·")
                            .foregroundStyle(palette.inkTertiary)

                        Text(RecipientTimezoneL10n.confidenceLabel(entry.confidence, localeCode: localeCode))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(
                                entry.confidence == .confirmed ? palette.accentPrimary : palette.inkTertiary
                            )
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                VStack(alignment: .trailing, spacing: 1) {
                    HStack(spacing: 4) {
                        if entry.dayOffset != .today {
                            Text(RecipientTimezoneL10n.dayOffsetLabel(entry.dayOffset, localeCode: localeCode))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(palette.inkSecondary)
                        }
                        Text(entry.localTimeFormatted)
                            .plumeFont(PlumeTypography.cardTitle)
                            .monospacedDigit()
                            .foregroundStyle(entry.courtesyStatus.needsCourtesyHint ? dotColor : palette.inkPrimary)
                    }

                    Text("\(city) · \(offsetText)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
            }

            workdayTimelineBar(entry: entry, dotColor: dotColor)

            HStack(spacing: 6) {
                scopeToggle(entry: entry, isDomainScope: isDomainScope)

                timezonePicker(entry: entry, isDomainScope: isDomainScope)

                if let matchedKey = entry.matchedOverrideKey {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            tzStore.removeOverride(scopeKey: matchedKey)
                            storeRevision += 1
                        }
                    } label: {
                        Text(RecipientTimezoneL10n.string("tz.popover.reset_override", localeCode: localeCode))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 3.5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.surfaceCard)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
                            )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.95))
                    .focusEffectDisabled()
                    .fixedSize()
                    .help(RecipientTimezoneL10n.string("tz.popover.reset_help", localeCode: localeCode))
                }
            }
        }
        .padding(9)
        .background(cardShape.fill(palette.surfaceSubtle))
        .overlay(
            cardShape.strokeBorder(
                entry.courtesyStatus.needsCourtesyHint
                    ? dotColor.opacity(palette.isDark ? 0.30 : 0.22)
                    : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }

    @ViewBuilder
    private func workdayTimelineBar(entry: RecipientTimezoneEntry, dotColor: Color) -> some View {
        let isWeekend = entry.courtesyStatus == .weekend
        let minuteFraction = localDayFraction(for: entry.timeZone)

        VStack(alignment: .leading, spacing: 3) {
            GeometryReader { geo in
                let width = max(geo.size.width, 1)
                let workStart = width * (9.0 / 24.0)
                let workWidth = width * (9.0 / 24.0) // 09:00..18:00
                let eveningStart = width * (18.0 / 24.0)
                let eveningWidth = width * (3.0 / 24.0) // 18:00..21:00
                let markerX = min(max(width * minuteFraction - 1.5, 0), width - 3)

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(palette.surfaceCard)
                        .frame(height: 6)

                    Rectangle()
                        .fill(
                            isWeekend
                                ? palette.inkTertiary.opacity(0.22)
                                : palette.accentSuccess.opacity(palette.isDark ? 0.62 : 0.55)
                        )
                        .frame(width: workWidth, height: 6)
                        .offset(x: workStart)

                    Rectangle()
                        .fill(
                            isWeekend
                                ? palette.inkTertiary.opacity(0.14)
                                : palette.accentWarning.opacity(palette.isDark ? 0.40 : 0.34)
                        )
                        .frame(width: eveningWidth, height: 6)
                        .offset(x: eveningStart)

                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(dotColor)
                        .frame(width: 3, height: 11)
                        .offset(x: markerX)
                        .animation(
                            reduceMotion ? nil : PlumeMotion.snappy,
                            value: markerX
                        )
                }
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            }
            .frame(height: 11)

            HStack {
                Text("00")
                Spacer()
                Text("09")
                Spacer()
                Text("18")
                Spacer()
                Text("24")
            }
            .font(.system(size: 9, weight: .regular).monospacedDigit())
            .foregroundStyle(palette.inkTertiary)
        }
    }

    @ViewBuilder
    private func scopeToggle(entry: RecipientTimezoneEntry, isDomainScope: Bool) -> some View {
        let binding = Binding<Bool>(
            get: { selectedDomainScopeByEmail[entry.email] ?? true },
            set: { selectedDomainScopeByEmail[entry.email] = $0 }
        )

        Picker("", selection: binding) {
            Text(RecipientTimezoneL10n.string("tz.popover.scope_email", localeCode: localeCode))
                .tag(false)
            Text(RecipientTimezoneL10n.format("tz.popover.scope_domain", localeCode: localeCode, entry.domain))
                .tag(true)
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .controlSize(.small)
        .frame(maxWidth: 136, alignment: .leading)
    }

    @ViewBuilder
    private func timezonePicker(entry: RecipientTimezoneEntry, isDomainScope: Bool) -> some View {
        let binding = Binding<String>(
            get: { entry.timeZoneId },
            set: { newTzId in
                let targetKey = isDomainScope ? entry.domain : entry.email
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    tzStore.setOverride(
                        emailOrDomain: targetKey,
                        isDomain: isDomainScope,
                        timeZoneId: newTzId
                    )
                    storeRevision += 1
                }
            }
        )

        let hasCurated = RecipientTimezonePreset.preset(for: entry.timeZoneId) != nil

        Picker("", selection: binding) {
            if !hasCurated {
                Text(RecipientTimezoneEngine.shortCityName(for: entry.timeZone, localeCode: localeCode))
                    .tag(entry.timeZoneId)
            }
            ForEach(RecipientTimezonePreset.curated) { preset in
                Text(RecipientTimezoneL10n.string(preset.l10nKey, localeCode: localeCode))
                    .tag(preset.timeZoneId)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .controlSize(.small)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func popoverFooter(_ eval: RecipientTimezoneEvaluation) -> some View {
        if let suggestion = eval.suggestion {
            let formattedDate = RecipientTimezoneL10n.formatSuggestedDate(suggestion.targetDate, localeCode: localeCode)
            VStack(alignment: .leading, spacing: 6) {
                Text(
                    RecipientTimezoneL10n.format(
                        "tz.popover.impacted_fmt",
                        localeCode: localeCode,
                        Int64(suggestion.impactedCount),
                        RecipientTimezoneL10n.string(suggestion.reasonKey, localeCode: localeCode)
                    )
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onScheduleAt(suggestion.targetDate)
                        showAdvisorPopover = false
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 12, weight: .semibold))
                        Text(
                            RecipientTimezoneL10n.format(
                                "tz.popover.schedule_primary_fmt",
                                localeCode: localeCode,
                                formattedDate
                            )
                        )
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimary)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
                .focusEffectDisabled()
            }
        } else {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentSuccess)
                Text(RecipientTimezoneL10n.string("tz.popover.all_good", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentSuccessSoft)
            )
        }
    }

    // MARK: - Helpers

    private func applyDemoSample() {
        tzStore.applyDemoSeedOverrides(now: nowTick)
        let sampleLine = RecipientTimezoneEngine.demoRecipientLine(localeCode: localeCode)
        onApplyDemoRecipients?(sampleLine)
        storeRevision += 1
    }

    private func localDayFraction(for timeZone: TimeZone) -> Double {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let comps = cal.dateComponents([.hour, .minute], from: nowTick)
        let totalMinutes = Double((comps.hour ?? 0) * 60 + (comps.minute ?? 0))
        return min(max(totalMinutes / 1440.0, 0.0), 1.0)
    }

    private func statusColor(_ status: RecipientCourtesyStatus) -> Color {
        switch status {
        case .workingHours:
            return palette.accentSuccess
        case .earlyEvening:
            return palette.accentWarning
        case .quietHours:
            return palette.accentPrimary
        case .weekend:
            return palette.inkTertiary
        }
    }
}

/// Compact demo trigger mounted inline on the trailing side of the `From:` row so
/// `--demo` mode adds zero extra vertical height before recipients are populated.
package struct ComposeTimezoneDemoPillButton: View {
    package let to: String
    package let cc: String
    package let bcc: String
    package let localeCode: String
    package let isDemoMode: Bool
    package let onApplyDemoRecipients: (String) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tzStore: RecipientTimezoneStore
    @State private var storeRevision: Int = 0

    package init(
        to: String,
        cc: String,
        bcc: String,
        localeCode: String,
        isDemoMode: Bool,
        onApplyDemoRecipients: @escaping (String) -> Void
    ) {
        self.to = to
        self.cc = cc
        self.bcc = bcc
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self.onApplyDemoRecipients = onApplyDemoRecipients
        _tzStore = State(initialValue: RecipientTimezoneStore(isDemoMode: isDemoMode))
    }

    private var hasDetectedGroups: Bool {
        _ = storeRevision
        return !RecipientTimezoneEngine.evaluate(
            to: to,
            cc: cc,
            bcc: bcc,
            overrides: tzStore.overridesMap(),
            now: Date()
        ).groups.isEmpty
    }

    package var body: some View {
        Group {
            if isDemoMode && !hasDetectedGroups {
                let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        tzStore.applyDemoSeedOverrides(now: Date())
                        onApplyDemoRecipients(RecipientTimezoneEngine.demoRecipientLine(localeCode: localeCode))
                        storeRevision += 1
                    }
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: "clock.badge.questionmark")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)

                        Text(RecipientTimezoneL10n.string("tz.strip.demo_pill", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 3.5)
                    .background(pillShape.fill(palette.surfaceSubtle))
                    .overlay(
                        pillShape.strokeBorder(
                            palette.accentPrimary.opacity(palette.isDark ? 0.30 : 0.22),
                            lineWidth: 1
                        )
                    )
                    .contentShape(pillShape)
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
                .fixedSize()
                .help(RecipientTimezoneL10n.string("tz.strip.demo_pill_help", localeCode: localeCode))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: RecipientTimezoneStore.didChangeNotification)) { _ in
            storeRevision += 1
        }
    }
}
