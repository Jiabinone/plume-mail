import PlumeModels
import SwiftUI

struct SettingsView: View {
    @Bindable var store: AppStore

    var body: some View {
        TabView(selection: $store.selectedSettingsTab) {
            GeneralSettingsTab(store: store)
                .tabItem { Label(store.l("settings.tab.general"), systemImage: "gearshape") }
                .tag(SettingsTab.general)

            AccountsSettingsTab(store: store)
                .tabItem { Label(store.l("settings.tab.accounts"), systemImage: "at") }
                .tag(SettingsTab.accounts)

            ConnectionSettingsTab(store: store)
                .tabItem { Label(store.l("settings.tab.connection"), systemImage: "network") }
                .tag(SettingsTab.connection)

            PrivacySettingsTab(store: store)
                .tabItem { Label(store.l("settings.tab.privacy"), systemImage: "shield.lefthalf.filled") }
                .tag(SettingsTab.privacy)

            AiSettingsTab(store: store)
                .tabItem { Label(store.l("settings.tab.ai"), systemImage: "sparkles") }
                .tag(SettingsTab.ai)
        }
        .frame(width: 660, height: 540)
        .padding(.top, 8)
    }
}

private struct GeneralSettingsTab: View {
    @Bindable var store: AppStore
    @FocusState private var domainFocused: Bool

    private var languageBinding: Binding<AppLanguage> {
        Binding(
            get: { store.selectedLanguage },
            set: { newLang in
                Task { await store.setLanguage(newLang) }
            }
        )
    }

