import AppKit
import PlumeModels
import PlumeAppCore
import SwiftUI

// MARK: - Outlook OAuth2 UI & Flows

extension AddAccountWizardView {
    var outlookDeviceOAuthFields: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.top, 1)
                Text(store.l("onboarding.device_oauth.hint"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentPrimarySoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentPrimary.opacity(0.24), lineWidth: 1)
            )

            if isAuthorizingOAuth {
                if let code = deviceUserCode {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                        HStack(spacing: PlumeMetrics.space2) {
                            ProgressView()
                                .controlSize(.small)
                            Text(store.l("onboarding.device_oauth.instruction"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        HStack(spacing: PlumeMetrics.space2) {
                            Text(code)
                                .font(.system(size: 19, weight: .bold, design: .monospaced))
                                .tracking(2)
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.surfaceSubtle)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(palette.accentPrimary.opacity(0.42), lineWidth: 1)
                                )
                            Spacer(minLength: PlumeMetrics.space2)
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(code, forType: .string)
                                copiedDeviceCode = true
                            } label: {
                                Label(
                                    store.l(copiedDeviceCode ? "onboarding.device_oauth.copied" : "onboarding.device_oauth.copy"),
                                    systemImage: copiedDeviceCode ? "checkmark" : "doc.on.doc"
                                )
                            }
                            .buttonStyle(WizardButtonStyle(variant: .secondary, compact: true))
                            .fixedSize()
                            if let urlStr = deviceVerificationUrl, let url = URL(string: urlStr) {
                                Button(store.l("onboarding.device_oauth.open_page")) {
                                    NSWorkspace.shared.open(url)
                                }
                                .buttonStyle(WizardButtonStyle(variant: .secondary, compact: true))
                                .fixedSize()
                            }
                            Button(store.l("onboarding.oauth.cancel")) {
                                cancelPendingOAuth()
                            }
                            .buttonStyle(WizardButtonStyle(variant: .secondary, compact: true))
                            .fixedSize()
                        }
                    }
                    .padding(10)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimarySoft)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.accentPrimary.opacity(0.32), lineWidth: 1)
                    )
                } else {
                    HStack(spacing: PlumeMetrics.space2 + 2) {
                        ProgressView()
                            .controlSize(.small)
                        Text(oauthStatusText ?? store.l("onboarding.oauth.waiting"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                        Button(store.l("onboarding.oauth.cancel")) {
                            cancelPendingOAuth()
                        }
                        .buttonStyle(WizardButtonStyle(variant: .secondary, compact: true))
                    }
                    .padding(10)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimarySoft)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.accentPrimary.opacity(0.32), lineWidth: 1)
                    )
                }
            }
        }
    }

    func outlookGraphOAuthFields(profile: ProviderUIProfile) -> some View {
        let fieldShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(store.l("onboarding.oauth.client_id"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)
            TextField(
                "",
                text: $oauthClientId,
                prompt: Text(store.l("onboarding.oauth.client_id_placeholder")).foregroundStyle(palette.inkTertiary)
            )
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.body)
            .foregroundStyle(palette.inkPrimary)
            .focused($isClientIdFocused)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(fieldShape.fill(palette.surfaceSubtle))
            .overlay(
                fieldShape.strokeBorder(
                    isClientIdFocused ? palette.accentPrimary.opacity(0.75) : palette.borderSubtle,
                    lineWidth: isClientIdFocused ? 1.25 : 1
                )
            )

            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.top, 1)
                Text(store.l("onboarding.oauth.hint"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: PlumeMetrics.space2)
                Button {
                    if let url = profile.helpURL {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(store.l("onboarding.oauth.azure_guide"))
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentPrimary)
                }
                .buttonStyle(PlumePressButtonStyle())
                .fixedSize()
            }
            .padding(10)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentPrimarySoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentPrimary.opacity(0.24), lineWidth: 1)
            )

            if isAuthorizingOAuth {
                HStack(spacing: PlumeMetrics.space2 + 2) {
                    ProgressView()
                        .controlSize(.small)
                    Text(oauthStatusText ?? store.l("onboarding.oauth.waiting"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    if let urlStr = oauthAuthorizeUrl, let url = URL(string: urlStr) {
                        Button(store.l("onboarding.oauth.reopen")) {
                            NSWorkspace.shared.open(url)
                        }
                        .buttonStyle(WizardButtonStyle(variant: .secondary, compact: true))
                    }
                    Button(store.l("onboarding.oauth.cancel")) {
                        cancelPendingOAuth()
                    }
                    .buttonStyle(WizardButtonStyle(variant: .secondary, compact: true))
                }
                .padding(10)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentPrimarySoft)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.accentPrimary.opacity(0.32), lineWidth: 1)
                )
            }
        }
    }

    func cancelPendingOAuth() {
        oauthPollTask?.cancel()
        oauthPollTask = nil
        if let sid = oauthSessionId {
            oauthSessionId = nil
            Task { try? await store.client.cancelOAuth(sessionId: sid) }
        }
        oauthAuthorizeUrl = nil
        deviceUserCode = nil
        deviceVerificationUrl = nil
        copiedDeviceCode = false
        oauthStatusText = nil
        isAuthorizingOAuth = false
    }

    func startOutlookImapDeviceOAuth(preset: ProviderPreset) async {
        let trimmedEmail = emailAddr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard AccountOnboardingHelper.isValidEmail(trimmedEmail) else {
            errorMessage = store.l("onboarding.error.empty_email")
            return
        }
        let rawClientId = imapOAuthClientId.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveClientId = rawClientId.isEmpty ? AddAccountWizardView.builtInOutlookClientId : rawClientId
        UserDefaults.standard.set(effectiveClientId, forKey: "plume.outlook.imapClientId")

        errorMessage = nil
        canSaveAnyway = false
        isAuthorizingOAuth = true
        deviceUserCode = nil
        deviceVerificationUrl = nil
        copiedDeviceCode = false
        oauthStatusText = store.l("onboarding.oauth.waiting")

        let existingIds = Set(store.accounts.map(\.id))
        let generatedId = AccountOnboardingHelper.generateAccountId(email: trimmedEmail, existingIds: existingIds)
        let trimmedProxy = proxy.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            let started = try await store.client.startOAuth(
                provider: "microsoft-imap",
                clientId: effectiveClientId,
                accountId: generatedId,
                email: trimmedEmail,
                proxy: trimmedProxy.isEmpty ? nil : trimmedProxy,
                flow: "device_code"
            )
            oauthSessionId = started.sessionId
            deviceUserCode = started.userCode
            let verifyUrlStr = started.verificationUri ?? started.authorizeUrl
            deviceVerificationUrl = verifyUrlStr
            oauthAuthorizeUrl = verifyUrlStr
            if let code = started.userCode, !code.isEmpty {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(code, forType: .string)
                copiedDeviceCode = true
            }
            if let url = URL(string: verifyUrlStr) {
                NSWorkspace.shared.open(url)
            }

            let sid = started.sessionId
            oauthPollTask?.cancel()
            oauthPollTask = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                    if Task.isCancelled { return }
                    guard let st = try? await store.client.pollOAuthStatus(sessionId: sid) else {
                        continue
                    }
                    switch st.status {
                    case "completed":
                        guard let tokenFile = st.tokenFile else {
                            isAuthorizingOAuth = false
                            deviceUserCode = nil
                            errorMessage = store.l("onboarding.oauth.error_no_token")
                            return
                        }
                        oauthSessionId = nil
                        isAuthorizingOAuth = false
                        deviceUserCode = nil
                        deviceVerificationUrl = nil
                        isConnecting = true
                        oauthStatusText = store.l("onboarding.oauth.success_verifying")
                        let finalDisplayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? AccountOnboardingHelper.defaultDisplayName(forEmail: trimmedEmail, preset: preset, localeCode: store.effectiveLocaleCode)
                            : displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let trimmedImapHost = imapHost.trimmingCharacters(in: .whitespacesAndNewlines)
                        let trimmedSmtpHost = smtpHost.trimmingCharacters(in: .whitespacesAndNewlines)
                        let parsedImapPort = UInt16(imapPort.trimmingCharacters(in: .whitespaces)) ?? (preset.imapPort ?? 993)
                        let parsedSmtpPort = UInt16(smtpPort.trimmingCharacters(in: .whitespaces)) ?? (preset.smtpPort ?? 587)
                        let cfg = AccountConfig(
                            id: generatedId,
                            displayName: finalDisplayName,
                            email: EmailAddress(name: finalDisplayName, address: trimmedEmail),
                            color: color,
                            protocolType: .imapSmtp,
                            enabled: true,
                            proxy: trimmedProxy.isEmpty ? nil : trimmedProxy,
                            syncOnStart: true,
                            imap: ImapConfig(
                                host: trimmedImapHost.isEmpty ? "outlook.office365.com" : trimmedImapHost,
                                port: parsedImapPort,
                                tls: true,
                                starttls: false,
                                username: trimmedEmail,
                                useXoauth2: true
                            ),
                            smtp: SmtpConfig(
                                host: trimmedSmtpHost.isEmpty ? "smtp-mail.outlook.com" : trimmedSmtpHost,
                                port: parsedSmtpPort,
                                tls: false,
                                starttls: true,
                                username: trimmedEmail,
                                useXoauth2: true
                            ),
                            oauth: OAuthAccountConfig(
                                provider: "microsoft-imap",
                                clientId: effectiveClientId,
                                tokenFile: tokenFile
                            ),
                            signature: ComposeSignatureHelper.normalize(signature)
                        )
                        do {
                            let testRes = try await store.client.testAccount(cfg)
                            if testRes.ok {
                                try await store.client.upsertAccount(cfg)
                                await store.refreshAll()
                                let appStore = store
                                let accountId = cfg.id
                                isConnecting = false
                                oauthStatusText = nil
                                onAdded()
                                Task { @MainActor in
                                    await appStore.syncAccount(accountId)
                                }
                            } else {
                                isConnecting = false
                                oauthStatusText = nil
                                errorMessage = AccountOnboardingHelper.friendlyErrorMessage(
                                    rawError: testRes.message,
                                    presetId: preset.id,
                                    localeCode: store.effectiveLocaleCode
                                )
                            }
                        } catch {
                            isConnecting = false
                            oauthStatusText = nil
                            errorMessage = AccountOnboardingHelper.friendlyErrorMessage(
                                rawError: error.localizedDescription,
                                presetId: preset.id,
                                localeCode: store.effectiveLocaleCode
                            )
                        }
                        return
                    case "failed":
                        oauthSessionId = nil
                        isAuthorizingOAuth = false
                        deviceUserCode = nil
                        deviceVerificationUrl = nil
                        oauthStatusText = nil
                        errorMessage = AccountOnboardingHelper.friendlyErrorMessage(
                            rawError: st.error ?? store.l("onboarding.oauth.error_failed"),
                            presetId: preset.id,
                            localeCode: store.effectiveLocaleCode
                        )
                        return
                    case "canceled":
                        oauthSessionId = nil
                        isAuthorizingOAuth = false
                        deviceUserCode = nil
                        deviceVerificationUrl = nil
                        oauthStatusText = nil
                        return
                    default:
                        break
                    }
                }
            }
        } catch {
            isAuthorizingOAuth = false
            deviceUserCode = nil
            deviceVerificationUrl = nil
            oauthStatusText = nil
            errorMessage = error.localizedDescription
        }
    }

    func startOutlookBrowserOAuth(preset: ProviderPreset) async {
        let trimmedEmail = emailAddr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard AccountOnboardingHelper.isValidEmail(trimmedEmail) else {
            errorMessage = store.l("onboarding.error.empty_email")
            return
        }
        let rawClientId = oauthClientId.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedClientId = rawClientId.isEmpty ? AddAccountWizardView.builtInOutlookClientId : rawClientId
        oauthClientId = trimmedClientId

        UserDefaults.standard.set(trimmedClientId, forKey: "plume.outlook.clientId")
        errorMessage = nil
        canSaveAnyway = false
        isAuthorizingOAuth = true
        oauthStatusText = store.l("onboarding.oauth.waiting")

        let existingIds = Set(store.accounts.map(\.id))
        let generatedId = AccountOnboardingHelper.generateAccountId(email: trimmedEmail, existingIds: existingIds)
        let trimmedProxy = proxy.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            let started = try await store.client.startOAuth(
                provider: "microsoft",
                clientId: trimmedClientId,
                accountId: generatedId,
                email: trimmedEmail,
                proxy: trimmedProxy.isEmpty ? nil : trimmedProxy
            )
            oauthSessionId = started.sessionId
            oauthAuthorizeUrl = started.authorizeUrl
            if let url = URL(string: started.authorizeUrl) {
                NSWorkspace.shared.open(url)
            }

            let sid = started.sessionId
            oauthPollTask?.cancel()
            oauthPollTask = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    if Task.isCancelled { return }
                    guard let st = try? await store.client.pollOAuthStatus(sessionId: sid) else {
                        continue
                    }
                    switch st.status {
                    case "completed":
                        guard let tokenFile = st.tokenFile else {
                            isAuthorizingOAuth = false
                            errorMessage = store.l("onboarding.oauth.error_no_token")
                            return
                        }
                        oauthSessionId = nil
                        isAuthorizingOAuth = false
                        isConnecting = true
                        oauthStatusText = store.l("onboarding.oauth.success_verifying")
                        let finalDisplayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? AccountOnboardingHelper.defaultDisplayName(forEmail: trimmedEmail, preset: preset, localeCode: store.effectiveLocaleCode)
                            : displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let cfg = AccountConfig(
                            id: generatedId,
                            displayName: finalDisplayName,
                            email: EmailAddress(name: finalDisplayName, address: trimmedEmail),
                            color: color,
                            protocolType: .microsoftGraph,
                            enabled: true,
                            proxy: trimmedProxy.isEmpty ? nil : trimmedProxy,
                            syncOnStart: true,
                            oauth: OAuthAccountConfig(
                                provider: "microsoft",
                                clientId: trimmedClientId,
                                tokenFile: tokenFile
                            ),
                            signature: ComposeSignatureHelper.normalize(signature)
                        )
                        do {
                            let testRes = try await store.client.testAccount(cfg)
                            if testRes.ok {
                                try await store.client.upsertAccount(cfg)
                                await store.refreshAll()
                                let appStore = store
                                let accountId = cfg.id
                                isConnecting = false
                                oauthStatusText = nil
                                onAdded()
                                Task { @MainActor in
                                    await appStore.syncAccount(accountId)
                                }
                            } else {
                                isConnecting = false
                                oauthStatusText = nil
                                errorMessage = AccountOnboardingHelper.friendlyErrorMessage(
                                    rawError: testRes.message,
                                    presetId: preset.id,
                                    localeCode: store.effectiveLocaleCode
                                )
                            }
                        } catch {
                            isConnecting = false
                            oauthStatusText = nil
                            errorMessage = AccountOnboardingHelper.friendlyErrorMessage(
                                rawError: error.localizedDescription,
                                presetId: preset.id,
                                localeCode: store.effectiveLocaleCode
                            )
                        }
                        return
                    case "failed":
                        oauthSessionId = nil
                        isAuthorizingOAuth = false
                        oauthStatusText = nil
                        errorMessage = AccountOnboardingHelper.friendlyErrorMessage(
                            rawError: st.error ?? store.l("onboarding.oauth.error_failed"),
                            presetId: preset.id,
                            localeCode: store.effectiveLocaleCode
                        )
                        return
                    case "canceled":
                        oauthSessionId = nil
                        isAuthorizingOAuth = false
                        oauthStatusText = nil
                        return
                    default:
                        break
                    }
                }
            }
        } catch {
            isAuthorizingOAuth = false
            oauthStatusText = nil
            errorMessage = error.localizedDescription
        }
    }
}
