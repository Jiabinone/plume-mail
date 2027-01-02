import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

package struct RecurringEmailsSidebarRow: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var showStudio: Bool = false

    private var localeCode: String { store.effectiveLocaleCode }

    package init(store: AppStore) { self.store = store }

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
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 6)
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
    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var schedules: [RecurringSchedule] = []
    @State var selectedId: String? = nil
    @State var draft = RecurringSchedule(accountId: "")
    @State var toText = ""
    @State var ccText = ""
    @State var bccText = ""
    @State var useEndDate = false
    @State var endDate = Date().addingTimeInterval(86_400 * 90)
    @State var useMaxRuns = false
    @State var maxRunsValue = 12
    @State private var previewTimestamps: [Int64] = []
    @State private var runHistory: [RecurringRunEntry] = []

    @State private var isLoading = false
    @State private var isSaving = false
    @State private var isRunningNow = false
    @State private var isLoadingPreview = false
    @State private var isLoadingRuns = false
    @State var errorMessage: String? = nil

    @State var showAiDrawer = false
    @State var showAiMultilingualSheet = false
    @State var aiScenario: RecurringAiScenario = .weeklyExecStatus
    @State var aiGoalPrompt = ""
    @State var aiTargetLanguage: TranslationTargetLanguage = .en
    @State var aiTargetLanguageInitialized = false
    @State var aiTone: RecurringAiTone = .executive
    @State var aiBlueprint: RecurringAiBlueprint? = nil
    @State var aiIsGenerating = false
    @State var aiErrorMessage: String? = nil
    @State var aiUndoSnapshot: RecurringAiUndoSnapshot? = nil
    @State var aiTask: Task<Void, Never>? = nil

    @State var aiLocalizedVariant: RecurringAiLocalizedVariant? = nil
    @State var aiLocalizeTargetLanguage: TranslationTargetLanguage = .ja
    @State var aiLocalizeTone: RecurringAiTone = .executive
    @State var aiIsLocalizing = false
    @State var aiIsSavingClone = false
    @State var aiLocalizeError: String? = nil
    @State var aiLocalizeTask: Task<Void, Never>? = nil

    var locale: String { store.effectiveLocaleCode }
    private var nowTs: Int64 { Int64(Date().timeIntervalSince1970) }
    var isDemo: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var effectiveDraft: RecurringSchedule {
        var s = draft
        s.to = RecurringSchedule.parseEmailList(toText)
        s.cc = RecurringSchedule.parseEmailList(ccText)
        s.bcc = RecurringSchedule.parseEmailList(bccText)
        s.endAtTs = useEndDate ? Int64(endDate.timeIntervalSince1970) : nil
        s.maxRuns = useMaxRuns ? max(1, maxRunsValue) : nil
        return s
    }

    private var validationError: String? { effectiveDraft.validationError(localeCode: locale) }

    private var footerState: RecurringFooterState {
        RecurringFooterState(
            schedule: draft,
            isSaving: isSaving,
            isRunningNow: isRunningNow,
            validationError: validationError,
            localeCode: locale
        )
    }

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
                    RecurringEmailsSidebarView(
                        schedules: schedules, selectedId: selectedId, accounts: store.accounts,
                        isLoading: isLoading, localeCode: locale, nowTs: nowTs, onSelect: selectSchedule
                    )
                    .frame(width: 256).background(palette.canvasList.opacity(0.65))
                    Rectangle().fill(palette.borderSubtle).frame(width: 1)
                    editorColumn.frame(maxWidth: .infinity, maxHeight: .infinity).background(palette.canvasDetail)
                }
            }
        }
        .frame(width: 820, height: 590)
        .background(palette.canvasDetail)
        .task { await loadSchedules() }
        .task(id: previewKey) { await refreshPreview() }
        .sheet(isPresented: $showAiMultilingualSheet) { aiMultilingualSheetContent }
        .onDisappear {
            aiTask?.cancel()
            aiTask = nil
            aiLocalizeTask?.cancel()
            aiLocalizeTask = nil
        }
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
                Text(l("rec.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("rec.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)

            if !store.accounts.isEmpty {
                Button { toggleAiStrategistDrawer() } label: {
                    Label(
                        RecurringAiStrategistL10n.string("rec_ai.trigger.strategist", localeCode: locale),
                        systemImage: "sparkles"
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: showAiDrawer ? .primary : .secondary, compact: true))
                .help(RecurringAiStrategistL10n.string("rec_ai.trigger.strategist.help", localeCode: locale))

                Button { openMultilingualStudio() } label: {
                    Label(
                        RecurringAiStrategistL10n.string("rec_ai.trigger.localize", localeCode: locale),
                        systemImage: "globe"
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .help(RecurringAiStrategistL10n.string("rec_ai.trigger.localize.help", localeCode: locale))

                Button { startNewSchedule() } label: {
                    Label(l("rec.sheet.new"), systemImage: "plus").lineLimit(1).fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            Button { dismiss() } label: {
                Text(l("rec.sheet.done")).lineLimit(1).fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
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

    private var editorColumn: some View {
        VStack(spacing: 0) {
            if isDemo {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "info.circle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentPrimary)
                    Text(l("rec.demo_notice")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 7)
                .background(palette.accentPrimarySoft.opacity(0.65))
                Divider().overlay(palette.borderSubtle)
            }

            if let err = errorMessage {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
                    Text(err).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button { errorMessage = nil } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)) }
                        .buttonStyle(.plain).foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8).background(palette.accentDangerSoft)
                Divider().overlay(palette.borderSubtle)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3 + 2) {
                    if showAiDrawer {
                        aiStrategistDrawerSlot
                    }
                    RecurringComposeCardView(draft: $draft, toText: $toText, ccText: $ccText, bccText: $bccText, accounts: store.accounts, localeCode: locale)
                    RecurringCadenceCardView(draft: $draft, localeCode: locale)
                    RecurringLimitsAndPreviewCardView(
                        draft: draft, useEndDate: $useEndDate, endDate: $endDate, useMaxRuns: $useMaxRuns,
                        maxRunsValue: $maxRunsValue, previewTimestamps: previewTimestamps, isLoadingPreview: isLoadingPreview, localeCode: locale
                    )
                    if !draft.id.isEmpty {
                        RecurringHistoryCardView(runHistory: runHistory, isLoadingRuns: isLoadingRuns, tzOffsetMinutes: draft.tzOffsetMinutes, localeCode: locale)
                    }
                }
                .padding(PlumeMetrics.space4)
            }

            Divider().overlay(palette.borderSubtle)
            RecurringFooterActionBarView(
                footerState: footerState,
                onDelete: { Task { await deleteSelected() } },
                onTogglePause: { Task { await togglePause() } },
                onRunNow: { Task { await runNow() } },
                onSave: { Task { await saveDraft() } }
            )
        }
    }

    func l(_ key: String) -> String { RecurringEmailL10n.string(key, localeCode: locale) }

    func applyDraft(_ sched: RecurringSchedule) {
        draft = sched
        toText = RecurringSchedule.formatEmailList(sched.to)
        ccText = RecurringSchedule.formatEmailList(sched.cc)
        bccText = RecurringSchedule.formatEmailList(sched.bcc)
        useEndDate = sched.endAtTs != nil
        if let end = sched.endAtTs { endDate = Date(timeIntervalSince1970: TimeInterval(end)) }
        useMaxRuns = sched.maxRuns != nil
        if let maxR = sched.maxRuns { maxRunsValue = maxR }
    }

    func selectSchedule(_ sched: RecurringSchedule) {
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
        } catch { errorMessage = RecurringEmailL10n.format("rec.error.load_failed", localeCode: locale, error.localizedDescription) }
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
        } catch { errorMessage = RecurringEmailL10n.format("rec.error.save_failed", localeCode: locale, error.localizedDescription) }
    }

    private func togglePause() async {
        guard !draft.id.isEmpty else { return }
        let targetPaused = draft.enabled
        do {
            let updated = try await store.client.setRecurringPaused(id: draft.id, paused: targetPaused)
            if let idx = schedules.firstIndex(where: { $0.id == updated.id }) { schedules[idx] = updated }
            selectSchedule(updated); store.showActionToast(l(targetPaused ? "rec.toast.paused" : "rec.toast.resumed"))
        } catch { errorMessage = RecurringEmailL10n.format("rec.error.action_failed", localeCode: locale, error.localizedDescription) }
    }

    private func runNow() async {
        guard !draft.id.isEmpty else { return }
        isRunningNow = true; defer { isRunningNow = false }
        do {
            let result = try await store.client.runRecurringNow(id: draft.id)
            if let runEntry = result.runEntry { runHistory.insert(runEntry, at: 0) }
            draft.lastOutboxId = result.outboxItem.id
            if let idx = schedules.firstIndex(where: { $0.id == draft.id }) { schedules[idx].lastOutboxId = result.outboxItem.id }
            if let warning = result.warning, !warning.isEmpty { errorMessage = warning }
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
