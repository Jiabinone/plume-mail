import AppKit
import PlumeModels
import PlumeAppCore
import SwiftUI

struct AddAccountWizardView: View {
    @Bindable var store: AppStore
    let onCancel: () -> Void
    let onAdded: () -> Void

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    enum Step {
        case chooseProvider
        case credentials
    }

    enum OutlookAuthMode: String, CaseIterable, Identifiable {
        case imapDeviceCode
        case graphOAuth
        var id: String { rawValue }
    }

    static let builtInOutlookClientId = "810f58c0-460f-4523-b197-6484fdcf8307"
    private static let legacyThirdPartyOutlookClientId = "9e5f94bc-e8a4-4e73-b8be-63364c29d753"

    private static func loadSavedOutlookClientId(forKey key: String) -> String {
        let saved = UserDefaults.standard.string(forKey: key)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if saved.isEmpty || saved.caseInsensitiveCompare(legacyThirdPartyOutlookClientId) == .orderedSame {
            return builtInOutlookClientId
        }
        return saved
    }

    @State var step: Step = .chooseProvider
    @State var outlookAuthMode: OutlookAuthMode = .imapDeviceCode
    @State private var quickEmail: String = ""
    @State private var hoveredPresetId: String? = nil

    @State var selectedPreset: ProviderPreset? = nil
    @State var emailAddr: String = ""
    @State var secret: String = ""
    @State var showSecret: Bool = false
    @State var oauthClientId: String = AddAccountWizardView.loadSavedOutlookClientId(forKey: "plume.outlook.clientId")
    @State var imapOAuthClientId: String = AddAccountWizardView.loadSavedOutlookClientId(forKey: "plume.outlook.imapClientId")
    @State var oauthSessionId: String? = nil
    @State var oauthAuthorizeUrl: String? = nil
    @State var deviceUserCode: String? = nil
    @State var deviceVerificationUrl: String? = nil
    @State var copiedDeviceCode: Bool = false
    @State var oauthStatusText: String? = nil
    @State var isAuthorizingOAuth: Bool = false
    @State var oauthPollTask: Task<Void, Never>? = nil
    @State var displayName: String = ""
    @State var signature: String = ""
    @State var proxy: String = ""
    @State var imapHost: String = ""
    @State var imapPort: String = "993"
    @State var smtpHost: String = ""
    @State var smtpPort: String = "465"
    @State var color: AccountColor = .blue
    @State var showAdvanced: Bool = false
    @State var hoveringAdvanced: Bool = false
    @State var userEditedServer: Bool = false
    @State var dismissedSuggestedPresetId: String? = nil

    @State var isConnecting: Bool = false
    @State var errorMessage: String? = nil
    @State var canSaveAnyway: Bool = false

    @FocusState private var isQuickEmailFocused: Bool
    @FocusState var isEmailFocused: Bool
    @FocusState var isSecretFocused: Bool
    @FocusState var isClientIdFocused: Bool