    private var notificationsBinding: Binding<Bool> {
        Binding(
            get: { store.settings.notificationsEnabled },
            set: { newVal in
                store.settings.notificationsEnabled = newVal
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
            Form {
                Section(store.l("language.section")) {
                    Picker(store.l("language.picker"), selection: languageBinding) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.pickerLabel(localeCode: store.effectiveLocaleCode))
                                .tag(lang)
                        }
                    }
                    Text(store.lf("language.hint", AppLanguage.nativeDisplayName(forLocaleCode: store.effectiveLocaleCode)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section(store.l("settings.otp.section")) {
                    Toggle(store.l("settings.otp.notifications"), isOn: notificationsBinding)
                    Toggle(store.l("settings.otp.auto_copy"), isOn: autoCopyOtpBinding)
                }

                Section(store.l("settings.undo.section")) {
                    Picker(store.l("settings.undo.delay"), selection: undoWindowBinding) {
                        Text(store.l("settings.undo.disabled")).tag(UInt64(0))
                        Text(store.lf("settings.undo.seconds", Int64(5))).tag(UInt64(5))
                        Text(store.lf("settings.undo.seconds", Int64(10))).tag(UInt64(10))
                        Text(store.lf("settings.undo.seconds", Int64(20))).tag(UInt64(20))
                        Text(store.lf("settings.undo.seconds", Int64(30))).tag(UInt64(30))
                    }
                }

                Section(store.l("settings.tempmail.section")) {
                    TextField(store.l("settings.tempmail.domain"), text: $store.settings.tempMailDomain)
                        .focused($domainFocused)
                        .onSubmit {
                            Task { await store.persistSettings() }
                        }
                        .onChange(of: domainFocused) { _, focused in
                            if !focused {
                                Task { await store.persistSettings() }
                            }
                        }
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Image(systemName: "checkmark.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(store.l("settings.autosave_hint"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
    }
}

private struct AccountsSettingsTab: View {
    @Bindable var store: AppStore
    @State private var showWizard = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(showWizard ? store.l("onboarding.step1.title") : store.l("settings.accounts.title"))
                    .font(.headline)
                Spacer()
                Button {
                    showWizard.toggle()
                } label: {
                    Label(
                        showWizard ? store.l("settings.accounts.back") : store.l("settings.accounts.add"),
                        systemImage: showWizard ? "chevron.left" : "plus"
                    )
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            Divider()

            if showWizard {
                AddAccountWizardView(
                    store: store,
                    onCancel: { showWizard = false },
                    onAdded: { showWizard = false }
                )
            } else if store.accounts.isEmpty {
                VStack(spacing: 14) {
                    Spacer()
                    Image(systemName: "envelope.badge.person.crop")
                        .font(.system(size: 40))
                        .foregroundStyle(.blue)
                    Text(store.l("onboarding.empty.title"))
                        .font(.headline)
                    Text(store.l("onboarding.empty.description"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 360)
                    Button {
                        showWizard = true
                    } label: {
                        Label(store.l("onboarding.empty.cta"), systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(20)
            } else {
                List {
                    ForEach(store.accounts) { acct in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(acct.color.swiftUIColor)
                                .frame(width: 10, height: 10)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(acct.displayName).font(.subheadline.weight(.semibold))
                                Text("\(acct.email.address) · \(acct.protocolType.localizedTitle(localeCode: store.effectiveLocaleCode))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let p = acct.proxy, !p.isEmpty {
                                    Text(store.lf("settings.accounts.proxy_prefix", p))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button(role: .destructive) {
                                Task {
                                    try? await store.client.deleteAccount(id: acct.id)
                                    await store.refreshAll()
                                }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listStyle(.inset)
            }
        }
    }
}

private struct ConnectionSettingsTab: View {
    @Bindable var store: AppStore

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Picker(store.l("settings.connection.mode"), selection: $store.connectionMode) {
                    Text(store.l("settings.connection.local")).tag("local")
                    Text(store.l("settings.connection.remote")).tag("remote")
                }
                .pickerStyle(.radioGroup)

                if store.connectionMode == "local" {
                    TextField(store.l("settings.connection.socket_path"), text: $store.localSocketPath)
                        .textFieldStyle(.roundedBorder)
                } else {
                    TextField(store.l("settings.connection.remote_url"), text: $store.remoteBaseURL)
                        .textFieldStyle(.roundedBorder)
                    SecureField(store.l("settings.connection.token"), text: $store.remoteToken)
                        .textFieldStyle(.roundedBorder)
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                if store.hasPendingConnectionChanges {
                    Circle()
                        .fill(Color.orange)
                        .frame(width: 8, height: 8)
                    Text(store.l("status.pending_apply"))
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else {
                    Circle()
                        .fill(store.isConnected ? Color.green : Color.red)
                        .frame(width: 8, height: 8)
                    Text(store.isConnected ? store.l("status.connected") : (store.statusError ?? store.l("status.disconnected")))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(store.l("settings.connection.apply")) {
                    Task { await store.applyConnectionSettings() }
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }
}

private struct PrivacySettingsTab: View {
    @Bindable var store: AppStore

    private var blockRemoteBinding: Binding<Bool> {
        Binding(
            get: { store.settings.blockRemoteImages },
            set: { newVal in
                store.settings.blockRemoteImages = newVal
                Task { await store.persistSettings() }
            }
        )
    }

    var body: some View {
        Form {
            Section(store.l("settings.privacy.section")) {
                Toggle(store.l("settings.privacy.block_remote"), isOn: blockRemoteBinding)
            }
            Section(store.lf("settings.privacy.trusted_section", Int64(store.trustedSenders.count))) {
                if store.trustedSenders.isEmpty {
                    Text(store.l("settings.privacy.trusted_empty"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.trustedSenders, id: \.self) { sender in
                        HStack {
                            Text(sender).font(.callout)
                            Spacer()
                            Button(store.l("action.remove"), role: .destructive) {
                                Task { await store.untrustSender(sender) }
                            }
                            .controlSize(.small)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct AiSettingsTab: View {
    @Bindable var store: AppStore
    @State private var apiKeyInput: String = ""
    @State private var saved: Bool = false

    private var translationEngineBinding: Binding<TranslationEngine> {
        Binding(
            get: { store.preferredTranslationEngine },
            set: { store.setPreferredTranslationEngine($0) }
        )
    }

    private var targetLanguageBinding: Binding<TranslationTargetLanguage> {
        Binding(
            get: { TranslationTargetLanguage.from(code: store.settings.ai.targetLanguage) },
            set: { store.settings.ai.targetLanguage = $0.aiLanguageCode }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section(store.l("settings.translation.section")) {
                    Picker(store.l("settings.translation.engine"), selection: translationEngineBinding) {
                        ForEach(TranslationEngine.allCases) { engine in
                            Text(engine.localizedTitle(localeCode: store.effectiveLocaleCode)).tag(engine)
                        }
                    }
                    Text(store.l("settings.translation.hint"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section(store.l("settings.tab.ai")) {
                    Toggle(store.l("settings.ai.enable"), isOn: $store.settings.ai.enabled)
                    Group {
                        TextField(store.l("settings.ai.base_url"), text: $store.settings.ai.baseUrl)
                        TextField(store.l("settings.ai.model"), text: $store.settings.ai.model)
                        SecureField(store.l("settings.ai.api_key"), text: $apiKeyInput)
                        Picker(store.l("settings.ai.target_language"), selection: targetLanguageBinding) {
                            ForEach(TranslationTargetLanguage.allCases) { lang in
                                Text(lang.nativeName).tag(lang)
                            }
                        }
                    }
                    .disabled(!store.settings.ai.enabled)
                    .opacity(store.settings.ai.enabled ? 1.0 : 0.45)
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                if saved {
                    Text(store.l("common.saved")).font(.caption).foregroundStyle(.green)
                }
                Spacer()
                Button(store.l("settings.ai.save")) {
                    Task {
                        if let updated = try? await store.client.updateSettings(
                            store.settings,
                            aiApiKey: apiKeyInput.isEmpty ? nil : apiKeyInput
                        ) {
                            store.settings = updated
                            apiKeyInput = ""
                            saved = true
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }
}
