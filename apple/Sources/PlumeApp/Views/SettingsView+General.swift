import AppKit
import PlumeModels
import PlumeAppCore
import PlumeComposeUI
import PlumeProductivityUI
import PlumeTriageUI
import PlumeTriageKit
import SwiftUI
import UserNotifications

// MARK: - General

private struct OtpShortcutRecorderPill: View {
    @Binding var shortcut: OtpShortcut
    let recordingLabel: String
    let helpText: String
    let resetHelpText: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRecording: Bool = false
    @State private var isHovered: Bool = false
    @State private var keyMonitor: Any? = nil

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        HStack(spacing: PlumeMetrics.space1) {
            Button {
                if isRecording {
                    stopRecording()
                } else {
                    startRecording()
                }
            } label: {
                Text(isRecording ? recordingLabel : shortcut.displayString)
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(isRecording ? palette.accentPrimary : palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        shape.fill(
                            isRecording
                                ? palette.accentPrimarySoft
                                : (isHovered ? palette.surfaceHover : palette.surfaceSubtle)
                        )
                    )
                    .overlay(
                        shape.strokeBorder(
                            isRecording ? palette.accentPrimary : palette.borderSubtle,
                            lineWidth: isRecording ? 1.2 : 1
                        )
                    )
                    .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
            }
            .buttonStyle(PlumePressButtonStyle())
            .onHover { isHovered = $0 }
            .help(helpText)

            if shortcut != .default && !isRecording {
                PlumeIconButton(
                    systemImage: "arrow.counterclockwise",
                    size: 22,
                    iconSize: 10.5,
                    helpText: resetHelpText
                ) {
                    shortcut = .default
                }
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        OtpAutoPasteService.shared.suspendGlobalHotkeyForRecording()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Escape cancels recording
            if event.keyCode == 53 {
                stopRecording()
                return nil
            }
            if let captured = OtpShortcut.from(event: event) {
                shortcut = captured
                stopRecording()
                return nil
            }
            NSSound.beep()
            return nil
        }
    }

    private func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        OtpAutoPasteService.shared.resumeGlobalHotkeyAfterRecording()
    }
}

