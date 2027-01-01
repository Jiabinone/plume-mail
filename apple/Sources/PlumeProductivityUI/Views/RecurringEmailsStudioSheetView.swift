import PlumeClient
import PlumeModels
import PlumeAppCore
import SwiftUI

package struct RecurringEmailsSidebarRow: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var showStudio: Bool = false

    private var localeCode: String { store.effectiveLocaleCode }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        Button { showStudio = true } label: {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "repeat.circle")
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 20)
                Text(RecurringEmailL10n.string("rec.sidebar.title", localeCode: localeCode))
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
        .help(RecurringEmailL10n.string("rec.sidebar.help", localeCode: localeCode))
        .onHover { isHovered = $0 }
        .sheet(isPresented: $showStudio) { RecurringEmailsStudioSheetView(store: store) }
    }
}

struct RecurringEmailsStudioSheetView: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var schedules: [RecurringSchedule] = []
    @State private var selectedId: String? = nil
    @State private var draft = RecurringSchedule(accountId: "")
    @State private var toText = ""
    @State private var ccText = ""
    @State private var bccText = ""
    @State private var useEndDate = false
    @State private var endDate = Date().addingTimeInterval(86_400 * 90)
    @State private var useMaxRuns = false
    @State private var maxRunsValue = 12
    @State private var previewTimestamps: [Int64] = []
    @State private var runHistory: [RecurringRunEntry] = []

    @State private var isLoading = false
    @State private var isSaving = false
    @State private var isRunningNow = false
    @State private var isLoadingPreview = false
    @State private var isLoadingRuns = false
    @State private var errorMessage: String? = nil

    private var locale: String { store.effectiveLocaleCode }
    private var nowTs: Int64 { Int64(Date().timeIntervalSince1970) }
    private var isDemo: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var effectiveDraft: RecurringSchedule {
        var s = draft
        s.to = RecurringSchedule.parseEmailList(toText)
        s.cc = RecurringSchedule.parseEmailList(ccText)
        s.bcc = RecurringSchedule.parseEmailList(bccText)
        s.endAtTs = useEndDate ? Int64(endDate.timeIntervalSince1970) : nil
        s.maxRuns = useMaxRuns ? max(1, maxRunsValue) : nil
        return s
    }

    private var validationError: String? { effectiveDraft.validationError(localeCode: locale) }

    private var previewKey: String {
        let s = effectiveDraft
        return "\(s.cadence.rawValue):\(s.hour):\(s.minute):\(s.tzOffsetMinutes):\(s.weekday ?? 0):\(s.dayOfMonth ?? 0):\(s.endAtTs ?? 0):\(s.maxRuns ?? 0):\(s.runCount)"
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            if store.accounts.isEmpty {
                emptyAccountsState
            } else {
                HStack(spacing: 0) {
                    scheduleSidebar.frame(width: 244).background(palette.canvasList.opacity(0.65))
                    Rectangle().fill(palette.borderSubtle).frame(width: 1)
                    editorColumn.frame(maxWidth: .infinity, maxHeight: .infinity).background(palette.canvasDetail)
                }
            }
        }
        .frame(width: 780, height: 560)
        .background(palette.canvasDetail)
        .task { await loadSchedules() }
        .task(id: previewKey) { await refreshPreview() }
    }

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "repeat.circle").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("rec.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("rec.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            if !store.accounts.isEmpty {
                Button { startNewSchedule() } label: { Label(l("rec.sheet.new"), systemImage: "plus") }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            Button(l("rec.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
    }

    private var emptyAccountsState: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer()
            Image(systemName: "repeat.circle").font(.system(size: 28, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(l("rec.sheet.no_accounts")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: 340)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var scheduleSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(l("rec.sheet.list_header"))
                .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, PlumeMetrics.space3 + 2).padding(.vertical, PlumeMetrics.space2 + 2)
            Divider().overlay(palette.borderSubtle)
            if isLoading {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if schedules.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "calendar.badge.clock").font(.system(size: 22)).foregroundStyle(palette.inkTertiary)
                    Text(l("rec.sheet.empty_list")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
                }
                .padding(PlumeMetrics.space4).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 5) { ForEach(schedules) { scheduleRow($0) } }.padding(PlumeMetrics.space2)
                }
            }
        }
    }

    private func scheduleRow(_ sched: RecurringSchedule) -> some View {
        let isSelected = selectedId == sched.id
        let account = store.accounts.first(where: { $0.id == sched.accountId })
        let tint = statusTint(for: sched)
        return Button { selectSchedule(sched) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle().fill(account?.color.swiftUIColor ?? palette.accentPrimary).frame(width: 7, height: 7)
                    Text(sched.title).plumeFont(PlumeTypography.callout).fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(palette.inkPrimary).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(statusLabel(for: sched)).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(tint)
                        .padding(.horizontal, 6).padding(.vertical, 1.5)
                        .background(Capsule().fill(tint.opacity(palette.isDark ? 0.16 : 0.11)))
                }
                Text(sched.cadenceSummary(localeCode: locale)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
                Text(sched.countdownLabel(nowTs: nowTs, localeCode: locale)).plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(sched.enabled ? palette.accentPrimary : palette.inkTertiary).lineLimit(1)
            }
            .padding(.horizontal, PlumeMetrics.space2 + 2).padding(.vertical, PlumeMetrics.space2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentPrimarySoft : Color.clear))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24) : Color.clear, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isSelected)
    }

    private var editorColumn: some View {
        VStack(spacing: 0) {
            if isDemo {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "info.circle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentPrimary)
                    Text(l("rec.demo_notice")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 7)
                .background(palette.accentPrimarySoft.opacity(0.65))
                Divider().overlay(palette.borderSubtle)
            }
            if let err = errorMessage {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
                    Text(err).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(2)
                    Spacer(minLength: 0)
                    Button { errorMessage = nil } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)) }
                        .buttonStyle(.plain).foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8).background(palette.accentDangerSoft)
                Divider().overlay(palette.borderSubtle)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3 + 2) {
                    composeCard
                    cadenceCard
                    limitsAndPreviewCard
                    if !draft.id.isEmpty { historyCard }
                }
                .padding(PlumeMetrics.space4)
            }
            Divider().overlay(palette.borderSubtle)
            footerActionBar
        }
    }

    private var composeCard: some View {
        SettingsSectionCard(title: l("rec.section.compose")) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space3) {
                    labeledTextField(l("rec.field.title"), placeholder: l("rec.field.title_placeholder"), text: $draft.title)
                    VStack(alignment: .leading, spacing: 4) {
                        fieldLabel(l("rec.field.account"))
                        Picker("", selection: $draft.accountId) {
                            ForEach(store.accounts) { Text("\($0.displayName) (\($0.email.address))").tag($0.id) }
                        }
                        .labelsHidden().frame(width: 190)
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
                        .font(.system(size: 12.5)).frame(minHeight: 74, maxHeight: 110)
                        .scrollContentBackground(.hidden).padding(6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
    }

    private var cadenceCard: some View {
        SettingsSectionCard(title: l("rec.section.cadence")) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 4) {
                        fieldLabel(l("rec.field.cadence"))
                        Picker("", selection: $draft.cadence) {
                            ForEach(RecurrenceCadence.allCases) { Text($0.localizedTitle(localeCode: locale)).tag($0) }
                        }
                        .labelsHidden().frame(width: 160)
                    }
                    if draft.cadence.usesWeekday {
                        VStack(alignment: .leading, spacing: 4) {
                            fieldLabel(l("rec.field.weekday"))
                            Picker("", selection: Binding(get: { draft.weekday ?? 1 }, set: { draft.weekday = $0 })) {
                                ForEach(1...7, id: \.self) { Text(RecurringEmailL10n.string("rec.weekday.\($0)", localeCode: locale)).tag($0) }
                            }
                            .labelsHidden().frame(width: 100)
                        }
                    }
                    if draft.cadence.usesDayOfMonth {
                        VStack(alignment: .leading, spacing: 4) {
                            fieldLabel(l("rec.field.day_of_month"))
                            Stepper(value: Binding(get: { draft.dayOfMonth ?? 1 }, set: { draft.dayOfMonth = $0 }), in: 1...31) {
                                Text("\(draft.dayOfMonth ?? 1)").plumeFont(PlumeTypography.callout).monospacedDigit()
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                if draft.cadence.usesDayOfMonth {
                    Text(l("rec.field.day_of_month_hint")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
                HStack(spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 4) {
                        fieldLabel(l("rec.field.hour"))
                        Picker("", selection: $draft.hour) { ForEach(0..<24, id: \.self) { Text(String(format: "%02d", $0)).tag($0) } }
                            .labelsHidden().frame(width: 68)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        fieldLabel(l("rec.field.minute"))
                        Picker("", selection: $draft.minute) { ForEach(0..<60, id: \.self) { Text(String(format: "%02d", $0)).tag($0) } }
                            .labelsHidden().frame(width: 68)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        fieldLabel(l("rec.field.timezone"))
                        Picker("", selection: $draft.tzOffsetMinutes) { ForEach(timezoneChoices, id: \.self) { Text(formatOffset($0)).tag($0) } }
                            .labelsHidden().frame(width: 120)
                    }
                    Spacer(minLength: 0)
                    Toggle(l("rec.field.enabled"), isOn: $draft.enabled).toggleStyle(.switch).controlSize(.small)
                }
            }
        }
    }

    private var limitsAndPreviewCard: some View {
        SettingsSectionCard(title: l("rec.section.limits")) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space4) {
                    Toggle(l("rec.field.enable_end_date"), isOn: $useEndDate).controlSize(.small)
                    if useEndDate { DatePicker("", selection: $endDate, displayedComponents: [.date]).labelsHidden().controlSize(.small) }
                    Spacer(minLength: 0)
                    Toggle(l("rec.field.enable_max_runs"), isOn: $useMaxRuns).controlSize(.small)
                    if useMaxRuns {
                        Stepper(value: $maxRunsValue, in: 1...500) {
                            Text("\(maxRunsValue)").plumeFont(PlumeTypography.callout).monospacedDigit()
                        }.frame(width: 82)
                    }
                }
                if !draft.id.isEmpty {
                    let countText = draft.maxRuns.map {
                        RecurringEmailL10n.format("rec.field.run_count_max", localeCode: locale, Int64(draft.runCount), Int64($0))
                    } ?? RecurringEmailL10n.format("rec.field.run_count", localeCode: locale, Int64(draft.runCount))
                    Text(countText).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                }
                SettingsRowDivider()
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(l("rec.section.preview")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        Spacer()
                        if isLoadingPreview { ProgressView().controlSize(.mini) }
                    }
                    if previewTimestamps.isEmpty {
                        Text(l("rec.preview.empty")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    } else {
                        ForEach(Array(previewTimestamps.prefix(5).enumerated()), id: \.offset) { idx, ts in
                            HStack(spacing: 8) {
                                Text("\(idx + 1).").plumeFont(PlumeTypography.timestamp).monospacedDigit().foregroundStyle(palette.inkTertiary).frame(width: 16, alignment: .trailing)
                                Text(formatTimestamp(ts)).plumeFont(PlumeTypography.caption).monospacedDigit().foregroundStyle(palette.inkPrimary)
                                Spacer()
                            }
                        }
                    }
                }
            }
        }
    }

    private var historyCard: some View {
        SettingsSectionCard(title: l("rec.section.history")) {
            if isLoadingRuns {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(l("rec.history.loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
            } else if runHistory.isEmpty {
                Text(l("rec.history.empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(runHistory.prefix(15)) { entry in
                        let statusTint: Color = entry.status == .enqueued ? palette.accentSuccess : (entry.status == .manual ? palette.accentPrimary : palette.accentWarning)
                        HStack(spacing: PlumeMetrics.space2) {
                            Text(entry.status.localizedTitle(localeCode: locale)).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(statusTint)
                                .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(statusTint.opacity(palette.isDark ? 0.16 : 0.11)))
                            Text(RecurringEmailL10n.format("rec.history.scheduled_for", localeCode: locale, formatTimestamp(entry.scheduledForTs)))
                                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(1)
                            Spacer(minLength: 4)
                            if let oid = entry.outboxId {
                                Text(RecurringEmailL10n.format("rec.history.outbox_id", localeCode: locale, String(oid.prefix(8))))
                                    .plumeFont(PlumeTypography.timestamp).monospacedDigit().foregroundStyle(palette.inkTertiary)
                            }
                        }
                    }
                }
            }
        }
    }

    private var footerActionBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if !draft.id.isEmpty {
                Button(role: .destructive) { Task { await deleteSelected() } } label: { Label(l("rec.action.delete"), systemImage: "trash") }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                Button { Task { await togglePause() } } label: {
                    Label(draft.enabled ? l("rec.action.pause") : l("rec.action.resume"), systemImage: draft.enabled ? "pause.circle" : "play.circle")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(!draft.enabled && draft.isCompleted)
                Button { Task { await runNow() } } label: {
                    Label(isRunningNow ? l("rec.action.running") : l("rec.action.run_now"), systemImage: "paperplane")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isRunningNow)
            }
            Spacer(minLength: PlumeMetrics.space2)
            if let valErr = validationError {
                Text(valErr).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning).lineLimit(1)
            }
            Button(isSaving ? l("rec.action.saving") : l("rec.action.save")) { Task { await saveDraft() } }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isSaving || validationError != nil)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
    }

    private var timezoneChoices: [Int] {
        var set = Set(RecurringSchedule.commonTimezoneOffsets)
        set.insert(draft.tzOffsetMinutes)
        return set.sorted()
    }

    private func formatOffset(_ minutes: Int) -> String {
        if minutes == 0 { return "UTC" }
        let absMin = abs(minutes)
        return String(format: "UTC%@%02d:%02d", minutes >= 0 ? "+" : "-", absMin / 60, absMin % 60)
    }

    private func formatTimestamp(_ ts: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: locale)
        formatter.timeZone = TimeZone(secondsFromGMT: draft.tzOffsetMinutes * 60) ?? .current
        formatter.dateFormat = "yyyy-MM-dd (EEE) HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }

    private func statusTint(for sched: RecurringSchedule) -> Color {
        if sched.isCompleted { return palette.inkTertiary }
        return sched.enabled ? palette.accentSuccess : palette.accentWarning
    }

    private func statusLabel(for sched: RecurringSchedule) -> String {
        if sched.isCompleted { return l("rec.status.completed") }
        return sched.enabled ? l("rec.status.active") : l("rec.status.paused")
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
    }

    private func labeledTextField(_ title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) { fieldLabel(title); TextField(placeholder, text: text).textFieldStyle(.roundedBorder) }
    }

    private func l(_ key: String) -> String { RecurringEmailL10n.string(key, localeCode: locale) }

    private func applyDraft(_ sched: RecurringSchedule) {
        draft = sched
        toText = RecurringSchedule.formatEmailList(sched.to)
        ccText = RecurringSchedule.formatEmailList(sched.cc)
        bccText = RecurringSchedule.formatEmailList(sched.bcc)
        if let end = sched.endAtTs { useEndDate = true; endDate = Date(timeIntervalSince1970: TimeInterval(end)) } else { useEndDate = false }
        if let maxR = sched.maxRuns { useMaxRuns = true; maxRunsValue = maxR } else { useMaxRuns = false }
    }

    private func selectSchedule(_ sched: RecurringSchedule) {
        selectedId = sched.id; errorMessage = nil; applyDraft(sched)
        Task { await loadRuns(for: sched.id) }
    }

    private func startNewSchedule() {
        selectedId = nil; errorMessage = nil; runHistory = []
        applyDraft(RecurringSchedule(accountId: store.accounts.first?.id ?? ""))
    }

    private func loadSchedules() async {
        isLoading = true; defer { isLoading = false }
        do {
            let list = try await store.client.listRecurringSchedules()
            schedules = list
            if let first = list.first { selectSchedule(first) } else { startNewSchedule() }
        } catch {
            errorMessage = RecurringEmailL10n.format("rec.error.load_failed", localeCode: locale, error.localizedDescription)
        }
    }

    private func refreshPreview() async {
        guard !draft.accountId.isEmpty else { previewTimestamps = []; return }
        isLoadingPreview = true; defer { isLoadingPreview = false }
        var previewDraft = effectiveDraft
        if previewDraft.to.isEmpty { previewDraft.to = [EmailAddress(name: nil, address: "preview@local")] }
        if previewDraft.title.isEmpty { previewDraft.title = "Preview" }
        if previewDraft.subject.isEmpty { previewDraft.subject = "Preview" }
        if let timestamps = try? await store.client.previewRecurringSchedule(previewDraft, count: 5) { previewTimestamps = timestamps }
    }

    private func loadRuns(for scheduleId: String) async {
        guard !scheduleId.isEmpty else { runHistory = []; return }
        isLoadingRuns = true; defer { isLoadingRuns = false }
        if let runs = try? await store.client.listRecurringRuns(scheduleId: scheduleId, limit: 30) { runHistory = runs }
    }

    private func saveDraft() async {
        guard validationError == nil else { return }
        isSaving = true; defer { isSaving = false }
        do {
            let saved = try await store.client.upsertRecurringSchedule(effectiveDraft)
            if let idx = schedules.firstIndex(where: { $0.id == saved.id }) { schedules[idx] = saved } else { schedules.insert(saved, at: 0) }
            selectSchedule(saved); store.showActionToast(l("rec.toast.saved"))
        } catch {
            errorMessage = RecurringEmailL10n.format("rec.error.save_failed", localeCode: locale, error.localizedDescription)
        }
    }

    private func togglePause() async {
        guard !draft.id.isEmpty else { return }
        let targetPaused = draft.enabled
        do {
            let updated = try await store.client.setRecurringPaused(id: draft.id, paused: targetPaused)
            if let idx = schedules.firstIndex(where: { $0.id == updated.id }) { schedules[idx] = updated }
            selectSchedule(updated); store.showActionToast(l(targetPaused ? "rec.toast.paused" : "rec.toast.resumed"))
        } catch {
            errorMessage = RecurringEmailL10n.format("rec.error.action_failed", localeCode: locale, error.localizedDescription)
        }
    }

    private func runNow() async {
        guard !draft.id.isEmpty else { return }
        isRunningNow = true; defer { isRunningNow = false }
        do {
            let result = try await store.client.runRecurringNow(id: draft.id)
            if let runEntry = result.runEntry {
                runHistory.insert(runEntry, at: 0)
            }
            draft.lastOutboxId = result.outboxItem.id
            if let idx = schedules.firstIndex(where: { $0.id == draft.id }) { schedules[idx].lastOutboxId = result.outboxItem.id }
            if let warning = result.warning, !warning.isEmpty {
                errorMessage = warning
            }
            store.showActionToast(l("rec.toast.run_now"))
        } catch {
            errorMessage = RecurringEmailL10n.format("rec.error.action_failed", localeCode: locale, error.localizedDescription)
        }
    }

    private func deleteSelected() async {
        let targetId = draft.id
        guard !targetId.isEmpty else { return }
        do {
            try await store.client.deleteRecurringSchedule(id: targetId)
            schedules.removeAll { $0.id == targetId }
            store.showActionToast(l("rec.toast.deleted"))
            if let next = schedules.first { selectSchedule(next) } else { startNewSchedule() }
        } catch {
            errorMessage = RecurringEmailL10n.format("rec.error.action_failed", localeCode: locale, error.localizedDescription)
        }
    }
}
