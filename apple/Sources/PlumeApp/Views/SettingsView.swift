import AppKit
import PlumeModels
import SwiftUI
import UserNotifications

struct SettingsView: View {
    @Bindable var store: AppStore
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private let tabs: [SettingsTab] = [.general, .accounts, .rules, .connection, .privacy, .ai]

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: PlumeMetrics.space1) {
                ForEach(tabs, id: \.self) { tab in
                    SettingsSidebarTabRow(
                        title: title(for: tab),
                        iconName: iconName(for: tab),
                        iconTint: iconTint(for: tab),
                        isSelected: store.selectedSettingsTab == tab,
                        appearsActive: appearsActive,
                        statusDotColor: tab == .connection ? connectionDotColor : nil
                    ) {
                        store.selectedSettingsTab = tab
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, PlumeMetrics.space3)
            .frame(width: 196)
            .frame(maxHeight: .infinity)
            .background {
                if reduceTransparency {
                    palette.canvasSidebar
                } else {
                    ZStack {
                        Rectangle().fill(.ultraThinMaterial)
                        palette.canvasSidebar.opacity(palette.isDark ? 0.62 : 0.68)
                    }
                }
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1)

            Group {
                switch store.selectedSettingsTab {
                case .general:
                    GeneralSettingsTab(store: store)
                case .accounts:
                    AccountsSettingsTab(store: store)
                case .rules:
                    RulesSettingsTab(store: store)
                case .connection:
                    ConnectionSettingsTab(store: store)
                case .privacy:
                    PrivacySettingsTab(store: store)
                case .ai:
                    AiSettingsTab(store: store)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasList)
        }
        .navigationTitle(title(for: store.selectedSettingsTab))
        .frame(width: 756, height: 616)
    }

    private var connectionDotColor: Color {
        if store.hasPendingConnectionChanges { return palette.accentWarning }
        return store.isConnected ? palette.accentSuccess : palette.accentWarning
    }

    private func title(for tab: SettingsTab) -> String {
        switch tab {
        case .general: store.l("settings.tab.general")
        case .accounts: store.l("settings.tab.accounts")
        case .rules: store.l("settings.tab.rules")
        case .connection: store.l("settings.tab.connection")
        case .privacy: store.l("settings.tab.privacy")
        case .ai: store.l("settings.tab.ai")
        }
    }

    private func iconName(for tab: SettingsTab) -> String {
        switch tab {
        case .general: "gearshape"
        case .accounts: "at"
        case .rules: "slider.horizontal.3"
        case .connection: "network"
        case .privacy: "lock.shield"
        case .ai: "sparkles"
        }
    }

    private func iconTint(for tab: SettingsTab) -> Color {
        switch tab {
        case .general: palette.inkSecondary
        case .accounts: palette.accentPrimary
        case .rules: palette.accentPrimary
        case .connection: palette.accentOtp
        case .privacy: palette.accentPrimary
        case .ai: palette.accentAi
        }
    }
}

// MARK: - Sidebar Navigation Tab Row

private struct SettingsSidebarTabRow: View {
    let title: String
    let iconName: String
    let iconTint: Color
    let isSelected: Bool
    let appearsActive: Bool
    let statusDotColor: Color?
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    private var rowFill: Color {
        if isSelected {
            return appearsActive ? palette.surfaceSelection : palette.surfaceSelection.opacity(0.75)
        }
        return isHovered ? palette.surfaceHover : .clear
    }

    private var rowBorder: Color {
        if isSelected {
            return appearsActive ? palette.surfaceSelectionBorder : palette.surfaceSelectionBorder.opacity(0.60)
        }
        return .clear
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius)
        Button(action: action) {
            HStack(spacing: PlumeMetrics.space2 + 1) {
                Image(systemName: iconName)
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? palette.accentPrimary : iconTint)
                    .frame(width: 20)

                Text(title)
                    .plumeFont(isSelected ? PlumeTypography.rowSenderUnread : PlumeTypography.callout)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .lineLimit(1)

                Spacer(minLength: PlumeMetrics.space1)

                if let dot = statusDotColor {
                    Circle()
                        .fill(dot)
                        .frame(width: 6.5, height: 6.5)
                }
            }
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, 7)
            .background(shape.fill(rowFill))
            .overlay(shape.strokeBorder(rowBorder, lineWidth: 1))
            .contentShape(shape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isSelected)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
        .focusEffectDisabled()
        .onHover { isHovered = $0 }
    }
}

// MARK: - Plume Atelier Shared Settings Primitives

private struct SettingsScrollContainer<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                content()
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.top, PlumeMetrics.space4)
            .padding(.bottom, PlumeMetrics.space5)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct SettingsSectionCard<HeaderAccessory: View, Content: View>: View {
    let title: String
    var footer: String? = nil
    @ViewBuilder var headerAccessory: () -> HeaderAccessory
    @ViewBuilder var content: () -> Content

    @Environment(\.plumePalette) private var palette

    init(
        title: String,
        footer: String? = nil,
        @ViewBuilder headerAccessory: @escaping () -> HeaderAccessory = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.footer = footer
        self.headerAccessory = headerAccessory
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(title)
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: PlumeMetrics.space2)
                headerAccessory()
            }
            .padding(.horizontal, PlumeMetrics.space1)

            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(
                    top: PlumeMetrics.space3,
                    leading: PlumeMetrics.space4,
                    bottom: PlumeMetrics.space3,
                    trailing: PlumeMetrics.space4
                ),
                elevation: .card
            ) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    content()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let footer, !footer.isEmpty {
                Text(footer)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, PlumeMetrics.space1)
            }
        }
    }
}

struct SettingsRowDivider: View {
    @Environment(\.plumePalette) private var palette

    var body: some View {
        Rectangle()
            .fill(palette.borderSubtle)
            .frame(height: 1)
    }
}

struct SettingsControlRow<Control: View>: View {
    let label: String
    @ViewBuilder var control: () -> Control

    @Environment(\.plumePalette) private var palette

    var body: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            Text(label)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space3)
            control()
        }
    }
}

private struct SettingsToggleRow: View {
    let label: String
    @Binding var isOn: Bool

    @Environment(\.plumePalette) private var palette

    var body: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            Text(label)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space3)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }
}

private struct SettingsFooterBar<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
            HStack(spacing: PlumeMetrics.space2) {
                content()
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.vertical, PlumeMetrics.space3)
            .background(palette.canvasList)
        }
    }
}

struct SettingsActionButtonStyle: ButtonStyle {
    enum Variant {
        case primary
        case secondary
        case destructive
    }

    let variant: Variant
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration, variant: variant, compact: compact)
    }

    private struct BodyView: View {
        let configuration: Configuration
        let variant: Variant
        let compact: Bool

        @Environment(\.plumePalette) private var palette
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var isHovered: Bool = false

        var body: some View {
            let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
            let bg: Color = switch variant {
            case .primary:
                isEnabled
                    ? (isHovered ? palette.accentPrimary.opacity(0.90) : palette.accentPrimary)
                    : palette.surfaceSubtle
            case .secondary:
                isHovered && isEnabled ? palette.surfaceHover : palette.surfaceSubtle
            case .destructive:
                isHovered && isEnabled
                    ? palette.accentDanger.opacity(palette.isDark ? 0.24 : 0.16)
                    : palette.accentDangerSoft
            }

            let fg: Color = switch variant {
            case .primary:
                isEnabled ? palette.inkOnAccent : palette.inkTertiary
            case .secondary:
                isEnabled ? palette.inkPrimary : palette.inkTertiary
            case .destructive:
                isEnabled ? palette.accentDanger : palette.accentDanger.opacity(0.5)
            }

            let border: Color = switch variant {
            case .primary:
                if !isEnabled {
                    palette.borderSubtle
                } else {
                    palette.isDark ? Color.white.opacity(0.16) : Color.clear
                }
            case .secondary:
                isHovered && isEnabled ? palette.borderStrong : palette.borderSubtle
            case .destructive:
                palette.accentDanger.opacity(0.28)
            }

            configuration.label
                .plumeFont(compact ? PlumeTypography.caption : PlumeTypography.callout)
                .fontWeight(.medium)
                .foregroundStyle(fg)
                .padding(.horizontal, compact ? 10 : 13)
                .padding(.vertical, compact ? 4.5 : 6)
                .background(shape.fill(bg))
                .overlay(shape.strokeBorder(border, lineWidth: 1))
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
                .opacity(configuration.isPressed ? 0.92 : 1.0)
                .animation(reduceMotion ? PlumeMotion.reducedMotionCrossfade : PlumeMotion.press, value: configuration.isPressed)
                .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
                .onHover { isHovered = $0 }
        }
    }
}

private struct SettingsInputField: View {
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false
    var commitOnBlur: Bool = true
    var onCommit: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @FocusState private var isFocused: Bool

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        Group {
            if isSecure {
                SecureField("", text: $text, prompt: Text(placeholder).foregroundStyle(palette.inkTertiary))
            } else {
                TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(palette.inkTertiary))
            }
        }
        .labelsHidden()
        .textFieldStyle(.plain)
        .plumeFont(PlumeTypography.callout)
        .foregroundStyle(palette.inkPrimary)
        .multilineTextAlignment(.leading)
        .focused($isFocused)
        .onSubmit { onCommit?() }
        .onChange(of: isFocused) { _, focused in
            if !focused && commitOnBlur { onCommit?() }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5.5)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(
            shape.strokeBorder(
                isFocused ? palette.accentPrimary.opacity(0.75) : palette.borderSubtle,
                lineWidth: isFocused ? 1.25 : 1
            )
        )
    }
}

private struct SettingsInputRow: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false
    var onCommit: (() -> Void)? = nil

    var body: some View {
        SettingsControlRow(label: label) {
            SettingsInputField(
                placeholder: placeholder,
                text: $text,
                isSecure: isSecure,
                onCommit: onCommit
            )
            .frame(width: 280)
        }
    }
}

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