struct GeneralSettingsTab: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @State private var notificationAuthStatus: UNAuthorizationStatus = .notDetermined
    @State private var notificationTestFeedback: (message: String, isError: Bool)? = nil
    @State private var isSendingTestNotification: Bool = false
    @State private var testFeedbackTask: Task<Void, Never>? = nil
    @State private var accessibilityGranted: Bool = false
    @State private var focusController = FocusModeController.shared

    private var isNotificationAuthorized: Bool {
        notificationAuthStatus == .authorized || notificationAuthStatus == .provisional
    }

    private var appearanceBinding: Binding<AppAppearance> {
        Binding(
            get: { store.effectiveAppearance },
            set: { newAppearance in
                store.setAppearance(newAppearance)
            }
        )
    }

    private var listDensityBinding: Binding<ListDensity> {
        Binding(
            get: { store.effectiveListDensity },
            set: { newDensity in
                store.setListDensity(newDensity)
            }
        )
    }

    private var languageBinding: Binding<AppLanguage> {
        Binding(
            get: { store.effectiveLanguage },
            set: { newLang in
                Task { await store.setLanguage(newLang) }
            }
        )
    }

    private var readerWidthBinding: Binding<ReaderWidthMode> {
        Binding(
            get: { store.readerWidthMode },
            set: { store.setReaderWidthMode($0) }
        )
    }

    private var markAsReadDelayBinding: Binding<MarkAsReadDelay> {
        Binding(
            get: { store.markAsReadDelay },
            set: { store.setMarkAsReadDelay($0) }
        )
    }

    private var notificationsBinding: Binding<Bool> {
        Binding(
            get: { store.settings.notificationsEnabled },
            set: { newVal in
                store.settings.notificationsEnabled = newVal
                Task {
                    await store.persistSettings()
                    if newVal && notificationAuthStatus == .notDetermined {
                        notificationAuthStatus = await NotificationService.shared.requestAuthorization()
                    }
                }
            }
        )
    }

    private var imapIdleBinding: Binding<Bool> {
        Binding(
            get: { store.settings.imapIdleEnabled },
            set: { newVal in
                store.settings.imapIdleEnabled = newVal
                Task { await store.persistSettings() }
            }
        )
    }

    private var backgroundSyncIntervalBinding: Binding<UInt64> {
        Binding(
            get: { store.settings.backgroundSyncIntervalSecs },
            set: { newVal in
                store.settings.backgroundSyncIntervalSecs = newVal
                Task { await store.persistSettings() }
            }
        )
    }

    private var autoCopyOtpBinding: Binding<Bool> {
        Binding(
            get: { store.settings.autoCopyOtp },
            set: { newVal in
                store.settings.autoCopyOtp = newVal
                Task { await store.persistSettings() }
            }
        )
    }

    private var quickPasteHotkeyBinding: Binding<Bool> {
        Binding(
            get: { store.otpQuickPasteHotkeyEnabled },
            set: { newVal in
                store.setOtpQuickPasteHotkeyEnabled(newVal)
                if newVal && !accessibilityGranted {
                    accessibilityGranted = OtpAutoPasteService.shared.requestAccessibilityPrompt()
                }
            }
        )
    }

    private var undoWindowBinding: Binding<UInt64> {
        Binding(
            get: { store.settings.defaultUndoWindowSecs },
            set: { newVal in
                store.settings.defaultUndoWindowSecs = newVal
                Task { await store.persistSettings() }
            }
        )
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
            settingsContent(scrollProxy: scrollProxy)
        }
    }

    private func settingsContent(scrollProxy: ScrollViewProxy) -> some View {
        VStack(spacing: 0) {
            SettingsScrollContainer {
                // Appearance, List Density & Language
                SettingsSectionCard(
                    title: GeneralSettingsSection.appearance.title(localeCode: store.effectiveLocaleCode),
                    footer: store.lf("language.hint", AppLanguage.nativeDisplayName(forLocaleCode: store.effectiveLocaleCode))
                ) {
                    SettingsControlRow(label: store.l("appearance.picker")) {
                        Picker("", selection: appearanceBinding) {
                            ForEach(AppAppearance.allCases) { mode in
                                Text(mode.localizedTitle(localeCode: store.effectiveLocaleCode))
                                    .tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 240)
                    }

                    SettingsRowDivider()

                    SettingsControlRow(label: store.l("density.picker")) {
                        Picker("", selection: listDensityBinding) {
                            ForEach(ListDensity.allCases) { density in
                                Text(density.localizedTitle(localeCode: store.effectiveLocaleCode))
                                    .tag(density)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 240)
                    }

                    SettingsRowDivider()

                    SettingsControlRow(label: store.l("language.picker")) {
                        Picker("", selection: languageBinding) {
                            ForEach(AppLanguage.allCases) { lang in
                                Text(lang.pickerLabel(localeCode: store.effectiveLocaleCode))
                                    .tag(lang)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 240, alignment: .trailing)
                    }
                }
                .id(GeneralSettingsSection.appearance)

                // Reading Preferences
                SettingsSectionCard(
                    title: GeneralSettingsSection.reading.title(localeCode: store.effectiveLocaleCode),
                    footer: store.l("reader.mark_read.footer")
                ) {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
                        SettingsControlRow(label: store.l("reader.zoom.label")) {
                            HStack(spacing: PlumeMetrics.space2) {
                                PlumeIconButton(
                                    systemImage: "minus",
                                    size: 24,
                                    iconSize: 11,
                                    helpText: store.l("reader.zoom.out")
                                ) {
                                    store.zoomOutReader()
                                }
                                .disabled(!ReaderZoom.canStepDown(store.readerZoom))

                                Text(ReaderZoom.percentageLabel(store.readerZoom))
                                    .plumeFont(PlumeTypography.callout)
                                    .monospacedDigit()
                                    .foregroundStyle(palette.inkPrimary)
                                    .frame(minWidth: 44, alignment: .center)

                                PlumeIconButton(
                                    systemImage: "plus",
                                    size: 24,
                                    iconSize: 11,
                                    helpText: store.l("reader.zoom.in")
                                ) {
                                    store.zoomInReader()
                                }
                                .disabled(!ReaderZoom.canStepUp(store.readerZoom))

                                if abs(store.readerZoom - ReaderZoom.defaultValue) > 0.001 {
                                    Button(store.l("reader.zoom.reset")) {
                                        store.resetReaderZoom()
                                    }
                                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                                }
                            }
                        }

                        Text(store.l("reader.zoom.footer"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    SettingsRowDivider()

                    SettingsControlRow(label: store.l("reader.width.label")) {
                        Picker("", selection: readerWidthBinding) {
                            ForEach(ReaderWidthMode.allCases) { mode in
                                Text(mode.localizedTitle(localeCode: store.effectiveLocaleCode))
                                    .tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 240)
                    }

                    SettingsRowDivider()

                    SettingsControlRow(label: store.l("reader.mark_read.label")) {
                        Picker("", selection: markAsReadDelayBinding) {
                            ForEach(MarkAsReadDelay.allCases) { delay in
                                Text(delay.localizedTitle(localeCode: store.effectiveLocaleCode))
                                    .tag(delay)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 240, alignment: .trailing)
                    }
                }
                .id(GeneralSettingsSection.reading)

                // Trackpad Swipe Gestures
                SwipeGestureSettingsSectionView(
                    localeCode: store.effectiveLocaleCode,
                    isDemoMode: store.isDemoMode || store.launchDemoMode
                )
                .id(GeneralSettingsSection.swipeGestures)

                // Custom Keyboard Shortcuts Studio & Presets
                KeyboardShortcutsSettingsCardView(store: store)
                    .id(GeneralSettingsSection.shortcuts)

                // Reply Templates & Snippets Studio
                ReplyTemplatesStudioSettingsCardView(store: store)
                    .id(GeneralSettingsSection.replyTemplates)

                // OTP & Notifications
                SettingsSectionCard(
                    title: GeneralSettingsSection.verificationCodes.title(localeCode: store.effectiveLocaleCode),
                    footer: store.lf("settings.otp.quick_paste_hint", store.otpQuickPasteShortcut.displayString),
                    headerAccessory: {
                        if store.settings.notificationsEnabled {
                            Button(store.l("settings.notifications.test_button")) {
                                guard !isSendingTestNotification else { return }
                                testFeedbackTask?.cancel()
                                isSendingTestNotification = true
                                testFeedbackTask = Task {
                                    let res = await NotificationService.shared.sendTestNotification(
                                        localeCode: store.effectiveLocaleCode
                                    )
                                    notificationAuthStatus = await NotificationService.shared.authorizationStatus()
                                    isSendingTestNotification = false
                                    guard !Task.isCancelled else { return }
                                    switch res {
                                    case .sent:
                                        notificationTestFeedback = (store.l("settings.notifications.test_sent"), false)
                                    case .denied:
                                        notificationTestFeedback = (store.l("settings.notifications.test_denied"), true)
                                    case .failed(let msg):
                                        notificationTestFeedback = (store.lf("settings.notifications.test_failed", msg), true)
                                    }
                                    try? await Task.sleep(nanoseconds: 3_500_000_000)
                                    guard !Task.isCancelled else { return }
                                    notificationTestFeedback = nil
                                }
                            }
                            .buttonStyle(PlumePressButtonStyle())
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.accentPrimary)
                            .disabled(isSendingTestNotification)
                        }
                    }
                ) {
                    SettingsToggleRow(label: store.l("settings.otp.notifications"), isOn: notificationsBinding)

                    SettingsRowDivider()

                    SettingsToggleRow(label: store.l("settings.otp.auto_copy"), isOn: autoCopyOtpBinding)

                    SettingsRowDivider()

                    let quickPasteTitle = store.l("settings.otp.quick_paste_toggle")
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(quickPasteTitle)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .accessibilityHidden(true)
                        OtpShortcutRecorderPill(
                            shortcut: Binding(
                                get: { store.otpQuickPasteShortcut },
                                set: { store.setOtpQuickPasteShortcut($0) }
                            ),
                            recordingLabel: store.l("settings.otp.shortcut_recording"),
                            helpText: store.l("settings.otp.shortcut_help"),
                            resetHelpText: store.l("settings.otp.shortcut_reset_help")
                        )
                        .disabled(!store.otpQuickPasteHotkeyEnabled)
                        .opacity(store.otpQuickPasteHotkeyEnabled ? 1 : 0.45)

                        Spacer(minLength: PlumeMetrics.space2)

                        Toggle("", isOn: quickPasteHotkeyBinding)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .accessibilityLabel(Text(verbatim: quickPasteTitle))
                    }

                    // Progressive disclosure: only show permission banners when action is actually needed
                    if store.settings.notificationsEnabled && !isNotificationAuthorized {
                        HStack(spacing: PlumeMetrics.space2 + 2) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .foregroundStyle(palette.accentWarning)
                                .font(.system(size: 13))
                            Text(store.l("settings.notifications.needs_permission"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: PlumeMetrics.space2)
                            Button(store.l("settings.notifications.open_system_settings")) {
                                NotificationService.shared.openSystemNotificationSettings()
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        }
                        .padding(PlumeMetrics.space2 + 2)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentWarningSoft)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.accentWarning.opacity(0.28), lineWidth: 1)
                        )
                    }

                    if store.otpQuickPasteHotkeyEnabled && !accessibilityGranted {
                        HStack(spacing: PlumeMetrics.space2 + 2) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .foregroundStyle(palette.accentWarning)
                                .font(.system(size: 13))
                            Text(store.l("settings.otp.accessibility.needs_permission"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: PlumeMetrics.space2)
                            Button(store.l("settings.otp.accessibility.grant_button")) {
                                accessibilityGranted = OtpAutoPasteService.shared.requestAccessibilityPrompt()
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            Button(store.l("settings.notifications.open_system_settings")) {
                                OtpAutoPasteService.shared.openSystemAccessibilitySettings()
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        }
                        .padding(PlumeMetrics.space2 + 2)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentWarningSoft)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.accentWarning.opacity(0.28), lineWidth: 1)
                        )
                    }

                    if let feedback = notificationTestFeedback {
                        HStack(spacing: 6) {
                            Image(systemName: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .foregroundStyle(feedback.isError ? palette.accentWarning : palette.accentSuccess)
                                .font(.system(size: 12))
                            Text(feedback.message)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(feedback.isError ? palette.accentWarning : palette.accentSuccess)
                        }
                    }
                }
                .id(GeneralSettingsSection.verificationCodes)
                .task {
                    notificationAuthStatus = await NotificationService.shared.authorizationStatus()
                    accessibilityGranted = OtpAutoPasteService.shared.isAccessibilityGranted()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    Task {
                        notificationAuthStatus = await NotificationService.shared.authorizationStatus()
                        accessibilityGranted = OtpAutoPasteService.shared.isAccessibilityGranted()
                    }
                }
                .onDisappear {
                    testFeedbackTask?.cancel()
                    testFeedbackTask = nil
                }

                // Notification Rules Matrix & Lock-Screen Privacy
                NotificationRulesSettingsCard(store: store)
                    .id(GeneralSettingsSection.notificationRules)

                // Outbound Webhooks & Multi-Channel Push Studio
                WebhookNotifierSettingsCardView(store: store)
                    .id(GeneralSettingsSection.webhooks)

                // Focus & Quiet Hours
                focusAndQuietHoursSectionCard
                    .id(GeneralSettingsSection.focus)

                // macOS Spotlight Search
                SpotlightSettingsSectionView(store: store)
                    .id(GeneralSettingsSection.spotlight)

                // Sync
                SettingsSectionCard(
                    title: GeneralSettingsSection.sync.title(localeCode: store.effectiveLocaleCode),
                    footer: store.l("settings.sync.hint")
                ) {
                    SettingsToggleRow(label: store.l("settings.sync.imap_idle"), isOn: imapIdleBinding)

                    SettingsRowDivider()

                    SettingsControlRow(label: store.l("settings.sync.interval")) {
                        Picker("", selection: backgroundSyncIntervalBinding) {
                            Text(store.l("settings.sync.interval.manual")).tag(UInt64(0))
                            Text(store.l("settings.sync.interval.30s")).tag(UInt64(30))
                            Text(store.l("settings.sync.interval.1m")).tag(UInt64(60))
                            Text(store.l("settings.sync.interval.3m")).tag(UInt64(180))
                            Text(store.l("settings.sync.interval.5m")).tag(UInt64(300))
                        }
                        .labelsHidden()
                        .frame(width: 200, alignment: .trailing)
                    }
                }
                .id(GeneralSettingsSection.sync)

                // Sending & Temp Mail
                SettingsSectionCard(
                    title: GeneralSettingsSection.sending.title(localeCode: store.effectiveLocaleCode),
                    footer: store.l("settings.tempmail.hint")
                ) {
                    SettingsControlRow(label: store.l("settings.undo.delay")) {
                        Picker("", selection: undoWindowBinding) {
                            Text(store.l("settings.undo.disabled")).tag(UInt64(0))
                            Text(store.lf("settings.undo.seconds", Int64(5))).tag(UInt64(5))
                            Text(store.lf("settings.undo.seconds", Int64(10))).tag(UInt64(10))
                            Text(store.lf("settings.undo.seconds", Int64(20))).tag(UInt64(20))
                            Text(store.lf("settings.undo.seconds", Int64(30))).tag(UInt64(30))
                        }
                        .labelsHidden()
                        .frame(width: 200, alignment: .trailing)
                    }

                    SettingsRowDivider()

                    SettingsInputRow(
                        label: store.l("settings.tempmail.domain"),
                        placeholder: "temp.plume.local",
                        text: $store.settings.tempMailDomain
                    ) {
                        Task { await store.persistSettings() }
                    }
                }
                .id(GeneralSettingsSection.sending)
            }

            GeneralSettingsFooter(localeCode: store.effectiveLocaleCode) { section in
                // 菜单可用键盘操作，直接定位，避免长距离滚动。
                scrollProxy.scrollTo(section, anchor: .top)
            }
        }
    }

    @ViewBuilder
    private var focusAndQuietHoursSectionCard: some View {
        let localeCode = store.effectiveLocaleCode
        let _ = focusController.clockTick
        let statusText = focusController.remainingSummary(localeCode: localeCode)
            ?? FocusModeL10n.string("focus.status.off", localeCode: localeCode)
        let isSessionActive = focusController.activeSession?.isActive() == true
        let isFocusActive = focusController.isActive()

        SettingsSectionCard(
            title: GeneralSettingsSection.focus.title(localeCode: localeCode),
            footer: FocusModeL10n.string("focus.settings.footer", localeCode: localeCode),
            headerAccessory: {
                Button(
                    FocusModeL10n.string(
                        isSessionActive ? "focus.action.end" : "focus.settings.start_25m",
                        localeCode: localeCode
                    )
                ) {
                    if isSessionActive {
                        focusController.endSession()
                    } else {
                        focusController.startSession(.minutes25)
                    }
                }
                .buttonStyle(PlumePressButtonStyle())
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.accentPrimary)
            }
        ) {
            SettingsControlRow(label: FocusModeL10n.string("focus.settings.status_row", localeCode: localeCode)) {
                HStack(spacing: 6) {
                    Image(systemName: isFocusActive ? "moon.fill" : "moon")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(isFocusActive ? palette.accentPrimary : palette.inkTertiary)
                    Text(statusText)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(isFocusActive ? .semibold : .regular)
                        .foregroundStyle(isFocusActive ? palette.accentPrimary : palette.inkSecondary)
                }
            }

            SettingsRowDivider()

            FocusQuietScheduleControls(
                controller: focusController,
                localeCode: localeCode,
                useSettingsRows: true
            )
        }
    }
}
