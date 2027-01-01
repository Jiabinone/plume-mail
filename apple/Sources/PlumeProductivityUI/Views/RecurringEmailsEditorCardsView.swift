import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

struct RecurringComposeCardView: View {
    @Binding var draft: RecurringSchedule
    @Binding var toText: String
    @Binding var ccText: String
    @Binding var bccText: String
    let accounts: [AccountInfo]
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    private var selectedAccountTooltip: String {
        guard let account = accounts.first(where: { $0.id == draft.accountId }) else { return "" }
        return "\(account.displayName) (\(account.email.address))"
    }

    var body: some View {
        SettingsSectionCard(title: l("rec.section.compose")) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    labeledTextField(
                        l("rec.field.title"),
                        placeholder: l("rec.field.title_placeholder"),
                        text: $draft.title
                    )
                    .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 4) {
                        fieldLabel(l("rec.field.account"))
                        Picker("", selection: $draft.accountId) {
                            ForEach(accounts) { account in
                                Text("\(account.displayName) (\(account.email.address))")
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .tag(account.id)
                            }
                        }
                        .labelsHidden()
                        .frame(minWidth: 195, idealWidth: 220, maxWidth: 245)
                        .help(selectedAccountTooltip)
                    }
                }

                labeledTextField(l("rec.field.to"), placeholder: l("rec.field.to_placeholder"), text: $toText)

                HStack(spacing: PlumeMetrics.space2) {
                    labeledTextField(l("rec.field.cc"), placeholder: l("rec.field.cc_placeholder"), text: $ccText)
                    labeledTextField(l("rec.field.bcc"), placeholder: l("rec.field.bcc_placeholder"), text: $bccText)
                }

                labeledTextField(l("rec.field.subject"), placeholder: l("rec.field.subject_placeholder"), text: $draft.subject)

                VStack(alignment: .leading, spacing: 4) {
                    fieldLabel(l("rec.field.body"))
                    TextEditor(text: $draft.textBody)
                        .font(.system(size: 12.5))
                        .frame(minHeight: 74, maxHeight: 110)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                }
            }
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(palette.inkSecondary)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private func labeledTextField(_ title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            fieldLabel(title)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func l(_ key: String) -> String {
        RecurringEmailL10n.string(key, localeCode: localeCode)
    }
}

struct RecurringCadenceCardView: View {
    @Binding var draft: RecurringSchedule
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    private var timezoneChoices: [Int] {
        RecurringTimeFormatter.timezoneChoices(including: draft.tzOffsetMinutes)
    }