private struct GeneralSettingsTab: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @State private var notificationAuthStatus: UNAuthorizationStatus = .notDetermined
    @State private var notificationTestFeedback: (message: String, isError: Bool)? = nil
    @State private var isSendingTestNotification: Bool = false
    @State private var testFeedbackTask: Task<Void, Never>? = nil
    @State private var accessibilityGranted: Bool = false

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
        VStack(spacing: 0) {
            SettingsScrollContainer {
                // Appearance, List Density & Language
                SettingsSectionCard(
                    title: store.l("appearance.section"),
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

                // Reading Preferences
                SettingsSectionCard(
                    title: store.l("reader.section"),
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

                // OTP & Notifications
                SettingsSectionCard(
                    title: store.l("settings.otp.section"),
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

                    HStack(spacing: PlumeMetrics.space2) {
                        Text(store.l("settings.otp.quick_paste_toggle"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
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

                // Sync
                SettingsSectionCard(
                    title: store.l("settings.sync.section"),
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

                // Sending & Temp Mail
                SettingsSectionCard(
                    title: store.l("settings.sending_tempmail.section"),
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
            }

            SettingsFooterBar {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkTertiary)
                Text(store.l("settings.autosave_hint"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
            }
        }
    }
}

// MARK: - Accounts

private struct AccountsSettingsTab: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @State private var showWizard = false
    @State private var editingAccount: AccountInfo? = nil
    @State private var pendingDeleteAccount: AccountInfo? = nil
    @State private var deletingAccountIds: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let editing = editingAccount {
                subpageHeader(title: store.l("settings.accounts.edit.title")) {
                    editingAccount = nil
                }

                EditAccountView(
                    store: store,
                    account: editing,
                    onCancel: { editingAccount = nil },
                    onSaved: { editingAccount = nil }
                )
            } else if showWizard {
                subpageHeader(title: store.l("onboarding.step1.title")) {
                    showWizard = false
                }

                AddAccountWizardView(
                    store: store,
                    onCancel: { showWizard = false },
                    onAdded: { showWizard = false }
                )
            } else if store.accounts.isEmpty {
                VStack(spacing: PlumeMetrics.space4) {
                    Spacer()
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
                            .fill(palette.accentPrimarySoft)
                            .frame(width: 60, height: 60)
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
                            .strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1)
                            .frame(width: 60, height: 60)
                        Image(systemName: "envelope.badge.person.crop")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundStyle(palette.accentPrimary)
                    }
                    VStack(spacing: PlumeMetrics.space1 + 2) {
                        Text(store.l("onboarding.empty.title"))
                            .plumeFont(PlumeTypography.windowTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(store.l("onboarding.empty.description"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 340)
                    }
                    Button {
                        showWizard = true
                    } label: {
                        Label(store.l("onboarding.empty.cta"), systemImage: "plus")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary))
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(PlumeMetrics.space6)
            } else {
                SettingsScrollContainer {
                    SettingsSectionCard(
                        title: store.l("settings.accounts.title"),
                        headerAccessory: {
                            Button {
                                showWizard = true
                            } label: {
                                Label(store.l("settings.accounts.add"), systemImage: "plus")
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                        }
                    ) {
                        ForEach(Array(store.accounts.enumerated()), id: \.element.id) { index, acct in
                            if index > 0 {
                                SettingsRowDivider()
                            }
                            accountRow(acct)
                        }
                    }
                }
            }
        }
        .alert(
            store.l("settings.accounts.delete_confirm.title"),
            isPresented: Binding(
                get: { pendingDeleteAccount != nil },
                set: { if !$0 { pendingDeleteAccount = nil } }
            ),
            presenting: pendingDeleteAccount
        ) { acct in
            Button(store.l("action.cancel"), role: .cancel) {
                pendingDeleteAccount = nil
            }
            Button(store.l("settings.accounts.delete_confirm.confirm"), role: .destructive) {
                let targetId = acct.id
                pendingDeleteAccount = nil
                deletingAccountIds.insert(targetId)
                Task {
                    _ = await store.deleteAccount(id: targetId)
                    deletingAccountIds.remove(targetId)
                }
            }
        } message: { acct in
            Text(store.lf("settings.accounts.delete_confirm.message", acct.email.address))
        }
    }

    private func subpageHeader(title: String, onBack: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) {
                    Label(store.l("settings.accounts.back"), systemImage: "chevron.left")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Spacer()

                Text(title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                Spacer()

                Color.clear.frame(width: 72, height: 1)
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.vertical, PlumeMetrics.space2 + 2)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
    }

    private func accountRow(_ acct: AccountInfo) -> some View {
        let isDeleting = deletingAccountIds.contains(acct.id)
        let monogram = acct.displayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .first
            .map { String($0).uppercased() } ?? "@"

        return HStack(spacing: PlumeMetrics.space3) {
            PlumeAvatarBadge(
                monogram: monogram,
                color: acct.color.swiftUIColor,
                size: 32,
                shape: .squircle
            )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(acct.displayName)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if ComposeSignatureHelper.normalize(acct.signature) != nil {
                        HStack(spacing: 3.5) {
                            Image(systemName: "pencil.line")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(store.l("settings.accounts.signature.badge"))
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(palette.accentPrimary.opacity(palette.isDark ? 0.14 : 0.10))
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.30 : 0.22), lineWidth: 1)
                        )
                    }
                }
                Text("\(acct.email.address) · \(acct.protocolType.localizedTitle(localeCode: store.effectiveLocaleCode))")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let p = acct.proxy, !p.isEmpty {
                    Text(store.lf("settings.accounts.proxy_prefix", p))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary.opacity(0.85))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: PlumeMetrics.space1) {
                PlumeIconButton(
                    systemImage: "pencil",
                    size: 26,
                    iconSize: 12,
                    helpText: store.l("action.edit")
                ) {
                    editingAccount = acct
                }

                if isDeleting {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.75)
                        .frame(width: 26, height: 26)
                } else {
                    PlumeIconButton(
                        systemImage: "trash",
                        isDestructive: true,
                        size: 26,
                        iconSize: 12,
                        helpText: store.l("action.remove")
                    ) {
                        pendingDeleteAccount = acct
                    }
                }
            }
        }
        .padding(.vertical, 2)
        .disabled(isDeleting)
        .opacity(isDeleting ? 0.5 : 1)
    }
}

private struct EditAccountView: View {
    @Bindable var store: AppStore
    let account: AccountInfo
    let onCancel: () -> Void
    let onSaved: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isLoading: Bool = true
    @State private var displayName: String = ""
    @State private var emailAddr: String = ""
    @State private var color: AccountColor = .blue
    @State private var enabled: Bool = true
    @State private var signature: String = ""
    @State private var proxy: String = ""
    @State private var secretInput: String = ""
    @State private var protocolType: AccountProtocol = .imapSmtp
    @State private var syncOnStart: Bool = true

    @State private var imapHost: String = ""
    @State private var imapPort: String = "993"
    @State private var imapTls: Bool = true
    @State private var imapStarttls: Bool = false
    @State private var imapUsername: String? = nil
    @State private var imapUseXoauth2: Bool = false

    @State private var smtpHost: String = ""
    @State private var smtpPort: String = "465"
    @State private var smtpTls: Bool = true
    @State private var smtpStarttls: Bool = false
    @State private var smtpUsername: String? = nil
    @State private var smtpUseXoauth2: Bool = false

    @State private var jmapSessionUrl: String = ""
    @State private var loadedOAuth: OAuthAccountConfig? = nil
    @State private var showServerConfig: Bool = false

    @State private var isTesting: Bool = false
    @State private var isSaving: Bool = false
    @State private var configLoadFailed: Bool = false
    @State private var statusOkMessage: String? = nil
    @State private var errorMessage: String? = nil

