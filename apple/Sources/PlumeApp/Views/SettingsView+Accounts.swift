import PlumeModels
import PlumeAppCore
import PlumeComposeUI
import PlumePrivacyUI
import PlumeProductivityUI
import PlumeTriageUI
import SwiftUI

// MARK: - Accounts

struct AccountsSettingsTab: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @State private var showWizard = false
    @State private var editingAccount: AccountInfo? = nil
    @State private var pendingDeleteAccount: AccountInfo? = nil
    @State private var deletingAccountIds: Set<String> = []
    @State private var showContactsDirectory: Bool = false
    @State private var showSignatureStudio: Bool = false
    @State private var showOutOfOfficeStudio: Bool = false
    @State private var showServiceFootprintAtlas: Bool = false
    @State private var showWorkspaceSpacesStudio: Bool = false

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

                    AccountHealthAiSettingsCardView(store: store)

                    ContactsDirectorySettingsCard(store: store, showSheet: $showContactsDirectory)
                    WorkspaceSpaceSettingsCardView(store: store, showSheet: $showWorkspaceSpacesStudio)
                    SignatureStudioSettingsCard(store: store, showSheet: $showSignatureStudio)
                    OutOfOfficeSettingsCard(store: store, showSheet: $showOutOfOfficeStudio)
                    ServiceFootprintSettingsCardView(store: store, showSheet: $showServiceFootprintAtlas)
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
        .sheet(isPresented: $showContactsDirectory) {
            ContactsDirectorySheetView(store: store)
                .plumeThemeScope()
        }
        .sheet(isPresented: $showSignatureStudio) {
            SignatureStudioSheetView(store: store)
                .plumeThemeScope()
        }
        .sheet(isPresented: $showOutOfOfficeStudio) {
            OutOfOfficeStudioSheetView(store: store)
                .plumeThemeScope()
        }
        .sheet(isPresented: $showServiceFootprintAtlas) {
            ServiceFootprintAtlasSheetView(store: store)
                .plumeThemeScope()
        }
        .sheet(isPresented: $showWorkspaceSpacesStudio) {
            WorkspaceSpaceStudioSheetView(store: store)
                .plumeThemeScope()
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

        return HStack(spacing: PlumeMetrics.space3) {
            PlumeAccountIconBadge(
                account: acct,
                presets: store.presets,
                size: 32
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