    var body: some View {
        SettingsSectionCard(title: l("rec.section.cadence")) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(alignment: .bottom, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 4) {
                        fieldLabel(l("rec.field.cadence"))
                        Picker("", selection: $draft.cadence) {
                            ForEach(RecurrenceCadence.allCases) { cadence in
                                Text(cadence.localizedTitle(localeCode: localeCode)).tag(cadence)
                            }
                        }
                        .labelsHidden()
                        .frame(minWidth: 165, maxWidth: 190)
                    }

                    if draft.cadence.usesWeekday {
                        VStack(alignment: .leading, spacing: 4) {
                            fieldLabel(l("rec.field.weekday"))
                            Picker("", selection: Binding(get: { draft.weekday ?? 1 }, set: { draft.weekday = $0 })) {
                                ForEach(1...7, id: \.self) { day in
                                    Text(RecurringEmailL10n.string("rec.weekday.\(day)", localeCode: localeCode)).tag(day)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 110)
                        }
                    }

                    if draft.cadence.usesDayOfMonth {
                        VStack(alignment: .leading, spacing: 4) {
                            fieldLabel(l("rec.field.day_of_month"))
                            Stepper(
                                value: Binding(get: { draft.dayOfMonth ?? 1 }, set: { draft.dayOfMonth = $0 }),
                                in: 1...31
                            ) {
                                Text("\(draft.dayOfMonth ?? 1)")
                                    .plumeFont(PlumeTypography.callout)
                                    .monospacedDigit()
                                    .frame(minWidth: 24, alignment: .trailing)
                            }
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }

                    Spacer(minLength: 0)
                }

                if draft.cadence.usesDayOfMonth {
                    Text(l("rec.field.day_of_month_hint"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(alignment: .bottom, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 4) {
                        fieldLabel(l("rec.field.hour"))
                        Picker("", selection: $draft.hour) {
                            ForEach(0..<24, id: \.self) { hour in
                                Text(String(format: "%02d", hour)).tag(hour)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 68)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        fieldLabel(l("rec.field.minute"))
                        Picker("", selection: $draft.minute) {
                            ForEach(0..<60, id: \.self) { minute in
                                Text(String(format: "%02d", minute)).tag(minute)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 68)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        fieldLabel(l("rec.field.timezone"))
                        Picker("", selection: $draft.tzOffsetMinutes) {
                            ForEach(timezoneChoices, id: \.self) { offset in
                                Text(RecurringTimeFormatter.formatUTCOffset(offset)).tag(offset)
                            }
                        }
                        .labelsHidden()
                        .frame(minWidth: 145, maxWidth: 175)
                    }

                    Spacer(minLength: 0)
                }

                SettingsRowDivider()

                HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("rec.field.enabled"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(RecurringTimeFormatter.enabledStatusHint(for: draft, localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: PlumeMetrics.space3)
                    Toggle("", isOn: $draft.enabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .accessibilityLabel(Text(verbatim: l("rec.field.enabled")))
                }
            }
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(palette.inkSecondary)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private func l(_ key: String) -> String {
        RecurringEmailL10n.string(key, localeCode: localeCode)
    }
}

struct RecurringLimitsAndPreviewCardView: View {
    let draft: RecurringSchedule
    @Binding var useEndDate: Bool
    @Binding var endDate: Date
    @Binding var useMaxRuns: Bool
    @Binding var maxRunsValue: Int
    let previewTimestamps: [Int64]
    let isLoadingPreview: Bool
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    var body: some View {
        SettingsSectionCard(title: l("rec.section.limits")) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                    Toggle(isOn: $useEndDate) {
                        Text(l("rec.field.enable_end_date"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .controlSize(.small)

                    Spacer(minLength: PlumeMetrics.space2)

                    if useEndDate {
                        DatePicker("", selection: $endDate, displayedComponents: [.date])
                            .labelsHidden()
                            .controlSize(.small)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .frame(minHeight: 24)

                HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                    Toggle(isOn: $useMaxRuns) {
                        Text(l("rec.field.enable_max_runs"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .controlSize(.small)

                    Spacer(minLength: PlumeMetrics.space2)

                    if useMaxRuns {
                        Stepper(value: $maxRunsValue, in: 1...500) {
                            Text("\(maxRunsValue)")
                                .plumeFont(PlumeTypography.callout)
                                .monospacedDigit()
                                .frame(minWidth: 34, alignment: .trailing)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .frame(minHeight: 24)

                if !draft.id.isEmpty {
                    Text(RecurringTimeFormatter.runCountSummary(for: draft, localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .monospacedDigit()
                }

                SettingsRowDivider()

                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(l("rec.section.preview"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                        if isLoadingPreview {
                            ProgressView().controlSize(.mini)
                        }
                    }

                    if previewTimestamps.isEmpty {
                        Text(l("rec.preview.empty"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        ForEach(Array(previewTimestamps.prefix(5).enumerated()), id: \.offset) { idx, ts in
                            HStack(spacing: 8) {
                                Text("\(idx + 1).")
                                    .plumeFont(PlumeTypography.timestamp)
                                    .monospacedDigit()
                                    .foregroundStyle(palette.inkTertiary)
                                    .frame(width: 16, alignment: .trailing)
                                Text(
                                    RecurringTimeFormatter.formatScheduledTimestamp(
                                        ts,
                                        tzOffsetMinutes: draft.tzOffsetMinutes,
                                        localeCode: localeCode
                                    )
                                )
                                .plumeFont(PlumeTypography.caption)
                                .monospacedDigit()
                                .foregroundStyle(palette.inkPrimary)
                                Spacer()
                            }
                        }
                    }
                }
            }
        }
    }

    private func l(_ key: String) -> String {
        RecurringEmailL10n.string(key, localeCode: localeCode)
    }
}

struct RecurringHistoryCardView: View {
    let runHistory: [RecurringRunEntry]
    let isLoadingRuns: Bool
    let tzOffsetMinutes: Int
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    var body: some View {
        SettingsSectionCard(title: RecurringEmailL10n.string("rec.section.history", localeCode: localeCode)) {
            if isLoadingRuns {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(RecurringEmailL10n.string("rec.history.loading", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
            } else if runHistory.isEmpty {
                Text(RecurringEmailL10n.string("rec.history.empty", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(runHistory.prefix(15)) { entry in
                        historyRow(entry)
                    }
                }
            }
        }
    }

    private func historyRow(_ entry: RecurringRunEntry) -> some View {
        let statusTint: Color = switch entry.status {
        case .enqueued: palette.accentSuccess
        case .manual: palette.accentPrimary
        case .skipped: palette.accentWarning
        }
        let formattedTs = RecurringTimeFormatter.formatScheduledTimestamp(
            entry.scheduledForTs,
            tzOffsetMinutes: tzOffsetMinutes,
            localeCode: localeCode
        )
        let scheduledLabel = RecurringEmailL10n.format(
            "rec.history.scheduled_for",
            localeCode: localeCode,
            formattedTs
        )

        return HStack(spacing: PlumeMetrics.space2) {
            Text(entry.status.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(statusTint)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(statusTint.opacity(palette.isDark ? 0.16 : 0.11)))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            Text(scheduledLabel)
                .plumeFont(PlumeTypography.caption)
                .monospacedDigit()
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(scheduledLabel)

            Spacer(minLength: PlumeMetrics.space2)

            if let oid = entry.outboxId {
                Text(RecurringEmailL10n.format("rec.history.outbox_id", localeCode: localeCode, String(oid.prefix(8))))
                    .plumeFont(PlumeTypography.timestamp)
                    .monospacedDigit()
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .help(oid)
            }
        }
    }
}

struct RecurringFooterActionBarView: View {
    let footerState: RecurringFooterState
    let onDelete: () -> Void
    let onTogglePause: () -> Void
    let onRunNow: () -> Void
    let onSave: () -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            if let validationMsg = footerState.validationMessage {
                HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.accentWarning)
                        .padding(.top, 1)
                    Text(validationMsg)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentWarning)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, 7)
                .background(palette.accentWarningSoft)

                Divider().overlay(palette.borderSubtle)
            }

            HStack(spacing: PlumeMetrics.space2) {
                ForEach(footerState.secondaryActions) { action in
                    Button(role: action.isDestructive ? .destructive : nil) {
                        switch action.kind {
                        case .delete: onDelete()
                        case .togglePause: onTogglePause()
                        case .runNow: onRunNow()
                        }
                    } label: {
                        Label(action.title, systemImage: action.systemImage)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(
                        SettingsActionButtonStyle(
                            variant: action.isDestructive ? .destructive : .secondary,
                            compact: true
                        )
                    )
                    .disabled(action.isDisabled)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button(action: onSave) {
                    Text(footerState.primaryAction.title)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(footerState.primaryAction.isDisabled)
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space3)
        }
    }
}