    var body: some View {
        VStack(spacing: 0) {
            if isLoading {
                VStack(spacing: PlumeMetrics.space2 + 2) {
                    ProgressView()
                    Text(store.l("settings.accounts.edit.loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                SettingsScrollContainer {
                    SettingsSectionCard(title: store.l("settings.accounts.edit.basic")) {
                        SettingsInputRow(
                            label: store.l("settings.accounts.display_name"),
                            placeholder: store.l("onboarding.display_name.placeholder"),
                            text: $displayName
                        )

                        SettingsRowDivider()

                        SettingsInputRow(
                            label: store.l("settings.accounts.email"),
                            placeholder: "name@example.com",
                            text: $emailAddr
                        )

                        SettingsRowDivider()

                        SettingsControlRow(label: store.l("settings.accounts.color")) {
                            HStack(spacing: PlumeMetrics.space2) {
                                ForEach(AccountColor.allCases) { swatch in
                                    Button {
                                        color = swatch
                                    } label: {
                                        ZStack {
                                            Circle()
                                                .fill(swatch.swiftUIColor)
                                                .frame(width: 18, height: 18)
                                            if color == swatch {
                                                Circle()
                                                    .strokeBorder(palette.inkPrimary, lineWidth: 2)
                                                    .frame(width: 24, height: 24)
                                            }
                                        }
                                        .frame(width: 24, height: 24)
                                    }
                                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.92))
                                    .help(swatch.localizedTitle(localeCode: store.effectiveLocaleCode))
                                }
                            }
                        }

                        SettingsRowDivider()

                        SettingsToggleRow(label: store.l("settings.accounts.edit.enabled"), isOn: $enabled)
                    }

                    SettingsSectionCard(
                        title: store.l("settings.accounts.signature.section"),
                        footer: store.l("settings.accounts.signature.hint")
                    ) {
                        ZStack(alignment: .topLeading) {
                            if signature.isEmpty {
                                Text(store.l("settings.accounts.signature.placeholder"))
                                    .plumeFont(PlumeTypography.callout)
                                    .foregroundStyle(palette.inkTertiary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .allowsHitTesting(false)
                            }
                            TextEditor(text: $signature)
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkPrimary)
                                .scrollContentBackground(.hidden)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 5)
                        }
                        .frame(minHeight: 78, maxHeight: 108)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                    }

                    SettingsSectionCard(
                        title: store.l("settings.accounts.edit.proxy_section") + " & " + store.l("settings.accounts.edit.auth_section"),
                        footer: store.l("settings.accounts.edit.proxy_hint")
                    ) {
                        SettingsInputRow(
                            label: store.l("settings.accounts.edit.proxy_label"),
                            placeholder: store.l("settings.accounts.edit.proxy_placeholder"),
                            text: $proxy
                        )

                        SettingsRowDivider()

                        SettingsInputRow(
                            label: store.l("settings.accounts.edit.secret_label"),
                            placeholder: store.l("settings.accounts.edit.secret_placeholder"),
                            text: $secretInput,
                            isSecure: true
                        )
                    }

                    if protocolType == .imapSmtp {
                        PlumeGlassCard(
                            cornerRadius: PlumeMetrics.radiusMd,
                            padding: EdgeInsets(
                                top: PlumeMetrics.space3,
                                leading: PlumeMetrics.space4,
                                bottom: PlumeMetrics.space3,
                                trailing: PlumeMetrics.space4
                            ),
                            elevation: .flat
                        ) {
                            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                                Button {
                                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                        showServerConfig.toggle()
                                    }
                                } label: {
                                    HStack(spacing: PlumeMetrics.space2) {
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(palette.inkSecondary)
                                            .rotationEffect(.degrees(showServerConfig ? 90 : 0))
                                            .frame(width: 12)
                                        Text(store.l("settings.accounts.edit.server_section"))
                                            .plumeFont(PlumeTypography.cardTitle)
                                            .foregroundStyle(palette.inkPrimary)
                                        Spacer()
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if showServerConfig {
                                    SettingsRowDivider()
                                    SettingsInputRow(
                                        label: store.l("settings.accounts.imap_host"),
                                        placeholder: "imap.example.com",
                                        text: $imapHost
                                    )
                                    SettingsRowDivider()
                                    SettingsInputRow(
                                        label: store.l("settings.accounts.edit.imap_port"),
                                        placeholder: "993",
                                        text: $imapPort
                                    )
                                    SettingsRowDivider()
                                    SettingsToggleRow(
                                        label: store.l("settings.accounts.edit.use_tls") + " (IMAP)",
                                        isOn: $imapTls
                                    )
                                    SettingsRowDivider()
                                    SettingsInputRow(
                                        label: store.l("settings.accounts.smtp_host"),
                                        placeholder: "smtp.example.com",
                                        text: $smtpHost
                                    )
                                    SettingsRowDivider()
                                    SettingsInputRow(
                                        label: store.l("settings.accounts.edit.smtp_port"),
                                        placeholder: "465",
                                        text: $smtpPort
                                    )
                                    SettingsRowDivider()
                                    SettingsToggleRow(
                                        label: store.l("settings.accounts.edit.use_tls") + " (SMTP)",
                                        isOn: $smtpTls
                                    )
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else if protocolType == .jmap {
                        PlumeGlassCard(
                            cornerRadius: PlumeMetrics.radiusMd,
                            padding: EdgeInsets(
                                top: PlumeMetrics.space3,
                                leading: PlumeMetrics.space4,
                                bottom: PlumeMetrics.space3,
                                trailing: PlumeMetrics.space4
                            ),
                            elevation: .flat
                        ) {
                            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                                Button {
                                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                        showServerConfig.toggle()
                                    }
                                } label: {
                                    HStack(spacing: PlumeMetrics.space2) {
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(palette.inkSecondary)
                                            .rotationEffect(.degrees(showServerConfig ? 90 : 0))
                                            .frame(width: 12)
                                        Text(store.l("settings.accounts.edit.server_section"))
                                            .plumeFont(PlumeTypography.cardTitle)
                                            .foregroundStyle(palette.inkPrimary)
                                        Spacer()
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if showServerConfig {
                                    SettingsRowDivider()
                                    SettingsInputRow(
                                        label: store.l("settings.accounts.edit.jmap_url"),
                                        placeholder: "https://api.fastmail.com/jmap/session",
                                        text: $jmapSessionUrl
                                    )
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }

            SettingsFooterBar {
                if isTesting {
                    ProgressView().controlSize(.small)
                    Text(store.l("settings.accounts.edit.testing"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                } else if isSaving {
                    ProgressView().controlSize(.small)
                    Text(store.l("settings.accounts.saving"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                } else if let okMsg = statusOkMessage {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentSuccess)
                    Text(okMsg)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentSuccess)
                        .lineLimit(1)
                } else if let errMsg = errorMessage {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentDanger)
                    Text(errMsg)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentDanger)
                        .lineLimit(2)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button(store.l("settings.accounts.test")) {
                    Task { await runConnectionTest() }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                .disabled(isLoading || configLoadFailed || isTesting || isSaving || !AccountOnboardingHelper.isValidEmail(emailAddr))

                Button(store.l("settings.accounts.edit.save")) {
                    Task { await saveChanges() }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary))
                .disabled(isLoading || configLoadFailed || isTesting || isSaving || !AccountOnboardingHelper.isValidEmail(emailAddr))
            }
        }
        .task(id: account.id) {
            await loadAccountConfig()
        }
    }

    private func loadAccountConfig() async {
        isLoading = true
        configLoadFailed = false
        errorMessage = nil
        displayName = account.displayName
        emailAddr = account.email.address
        color = account.color
        enabled = account.enabled
        signature = account.signature ?? ""
        proxy = account.proxy ?? ""
        protocolType = account.protocolType

        do {
            let cfg = try await store.client.getAccountConfig(id: account.id)
            displayName = cfg.displayName
            emailAddr = cfg.email.address
            color = cfg.color
            enabled = cfg.enabled
            signature = cfg.signature ?? ""
            proxy = cfg.proxy ?? ""
            protocolType = cfg.protocolType
            syncOnStart = cfg.syncOnStart
            if let imap = cfg.imap {
                imapHost = imap.host
                imapPort = String(imap.port)
                imapTls = imap.tls
                imapStarttls = imap.starttls
                imapUsername = imap.username
                imapUseXoauth2 = imap.useXoauth2
            }
            if let smtp = cfg.smtp {
                smtpHost = smtp.host
                smtpPort = String(smtp.port)
                smtpTls = smtp.tls
                smtpStarttls = smtp.starttls
                smtpUsername = smtp.username
                smtpUseXoauth2 = smtp.useXoauth2
            }
            jmapSessionUrl = cfg.jmapSessionUrl ?? ""
            loadedOAuth = cfg.oauth
        } catch {
            configLoadFailed = true
            errorMessage = store.lf("settings.accounts.load_failed", error.localizedDescription)
        }
        isLoading = false
    }

    private func buildConfig() -> AccountConfig {
        let trimmedEmail = emailAddr.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty ? (trimmedEmail.split(separator: "@").first.map(String.init) ?? account.id) : trimmedName
        let trimmedProxy = proxy.trimmingCharacters(in: .whitespacesAndNewlines)

        let imapCfg: ImapConfig? = protocolType == .imapSmtp
            ? ImapConfig(
                host: imapHost.trimmingCharacters(in: .whitespacesAndNewlines),
                port: UInt16(imapPort.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 993,
                tls: imapTls,
                starttls: imapStarttls,
                username: imapUsername ?? trimmedEmail,
                useXoauth2: imapUseXoauth2
            )
            : nil

        let smtpCfg: SmtpConfig? = protocolType == .imapSmtp
            ? SmtpConfig(
                host: smtpHost.trimmingCharacters(in: .whitespacesAndNewlines),
                port: UInt16(smtpPort.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 465,
                tls: smtpTls,
                starttls: smtpStarttls,
                username: smtpUsername ?? trimmedEmail,
                useXoauth2: smtpUseXoauth2
            )
            : nil

        let trimmedJmap = jmapSessionUrl.trimmingCharacters(in: .whitespacesAndNewlines)

        return AccountConfig(
            id: account.id,
            displayName: finalName,
            email: EmailAddress(name: finalName, address: trimmedEmail),
            color: color,
            protocolType: protocolType,
            enabled: enabled,
            proxy: trimmedProxy.isEmpty ? nil : trimmedProxy,
            syncOnStart: syncOnStart,
            imap: imapCfg,
            smtp: smtpCfg,
            jmapSessionUrl: protocolType == .jmap && !trimmedJmap.isEmpty ? trimmedJmap : nil,
            oauth: loadedOAuth,
            signature: ComposeSignatureHelper.normalize(signature)
        )
    }

    private var optionalSecretPlaintext: String? {
        let trimmed = secretInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func runConnectionTest() async {
        isTesting = true
        statusOkMessage = nil
        errorMessage = nil
        defer { isTesting = false }

        do {
            let res = try await store.client.testAccount(buildConfig(), secretPlaintext: optionalSecretPlaintext)
            if res.ok {
                statusOkMessage = store.lf("settings.accounts.edit.test_ok", Int64(res.foldersFound))
            } else {
                let detectedPresetId = AccountOnboardingHelper.detectPreset(forEmail: emailAddr, in: store.presets)?.id ?? "custom"
                errorMessage = AccountOnboardingHelper.friendlyErrorMessage(
                    rawError: res.message,
                    presetId: detectedPresetId,
                    localeCode: store.effectiveLocaleCode
                )
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveChanges() async {
        isSaving = true
        statusOkMessage = nil
        errorMessage = nil
        defer { isSaving = false }

        do {
            try await store.client.upsertAccount(buildConfig(), secretPlaintext: optionalSecretPlaintext)
            await store.refreshAll()
            onSaved()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Selectable Option Card (Connection & AI)

private struct SettingsSelectableCard: View {
    let icon: String
    let title: String
    let badge: String
    let description: String
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                    Text(title)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Spacer(minLength: PlumeMetrics.space1)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13.5))
                            .foregroundStyle(palette.accentPrimary)
                    }
                }

                Text(badge)
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                    )

                Text(description)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)

                Spacer(minLength: 0)
            }
            .padding(PlumeMetrics.space3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                shape.fill(
                    isSelected
                        ? palette.accentPrimarySoft.opacity(palette.isDark ? 0.72 : 0.65)
                        : (isHovered ? palette.surfaceHover : palette.surfaceSubtle)
                )
            )
            .overlay(
                shape.strokeBorder(
                    isSelected
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.75 : 0.65)
                        : (isHovered ? palette.borderStrong : palette.borderSubtle),
                    lineWidth: isSelected ? 1.5 : 1
                )
            )
            .contentShape(shape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isSelected)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
        .focusEffectDisabled()
        .onHover { isHovered = $0 }
    }
}

// MARK: - Connection

private struct ConnectionSettingsTab: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isApplying: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            SettingsScrollContainer {
                StorageAndSyncHealthView(store: store)

                SettingsSectionCard(title: store.l("settings.connection.mode")) {
                    HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                        SettingsSelectableCard(
                            icon: "desktopcomputer",
                            title: store.l("settings.connection.local_title"),
                            badge: "Unix Socket",
                            description: store.l("settings.connection.local_desc"),
                            isSelected: store.connectionMode == "local"
                        ) {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                store.connectionMode = "local"
                            }
                        }

                        SettingsSelectableCard(
                            icon: "server.rack",
                            title: store.l("settings.connection.remote_title"),
                            badge: "HTTP + SSE",
                            description: store.l("settings.connection.remote_desc"),
                            isSelected: store.connectionMode == "remote"
                        ) {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                store.connectionMode = "remote"
                            }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }

                SettingsSectionCard(title: store.l("settings.connection.params")) {
                    if store.connectionMode == "local" {
                        SettingsInputRow(
                            label: store.l("settings.connection.socket_path"),
                            placeholder: "~/.plume/plume.sock",
                            text: $store.localSocketPath
                        )
                    } else {
                        SettingsInputRow(
                            label: store.l("settings.connection.remote_url_short"),
                            placeholder: "https://mail.example.com",
                            text: $store.remoteBaseURL
                        )
                        SettingsRowDivider()
                        SettingsInputRow(
                            label: store.l("settings.connection.token"),
                            placeholder: store.l("settings.connection.token_placeholder"),
                            text: $store.remoteToken,
                            isSecure: true
                        )
                    }
                }

                SettingsSectionCard(title: store.l("settings.connection.status_section")) {
                    SettingsControlRow(label: store.l("settings.connection.status_label")) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(statusColor)
                                .frame(width: 7, height: 7)
                            Text(statusText)
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(store.hasPendingConnectionChanges ? palette.accentWarning : palette.inkPrimary)
                        }
                    }

                    SettingsRowDivider()

                    SettingsControlRow(label: store.l("settings.connection.active_mode")) {
                        Text(activeModeLabel)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                    }

                    SettingsRowDivider()

                    SettingsControlRow(label: store.l("settings.connection.active_endpoint")) {
                        Text(store.appliedConnectionMode == "remote" ? store.appliedRemoteBaseURL : store.appliedLocalSocketPath)
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 260, alignment: .trailing)
                    }
                }
            }

            SettingsFooterBar {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7.5, height: 7.5)
                Text(statusText)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(store.hasPendingConnectionChanges ? palette.accentWarning : palette.inkSecondary)
                    .lineLimit(1)
                Spacer(minLength: PlumeMetrics.space2)
                Button {
                    applyConnection()
                } label: {
                    applyButtonLabel
                }
                .buttonStyle(SettingsActionButtonStyle(variant: store.hasPendingConnectionChanges ? .primary : .secondary))
                .disabled(isApplying)
            }
        }
    }

    @ViewBuilder
    private var applyButtonLabel: some View {
        if isApplying {
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text(store.l("settings.connection.apply"))
            }
        } else {
            Text(store.l("settings.connection.apply"))
        }
    }

