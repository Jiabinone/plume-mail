import AppKit
import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI
import UniformTypeIdentifiers

package struct ComposeCalendarInviteButton: View {
    @Bindable package var store: AppStore
    package let isMarkdown: Bool
    package let onDraftMutated: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showSheet: Bool = false


    package init(
        store: AppStore,
        isMarkdown: Bool,
        onDraftMutated: @escaping () -> Void
    ) {
        self.store = store
        self.isMarkdown = isMarkdown
        self.onDraftMutated = onDraftMutated
    }
    package var body: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let helpText = ComposeCalendarInviteL10n.string("cal_invite.toolbar.help", localeCode: store.effectiveLocaleCode)

        Button { showSheet = true } label: {
            Image(systemName: "calendar")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(showSheet ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(pillShape.fill(showSheet ? palette.accentPrimarySoft : palette.surfaceSubtle))
                .overlay(
                    pillShape.strokeBorder(
                        showSheet ? palette.accentPrimary.opacity(0.32) : palette.borderStrong.opacity(0.72),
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
        .sheet(isPresented: $showSheet) {
            ComposeCalendarInviteSheetView(store: store, isMarkdown: isMarkdown, onDraftMutated: onDraftMutated)
                .plumeThemeScope()
        }
    }
}

struct ComposeCalendarInviteSheetView: View {
    private enum PreviewMode: String, CaseIterable, Identifiable {
        case summary, rawIcs
        var id: String { rawValue }
    }

    @Bindable var store: AppStore
    let isMarkdown: Bool
    let onDraftMutated: () -> Void

    @Environment(\.dismiss) var dismiss
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var prefsStore: ComposeCalendarInvitePreferencesStore
    @State var draft: CalendarInviteDraft
    @State private var previewMode: PreviewMode = .summary
    @State private var appendSummaryToBody: Bool = true
    @State private var newAttendeeInput: String = ""
    @State private var attendeeError: String? = nil
    @State var actionFeedback: String? = nil
    @State var actionError: String? = nil
    @State private var copiedIcs: Bool = false
    @State private var feedbackTask: Task<Void, Never>? = nil
    @State private var previewUid: String = UUID().uuidString
    @State private var previewTimestamp: Date = Date()

    @State var showAiArchitectDrawer: Bool = false
    @State var aiPromptText: String = ""
    @State var aiTargetLanguage: TranslationTargetLanguage = .en
    @State var aiSecondaryLanguage: TranslationTargetLanguage = .zhHans
    @State var aiLayout: CalendarInviteAiLanguageLayout = .bilingualDual
    @State var aiTone: CalendarInviteAiTone = .executive
    @State var aiPlan: CalendarInviteAiPlan? = nil
    @State var isRunningAiArchitect: Bool = false
    @State var aiErrorMessage: String? = nil
    @State var undoDraftSnapshot: CalendarInviteDraft? = nil
    @State var showBilingualVerifySheet: Bool = false
    @State var aiArchitectTask: Task<Void, Never>? = nil

    init(store: AppStore, isMarkdown: Bool, onDraftMutated: @escaping () -> Void) {
        self.store = store
        self.isMarkdown = isMarkdown
        self.onDraftMutated = onDraftMutated
        let demoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        let prefs = ComposeCalendarInvitePreferencesStore(isDemoMode: demoActive)
        let loadedPrefs = prefs.loadPreferences()
        let sender = store.accounts.first(where: { $0.id == store.composeState.accountId }) ?? store.accounts.first
        let initialDraft = ComposeCalendarInviteEngine.prefillDraft(
            subject: store.composeState.subject,
            to: store.composeState.to,
            cc: store.composeState.cc,
            organizerName: sender?.displayName,
            organizerEmail: sender?.email.address,
            preferences: loadedPrefs,
            isDemoMode: demoActive,
            localeCode: store.effectiveLocaleCode
        )
        _prefsStore = State(initialValue: prefs)
        _draft = State(initialValue: initialDraft)
    }

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var activeSender: AccountInfo? { store.accounts.first(where: { $0.id == store.composeState.accountId }) ?? store.accounts.first }
    private var hasValidTitle: Bool { !draft.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var hasUnsafeMeetingUrl: Bool {
        let trimmed = draft.meetingUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && ComposeCalendarInviteEngine.validatedMeetingUrl(trimmed) == nil
    }
    private var generatedIcs: String? { try? ComposeCalendarInviteEngine.buildIcs(draft: draft, now: previewTimestamp, uid: previewUid) }
    private var summaryPreviewText: String {
        ComposeCalendarInviteEngine.formatBodySummary(draft: draft, localeCode: localeCode, isMarkdown: isMarkdown)
    }
    private var attachmentFilename: String { ComposeCalendarInviteEngine.sanitizeFilename(for: draft.summary) }
    private var availableTimeZones: [String] { CalendarInviteTimezoneOption.availableTimeZoneIds(selectedId: draft.timeZoneId) }

    private func l(_ key: String) -> String { ComposeCalendarInviteL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let localeId = AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en"
        return String(format: l(key), locale: Locale(identifier: localeId), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            HStack(spacing: 0) {
                formColumn.frame(width: 452)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                previewColumn.frame(maxWidth: .infinity)
                if showAiArchitectDrawer {
                    Rectangle().fill(palette.borderSubtle).frame(width: 1)
                    aiArchitectDrawerPane
                        .frame(width: 332)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .frame(maxHeight: .infinity)
            hairlineDivider
            footerBar
        }
        .frame(width: showAiArchitectDrawer ? 1152 : 820, height: 600)
        .background(palette.canvasDetail)
        .sheet(isPresented: $showBilingualVerifySheet) {
            bilingualVerifySheetContent
        }
        .onChange(of: draft.duration) { _, _ in persistPreferences() }
        .onChange(of: draft.reminder) { _, _ in persistPreferences() }
        .onChange(of: draft.timeZoneId) { _, _ in persistPreferences() }
        .onDisappear {
            feedbackTask?.cancel()
            aiArchitectTask?.cancel()
        }
    }

    private var hairlineDivider: some View { Rectangle().fill(palette.borderSubtle).frame(height: 1) }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "calendar").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("cal_invite.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if isDemoActive {
                        Text(l("cal_invite.sheet.demo_badge"))
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.medium).foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                    }
                }
                Text(l("cal_invite.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiArchitectHeaderControls

            if isDemoActive {
                Button { loadDemoSample() } label: { Label(l("cal_invite.action.load_demo"), systemImage: "sparkles") }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            Button { resetDraft() } label: { Label(l("cal_invite.action.reset"), systemImage: "arrow.counterclockwise") }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasList)
    }

    // MARK: - Form Column

    private var formColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                titleSection
                scheduleSection
                locationSection
                peopleSection
                notesSection
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var titleSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel(l("cal_invite.form.title"))
            TextField(l("cal_invite.form.title_placeholder"), text: $draft.summary)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.body)
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(
                        hasValidTitle ? palette.borderStrong.opacity(0.75) : palette.accentWarning.opacity(0.75),
                        lineWidth: 1
                    )
                )
        }
    }

    private var scheduleSection: some View {
        formCard {
            HStack(spacing: PlumeMetrics.space2) {
                Toggle(l("cal_invite.form.all_day"), isOn: $draft.isAllDay)
                    .toggleStyle(.checkbox).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                Spacer()
                DatePicker(
                    l("cal_invite.form.starts"),
                    selection: $draft.startDate,
                    displayedComponents: draft.isAllDay ? [.date] : [.date, .hourAndMinute]
                )
                .labelsHidden().controlSize(.small)
            }

            if !draft.isAllDay {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("cal_invite.form.duration")).plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary).frame(width: 58, alignment: .leading)
                    HStack(spacing: 4) {
                        ForEach(CalendarInviteDuration.allCases) { dur in
                            let selected = draft.duration == dur
                            Button {
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { draft.duration = dur }
                            } label: {
                                Text(dur.shortLabel(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.timestamp).fontWeight(selected ? .semibold : .medium)
                                    .foregroundStyle(selected ? palette.accentPrimary : palette.inkSecondary)
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(selected ? palette.accentPrimarySoft : palette.surfaceSubtle))
                                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).strokeBorder(selected ? palette.accentPrimary.opacity(0.36) : palette.borderSubtle, lineWidth: 1))
                            }
                            .buttonStyle(.plain).focusEffectDisabled()
                        }
                    }
                    Spacer()
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                Text(l("cal_invite.form.timezone")).plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary).frame(width: 58, alignment: .leading)
                Picker("", selection: $draft.timeZoneId) {
                    ForEach(availableTimeZones, id: \.self) { tzId in
                        Text(CalendarInviteTimezoneOption.displayLabel(for: tzId, localeCode: localeCode, at: draft.startDate)).tag(tzId)
                    }
                }
                .labelsHidden().pickerStyle(.menu).controlSize(.small)
                Spacer(minLength: 0)
            }

            HStack(spacing: PlumeMetrics.space3) {
                HStack(spacing: 6) {
                    Text(l("cal_invite.form.recurrence")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $draft.recurrence) {
                        ForEach(CalendarInviteRecurrence.allCases) { Text($0.localizedLabel(localeCode: localeCode)).tag($0) }
                    }
                    .labelsHidden().pickerStyle(.menu).controlSize(.small)
                }
                Spacer(minLength: 6)
                HStack(spacing: 6) {
                    Text(l("cal_invite.form.reminder")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $draft.reminder) {
                        ForEach(CalendarInviteReminder.allCases) { Text($0.localizedLabel(localeCode: localeCode)).tag($0) }
                    }
                    .labelsHidden().pickerStyle(.menu).controlSize(.small)
                }
            }
        }
    }

    private var locationSection: some View {
        formCard {
            compactField(
                label: l("cal_invite.form.location"),
                placeholder: l("cal_invite.form.location_placeholder"),
                text: $draft.location,
                isWarning: false
            )
            compactField(
                label: l("cal_invite.form.meeting_url"),
                placeholder: l("cal_invite.form.meeting_url_placeholder"),
                text: $draft.meetingUrl,
                isWarning: hasUnsafeMeetingUrl
            )
            if hasUnsafeMeetingUrl {
                Label(l("cal_invite.form.url_warning"), systemImage: "exclamationmark.triangle")
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning)
            }
        }
    }

    private var peopleSection: some View {
        formCard {
            if let orgEmail = draft.organizerEmail, !orgEmail.isEmpty {
                HStack(spacing: 6) {
                    sectionLabel(l("cal_invite.form.organizer"))
                    Spacer()
                    let orgText = (draft.organizerName?.isEmpty == false) ? "\(draft.organizerName!) <\(orgEmail)>" : orgEmail
                    Text(orgText).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    sectionLabel(l("cal_invite.form.attendees"))
                    Spacer()
                    Text("\(draft.attendees.count)").plumeFont(PlumeTypography.badgeCount).foregroundStyle(palette.inkSecondary)
                }
                if draft.attendees.isEmpty {
                    Text(l("cal_invite.form.attendees_empty")).plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary).padding(.vertical, 2)
                } else {
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(draft.attendees) { attendee in
                            HStack(spacing: 5) {
                                Text(attendee.name ?? attendee.email).plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkPrimary).lineLimit(1)
                                Button { removeAttendee(attendee.id) } label: {
                                    Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(palette.inkTertiary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 3.5)
                            .background(Capsule().fill(palette.surfaceSubtle))
                            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                            .help(attendee.displayLabel)
                        }
                    }
                }

                HStack(spacing: 6) {
                    TextField(l("cal_invite.form.add_attendee_placeholder"), text: $newAttendeeInput)
                        .textFieldStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 9).padding(.vertical, 5.5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        .onSubmit { addAttendeeFromInput() }
                    Button(l("cal_invite.form.add_attendee_btn")) { addAttendeeFromInput() }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .disabled(newAttendeeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if let attendeeError {
                    Text(attendeeError).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentDanger)
                }
            }
        }
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel(l("cal_invite.form.notes"))
            ZStack(alignment: .topLeading) {
                if draft.notes.isEmpty {
                    Text(l("cal_invite.form.notes_placeholder")).plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkTertiary).padding(.horizontal, 10).padding(.vertical, 8).allowsHitTesting(false)
                }
                TextEditor(text: $draft.notes)
                    .font(.system(size: 12.5)).scrollContentBackground(.hidden).foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 5).padding(.vertical, 4)
            }
            .frame(height: 82)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderStrong.opacity(0.65), lineWidth: 1))
        }
    }

    // MARK: - Preview Column

    private var previewColumn: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("cal_invite.preview.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer()
                Picker("", selection: $previewMode) {
                    Text(l("cal_invite.preview.mode_summary")).tag(PreviewMode.summary)
                    Text(l("cal_invite.preview.mode_ics")).tag(PreviewMode.rawIcs)
                }
                .labelsHidden().pickerStyle(.segmented).controlSize(.small).frame(width: 170)

                Button { copyRawIcs() } label: {
                    Label(copiedIcs ? l("cal_invite.preview.copied") : l("cal_invite.preview.copy_ics"),
                          systemImage: copiedIcs ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(generatedIcs == nil)
            }

            HStack(spacing: 6) {
                Image(systemName: "paperclip").font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.accentPrimary)
                Text(lf("cal_invite.preview.filename_fmt", attachmentFilename)).plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            .padding(.horizontal, 9).padding(.vertical, 5).frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            ScrollView {
                if previewMode == .summary {
                    Text(summaryPreviewText).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3)
                } else if let ics = generatedIcs {
                    Text(ics).font(.system(size: 11, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3)
                } else {
                    Text(l("cal_invite.preview.empty_title_hint")).plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkTertiary).frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3)
                }
            }
            .frame(maxHeight: .infinity)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            Toggle(l("cal_invite.preview.append_summary"), isOn: $appendSummaryToBody)
                .toggleStyle(.checkbox).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)

            if let actionError {
                Text(actionError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger)
            } else if let actionFeedback {
                Text(actionFeedback).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
            }
        }
        .padding(PlumeMetrics.space4)
        .background(palette.canvasList.opacity(0.55))
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button { saveIcsToDisk() } label: { Label(l("cal_invite.action.save_ics"), systemImage: "square.and.arrow.down") }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary)).disabled(!hasValidTitle)
            Button { openInAppleCalendar() } label: { Label(l("cal_invite.action.open_calendar"), systemImage: "calendar.badge.plus") }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary)).disabled(!hasValidTitle)
            Spacer(minLength: 8)
            Button(l("cal_invite.action.cancel")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary)).keyboardShortcut(.escape, modifiers: [])
            Button(l("cal_invite.action.insert_summary")) { insertSummaryOnly() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary)).disabled(!hasValidTitle)
            Button { attachIcsInvite() } label: { Label(l("cal_invite.action.attach_ics"), systemImage: "paperclip") }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary)).disabled(!hasValidTitle)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasList)
    }

    // MARK: - Helpers & Actions

    private func sectionLabel(_ title: String) -> some View {
        Text(title).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
    }

    private func formCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) { content() }
            .padding(PlumeMetrics.space3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func compactField(label: String, placeholder: String, text: Binding<String>, isWarning: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            sectionLabel(label)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 9).padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).fill(palette.surfaceSubtle))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                        .strokeBorder(isWarning ? palette.accentWarning.opacity(0.75) : palette.borderSubtle, lineWidth: 1)
                )
        }
    }

    private func persistPreferences() {
        prefsStore.savePreferences(
            CalendarInvitePreferences(defaultDuration: draft.duration, defaultReminder: draft.reminder, defaultTimeZoneId: draft.timeZoneId)
        )
    }

    private func addAttendeeFromInput() {
        let raw = newAttendeeInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        guard let email = ComposeCalendarInviteEngine.normalizedValidEmail(raw) else {
            attendeeError = l("cal_invite.form.attendee_invalid")
            return
        }
        attendeeError = nil
        if !draft.attendees.contains(where: { $0.id == email }) {
            draft.attendees.append(CalendarInviteAttendee(email: email))
        }
        newAttendeeInput = ""
    }

    private func removeAttendee(_ id: String) { draft.attendees.removeAll { $0.id == id } }

    private func loadDemoSample() {
        var demo = ComposeCalendarInviteEngine.demoDraft(localeCode: localeCode)
        if let sender = activeSender {
            demo.organizerName = sender.displayName
            demo.organizerEmail = sender.email.address
        }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            draft = demo; actionError = nil
        }
    }

    private func resetDraft() {
        let loadedPrefs = prefsStore.loadPreferences()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            draft = CalendarInviteDraft(
                summary: "",
                isAllDay: false,
                startDate: CalendarInviteDraft.defaultStartDate(),
                duration: loadedPrefs.defaultDuration,
                timeZoneId: loadedPrefs.defaultTimeZoneId,
                recurrence: .none,
                reminder: loadedPrefs.defaultReminder,
                organizerName: activeSender?.displayName,
                organizerEmail: activeSender?.email.address
            )
            newAttendeeInput = ""; attendeeError = nil; actionError = nil
        }
    }

    private func copyRawIcs() {
        guard let ics = generatedIcs else { return }
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(ics, forType: .string)
        copiedIcs = true
        scheduleFeedbackReset { copiedIcs = false }
    }

    private func saveIcsToDisk() {
        guard let ics = buildIcsOrReportError() else { return }
        let panel = NSSavePanel(); panel.canCreateDirectories = true; panel.nameFieldStringValue = attachmentFilename
        if let icsType = UTType(filenameExtension: "ics") { panel.allowedContentTypes = [icsType] }
        guard panel.runModal() == .OK, let destURL = panel.url else { return }
        do {
            try Data(ics.utf8).write(to: destURL, options: .atomic)
            showTemporaryFeedback(l("cal_invite.feedback.saved_ics"))
        } catch { actionError = error.localizedDescription }
    }

    private func openInAppleCalendar() {
        guard let ics = buildIcsOrReportError() else { return }
        let dirURL = FileManager.default.temporaryDirectory.appendingPathComponent("plume-compose-ics-\(UUID().uuidString)", isDirectory: true)
        let fileURL = dirURL.appendingPathComponent(attachmentFilename)
        do {
            try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
            try Data(ics.utf8).write(to: fileURL, options: .atomic)
            if NSWorkspace.shared.open(fileURL) { showTemporaryFeedback(l("cal_invite.feedback.opened_calendar")) }
        } catch { actionError = error.localizedDescription }
    }

    private func insertSummaryOnly() {
        guard hasValidTitle else { actionError = l("cal_invite.error.empty_title"); return }
        store.composeState.body = ComposeCalendarInviteEngine.insertSummaryBlock(summaryPreviewText, into: store.composeState.body)
        onDraftMutated(); dismiss()
    }

    private func attachIcsInvite() {
        guard let ics = buildIcsOrReportError() else { return }
        let data = Data(ics.utf8); let filename = attachmentFilename
        if appendSummaryToBody {
            store.composeState.body = ComposeCalendarInviteEngine.insertSummaryBlock(summaryPreviewText, into: store.composeState.body)
        }
        onDraftMutated()
        Task {
            await store.addComposeAttachmentData(filename: filename, contentType: ComposeCalendarInviteEngine.icsContentType, data: data)
        }
        dismiss()
    }

    private func buildIcsOrReportError() -> String? {
        do {
            actionError = nil
            return try ComposeCalendarInviteEngine.buildIcs(draft: draft, now: previewTimestamp, uid: previewUid)
        } catch CalendarInviteValidationError.emptySummary {
            actionError = l("cal_invite.error.empty_title"); return nil
        } catch { actionError = error.localizedDescription; return nil }
    }

    func showTemporaryFeedback(_ message: String) {
        actionError = nil; actionFeedback = message
        scheduleFeedbackReset { actionFeedback = nil }
    }

    private func scheduleFeedbackReset(_ reset: @escaping @MainActor () -> Void) {
        feedbackTask?.cancel()
        feedbackTask = Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            reset()
        }
    }
}