    private let gridColumns = [
        GridItem(.flexible(), spacing: PlumeMetrics.space2 + 2),
        GridItem(.flexible(), spacing: PlumeMetrics.space2 + 2),
        GridItem(.flexible(), spacing: PlumeMetrics.space2 + 2),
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
        .background(palette.canvasDetail)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: step)
        .onDisappear {
            cancelPendingOAuth()
        }
    }

    // MARK: - Step Indicator Pill

    func stepIndicatorPill(current: Int, total: Int = 2) -> some View {
        HStack(spacing: 6) {
            HStack(spacing: 4) {
                ForEach(1...total, id: \.self) { index in
                    Capsule()
                        .fill(index <= current ? palette.accentPrimary : palette.borderStrong)
                        .frame(width: index == current ? 14 : 6, height: 4)
                }
            }
            Text("\(current)/\(total)")
                .plumeFont(PlumeTypography.badgeCount)
                .foregroundStyle(palette.accentPrimary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(palette.accentPrimarySoft)
        )
        .overlay(
            Capsule()
                .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
        )
    }

    // MARK: - Step 1: Provider Card Grid + Email Auto-Detect

    private var chooseProviderStep: some View {
        let detected = AccountOnboardingHelper.detectPreset(forEmail: quickEmail, in: store.presets)
        let inputShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        return VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                        VStack(alignment: .leading, spacing: PlumeMetrics.space1) {
                            Text(store.l("onboarding.step1.title"))
                                .plumeFont(PlumeTypography.windowTitle)
                                .foregroundStyle(palette.inkPrimary)
                            Text(store.l("onboarding.step1.subtitle"))
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkSecondary)
                        }
                        Spacer(minLength: PlumeMetrics.space2)
                        stepIndicatorPill(current: 1)
                    }

                    // Quick Email Auto-Detect Input
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: PlumeMetrics.space2) {
                            HStack(spacing: PlumeMetrics.space2) {
                                Image(systemName: "envelope")
                                    .font(.system(size: 13))
                                    .foregroundStyle(isQuickEmailFocused ? palette.accentPrimary : palette.inkTertiary)
                                TextField(
                                    "",
                                    text: $quickEmail,
                                    prompt: Text(store.l("onboarding.quick_email.placeholder")).foregroundStyle(palette.inkTertiary)
                                )
                                .textFieldStyle(.plain)
                                .plumeFont(PlumeTypography.body)
                                .foregroundStyle(palette.inkPrimary)
                                .focused($isQuickEmailFocused)
                                .onSubmit {
                                    advanceFromQuickEmail()
                                }
                                if !quickEmail.isEmpty {
                                    Button {
                                        quickEmail = ""
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 13))
                                            .foregroundStyle(palette.inkTertiary)
                                    }
                                    .buttonStyle(PlumePressButtonStyle())
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(inputShape.fill(palette.surfaceSubtle))
                            .overlay(
                                inputShape.strokeBorder(
                                    isQuickEmailFocused ? palette.accentPrimary.opacity(0.75) : palette.borderSubtle,
                                    lineWidth: isQuickEmailFocused ? 1.25 : 1
                                )
                            )

                            Button(store.l("onboarding.quick_email.continue")) {
                                advanceFromQuickEmail()
                            }
                            .buttonStyle(WizardButtonStyle(variant: .primary))
                            .disabled(!AccountOnboardingHelper.isValidEmail(quickEmail))
                        }

                        if let detected {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(detected.suggestedColor.swiftUIColor)
                                Text(store.lf("onboarding.detected_badge", AccountOnboardingHelper.shortTitle(for: detected, localeCode: store.effectiveLocaleCode)))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule()
                                    .fill(detected.suggestedColor.swiftUIColor.opacity(palette.isDark ? 0.16 : 0.10))
                            )
                        }
                    }

                    // 3x3 Provider Cards
                    LazyVGrid(columns: gridColumns, spacing: PlumeMetrics.space2 + 2) {
                        ForEach(store.presets) { preset in
                            providerCard(preset)
                        }
                    }
                }
                .padding(.horizontal, PlumeMetrics.space5)
                .padding(.vertical, PlumeMetrics.space4)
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
            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 10, leading: 11, bottom: 10, trailing: 11),
                elevation: isHovered ? .card : .flat,
                tint: isHovered ? tint : nil,
                borderColor: isHovered ? tint.opacity(palette.isDark ? 0.60 : 0.45) : nil
            ) {
                HStack(spacing: PlumeMetrics.space2 + 2) {
                    providerBadge(profile: profile, tint: tint, size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AccountOnboardingHelper.shortTitle(for: preset, localeCode: store.effectiveLocaleCode))
                            .plumeFont(PlumeTypography.rowSenderUnread)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Text(profile.domainHint)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: 0)
                }
            }
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .onHover { hovering in
            hoveredPresetId = hovering ? preset.id : (hoveredPresetId == preset.id ? nil : hoveredPresetId)
        }
    }

    // MARK: - Helpers & Account Actions

    var canSubmit: Bool {
        AccountOnboardingHelper.isValidEmail(emailAddr)
    }

    func wizardTextField(placeholder: String, text: Binding<String>) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return TextField(
            "",
            text: text,
            prompt: Text(placeholder).foregroundStyle(palette.inkTertiary)
        )
        .textFieldStyle(.plain)
        .plumeFont(PlumeTypography.callout)
        .foregroundStyle(palette.inkPrimary)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(
            shape.strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    func providerBadge(profile: ProviderUIProfile, tint: Color, size: CGFloat) -> some View {
        PlumeAccountIconBadge(profile: profile, tint: tint, size: size)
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

    func isOutlookOAuthMode(_ preset: ProviderPreset) -> Bool {
        preset.id == "outlook"
    }

    func isOutlookDeviceImapMode(_ preset: ProviderPreset) -> Bool {
        preset.id == "outlook" && outlookAuthMode == .imapDeviceCode
    }

    func isOutlookGraphOAuthMode(_ preset: ProviderPreset) -> Bool {
        preset.id == "outlook" && outlookAuthMode == .graphOAuth
    }

    private func selectPreset(_ preset: ProviderPreset, prefillEmail: String) {
        cancelPendingOAuth()
        applyPresetDefaults(preset)
        if !prefillEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            emailAddr = prefillEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if preset.id == "outlook" {
            outlookAuthMode = .imapDeviceCode
        }
        showAdvanced = (preset.id == "custom")
        userEditedServer = false
        dismissedSuggestedPresetId = nil
        errorMessage = nil
        canSaveAnyway = false
        step = .credentials
    }

    func switchToSuggestedPreset(_ matched: ProviderPreset) {
        cancelPendingOAuth()
        applyPresetDefaults(matched)
        if matched.id == "outlook" {
            outlookAuthMode = .imapDeviceCode
        }
        showAdvanced = (matched.id == "custom")
        userEditedServer = false
        dismissedSuggestedPresetId = nil
        errorMessage = nil
        canSaveAnyway = false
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
            ),
            signature: ComposeSignatureHelper.normalize(signature)
        )
    }

    func verifyAndAdd(preset: ProviderPreset) async {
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

        let trimmedSecret = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let res = try await store.client.testAccount(cfg, secretPlaintext: trimmedSecret)
            if res.ok {
                try await store.client.upsertAccount(cfg, secretPlaintext: trimmedSecret)
                await store.refreshAll()
                let appStore = store
                let accountId = cfg.id
                isConnecting = false
                onAdded()
                Task { @MainActor in
                    await appStore.syncAccount(accountId)
                }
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

    func saveDirect(preset: ProviderPreset) async {
        isConnecting = true
        let cfg = buildConfig(preset: preset)
        let trimmedSecret = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await store.client.upsertAccount(cfg, secretPlaintext: trimmedSecret)
            await store.refreshAll()
            let appStore = store
            let accountId = cfg.id
            isConnecting = false
            onAdded()
            Task { @MainActor in
                await appStore.syncAccount(accountId)
            }
        } catch {
            isConnecting = false
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Wizard Button Style

struct WizardButtonStyle: ButtonStyle {
    enum Variant {
        case primary
        case secondary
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
                    : palette.accentPrimary.opacity(0.35)
            case .secondary:
                isHovered && isEnabled ? palette.surfaceHover : palette.surfaceSubtle
            }

            let fg: Color = switch variant {
            case .primary:
                palette.inkOnAccent.opacity(isEnabled ? 1.0 : 0.72)
            case .secondary:
                isEnabled ? palette.inkPrimary : palette.inkTertiary
            }

            let border: Color = switch variant {
            case .primary:
                palette.isDark ? Color.white.opacity(0.16) : Color.clear
            case .secondary:
                isHovered && isEnabled ? palette.borderStrong : palette.borderSubtle
            }

            configuration.label
                .plumeFont(compact ? PlumeTypography.caption : PlumeTypography.callout)
                .fontWeight(.medium)
                .foregroundStyle(fg)
                .padding(.horizontal, compact ? 10 : 13)
                .padding(.vertical, compact ? 4.5 : 6.5)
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
