import AppKit
import PlumeModels
import SwiftUI

struct AddAccountWizardView: View {
    @Bindable var store: AppStore
    let onCancel: () -> Void
    let onAdded: () -> Void

    private enum Step {
        case chooseProvider
        case credentials
    }

    @State private var step: Step = .chooseProvider
    @State private var quickEmail: String = ""
    @State private var hoveredPresetId: String? = nil

    @State private var selectedPreset: ProviderPreset? = nil
    @State private var emailAddr: String = ""
    @State private var secret: String = ""
    @State private var showSecret: Bool = false
    @State private var displayName: String = ""
    @State private var proxy: String = ""
    @State private var imapHost: String = ""
    @State private var imapPort: String = "993"
    @State private var smtpHost: String = ""
    @State private var smtpPort: String = "465"
    @State private var color: AccountColor = .blue
    @State private var showAdvanced: Bool = false
    @State private var userEditedServer: Bool = false

    @State private var isConnecting: Bool = false
    @State private var errorMessage: String? = nil
    @State private var canSaveAnyway: Bool = false

    private let gridColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    var body: some View {
        Group {
            switch step {
            case .chooseProvider:
                chooseProviderStep
            case .credentials:
                credentialsStep
            }
        }
        .animation(.easeOut(duration: 0.18), value: step)
    }

    // MARK: - Step 1: Provider Card Grid + Email Auto-Detect