    private func applyConnection() {
        guard !isApplying else { return }
        isApplying = true
        Task {
            await store.applyConnectionSettings()
            isApplying = false
        }
    }

    private var statusColor: Color {
        if store.hasPendingConnectionChanges { return palette.accentWarning }
        return store.isConnected ? palette.accentSuccess : palette.accentDanger
    }

    private var statusText: String {
        if store.hasPendingConnectionChanges {
            return store.l("status.pending_apply")
        }
        return store.isConnected ? store.l("status.connected") : (store.statusError ?? store.l("status.disconnected"))
    }

    private var activeModeLabel: String {
        if store.isDemoMode { return store.l("status.demo_engine") }
        return store.appliedConnectionMode == "remote"
            ? store.l("status.remote_node")
            : store.l("status.local_daemon")
    }
}

// MARK: - Privacy

private struct PrivacySettingsTab: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette

    private var blockRemoteBinding: Binding<Bool> {
        Binding(
            get: { store.settings.blockRemoteImages },
            set: { newVal in
                store.settings.blockRemoteImages = newVal
                Task { await store.persistSettings() }
            }
        )
    }

    private var composeTranslateLocalOnlyBinding: Binding<Bool> {
        Binding(
            get: { store.composeTranslateLocalOnly },
            set: { store.setComposeTranslateLocalOnly($0) }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsScrollContainer {
                PrivacyPolicyDashboardView(store: store)

                SettingsSectionCard(
                    title: store.l("settings.privacy.section"),
                    footer: store.l("settings.privacy.block_remote_hint")
                ) {
                    SettingsToggleRow(label: store.l("settings.privacy.block_remote"), isOn: blockRemoteBinding)
                }

                SettingsSectionCard(
                    title: store.l("settings.privacy.compose_translate_section"),
                    footer: store.l("settings.privacy.compose_translate_local_only_hint")
                ) {
                    SettingsToggleRow(
                        label: store.l("settings.privacy.compose_translate_local_only"),
                        isOn: composeTranslateLocalOnlyBinding
                    )
                }

                SettingsSectionCard(
                    title: store.lf("settings.privacy.trusted_section", Int64(store.trustedSenders.count))
                ) {
                    if store.trustedSenders.isEmpty {
                        VStack(spacing: PlumeMetrics.space2) {
                            ZStack {
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                                    .fill(palette.surfaceSubtle)
                                    .frame(width: 40, height: 40)
                                Image(systemName: "lock.shield")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            Text(store.l("settings.privacy.trusted_empty_title"))
                                .plumeFont(PlumeTypography.cardTitle)
                                .foregroundStyle(palette.inkPrimary)
                            Text(store.l("settings.privacy.trusted_empty_desc"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 340)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, PlumeMetrics.space4)
                    } else {
                        ForEach(Array(store.trustedSenders.enumerated()), id: \.element) { index, sender in
                            if index > 0 {
                                SettingsRowDivider()
                            }
                            HStack(spacing: PlumeMetrics.space2 + 2) {
                                PlumeAvatarBadge(name: sender, size: 26, shape: .circle)
                                Text(sender)
                                    .plumeFont(PlumeTypography.callout)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer(minLength: PlumeMetrics.space2)
                                Button(store.l("action.remove"), role: .destructive) {
                                    Task { await store.untrustSender(sender) }
                                }
                                .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                            }
                        }
                    }
                }

                SettingsSectionCard(
                    title: store.lf("settings.sender_prefs.section", Int64(store.senderPreferences.count))
                ) {
                    if store.senderPreferences.isEmpty {
                        VStack(spacing: PlumeMetrics.space2) {
                            ZStack {
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                                    .fill(palette.surfaceSubtle)
                                    .frame(width: 40, height: 40)
                                Image(systemName: "slider.horizontal.3")
                                    .font(.system(size: 17, weight: .medium))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            Text(store.l("settings.sender_prefs.empty_title"))
                                .plumeFont(PlumeTypography.cardTitle)
                                .foregroundStyle(palette.inkPrimary)
                            Text(store.l("settings.sender_prefs.empty_desc"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 360)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, PlumeMetrics.space4)
                    } else {
                        ForEach(Array(store.senderPreferences.enumerated()), id: \.element.id) { index, pref in
                            if index > 0 {
                                SettingsRowDivider()
                            }
                            senderPreferenceRow(pref)
                        }
                    }
                }
            }

            SettingsFooterBar {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkTertiary)
                Text(store.l("settings.autosave_hint"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
            }
        }
    }

    private func senderPreferenceRow(_ pref: SenderPreference) -> some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            PlumeAvatarBadge(name: pref.senderAddr, size: 26, shape: .circle)

            VStack(alignment: .leading, spacing: 3) {
                Text(pref.senderAddr)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                HStack(spacing: 5) {
                    if pref.isVip == true {
                        HStack(spacing: 3) {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 8.5, weight: .semibold))
                            Text(store.l("settings.sender_prefs.badge.vip"))
                                .plumeFont(PlumeTypography.timestamp)
                        }
                        .foregroundStyle(palette.accentStar)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentStar.opacity(palette.isDark ? 0.18 : 0.14)))
                    }

                    if pref.autoTranslate == true {
                        senderPrefBadge(
                            alwaysTranslateSummary(for: pref),
                            foreground: palette.accentPrimary,
                            background: palette.accentPrimarySoft
                        )
                    } else if pref.autoTranslate == false {
                        senderPrefBadge(
                            store.l("settings.sender_prefs.badge.never_translate"),
                            foreground: palette.inkSecondary,
                            background: palette.surfaceSubtle
                        )
                    }

                    if pref.forceLightPaper == true {
                        senderPrefBadge(
                            store.l("settings.sender_prefs.badge.light_paper"),
                            foreground: palette.accentWarning,
                            background: palette.accentWarningSoft
                        )
                    } else if pref.forceLightPaper == false {
                        senderPrefBadge(
                            store.l("settings.sender_prefs.badge.dark_adaptive"),
                            foreground: palette.inkSecondary,
                            background: palette.surfaceSubtle
                        )
                    }

                    if let defaultCategory = pref.defaultCategory {
                        let (fg, bg) = senderCategoryBadgeColors(for: defaultCategory)
                        senderPrefBadge(
                            store.lf(
                                "settings.sender_prefs.badge.route_category",
                                defaultCategory.localizedTitle(localeCode: store.effectiveLocaleCode)
                            ),
                            foreground: fg,
                            background: bg
                        )
                    }

                    if pref.unsubscribedAtTs != nil {
                        senderPrefBadge(
                            store.l("subscriptions.badge.unsubscribed"),
                            foreground: palette.accentSuccess,
                            background: palette.accentSuccessSoft
                        )
                    }
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeIconButton(
                systemImage: "arrow.counterclockwise",
                isDestructive: true,
                size: 26,
                iconSize: 11.5,
                helpText: store.l("settings.sender_prefs.reset_help"),
                accessibilityLabelText: store.l("settings.sender_prefs.reset_help")
            ) {
                Task { await store.resetSenderPreference(for: pref.senderAddr) }
            }
        }
    }

    private func alwaysTranslateSummary(for pref: SenderPreference) -> String {
        var parts = [store.l("settings.sender_prefs.badge.always_translate")]
        if let mode = pref.parsedDisplayMode {
            parts.append(mode.localizedTitle(localeCode: store.effectiveLocaleCode))
        }
        if let engine = pref.parsedEngine {
            parts.append(engine.localizedTitle(localeCode: store.effectiveLocaleCode))
        }
        return parts.joined(separator: " · ")
    }

    private func senderCategoryBadgeColors(for category: MailCategory) -> (Color, Color) {
        switch category {
        case .primary:
            (palette.accentPrimary, palette.accentPrimarySoft)
        case .promotions:
            (palette.accentWarning, palette.accentWarningSoft)
        case .newsletters:
            (palette.accentAi, palette.accentAiSoft)
        case .updates:
            (palette.inkSecondary, palette.surfaceSubtle)
        }
    }

    private func senderPrefBadge(_ text: String, foreground: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(foreground)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                    .fill(background)
            )
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}

// MARK: - AI Assistant

