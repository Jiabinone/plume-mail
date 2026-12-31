import AppKit
import PlumeModels
import SwiftUI

// MARK: - Step 2: Clean 2-Field Credentials + Collapsible Advanced Options

extension AddAccountWizardView {
    var credentialsStep: some View {
        let preset = selectedPreset ?? store.presets.first ?? ProviderPreset(
            id: "custom",
            name: "Custom",
            domains: [],
            protocolType: .imapSmtp,
            imapHost: nil,
            imapPort: 993,
            imapTls: true,
            smtpHost: nil,
            smtpPort: 465,
            smtpTls: true,
            smtpStarttls: false,
            supportsOauth2: false,
            oauthProvider: nil,
            authHint: "",
            suggestedColor: .blue
        )
        let profile = AccountOnboardingHelper.profile(for: preset.id)
        let tint = preset.suggestedColor.swiftUIColor
        let fieldShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let suggestedPreset = AccountOnboardingHelper.suggestedPresetSwitch(
            forEmail: emailAddr,
            currentPresetId: preset.id,
            dismissedPresetId: dismissedSuggestedPresetId,
            userEditedServer: userEditedServer,
            in: store.presets
        )

        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    // Selected Provider Banner
                    PlumeGlassCard(
                        cornerRadius: PlumeMetrics.radiusMd,
                        padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
                        elevation: .flat,
                        tint: tint
                    ) {
                        HStack(spacing: PlumeMetrics.space3) {
                            providerBadge(profile: profile, tint: tint, size: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.localizedName(localeCode: store.effectiveLocaleCode))
                                    .plumeFont(PlumeTypography.cardTitle)
                                    .foregroundStyle(palette.inkPrimary)
                                Text(profile.domainHint)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            Spacer(minLength: PlumeMetrics.space2)
                            stepIndicatorPill(current: 2)
                            Button(store.l("onboarding.change_provider")) {
                                cancelPendingOAuth()
                                step = .chooseProvider
                                dismissedSuggestedPresetId = nil
                                errorMessage = nil
                                canSaveAnyway = false
                            }
                            .buttonStyle(WizardButtonStyle(variant: .secondary, compact: true))
                        }
                    }

                    if preset.id == "outlook" {
                        Picker("", selection: $outlookAuthMode) {
                            Text(store.l("onboarding.outlook_mode.device_imap")).tag(OutlookAuthMode.imapDeviceCode)
                            Text(store.l("onboarding.outlook_mode.azure_graph")).tag(OutlookAuthMode.graphOAuth)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .onChange(of: outlookAuthMode) { _, _ in
                            cancelPendingOAuth()
                            errorMessage = nil
                            canSaveAnyway = false
                        }
                    }

                    // Core Credentials Card
                    PlumeGlassCard(
                        cornerRadius: PlumeMetrics.radiusMd,
                        padding: EdgeInsets(
                            top: PlumeMetrics.space3 + 2,
                            leading: PlumeMetrics.space4,
                            bottom: PlumeMetrics.space3 + 2,
                            trailing: PlumeMetrics.space4
                        ),
                        elevation: .flat
                    ) {
                        VStack(alignment: .leading, spacing: PlumeMetrics.space3 + 2) {
                            // Core Field 1: Email Address
                            VStack(alignment: .leading, spacing: 6) {
                                Text(store.l("onboarding.email.label"))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkSecondary)
                                TextField(
                                    "",
                                    text: $emailAddr,
                                    prompt: Text(profile.emailPlaceholder).foregroundStyle(palette.inkTertiary)
                                )
                                .textFieldStyle(.plain)
                                .plumeFont(PlumeTypography.body)
                                .foregroundStyle(palette.inkPrimary)
                                .focused($isEmailFocused)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(fieldShape.fill(palette.surfaceSubtle))
                                .overlay(
                                    fieldShape.strokeBorder(
                                        isEmailFocused ? palette.accentPrimary.opacity(0.75) : palette.borderSubtle,
                                        lineWidth: isEmailFocused ? 1.25 : 1
                                    )
                                )
                                .onChange(of: emailAddr) { _, newValue in
                                    let detectedId = AccountOnboardingHelper.detectPreset(forEmail: newValue, in: store.presets)?.id
                                    if detectedId != dismissedSuggestedPresetId {
                                        dismissedSuggestedPresetId = nil
                                    }
                                }

                                if let suggested = suggestedPreset {
                                    let suggestedName = AccountOnboardingHelper.shortTitle(for: suggested, localeCode: store.effectiveLocaleCode)
                                    let suggestedTint = suggested.suggestedColor.swiftUIColor
                                    HStack(spacing: PlumeMetrics.space2) {
                                        Image(systemName: "arrow.triangle.2.circlepath")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(suggestedTint)
                                        Text(store.lf("onboarding.switch_suggestion.message", suggestedName))
                                            .plumeFont(PlumeTypography.caption)
                                            .foregroundStyle(palette.inkSecondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Spacer(minLength: PlumeMetrics.space2)
                                        Button(store.lf("onboarding.switch_suggestion.action", suggestedName)) {
                                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                                switchToSuggestedPreset(suggested)
                                            }
                                        }
                                        .buttonStyle(WizardButtonStyle(variant: .secondary, compact: true))
                                        .fixedSize()
                                        Button {
                                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                                dismissedSuggestedPresetId = suggested.id
                                            }
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(palette.inkTertiary)
                                                .frame(width: 20, height: 20)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(PlumePressButtonStyle())
                                        .help(store.l("onboarding.switch_suggestion.dismiss"))
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .fill(suggestedTint.opacity(palette.isDark ? 0.14 : 0.08))
                                    )
                                    .overlay(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .strokeBorder(suggestedTint.opacity(palette.isDark ? 0.30 : 0.22), lineWidth: 1)
                                    )
                                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                                }
                            }
                            .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: suggestedPreset?.id)

                            // Core Field 2: Outlook OAuth2 (Device Code IMAP or Custom Azure Graph) OR Password / Auth Code
                            if isOutlookDeviceImapMode(preset) {
                                outlookDeviceOAuthFields
                            } else if isOutlookGraphOAuthMode(preset) {
                                outlookGraphOAuthFields(profile: profile)
                            } else {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(store.l(profile.secretLabelKey))
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(palette.inkSecondary)

                                    HStack(spacing: PlumeMetrics.space2) {
                                        Group {
                                            if showSecret {
                                                TextField(
                                                    "",
                                                    text: $secret,
                                                    prompt: Text(store.l("onboarding.secret.placeholder")).foregroundStyle(palette.inkTertiary)
                                                )
                                            } else {
                                                SecureField(
                                                    "",
                                                    text: $secret,
                                                    prompt: Text(store.l("onboarding.secret.placeholder")).foregroundStyle(palette.inkTertiary)
                                                )
                                            }
                                        }
                                        .textFieldStyle(.plain)
                                        .plumeFont(PlumeTypography.body)
                                        .foregroundStyle(palette.inkPrimary)
                                        .focused($isSecretFocused)
                                        .onSubmit {
                                            if canSubmit {
                                                Task { await verifyAndAdd(preset: preset) }
                                            }
                                        }

                                        Button {
                                            showSecret.toggle()
                                        } label: {
                                            Image(systemName: showSecret ? "eye.slash" : "eye")
                                                .font(.system(size: 13))
                                                .foregroundStyle(palette.inkTertiary)
                                        }
                                        .buttonStyle(PlumePressButtonStyle())
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(fieldShape.fill(palette.surfaceSubtle))
                                    .overlay(
                                        fieldShape.strokeBorder(
                                            isSecretFocused ? palette.accentPrimary.opacity(0.75) : palette.borderSubtle,
                                            lineWidth: isSecretFocused ? 1.25 : 1
                                        )
                                    )

                                    // Inline Auth Guide + Direct Link
                                    HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                                        Image(systemName: "info.circle.fill")
                                            .font(.system(size: 12))
                                            .foregroundStyle(palette.accentPrimary)
                                            .padding(.top, 1)
                                        Text(preset.localizedAuthHint(localeCode: store.effectiveLocaleCode))
                                            .plumeFont(PlumeTypography.caption)
                                            .foregroundStyle(palette.inkSecondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Spacer(minLength: PlumeMetrics.space2)
                                        if let url = profile.helpURL {
                                            Button {
                                                NSWorkspace.shared.open(url)
                                            } label: {
                                                HStack(spacing: 3) {
                                                    Text(store.l("onboarding.open_guide"))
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
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    // Collapsible Advanced Options (Full-row clickable header)
                    PlumeGlassCard(
                        cornerRadius: PlumeMetrics.radiusMd,
                        padding: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0),
                        elevation: .flat,
                        borderColor: hoveringAdvanced && !showAdvanced ? palette.borderStrong : nil
                    ) {
                        VStack(alignment: .leading, spacing: 0) {
                            Button {
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    showAdvanced.toggle()
                                }
                            } label: {
                                HStack(spacing: PlumeMetrics.space2) {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(palette.inkSecondary)
                                        .rotationEffect(.degrees(showAdvanced ? 90 : 0))
                                        .frame(width: 12)
                                    Text(store.l("onboarding.advanced.title"))
                                        .plumeFont(PlumeTypography.callout)
                                        .fontWeight(.medium)
                                        .foregroundStyle(hoveringAdvanced || showAdvanced ? palette.inkPrimary : palette.inkSecondary)
                                    Spacer()
                                }
                                .padding(.horizontal, PlumeMetrics.space4)
                                .padding(.vertical, PlumeMetrics.space3)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .onHover { hoveringAdvanced = $0 }

                            if showAdvanced {
                                Rectangle()
                                    .fill(palette.borderSubtle)
                                    .frame(height: 1)

                                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                                    // Display Name
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(store.l("settings.accounts.display_name"))
                                            .plumeFont(PlumeTypography.caption)
                                            .fontWeight(.medium)
                                            .foregroundStyle(palette.inkSecondary)
                                        wizardTextField(
                                            placeholder: store.l("onboarding.display_name.placeholder"),
                                            text: $displayName
                                        )
                                    }

                                    // Per-Account Signature
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(store.l("settings.accounts.signature.label"))
                                            .plumeFont(PlumeTypography.caption)
                                            .fontWeight(.medium)
                                            .foregroundStyle(palette.inkSecondary)
                                        ZStack(alignment: .topLeading) {
                                            if signature.isEmpty {
                                                Text(store.l("settings.accounts.signature.placeholder"))
                                                    .plumeFont(PlumeTypography.callout)
                                                    .foregroundStyle(palette.inkTertiary)
                                                    .padding(.horizontal, 10)
                                                    .padding(.vertical, 7)
                                                    .allowsHitTesting(false)
                                            }
                                            TextEditor(text: $signature)
                                                .plumeFont(PlumeTypography.callout)
                                                .foregroundStyle(palette.inkPrimary)
                                                .scrollContentBackground(.hidden)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 4)
                                        }
                                        .frame(minHeight: 68, maxHeight: 96)
                                        .background(
                                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                                .fill(palette.surfaceSubtle)
                                        )
                                        .overlay(
                                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                                        )
                                    }

                                    // Color Swatch Picker
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(store.l("settings.accounts.color"))
                                            .plumeFont(PlumeTypography.caption)
                                            .fontWeight(.medium)
                                            .foregroundStyle(palette.inkSecondary)
                                        HStack(spacing: 10) {
                                            ForEach(AccountColor.allCases) { swatch in
                                                Button {
                                                    color = swatch
                                                } label: {
                                                    ZStack {
                                                        Circle()
                                                            .fill(swatch.swiftUIColor)
                                                            .frame(width: 22, height: 22)
                                                        if color == swatch {
                                                            Image(systemName: "checkmark")
                                                                .font(.system(size: 10, weight: .bold))
                                                                .foregroundStyle(.white)
                                                        }
                                                    }
                                                    .padding(2)
                                                    .overlay(
                                                        Circle()
                                                            .strokeBorder(color == swatch ? swatch.swiftUIColor : Color.clear, lineWidth: 1.5)
                                                    )
                                                }
                                                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.92))
                                                .help(swatch.localizedTitle(localeCode: store.effectiveLocaleCode))
                                            }
                                            Spacer()
                                        }
                                    }

                                    // Per-Account Proxy
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(store.l("settings.accounts.proxy"))
                                            .plumeFont(PlumeTypography.caption)
                                            .fontWeight(.medium)
                                            .foregroundStyle(palette.inkSecondary)
                                        wizardTextField(
                                            placeholder: "socks5h://127.0.0.1:7890",
                                            text: $proxy
                                        )
                                        if profile.recommendsProxyHint {
                                            Text(store.l("onboarding.advanced.proxy_hint"))
                                                .plumeFont(PlumeTypography.caption)
                                                .foregroundStyle(palette.inkTertiary)
                                        }
                                    }

                                    // IMAP / SMTP Servers (not used by Microsoft Graph OAuth2)
                                    if !isOutlookGraphOAuthMode(preset) {
                                        HStack(spacing: PlumeMetrics.space2) {
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(store.l("settings.accounts.imap_host"))
                                                    .plumeFont(PlumeTypography.caption)
                                                    .fontWeight(.medium)
                                                    .foregroundStyle(palette.inkSecondary)
                                                wizardTextField(placeholder: "imap.example.com", text: $imapHost)
                                                    .onChange(of: imapHost) { _, _ in userEditedServer = true }
                                            }
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(store.l("settings.accounts.port"))
                                                    .plumeFont(PlumeTypography.caption)
                                                    .fontWeight(.medium)
                                                    .foregroundStyle(palette.inkSecondary)
                                                wizardTextField(placeholder: "993", text: $imapPort)
                                                    .frame(width: 72)
                                            }
                                        }

                                        HStack(spacing: PlumeMetrics.space2) {
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(store.l("settings.accounts.smtp_host"))
                                                    .plumeFont(PlumeTypography.caption)
                                                    .fontWeight(.medium)
                                                    .foregroundStyle(palette.inkSecondary)
                                                wizardTextField(placeholder: "smtp.example.com", text: $smtpHost)
                                                    .onChange(of: smtpHost) { _, _ in userEditedServer = true }
                                            }
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(store.l("settings.accounts.port"))
                                                    .plumeFont(PlumeTypography.caption)
                                                    .fontWeight(.medium)
                                                    .foregroundStyle(palette.inkSecondary)
                                                wizardTextField(placeholder: "465", text: $smtpPort)
                                                    .frame(width: 72)
                                            }
                                        }
                                    }

                                    if isOutlookDeviceImapMode(preset) {
                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(store.l("onboarding.device_oauth.client_id_label"))
                                                .plumeFont(PlumeTypography.caption)
                                                .fontWeight(.medium)
                                                .foregroundStyle(palette.inkSecondary)
                                            wizardTextField(
                                                placeholder: AddAccountWizardView.builtInOutlookClientId,
                                                text: $imapOAuthClientId
                                            )
                                            Text(store.l("onboarding.device_oauth.client_id_hint"))
                                                .plumeFont(PlumeTypography.caption)
                                                .foregroundStyle(palette.inkTertiary)
                                        }
                                    }
                                }
                                .padding(.horizontal, PlumeMetrics.space4)
                                .padding(.vertical, PlumeMetrics.space3)
                            }
                        }
                    }

                    // Friendly Error Banner
                    if let err = errorMessage {
                        PlumeGlassCard(
                            cornerRadius: PlumeMetrics.radiusSm + 2,
                            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
                            elevation: .flat,
                            accentBarColor: palette.accentDanger,
                            tint: palette.accentDanger,
                            borderColor: palette.accentDanger.opacity(0.32)
                        ) {
                            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(palette.accentDanger)
                                    .padding(.top, 1)
                                Text(err)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
                .padding(.horizontal, PlumeMetrics.space5)
                .padding(.vertical, PlumeMetrics.space4)
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            // Footer Action Bar
            HStack(spacing: PlumeMetrics.space2 + 2) {
                if isConnecting {
                    ProgressView()
                        .controlSize(.small)
                    Text(oauthStatusText ?? store.l("onboarding.verifying"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                } else if canSaveAnyway && !isOutlookOAuthMode(preset) {
                    Button(store.l("onboarding.save_anyway")) {
                        Task { await saveDirect(preset: preset) }
                    }
                    .buttonStyle(WizardButtonStyle(variant: .secondary))
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button(store.l("onboarding.back")) {
                    cancelPendingOAuth()
                    step = .chooseProvider
                    dismissedSuggestedPresetId = nil
                    errorMessage = nil
                    canSaveAnyway = false
                }
                .buttonStyle(WizardButtonStyle(variant: .secondary))
                .disabled(isConnecting)

                if isOutlookDeviceImapMode(preset) {
                    Button {
                        Task { await startOutlookImapDeviceOAuth(preset: preset) }
                    } label: {
                        Label(store.l("onboarding.device_oauth.start_btn"), systemImage: "safari")
                    }
                    .buttonStyle(WizardButtonStyle(variant: .primary))
                    .disabled(!canSubmit || isConnecting || isAuthorizingOAuth)
                } else if isOutlookGraphOAuthMode(preset) {
                    Button {
                        Task { await startOutlookBrowserOAuth(preset: preset) }
                    } label: {
                        Label(store.l("onboarding.oauth.sign_in_btn"), systemImage: "safari")
                    }
                    .buttonStyle(WizardButtonStyle(variant: .primary))
                    .disabled(!canSubmit || isConnecting || isAuthorizingOAuth)
                } else {
                    Button(store.l("onboarding.verify_and_add")) {
                        Task { await verifyAndAdd(preset: preset) }
                    }
                    .buttonStyle(WizardButtonStyle(variant: .primary))
                    .disabled(!canSubmit || isConnecting)
                }
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.vertical, PlumeMetrics.space3)
            .background(palette.canvasDetail)
        }
    }
}