    private var chooseProviderStep: some View {
        let detected = AccountOnboardingHelper.detectPreset(forEmail: quickEmail, in: store.presets)

        return VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.l("onboarding.step1.title"))
                            .font(.title3.weight(.semibold))
                        Text(store.l("onboarding.step1.subtitle"))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }

                    // Quick Email Auto-Detect Input
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: "envelope")
                                    .foregroundStyle(.secondary)
                                TextField(store.l("onboarding.quick_email.placeholder"), text: $quickEmail)
                                    .textFieldStyle(.plain)
                                    .onSubmit {
                                        advanceFromQuickEmail()
                                    }
                                if !quickEmail.isEmpty {
                                    Button {
                                        quickEmail = ""
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(Color.primary.opacity(0.055))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                            )

                            Button(store.l("onboarding.quick_email.continue")) {
                                advanceFromQuickEmail()
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!quickEmail.contains("@"))
                        }

                        if let detected {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(detected.suggestedColor.swiftUIColor)
                                Text(store.lf("onboarding.detected_badge", AccountOnboardingHelper.shortTitle(for: detected, localeCode: store.effectiveLocaleCode)))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    // 3x3 Provider Cards
                    LazyVGrid(columns: gridColumns, spacing: 10) {
                        ForEach(store.presets) { preset in
                            providerCard(preset)
                        }
                    }
                }
                .padding(20)
            }
        }
    }

    private func providerCard(_ preset: ProviderPreset) -> some View {
        let profile = AccountOnboardingHelper.profile(for: preset.id)
        let isHovered = hoveredPresetId == preset.id
        let tint = preset.suggestedColor.swiftUIColor

        return Button {
            selectPreset(preset, prefillEmail: quickEmail)
        } label: {
            HStack(spacing: 10) {
                providerBadge(profile: profile, tint: tint, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(AccountOnboardingHelper.shortTitle(for: preset, localeCode: store.effectiveLocaleCode))
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(profile.domainHint)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(isHovered ? 0.09 : 0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isHovered ? tint.opacity(0.55) : Color.primary.opacity(0.10),
                        lineWidth: 1
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredPresetId = hovering ? preset.id : (hoveredPresetId == preset.id ? nil : hoveredPresetId)
        }
    }

    // MARK: - Step 2: Clean 2-Field Credentials + Collapsible Advanced Options

    private var credentialsStep: some View {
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

        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Selected Provider Banner
                    HStack(spacing: 12) {
                        providerBadge(profile: profile, tint: tint, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.localizedName(localeCode: store.effectiveLocaleCode))
                                .font(.headline)
                            Text(profile.domainHint)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(store.l("onboarding.change_provider")) {
                            step = .chooseProvider
                            errorMessage = nil
                            canSaveAnyway = false
                        }
                        .controlSize(.small)
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.045))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
                    )

                    // Core Field 1: Email Address
                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.l("onboarding.email.label"))
                            .font(.subheadline.weight(.medium))
                        TextField(profile.emailPlaceholder, text: $emailAddr)
                            .textFieldStyle(.plain)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(Color.primary.opacity(0.055))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
                            )
                            .onChange(of: emailAddr) { _, newValue in
                                if !userEditedServer,
                                   let matched = AccountOnboardingHelper.detectPreset(forEmail: newValue, in: store.presets),
                                   matched.id != preset.id {
                                    applyPresetDefaults(matched)
                                }
                            }
                    }

                    // Core Field 2: Dynamic Password / Auth Code with Eye Toggle
                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.l(profile.secretLabelKey))
                            .font(.subheadline.weight(.medium))
                        HStack(spacing: 8) {
                            Group {
                                if showSecret {
                                    TextField(store.l("onboarding.secret.placeholder"), text: $secret)
                                } else {
                                    SecureField(store.l("onboarding.secret.placeholder"), text: $secret)
                                }
                            }
                            .textFieldStyle(.plain)
                            .onSubmit {
                                if canSubmit {
                                    Task { await verifyAndAdd(preset: preset) }
                                }
                            }

                            Button {
                                showSecret.toggle()
                            } label: {
                                Image(systemName: showSecret ? "eye.slash" : "eye")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.primary.opacity(0.055))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
                        )

                        // Inline Auth Guide + Direct Link
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "info.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.blue)
                                .padding(.top, 1)
                            Text(preset.localizedAuthHint(localeCode: store.effectiveLocaleCode))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            if let url = profile.helpURL {
                                Button {
                                    NSWorkspace.shared.open(url)
                                } label: {
                                    HStack(spacing: 3) {
                                        Text(store.l("onboarding.open_guide"))
                                        Image(systemName: "arrow.up.right")
                                            .font(.caption2)
                                    }
                                    .font(.caption.weight(.medium))
                                }
                                .buttonStyle(.link)
                                .fixedSize()
                            }
                        }
                        .padding(10)
                        .background(Color.blue.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    // Collapsible Advanced Options (Collapsed by default for known providers)
                    DisclosureGroup(isExpanded: $showAdvanced) {
                        VStack(alignment: .leading, spacing: 12) {
                            // Display Name + Color Swatch Picker
                            VStack(alignment: .leading, spacing: 6) {
                                Text(store.l("settings.accounts.display_name"))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                TextField(store.l("onboarding.display_name.placeholder"), text: $displayName)
                                    .textFieldStyle(.plain)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(Color.primary.opacity(0.055))
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                                    )
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text(store.l("settings.accounts.color"))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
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
                                        .buttonStyle(.plain)
                                        .help(swatch.localizedTitle(localeCode: store.effectiveLocaleCode))
                                    }
                                    Spacer()
                                }
                            }

                            // Per-Account Proxy
                            VStack(alignment: .leading, spacing: 5) {
                                Text(store.l("settings.accounts.proxy"))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                TextField("socks5h://127.0.0.1:7890", text: $proxy)
                                    .textFieldStyle(.plain)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(Color.primary.opacity(0.055))
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                                    )
                                if profile.recommendsProxyHint {
                                    Text(store.l("onboarding.advanced.proxy_hint"))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            // IMAP / SMTP Servers
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(store.l("settings.accounts.imap_host"))
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                    TextField("imap.example.com", text: $imapHost)
                                        .textFieldStyle(.plain)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 7)
                                        .background(Color.primary.opacity(0.055))
                                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                                        )
                                        .onChange(of: imapHost) { _, _ in userEditedServer = true }
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(store.l("settings.accounts.port"))
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                    TextField("993", text: $imapPort)
                                        .textFieldStyle(.plain)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 7)
                                        .frame(width: 68)
                                        .background(Color.primary.opacity(0.055))
                                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                                        )
                                }
                            }

                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(store.l("settings.accounts.smtp_host"))
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                    TextField("smtp.example.com", text: $smtpHost)
                                        .textFieldStyle(.plain)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 7)
                                        .background(Color.primary.opacity(0.055))
                                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                                        )
                                        .onChange(of: smtpHost) { _, _ in userEditedServer = true }
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(store.l("settings.accounts.port"))
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                    TextField("465", text: $smtpPort)
                                        .textFieldStyle(.plain)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 7)
                                        .frame(width: 68)
                                        .background(Color.primary.opacity(0.055))
                                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                                        )
                                }
                            }
                        }
                        .padding(.top, 10)
                    } label: {
                        Text(store.l("onboarding.advanced.title"))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.035))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )

                    // Friendly Error Banner
                    if let err = errorMessage {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .padding(.top, 1)
                            Text(err)
                                .font(.caption)
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.orange.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                .padding(20)
            }

            Divider()

            // Footer Action Bar
            HStack(spacing: 10) {
                if isConnecting {
                    ProgressView()
                        .controlSize(.small)
                    Text(store.l("onboarding.verifying"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if canSaveAnyway {
                    Button(store.l("onboarding.save_anyway")) {
                        Task { await saveDirect(preset: preset) }
                    }
                    .controlSize(.regular)
                }

                Spacer()

                Button(store.l("onboarding.back")) {
                    step = .chooseProvider
                    errorMessage = nil
                    canSaveAnyway = false
                }
                .disabled(isConnecting)

                Button(store.l("onboarding.verify_and_add")) {
                    Task { await verifyAndAdd(preset: preset) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSubmit || isConnecting)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    // MARK: - Helpers

    private var canSubmit: Bool {
        let email = emailAddr.trimmingCharacters(in: .whitespacesAndNewlines)
        return email.contains("@") && !email.isEmpty
    }

    private func providerBadge(profile: ProviderUIProfile, tint: Color, size: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(tint.opacity(0.18))
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .strokeBorder(tint.opacity(0.45), lineWidth: 0.75)
            if let sym = profile.symbolName {
                Image(systemName: sym)
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(tint)
            } else if let text = profile.shortBadgeText {
                Text(text)
                    .font(.system(size: text.count >= 3 ? size * 0.34 : size * 0.40, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
            }
        }
        .frame(width: size, height: size)
    }

    private func advanceFromQuickEmail() {
        let trimmed = quickEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard AccountOnboardingHelper.isValidEmail(trimmed) else { return }
        if let matched = AccountOnboardingHelper.detectPreset(forEmail: trimmed, in: store.presets) {
            selectPreset(matched, prefillEmail: trimmed)
        } else if let custom = store.presets.first(where: { $0.id == "custom" }) ?? store.presets.last {
            selectPreset(custom, prefillEmail: trimmed)
        }
    }

    private func selectPreset(_ preset: ProviderPreset, prefillEmail: String) {
        applyPresetDefaults(preset)
        if !prefillEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            emailAddr = prefillEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        showAdvanced = (preset.id == "custom")
        userEditedServer = false
        errorMessage = nil
        canSaveAnyway = false
        step = .credentials
    }

    private func applyPresetDefaults(_ preset: ProviderPreset) {
        selectedPreset = preset
        imapHost = preset.imapHost ?? ""
        imapPort = preset.imapPort.map(String.init) ?? "993"
        smtpHost = preset.smtpHost ?? ""
        smtpPort = preset.smtpPort.map(String.init) ?? "465"
        color = preset.suggestedColor
    }

    private func buildConfig(preset: ProviderPreset) -> AccountConfig {
        let trimmedEmail = emailAddr.trimmingCharacters(in: .whitespacesAndNewlines)
        let existingIds = Set(store.accounts.map(\.id))
        let generatedId = AccountOnboardingHelper.generateAccountId(email: trimmedEmail, existingIds: existingIds)
        let finalDisplayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? AccountOnboardingHelper.defaultDisplayName(forEmail: trimmedEmail, preset: preset, localeCode: store.effectiveLocaleCode)
            : displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedProxy = proxy.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsedImapPort = UInt16(imapPort.trimmingCharacters(in: .whitespaces)) ?? (preset.imapPort ?? 993)
        let parsedSmtpPort = UInt16(smtpPort.trimmingCharacters(in: .whitespaces)) ?? (preset.smtpPort ?? 465)

        return AccountConfig(
            id: generatedId,
            displayName: finalDisplayName,
            email: EmailAddress(name: finalDisplayName, address: trimmedEmail),
            color: color,
            protocolType: .imapSmtp,
            enabled: true,
            proxy: trimmedProxy.isEmpty ? nil : trimmedProxy,
            syncOnStart: true,
            imap: ImapConfig(
                host: imapHost.trimmingCharacters(in: .whitespacesAndNewlines),
                port: parsedImapPort,
                tls: preset.imapTls,
                starttls: !preset.imapTls
            ),
            smtp: SmtpConfig(
                host: smtpHost.trimmingCharacters(in: .whitespacesAndNewlines),
                port: parsedSmtpPort,
                tls: preset.smtpTls,
                starttls: preset.smtpStarttls
            )
        )
    }

    private func verifyAndAdd(preset: ProviderPreset) async {
        let trimmedEmail = emailAddr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard AccountOnboardingHelper.isValidEmail(trimmedEmail) else {
            errorMessage = store.l("onboarding.error.empty_email")
            canSaveAnyway = false
            return
        }
        guard !secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = store.l("onboarding.error.empty_secret")
            canSaveAnyway = false
            return
        }
        isConnecting = true
        errorMessage = nil
        canSaveAnyway = false
        let cfg = buildConfig(preset: preset)

        do {
            let res = try await store.client.testAccount(cfg, secretPlaintext: secret)
            if res.ok {
                try await store.client.upsertAccount(cfg, secretPlaintext: secret)
                await store.refreshAll()
                isConnecting = false
                onAdded()
            } else {
                isConnecting = false
                canSaveAnyway = true
                errorMessage = AccountOnboardingHelper.friendlyErrorMessage(
                    rawError: res.message,
                    presetId: preset.id,
                    localeCode: store.effectiveLocaleCode
                )
            }
        } catch {
            isConnecting = false
            canSaveAnyway = true
            errorMessage = AccountOnboardingHelper.friendlyErrorMessage(
                rawError: error.localizedDescription,
                presetId: preset.id,
                localeCode: store.effectiveLocaleCode
            )
        }
    }

    private func saveDirect(preset: ProviderPreset) async {
        isConnecting = true
        let cfg = buildConfig(preset: preset)
        do {
            try await store.client.upsertAccount(cfg, secretPlaintext: secret)
            await store.refreshAll()
            isConnecting = false
            onAdded()
        } catch {
            isConnecting = false
            errorMessage = error.localizedDescription
        }
    }
}