private struct AiSettingsTab: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var apiKeyInput: String = ""
    @State private var saved: Bool = false
    @State private var hasUnsavedChanges: Bool = false

    @State private var fetchedModels: [AiModelInfo] = []
    @State private var isFetchingModels: Bool = false
    @State private var modelsError: String? = nil

    @State private var detectedClis: [AiCliInfo] = []
    @State private var isDetectingClis: Bool = false

    @State private var isTesting: Bool = false
    @State private var isSaving: Bool = false
    @State private var saveError: String? = nil
    @State private var testStatusOk: String? = nil
    @State private var testStatusError: String? = nil

    private var translationEngineBinding: Binding<TranslationEngine> {
        Binding(
            get: { store.preferredTranslationEngine },
            set: { store.setPreferredTranslationEngine($0) }
        )
    }

    private var aiEnabledBinding: Binding<Bool> {
        Binding(
            get: { store.settings.ai.enabled },
            set: { newVal in
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    store.settings.ai.enabled = newVal
                }
                markDirty()
            }
        )
    }

    private var protocolBinding: Binding<OpenAiProtocol> {
        Binding(
            get: { store.settings.ai.apiProtocol },
            set: {
                store.settings.ai.apiProtocol = $0
                markDirty()
            }
        )
    }

    private var reasoningEffortBinding: Binding<ReasoningEffort> {
        Binding(
            get: { store.settings.ai.reasoningEffort },
            set: {
                store.settings.ai.reasoningEffort = $0
                markDirty()
            }
        )
    }

    private var cliPresetBinding: Binding<AiCliPreset> {
        Binding(
            get: { store.settings.ai.cliPreset },
            set: {
                store.settings.ai.cliPreset = $0
                fetchedModels = []
                modelsError = nil
                markDirty()
            }
        )
    }

    private var cliProtocolBinding: Binding<AiCliProtocol> {
        Binding(
            get: { store.settings.ai.cliProtocol },
            set: {
                store.settings.ai.cliProtocol = $0
                markDirty()
            }
        )
    }

    private var targetLanguageBinding: Binding<TranslationTargetLanguage> {
        Binding(
            get: { TranslationTargetLanguage.from(code: store.settings.ai.targetLanguage) },
            set: {
                store.settings.ai.targetLanguage = $0.aiLanguageCode
                markDirty()
            }
        )
    }

    private var outputLanguageBinding: Binding<AiOutputLanguage> {
        Binding(
            get: { AiOutputLanguage.from(code: store.settings.ai.outputLanguage) },
            set: {
                store.settings.ai.outputLanguage = $0.rawValue
                markDirty()
            }
        )
    }

    private var autoSummarizeBinding: Binding<Bool> {
        Binding(
            get: { store.settings.ai.autoSummarize },
            set: {
                store.settings.ai.autoSummarize = $0
                markDirty()
            }
        )
    }

    private var autoTranslateForeignBinding: Binding<Bool> {
        Binding(
            get: { store.autoTranslateForeignEmails },
            set: { store.setAutoTranslateForeignEmails($0) }
        )
    }

    private var activeCliInfo: AiCliInfo? {
        detectedClis.first(where: { $0.preset == store.settings.ai.cliPreset })
    }

    private var aiFooterHint: String? {
        if !store.settings.ai.enabled {
            return store.l("settings.ai.disabled_hint")
        } else if store.settings.ai.backend == .cli {
            return store.l("settings.ai.cli_sandbox_hint")
        }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsScrollContainer {
                // Translation Engine
                SettingsSectionCard(
                    title: store.l("settings.translation.section"),
                    footer: store.l("settings.translation.hint")
                ) {
                    SettingsControlRow(label: store.l("settings.translation.engine")) {
                        Picker("", selection: translationEngineBinding) {
                            ForEach(TranslationEngine.allCases) { engine in
                                Text(engine.localizedTitle(localeCode: store.effectiveLocaleCode)).tag(engine)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 240, alignment: .trailing)
                    }

                    SettingsRowDivider()

                    SettingsToggleRow(
                        label: store.l("settings.translation.auto_foreign"),
                        isOn: autoTranslateForeignBinding
                    )
                }

                // AI Assistant Configuration
                SettingsSectionCard(
                    title: store.l("settings.tab.ai"),
                    footer: aiFooterHint
                ) {
                    SettingsToggleRow(label: store.l("settings.ai.enable"), isOn: aiEnabledBinding)

                    if store.settings.ai.enabled {
                        SettingsRowDivider()

                        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                            SettingsSelectableCard(
                                icon: "network",
                                title: store.l("settings.ai.backend.api"),
                                badge: store.l("settings.ai.badge.openai_dual"),
                                description: store.l("settings.ai.backend.api_desc"),
                                isSelected: store.settings.ai.backend == .api
                            ) {
                                switchBackend(.api)
                            }

                            SettingsSelectableCard(
                                icon: "terminal",
                                title: store.l("settings.ai.backend.cli"),
                                badge: store.l("settings.ai.badge.acp_first"),
                                description: store.l("settings.ai.backend.cli_desc"),
                                isSelected: store.settings.ai.backend == .cli
                            ) {
                                switchBackend(.cli)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)

                        SettingsRowDivider()

                        if store.settings.ai.backend == .api {
                            SettingsControlRow(label: store.l("settings.ai.protocol_label")) {
                                Picker("", selection: protocolBinding) {
                                    ForEach(OpenAiProtocol.allCases) { proto in
                                        Text(proto.localizedTitle(localeCode: store.effectiveLocaleCode)).tag(proto)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 280, alignment: .trailing)
                            }

                            SettingsRowDivider()

                            SettingsInputRow(
                                label: store.l("settings.ai.base_url"),
                                placeholder: "https://api.openai.com/v1",
                                text: Binding(
                                    get: { store.settings.ai.baseUrl },
                                    set: {
                                        store.settings.ai.baseUrl = $0
                                        markDirty()
                                    }
                                )
                            )

                            SettingsRowDivider()

                            HStack(spacing: PlumeMetrics.space3) {
                                HStack(spacing: 6) {
                                    Text(store.l("settings.ai.api_key_short"))
                                        .plumeFont(PlumeTypography.callout)
                                        .foregroundStyle(palette.inkPrimary)
                                    if store.settings.ai.apiKeyVaultId != nil && apiKeyInput.isEmpty {
                                        Text(store.l("settings.ai.api_key_configured"))
                                            .plumeFont(PlumeTypography.keycap)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1.5)
                                            .background(palette.accentSuccessSoft)
                                            .foregroundStyle(palette.accentSuccess)
                                            .clipShape(Capsule())
                                    }
                                }
                                Spacer(minLength: PlumeMetrics.space2)
                                SettingsInputField(
                                    placeholder: store.l("settings.ai.api_key_placeholder"),
                                    text: Binding(
                                        get: { apiKeyInput },
                                        set: {
                                            apiKeyInput = $0
                                            markDirty()
                                        }
                                    ),
                                    isSecure: true
                                )
                                .frame(width: 280)
                            }

                            SettingsRowDivider()

                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: PlumeMetrics.space2) {
                                    Text(store.l("settings.ai.model"))
                                        .plumeFont(PlumeTypography.callout)
                                        .foregroundStyle(palette.inkPrimary)
                                    Spacer(minLength: PlumeMetrics.space2)
                                    HStack(spacing: 6) {
                                        SettingsInputField(
                                            placeholder: "gpt-4o-mini",
                                            text: Binding(
                                                get: { store.settings.ai.model },
                                                set: {
                                                    store.settings.ai.model = $0
                                                    markDirty()
                                                }
                                            )
                                        )

                                        if !fetchedModels.isEmpty {
                                            Menu {
                                                ForEach(fetchedModels) { model in
                                                    Button {
                                                        store.settings.ai.model = model.id
                                                        markDirty()
                                                    } label: {
                                                        HStack {
                                                            Text(model.id)
                                                            if model.id == store.settings.ai.model {
                                                                Image(systemName: "checkmark")
                                                            }
                                                        }
                                                    }
                                                }
                                            } label: {
                                                Text(store.lf("settings.ai.models_count", Int64(fetchedModels.count)))
                                                    .plumeFont(PlumeTypography.caption)
                                            }
                                            .fixedSize()
                                            .controlSize(.small)
                                        }

                                        Button {
                                            Task { await fetchUpstreamModels() }
                                        } label: {
                                            if isFetchingModels {
                                                ProgressView()
                                                    .controlSize(.small)
                                            } else {
                                                Text(store.l("settings.ai.fetch_models"))
                                            }
                                        }
                                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                                        .fixedSize()
                                        .disabled(isFetchingModels || store.settings.ai.baseUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                    }
                                    .frame(width: 280)
                                }

                                if let err = modelsError {
                                    Text(err)
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(palette.accentDanger)
                                        .lineLimit(2)
                                }
                            }
                        } else {
                            SettingsControlRow(label: store.l("settings.ai.cli_protocol_label")) {
                                Picker("", selection: cliProtocolBinding) {
                                    ForEach(AiCliProtocol.allCases) { proto in
                                        Text(proto.localizedTitle(localeCode: store.effectiveLocaleCode)).tag(proto)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 280, alignment: .trailing)
                            }

                            SettingsRowDivider()

                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: PlumeMetrics.space2) {
                                    Text(store.l("settings.ai.cli_preset_label"))
                                        .plumeFont(PlumeTypography.callout)
                                        .foregroundStyle(palette.inkPrimary)
                                    Spacer(minLength: PlumeMetrics.space2)
                                    HStack(spacing: 6) {
                                        Picker("", selection: cliPresetBinding) {
                                            ForEach(AiCliPreset.allCases) { preset in
                                                Text(preset.localizedTitle(localeCode: store.effectiveLocaleCode)).tag(preset)
                                            }
                                        }
                                        .labelsHidden()
                                        .frame(maxWidth: .infinity, alignment: .trailing)

                                        if isDetectingClis {
                                            ProgressView()
                                                .controlSize(.small)
                                                .frame(width: 26, height: 26)
                                        } else {
                                            PlumeIconButton(
                                                systemImage: "arrow.clockwise",
                                                size: 26,
                                                iconSize: 12,
                                                helpText: store.l("settings.ai.cli_detect_refresh")
                                            ) {
                                                Task { await detectLocalClis() }
                                            }
                                        }
                                    }
                                    .frame(width: 280)
                                }

                                if store.settings.ai.cliPreset != .custom, let info = activeCliInfo {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(info.acpAvailable ? palette.accentSuccess : (info.available ? palette.accentPrimary : palette.accentWarning))
                                            .frame(width: 6, height: 6)
                                        if info.acpAvailable, let path = info.acpPath ?? info.path {
                                            Text(store.lf("settings.ai.cli_status_acp_ready", path))
                                                .plumeFont(PlumeTypography.keycap)
                                                .foregroundStyle(palette.inkSecondary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        } else if info.available, let path = info.path {
                                            Text(store.lf("settings.ai.cli_status_headless_only", path))
                                                .plumeFont(PlumeTypography.caption)
                                                .foregroundStyle(palette.inkSecondary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        } else {
                                            Text(store.l("settings.ai.cli_status_missing"))
                                                .plumeFont(PlumeTypography.caption)
                                                .foregroundStyle(palette.accentWarning)
                                        }
                                    }
                                }
                            }

                            SettingsRowDivider()

                            if store.settings.ai.cliPreset == .custom {
                                SettingsInputRow(
                                    label: store.l("settings.ai.cli_custom_cmd"),
                                    placeholder: store.l("settings.ai.cli_custom_cmd_placeholder"),
                                    text: Binding(
                                        get: { store.settings.ai.cliCommand },
                                        set: {
                                            store.settings.ai.cliCommand = $0
                                            markDirty()
                                        }
                                    )
                                )
                            } else {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: PlumeMetrics.space2) {
                                        Text(store.l("settings.ai.cli_model"))
                                            .plumeFont(PlumeTypography.callout)
                                            .foregroundStyle(palette.inkPrimary)
                                        Spacer(minLength: PlumeMetrics.space2)
                                        HStack(spacing: 6) {
                                            SettingsInputField(
                                                placeholder: store.l("settings.ai.cli_model_placeholder"),
                                                text: Binding(
                                                    get: { store.settings.ai.cliModel },
                                                    set: {
                                                        store.settings.ai.cliModel = $0
                                                        markDirty()
                                                    }
                                                )
                                            )

                                            if !fetchedModels.isEmpty {
                                                Menu {
                                                    ForEach(fetchedModels) { model in
                                                        Button {
                                                            store.settings.ai.cliModel = model.id
                                                            markDirty()
                                                        } label: {
                                                            HStack {
                                                                Text(model.id)
                                                                if model.id == store.settings.ai.cliModel {
                                                                    Image(systemName: "checkmark")
                                                                }
                                                            }
                                                        }
                                                    }
                                                } label: {
                                                    Text(store.lf("settings.ai.models_count", Int64(fetchedModels.count)))
                                                        .plumeFont(PlumeTypography.caption)
                                                }
                                                .fixedSize()
                                                .controlSize(.small)
                                            }

                                            if store.settings.ai.cliProtocol != .headless {
                                                Button {
                                                    Task { await fetchUpstreamModels() }
                                                } label: {
                                                    if isFetchingModels {
                                                        ProgressView()
                                                            .controlSize(.small)
                                                    } else {
                                                        Text(store.l("settings.ai.fetch_models"))
                                                    }
                                                }
                                                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                                                .fixedSize()
                                                .disabled(isFetchingModels)
                                            }
                                        }
                                        .frame(width: 280)
                                    }

                                    if let err = modelsError {
                                        Text(err)
                                            .plumeFont(PlumeTypography.caption)
                                            .foregroundStyle(palette.accentDanger)
                                            .lineLimit(2)
                                    }
                                }

                                SettingsRowDivider()

                                SettingsInputRow(
                                    label: store.l("settings.ai.cli_path"),
                                    placeholder: store.l("settings.ai.cli_path_placeholder"),
                                    text: Binding(
                                        get: { store.settings.ai.cliCommand },
                                        set: {
                                            store.settings.ai.cliCommand = $0
                                            markDirty()
                                        }
                                    )
                                )
                            }
                        }

                        SettingsRowDivider()

                        SettingsControlRow(label: store.l("settings.ai.reasoning_effort")) {
                            Picker("", selection: reasoningEffortBinding) {
                                ForEach(ReasoningEffort.allCases) { effort in
                                    Text(effort.localizedTitle(localeCode: store.effectiveLocaleCode)).tag(effort)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 240, alignment: .trailing)
                        }

                        SettingsRowDivider()

                        SettingsControlRow(label: store.l("settings.ai.output_language")) {
                            Picker("", selection: outputLanguageBinding) {
                                ForEach(AiOutputLanguage.allCases) { lang in
                                    Text(lang.localizedTitle(localeCode: store.effectiveLocaleCode)).tag(lang)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 240, alignment: .trailing)
                        }

                        SettingsRowDivider()

                        SettingsToggleRow(label: store.l("settings.ai.auto_summarize"), isOn: autoSummarizeBinding)

                        SettingsRowDivider()

                        SettingsControlRow(label: store.l("settings.ai.target_language")) {
                            Picker("", selection: targetLanguageBinding) {
                                ForEach(TranslationTargetLanguage.allCases) { lang in
                                    Text(lang.nativeName).tag(lang)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 240, alignment: .trailing)
                        }
                    }
                }
            }

            SettingsFooterBar {
                if isSaving {
                    ProgressView().controlSize(.small)
                    Text(store.l("settings.ai.saving"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                } else if let err = saveError {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentDanger)
                    Text(err)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentDanger)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else if let err = testStatusError {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentDanger)
                    Text(err)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentDanger)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else if let ok = testStatusOk {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentSuccess)
                    Text(ok)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentSuccess)
                        .lineLimit(1)
                } else if hasUnsavedChanges {
                    Circle()
                        .fill(palette.accentWarning)
                        .frame(width: 7, height: 7)
                    Text(store.l("settings.ai.unsaved_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentWarning)
                } else if saved {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentSuccess)
                    Text(store.l("common.saved"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentSuccess)
                } else {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkTertiary)
                    Text(store.l("settings.ai.saved_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }

                Spacer(minLength: PlumeMetrics.space2)

                if store.settings.ai.enabled {
                    Button {
                        Task { await runAiTest() }
                    } label: {
                        if isTesting {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text(store.l("settings.ai.testing"))
                            }
                        } else {
                            Text(store.l("settings.ai.test"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                    .disabled(isTesting || isSaving)
                }

                Button(store.l("settings.ai.save")) {
                    saveAiSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: hasUnsavedChanges ? .primary : .secondary))
                .disabled(isSaving || !hasUnsavedChanges)
            }
        }
        .task {
            await detectLocalClis()
        }
    }

    private func switchBackend(_ backend: AiBackend) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.settings.ai.backend = backend
        }
        fetchedModels = []
        modelsError = nil
        markDirty()
        if backend == .cli && detectedClis.isEmpty {
            Task { await detectLocalClis() }
        }
    }

    private func markDirty() {
        saved = false
        hasUnsavedChanges = true
        saveError = nil
        testStatusOk = nil
        testStatusError = nil
    }

    private var draftApiKey: String? {
        let trimmed = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func fetchUpstreamModels() async {
        isFetchingModels = true
        modelsError = nil
        defer { isFetchingModels = false }
        do {
            let models = try await store.client.aiListModels(
                config: store.settings.ai,
                apiKeyPlaintext: draftApiKey
            )
            fetchedModels = models
            if store.settings.ai.backend == .api {
                if store.settings.ai.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   let first = models.first {
                    store.settings.ai.model = first.id
                    markDirty()
                }
            } else {
                if store.settings.ai.cliModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   let first = models.first {
                    store.settings.ai.cliModel = first.id
                    markDirty()
                }
            }
        } catch {
            modelsError = error.localizedDescription
        }
    }

    private func detectLocalClis() async {
        isDetectingClis = true
        defer { isDetectingClis = false }
        if let list = try? await store.client.aiDetectClis() {
            detectedClis = list
        }
    }

    private func runAiTest() async {
        isTesting = true
        testStatusOk = nil
        testStatusError = nil
        defer { isTesting = false }
        do {
            let res = try await store.client.aiTest(
                config: store.settings.ai,
                apiKeyPlaintext: draftApiKey
            )
            if res.ok {
                let proto = res.protocolUsed ?? store.settings.ai.backend.rawValue
                testStatusOk = store.lf("settings.ai.test_ok", proto, Int64(res.latencyMs))
            } else {
                testStatusError = res.message
            }
        } catch {
            testStatusError = error.localizedDescription
        }
    }

    private func saveAiSettings() {
        guard !isSaving else { return }
        isSaving = true
        saveError = nil
        Task {
            defer { isSaving = false }
            do {
                let updated = try await store.client.updateSettings(
                    store.settings,
                    aiApiKey: draftApiKey
                )
                store.settings = updated
                store.briefingNeedsAiConfig = false
                store.askInboxNeedsAiConfig = false
                apiKeyInput = ""
                hasUnsavedChanges = false
                saved = true
            } catch {
                saveError = store.lf("settings.ai.save_failed", error.localizedDescription)
            }
        }
    }
}

// MARK: - Smart Mail Rules

private struct RulesSettingsTab: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @State private var aiPrompt: String = ""
    @State private var pendingDeleteRule: MailRule? = nil

    var body: some View {
        VStack(spacing: 0) {
            SettingsScrollContainer {
                // Header
                HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                    Text(store.l("rules.title"))
                        .plumeFont(PlumeTypography.windowTitle)
                        .foregroundStyle(palette.inkPrimary)

                    Spacer(minLength: PlumeMetrics.space2)

                    Button {
                        store.openNewRuleEditor()
                    } label: {
                        Label(store.l("rules.new_button"), systemImage: "plus")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .focusEffectDisabled()
                }
                .padding(.horizontal, PlumeMetrics.space1)

                // Inline status / error toast strip
                if let err = store.ruleErrorMessage, !err.isEmpty {
                    ruleFeedbackStrip(
                        text: err,
                        icon: "exclamationmark.triangle.fill",
                        tint: palette.accentDanger,
                        background: palette.accentDangerSoft
                    ) {
                        store.ruleErrorMessage = nil
                    }
                } else if let status = store.ruleStatusMessage, !status.isEmpty {
                    ruleFeedbackStrip(
                        text: status,
                        icon: "checkmark.circle.fill",
                        tint: palette.accentSuccess,
                        background: palette.accentSuccessSoft
                    ) {
                        store.ruleStatusMessage = nil
                    }
                }

                // Inline AI Rule Builder Card
                SettingsSectionCard(
                    title: store.l("rules.ai.section"),
                    footer: store.l("rules.ai.hint")
                ) {
                    HStack(spacing: PlumeMetrics.space2 + 2) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(palette.accentAi)
                            .frame(width: 20)

                        SettingsInputField(
                            placeholder: store.l("rules.ai.placeholder"),
                            text: $aiPrompt,
                            commitOnBlur: false,
                            onCommit: triggerAiGenerate
                        )

                        let canGenerate = !aiPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !store.aiRuleParsing
                        Button {
                            triggerAiGenerate()
                        } label: {
                            HStack(spacing: 6) {
                                if store.aiRuleParsing {
                                    ProgressView()
                                        .controlSize(.mini)
                                        .scaleEffect(0.75)
                                }
                                Text(store.l(store.aiRuleParsing ? "rules.ai.generating" : "rules.ai.generate"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: canGenerate ? .primary : .secondary, compact: true))
                        .focusEffectDisabled()
                        .disabled(!canGenerate)
                    }
                }

                // Saved Rules List Card
                SettingsSectionCard(
                    title: store.lf("rules.list.section", Int64(store.mailRules.count))
                ) {
                    if store.mailRules.isEmpty {
                        emptyRulesState
                    } else {
                        ForEach(Array(store.mailRules.enumerated()), id: \.element.id) { index, rule in
                            if index > 0 {
                                SettingsRowDivider()
                            }
                            ruleRow(rule)
                        }
                    }
                }
            }

            SettingsFooterBar {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkSecondary)
                Text(store.l("rules.list.footer"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                Spacer()
            }
        }
        .onAppear {
            Task { await store.refreshMailRules() }
        }
        .sheet(item: $store.mailRuleEditorSession, onDismiss: {
            store.dismissRuleEditor()
        }) { session in
            MailRuleEditorSheet(
                store: store,
                session: session
            )
        }
        .alert(
            store.l("rules.delete_confirm.title"),
            isPresented: Binding(
                get: { pendingDeleteRule != nil },
                set: { if !$0 { pendingDeleteRule = nil } }
            ),
            presenting: pendingDeleteRule
        ) { rule in
            Button(store.l("action.cancel"), role: .cancel) {
                pendingDeleteRule = nil
            }
            Button(store.l("action.delete"), role: .destructive) {
                let targetId = rule.id
                pendingDeleteRule = nil
                Task { await store.deleteMailRule(id: targetId) }
            }
        } message: { rule in
            Text(store.lf("rules.delete_confirm.message", rule.name))
        }
    }

    private func triggerAiGenerate() {
        let prompt = aiPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, !store.aiRuleParsing else { return }
        Task {
            await store.generateMailRuleWithAI(prompt: prompt)
            if store.mailRuleEditorSession != nil {
                aiPrompt = ""
            }
        }
    }

    private func ruleFeedbackStrip(
        text: String,
        icon: String,
        tint: Color,
        background: Color,
        onDismiss: @escaping () -> Void
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(shape.fill(background))
        .overlay(shape.strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }

    private var emptyRulesState: some View {
        let templates = MailRuleHelper.starterTemplates(localeCode: store.effectiveLocaleCode)
        return VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(palette.accentPrimarySoft)
                    .frame(width: 44, height: 44)
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)
            }

            VStack(spacing: 4) {
                Text(store.l("rules.empty.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(store.l("rules.empty.desc"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }

            VStack(spacing: PlumeMetrics.space2) {
                Text(store.l("rules.empty.templates_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)

                HStack(spacing: PlumeMetrics.space2) {
                    ForEach(Array(templates.enumerated()), id: \.offset) { _, tpl in
                        Button {
                            store.openNewRuleEditor(template: tpl)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus.circle")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text(tpl.name)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .focusEffectDisabled()
                    }
                }
            }
            .padding(.top, PlumeMetrics.space1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, PlumeMetrics.space4)
    }

    private func ruleRow(_ rule: MailRule) -> some View {
        let locale = store.effectiveLocaleCode
        let isRunning = store.runningRuleIds.contains(rule.id)
        let condSummary = MailRuleHelper.conditionSummary(for: rule, localeCode: locale)
        let actSummary = MailRuleHelper.actionSummary(for: rule, localeCode: locale)

        return HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            Toggle(
                "",
                isOn: Binding(
                    get: { rule.enabled },
                    set: { _ in
                        Task { await store.toggleMailRuleEnabled(rule) }
                    }
                )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
            .focusEffectDisabled()

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(rule.name)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(rule.enabled ? palette.inkPrimary : palette.inkSecondary)
                        .lineLimit(1)

                    if rule.hitCount > 0 {
                        rulePill(
                            store.lf("rules.badge.hits", Int64(rule.hitCount)),
                            foreground: palette.accentPrimary,
                            background: palette.accentPrimarySoft
                        )
                    }

                    if rule.stopProcessing {
                        rulePill(
                            store.l("rules.badge.stop"),
                            foreground: palette.inkSecondary,
                            background: palette.surfaceSubtle
                        )
                    }
                }

                Text("\(condSummary) → \(actSummary)")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 4) {
                if isRunning {
                    ProgressView()
                        .controlSize(.mini)
                        .frame(width: 26, height: 26)
                } else {
                    PlumeIconButton(
                        systemImage: "play.fill",
                        size: 26,
                        iconSize: 10.5,
                        helpText: store.l("rules.action.run_now_help")
                    ) {
                        Task { await store.runMailRuleNow(id: rule.id) }
                    }
                    .focusEffectDisabled()
                }

                PlumeIconButton(
                    systemImage: "pencil",
                    size: 26,
                    iconSize: 11.5,
                    helpText: store.l("rules.action.edit_help")
                ) {
                    store.openEditRuleEditor(rule)
                }
                .focusEffectDisabled()

                PlumeIconButton(
                    systemImage: "trash",
                    isDestructive: true,
                    size: 26,
                    iconSize: 11.5,
                    helpText: store.l("rules.action.delete_help")
                ) {
                    pendingDeleteRule = rule
                }
                .focusEffectDisabled()
            }
        }
    }

    private func rulePill(_ text: String, foreground: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(foreground)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(background))
    }
}

// MARK: - Rule Editor Sheet

private struct MailRuleEditorSheet: View {
    private struct PreviewTrigger: Hashable {
        let accountId: String?
        let matchMode: RuleMatchMode
        let conditions: [RuleCondition]
    }

    @Bindable var store: AppStore
    let isEditingExisting: Bool
    let aiExplanation: String?
    let initialPreview: RulePreviewResult?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette

    @State private var draft: MailRule
    @State private var previewResult: RulePreviewResult?
    @State private var isLoadingPreview: Bool = false
    @State private var previewError: String? = nil
    @State private var didConsumeInitialPreview: Bool = false
    @State private var isSaving: Bool = false
    @State private var saveError: String? = nil

    init(
        store: AppStore,
        session: MailRuleEditorSession
    ) {
        self.store = store
        self.isEditingExisting = session.isEditingExisting
        self.aiExplanation = session.aiExplanation
        self.initialPreview = session.initialPreview
        _draft = State(initialValue: MailRuleHelper.normalizedForEditor(session.rule))
        _previewResult = State(initialValue: session.initialPreview)
    }

    private var previewTrigger: PreviewTrigger {
        PreviewTrigger(
            accountId: draft.accountId,
            matchMode: draft.matchMode,
            conditions: draft.conditions
        )
    }

    private var validationError: String? {
        MailRuleHelper.clientValidationError(for: draft, localeCode: store.effectiveLocaleCode)
    }

    private var availableFolders: [FolderInfo] {
        let scoped: [FolderInfo]
        if let aid = draft.accountId, !aid.isEmpty {
            scoped = store.folders.filter { $0.accountId == aid }
        } else {
            scoped = store.folders
        }
        var seen = Set<String>()
        var unique: [FolderInfo] = []
        for folder in scoped where seen.insert(folder.path).inserted {
            unique.append(folder)
        }
        return unique
    }

    var body: some View {
        VStack(spacing: 0) {
            // Sheet Header
            HStack(spacing: PlumeMetrics.space2) {
                Text(store.l(isEditingExisting ? "rules.editor.title_edit" : "rules.editor.title_new"))
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)

                Spacer()

                PlumeIconButton(systemImage: "xmark", size: 26, iconSize: 11) {
                    dismiss()
                }
                .focusEffectDisabled()
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.vertical, PlumeMetrics.space3)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            // Scrollable Editor Form
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    if let explanation = aiExplanation, !explanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        aiExplanationBanner(explanation)
                    }

                    // Name, Scope & Match Mode
                    PlumeGlassCard(
                        cornerRadius: PlumeMetrics.radiusMd,
                        padding: EdgeInsets(
                            top: PlumeMetrics.space3,
                            leading: PlumeMetrics.space4,
                            bottom: PlumeMetrics.space3,
                            trailing: PlumeMetrics.space4
                        ),
                        elevation: .card
                    ) {
                        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                            SettingsControlRow(label: store.l("rules.editor.name_label")) {
                                SettingsInputField(
                                    placeholder: store.l("rules.editor.name_placeholder"),
                                    text: $draft.name
                                )
                                .frame(width: 340)
                            }

                            SettingsRowDivider()

                            SettingsControlRow(label: store.l("rules.editor.account_label")) {
                                Picker(
                                    "",
                                    selection: Binding(
                                        get: { draft.accountId ?? "" },
                                        set: { draft.accountId = $0.isEmpty ? nil : $0 }
                                    )
                                ) {
                                    Text(store.l("rules.editor.account_all")).tag("")
                                    ForEach(store.accounts) { acct in
                                        Text("\(acct.displayName) (\(acct.email.address))")
                                            .tag(acct.id)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 340, alignment: .trailing)
                            }

                            SettingsRowDivider()

                            SettingsControlRow(label: store.l("rules.editor.match_mode_label")) {
                                Picker("", selection: $draft.matchMode) {
                                    ForEach(RuleMatchMode.allCases) { mode in
                                        Text(mode.localizedTitle(localeCode: store.effectiveLocaleCode))
                                            .tag(mode)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.segmented)
                                .frame(width: 240)
                            }
                        }
                    }

                    // Conditions Section
                    SettingsSectionCard(
                        title: store.l("rules.editor.conditions_section"),
                        headerAccessory: {
                            Button {
                                draft.conditions.append(RuleCondition(field: .subject, op: .contains, value: ""))
                            } label: {
                                Label(store.l("rules.editor.add_condition"), systemImage: "plus")
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()
                            .disabled(draft.conditions.count >= 10)
                        }
                    ) {
                        ForEach(Array(draft.conditions.enumerated()), id: \.element.id) { idx, cond in
                            if idx > 0 {
                                SettingsRowDivider()
                            }
                            conditionRow(conditionId: cond.id)
                        }
                    }

                    // Actions Section
                    SettingsSectionCard(
                        title: store.l("rules.editor.actions_section"),
                        headerAccessory: {
                            Button {
                                draft.actions.append(RuleAction(kind: .markRead))
                            } label: {
                                Label(store.l("rules.editor.add_action"), systemImage: "plus")
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()
                            .disabled(draft.actions.count >= 6)
                        }
                    ) {
                        ForEach(Array(draft.actions.enumerated()), id: \.element.id) { idx, act in
                            if idx > 0 {
                                SettingsRowDivider()
                            }
                            actionRow(actionId: act.id)
                        }

                        SettingsRowDivider()

                        SettingsToggleRow(
                            label: store.l("rules.editor.stop_processing"),
                            isOn: $draft.stopProcessing
                        )
                    }

                    // Live Dry-Run Preview Card
                    SettingsSectionCard(title: store.l("rules.editor.preview_section")) {
                        livePreviewContent
                    }
                }
                .padding(.horizontal, PlumeMetrics.space5)
                .padding(.vertical, PlumeMetrics.space4)
            }

            // Footer Bar
            SettingsFooterBar {
                if let err = saveError ?? validationError {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.circle")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.accentDanger)
                        Text(err)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentDanger)
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button(store.l("action.cancel")) {
                    dismiss()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                .focusEffectDisabled()

                Button(store.l(isSaving ? "rules.editor.saving" : "rules.editor.save")) {
                    saveDraft()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary))
                .focusEffectDisabled()
                .disabled(validationError != nil || isSaving)
            }
        }
        .background(palette.canvasList)
        .frame(width: 600, height: 620)
        .onChange(of: draft) { _, _ in
            if saveError != nil {
                saveError = nil
            }
        }
        .task(id: previewTrigger) {
            if !didConsumeInitialPreview, initialPreview != nil {
                didConsumeInitialPreview = true
                return
            }
            didConsumeInitialPreview = true
            await runDebouncedPreview()
        }
    }

    private func aiExplanationBanner(_ explanation: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(store.l("rules.editor.ai_draft_label"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                Text(explanation)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.accentAiSoft))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1))
    }

    @ViewBuilder
    private func conditionRow(conditionId: UUID) -> some View {
        if let index = draft.conditions.firstIndex(where: { $0.id == conditionId }) {
            let cond = draft.conditions[index]
            let locale = store.effectiveLocaleCode
            let fieldBinding = Binding<RuleConditionField>(
                get: { draft.conditions.first(where: { $0.id == conditionId })?.field ?? .subject },
                set: { newField in
                    guard let i = draft.conditions.firstIndex(where: { $0.id == conditionId }) else { return }
                    let oldField = draft.conditions[i].field
                    draft.conditions[i].field = newField
                    if !newField.supportedOperators.contains(draft.conditions[i].op) {
                        draft.conditions[i].op = newField.defaultOperator
                    }
                    let oldIsStructured = oldField.isBooleanField || oldField == .category
                    let newIsStructured = newField.isBooleanField || newField == .category
                    if oldIsStructured != newIsStructured || (oldIsStructured && oldField != newField) {
                        draft.conditions[i].value = newField.defaultValue
                    }
                }
            )
            let opBinding = Binding<RuleConditionOp>(
                get: { draft.conditions.first(where: { $0.id == conditionId })?.op ?? .contains },
                set: { newOp in
                    guard let i = draft.conditions.firstIndex(where: { $0.id == conditionId }) else { return }
                    draft.conditions[i].op = newOp
                }
            )
            let valBinding = Binding<String>(
                get: { draft.conditions.first(where: { $0.id == conditionId })?.value ?? "" },
                set: { newVal in
                    guard let i = draft.conditions.firstIndex(where: { $0.id == conditionId }) else { return }
                    draft.conditions[i].value = newVal
                }
            )

            HStack(spacing: PlumeMetrics.space2) {
                Picker("", selection: fieldBinding) {
                    ForEach(RuleConditionField.allCases) { field in
                        Text(field.localizedTitle(localeCode: locale)).tag(field)
                    }
                }
                .labelsHidden()
                .frame(width: 130)

                Picker("", selection: opBinding) {
                    ForEach(cond.field.supportedOperators) { op in
                        Text(op.localizedTitle(localeCode: locale)).tag(op)
                    }
                }
                .labelsHidden()
                .frame(width: 112)

                if cond.field.isBooleanField {
                    Picker("", selection: valBinding) {
                        Text(store.l("rules.bool.yes")).tag("true")
                        Text(store.l("rules.bool.no")).tag("false")
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(maxWidth: .infinity)
                } else if cond.field == .category {
                    Picker("", selection: valBinding) {
                        ForEach(MailCategory.allCases) { cat in
                            Text(cat.localizedTitle(localeCode: locale)).tag(cat.rawValue)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                } else {
                    SettingsInputField(
                        placeholder: store.l(
                            cond.field == .fromDomain
                                ? "rules.editor.domain_placeholder"
                                : "rules.editor.condition_value_placeholder"
                        ),
                        text: valBinding
                    )
                    .frame(maxWidth: .infinity)
                }

                if draft.conditions.count > 1 {
                    PlumeIconButton(systemImage: "minus.circle", isDestructive: true, size: 24, iconSize: 12) {
                        draft.conditions.removeAll { $0.id == conditionId }
                    }
                    .focusEffectDisabled()
                }
            }
        }
    }

    @ViewBuilder
    private func actionRow(actionId: UUID) -> some View {
        if let index = draft.actions.firstIndex(where: { $0.id == actionId }) {
            let action = draft.actions[index]
            let locale = store.effectiveLocaleCode
            let kindBinding = Binding<RuleActionKind>(
                get: { draft.actions.first(where: { $0.id == actionId })?.kind ?? .archive },
                set: { newKind in
                    guard let i = draft.actions.firstIndex(where: { $0.id == actionId }) else { return }
                    draft.actions[i].kind = newKind
                    draft.actions[i].value = newKind.defaultValue
                }
            )
            let valBinding = Binding<String>(
                get: { draft.actions.first(where: { $0.id == actionId })?.value ?? "" },
                set: { newVal in
                    guard let i = draft.actions.firstIndex(where: { $0.id == actionId }) else { return }
                    draft.actions[i].value = newVal
                }
            )

            HStack(spacing: PlumeMetrics.space2) {
                Picker("", selection: kindBinding) {
                    ForEach(RuleActionKind.allCases) { kind in
                        Text(kind.localizedTitle(localeCode: locale)).tag(kind)
                    }
                }
                .labelsHidden()
                .frame(width: 170)

                switch action.kind {
                case .setCategory:
                    Picker("", selection: valBinding) {
                        ForEach(MailCategory.allCases) { cat in
                            Text(cat.localizedTitle(localeCode: locale)).tag(cat.rawValue)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)

                case .markNeedsReply:
                    Picker("", selection: valBinding) {
                        Text(store.l("rules.bool.yes")).tag("true")
                        Text(store.l("rules.bool.no")).tag("false")
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(maxWidth: .infinity)

                case .moveToFolder:
                    HStack(spacing: PlumeMetrics.space1) {
                        SettingsInputField(
                            placeholder: store.l("rules.editor.folder_placeholder"),
                            text: valBinding
                        )
                        if !availableFolders.isEmpty {
                            Menu {
                                ForEach(availableFolders) { folder in
                                    Button(folder.path) {
                                        valBinding.wrappedValue = folder.path
                                    }
                                }
                            } label: {
                                Image(systemName: "folder")
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.inkSecondary)
                                    .frame(width: 26, height: 26)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .fill(palette.surfaceSubtle)
                                    )
                            }
                            .menuStyle(.button)
                            .buttonStyle(.plain)
                            .menuIndicator(.hidden)
                            .focusEffectDisabled()
                        }
                    }
                    .frame(maxWidth: .infinity)

                case .markRead, .star, .archive:
                    Spacer(minLength: 0)
                }

                if draft.actions.count > 1 {
                    PlumeIconButton(systemImage: "minus.circle", isDestructive: true, size: 24, iconSize: 12) {
                        draft.actions.removeAll { $0.id == actionId }
                    }
                    .focusEffectDisabled()
                }
            }
        }
    }

    @ViewBuilder
    private var livePreviewContent: some View {
        if isLoadingPreview {
            HStack(spacing: PlumeMetrics.space2) {
                ProgressView()
                    .controlSize(.small)
                Text(store.l("rules.editor.preview_loading"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(.vertical, 4)
        } else if let previewError, !previewError.isEmpty {
            Text(previewError)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        } else if let preview = previewResult {
            if preview.matchedCount == 0 {
                HStack(spacing: 6) {
                    Image(systemName: "tray")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkTertiary)
                    Text(store.l("rules.editor.preview_empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
            } else {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accentPrimary)
                        Text(store.lf("rules.editor.preview_count", Int64(preview.matchedCount)))
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                    }

                    let shownSamples = Array(preview.samples.prefix(5))
                    if !shownSamples.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(shownSamples) { sample in
                                HStack(spacing: PlumeMetrics.space2) {
                                    Text(sample.from.displayLabel)
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(.medium)
                                        .foregroundStyle(palette.inkPrimary)
                                        .lineLimit(1)
                                        .frame(width: 140, alignment: .leading)

                                    Text(sample.subject.isEmpty ? store.l("common.no_subject") : sample.subject)
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(palette.inkSecondary)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                        .fill(palette.surfaceSubtle)
                                )
                            }
                        }
                    }

                    if preview.matchedCount > shownSamples.count {
                        Text(store.lf("rules.editor.preview_more", Int64(preview.matchedCount - shownSamples.count)))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                    }
                }
            }
        } else {
            Text(store.l("rules.editor.preview_empty"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
        }
    }

    private func runDebouncedPreview() async {
        // Construct a previewable copy even if the user hasn't finished typing a rule name or actions yet
        var previewDraft = draft
        let trimmedName = previewDraft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedName.isEmpty || trimmedName.count > 120 {
            previewDraft.name = "Preview"
        }
        // Preview only evaluates account scope + conditions; use a valid placeholder action so incomplete action inputs don't block condition preview.
        previewDraft.actions = [RuleAction(kind: .star)]
        // Only run preview when conditions themselves are valid
        if MailRuleHelper.clientValidationError(for: previewDraft, localeCode: store.effectiveLocaleCode) != nil {
            previewResult = nil
            previewError = nil
            isLoadingPreview = false
            return
        }

        isLoadingPreview = true
        previewError = nil
        try? await Task.sleep(nanoseconds: 300_000_000)
        guard !Task.isCancelled else { return }

        do {
            let result = try await store.previewMailRule(previewDraft, limit: 8)
            guard !Task.isCancelled else { return }
            previewResult = result
            previewError = nil
        } catch {
            guard !Task.isCancelled else { return }
            previewError = error.localizedDescription
        }
        isLoadingPreview = false
    }

    private func saveDraft() {
        guard !isSaving, validationError == nil else { return }
        isSaving = true
        saveError = nil
        let toSave = draft
        Task {
            defer { isSaving = false }
            let ok = await store.saveMailRule(toSave)
            if ok {
                dismiss()
            } else {
                saveError = store.ruleErrorMessage
            }
        }
    }
}
