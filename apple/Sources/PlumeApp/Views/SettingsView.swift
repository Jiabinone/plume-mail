import PlumeModels
import SwiftUI

struct SettingsView: View {
    @Bindable var store: AppStore

    var body: some View {
        TabView {
            AccountsSettingsTab(store: store)
                .tabItem { Label("Accounts", systemImage: "at") }

            ConnectionSettingsTab(store: store)
                .tabItem { Label("Connection", systemImage: "network") }

            PrivacySettingsTab(store: store)
                .tabItem { Label("Privacy", systemImage: "shield.lefthalf.filled") }

            NotificationsOtpSettingsTab(store: store)
                .tabItem { Label("OTP & Send", systemImage: "key.fill") }

            AiSettingsTab(store: store)
                .tabItem { Label("AI Assistant", systemImage: "sparkles") }
        }
        .frame(width: 620, height: 470)
        .padding(16)
    }
}

private struct AccountsSettingsTab: View {
    @Bindable var store: AppStore
    @State private var showWizard = false
    @State private var selectedPresetId = "gmail"
    @State private var accountId = ""
    @State private var displayName = ""
    @State private var emailAddr = ""
    @State private var secret = ""
    @State private var proxy = ""
    @State private var imapHost = "imap.gmail.com"
    @State private var imapPort = "993"
    @State private var smtpHost = "smtp.gmail.com"
    @State private var smtpPort = "465"
    @State private var color: AccountColor = .blue
    @State private var testStatus: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Connected Mail Accounts")
                    .font(.headline)
                Spacer()
                Button {
                    showWizard.toggle()
                } label: {
                    Label(showWizard ? "Back to List" : "Add Account", systemImage: showWizard ? "chevron.left" : "plus")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            if showWizard {
                Form {
                    Picker("Provider Preset", selection: $selectedPresetId) {
                        ForEach(store.presets) { p in
                            Text(p.name).tag(p.id)
                        }
                    }
                    .onChange(of: selectedPresetId) { _, newId in
                        if let p = store.presets.first(where: { $0.id == newId }) {
                            imapHost = p.imapHost ?? ""
                            imapPort = p.imapPort.map(String.init) ?? "993"
                            smtpHost = p.smtpHost ?? ""
                            smtpPort = p.smtpPort.map(String.init) ?? "465"
                            color = p.suggestedColor
                        }
                    }

                    TextField("Account ID (e.g. work)", text: $accountId)
                    TextField("Display Name", text: $displayName)
                    TextField("Email Address", text: $emailAddr)
                    SecureField("App Password / Auth Code / Token", text: $secret)
                    TextField("Per-Account Proxy (optional, e.g. socks5h://127.0.0.1:7890)", text: $proxy)

                    HStack {
                        TextField("IMAP Host", text: $imapHost)
                        TextField("Port", text: $imapPort).frame(width: 64)
                    }
                    HStack {
                        TextField("SMTP Host", text: $smtpHost)
                        TextField("Port", text: $smtpPort).frame(width: 64)
                    }

                    Picker("Color Accent", selection: $color) {
                        ForEach(AccountColor.allCases) { c in
                            Text(c.rawValue.capitalized).tag(c)
                        }
                    }

                    HStack {
                        Button("Test Connection") {
                            Task {
                                let cfg = buildAccountConfig()
                                if let res = try? await store.client.testAccount(cfg, secretPlaintext: secret) {
                                    testStatus = res.message
                                }
                            }
                        }
                        Button("Save Account") {
                            Task {
                                let cfg = buildAccountConfig()
                                try? await store.client.upsertAccount(cfg, secretPlaintext: secret)
                                showWizard = false
                                await store.refreshAll()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(emailAddr.isEmpty)
                    }
                    if !testStatus.isEmpty {
                        Text(testStatus).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .formStyle(.grouped)
            } else {
                List {
                    ForEach(store.accounts) { acct in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(acct.color.swiftUIColor)
                                .frame(width: 10, height: 10)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(acct.displayName).font(.subheadline.weight(.semibold))
                                Text("\(acct.email.address) · \(acct.protocolType.rawValue)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let p = acct.proxy, !p.isEmpty {
                                    Text("Proxy: \(p)").font(.caption2).foregroundStyle(.tertiary)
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
            }
        }
    }

    private func buildAccountConfig() -> AccountConfig {
        let id = accountId.isEmpty ? (emailAddr.split(separator: "@").first.map(String.init) ?? UUID().uuidString) : accountId
        return AccountConfig(
            id: id,
            displayName: displayName.isEmpty ? emailAddr : displayName,
            email: EmailAddress(name: displayName.isEmpty ? nil : displayName, address: emailAddr),
            color: color,
            protocolType: .imapSmtp,
            enabled: true,
            proxy: proxy.isEmpty ? nil : proxy,
            syncOnStart: true,
            imap: ImapConfig(host: imapHost, port: UInt16(imapPort) ?? 993, tls: true),
            smtp: SmtpConfig(host: smtpHost, port: UInt16(smtpPort) ?? 465, tls: true)
        )
    }
}

private struct ConnectionSettingsTab: View {
    @Bindable var store: AppStore

    var body: some View {
        Form {
            Picker("Engine Mode", selection: $store.connectionMode) {
                Text("Local Daemon (Unix Socket)").tag("local")
                Text("Remote Self-Hosted Node (HTTP + SSE)").tag("remote")
            }
            .pickerStyle(.radioGroup)

            if store.connectionMode == "local" {
                TextField("Unix Socket Path", text: $store.localSocketPath)
            } else {
                TextField("Remote Base URL (e.g. https://mail.example.com)", text: $store.remoteBaseURL)
                SecureField("API Bearer Token", text: $store.remoteToken)
            }

            HStack {
                Circle()
                    .fill(store.isConnected ? Color.green : Color.red)
                    .frame(width: 8, height: 8)
                Text(store.isConnected ? "Connected" : (store.statusError ?? "Disconnected"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Apply & Reconnect") {
                    Task { await store.applyConnectionSettings() }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .formStyle(.grouped)
    }
}

private struct PrivacySettingsTab: View {
    @Bindable var store: AppStore

    var body: some View {
        Form {
            Section("Remote Content & Tracker Protection") {
                Toggle("Block remote images & tracking pixels by default", isOn: $store.settings.blockRemoteImages)
                    .onChange(of: store.settings.blockRemoteImages) { _, _ in
                        Task { _ = try? await store.client.updateSettings(store.settings) }
                    }
            }
            Section("Trusted Senders (\(store.trustedSenders.count))") {
                if store.trustedSenders.isEmpty {
                    Text("No trusted senders yet. Remote images remain blocked for all senders.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.trustedSenders, id: \.self) { sender in
                        HStack {
                            Text(sender).font(.callout)
                            Spacer()
                            Button("Remove", role: .destructive) {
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

private struct NotificationsOtpSettingsTab: View {
    @Bindable var store: AppStore

    var body: some View {
        Form {
            Section("Verification Codes (OTP)") {
                Toggle("Enable macOS notifications", isOn: $store.settings.notificationsEnabled)
                Toggle("Automatically copy incoming verification codes to clipboard", isOn: $store.settings.autoCopyOtp)
            }
            Section("Undo Send Window") {
                Picker("Delay before sending", selection: $store.settings.defaultUndoWindowSecs) {
                    Text("Disabled (0s)").tag(UInt64(0))
                    Text("5 seconds").tag(UInt64(5))
                    Text("10 seconds").tag(UInt64(10))
                    Text("20 seconds").tag(UInt64(20))
                    Text("30 seconds").tag(UInt64(30))
                }
            }
            Section("Temp Mail") {
                TextField("Default Temp Mail Domain", text: $store.settings.tempMailDomain)
            }
            HStack {
                Spacer()
                Button("Save Preferences") {
                    Task { _ = try? await store.client.updateSettings(store.settings) }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .formStyle(.grouped)
    }
}

private struct AiSettingsTab: View {
    @Bindable var store: AppStore
    @State private var apiKeyInput: String = ""
    @State private var savedHint: String = ""

    var body: some View {
        Form {
            Toggle("Enable AI Assistant (OpenAI-compatible API)", isOn: $store.settings.ai.enabled)
            TextField("Base URL", text: $store.settings.ai.baseUrl)
            TextField("Model", text: $store.settings.ai.model)
            SecureField("API Key (stored encrypted in daemon vault)", text: $apiKeyInput)
            TextField("Default Translation Language", text: $store.settings.ai.targetLanguage)

            HStack {
                if !savedHint.isEmpty {
                    Text(savedHint).font(.caption).foregroundStyle(.green)
                }
                Spacer()
                Button("Save AI Settings") {
                    Task {
                        if let updated = try? await store.client.updateSettings(
                            store.settings,
                            aiApiKey: apiKeyInput.isEmpty ? nil : apiKeyInput
                        ) {
                            store.settings = updated
                            apiKeyInput = ""
                            savedHint = "Saved"
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .formStyle(.grouped)
    }
}
