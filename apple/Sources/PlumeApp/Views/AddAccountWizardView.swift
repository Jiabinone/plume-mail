import AppKit
import PlumeModels
import SwiftUI

struct AddAccountWizardView: View {
    @Bindable var store: AppStore
    let onCancel: () -> Void
    let onAdded: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Step {
        case chooseProvider
        case credentials
    }

    private enum OutlookAuthMode: String, CaseIterable, Identifiable {
        case imapDeviceCode
        case graphOAuth
        var id: String { rawValue }
    }

    private static let builtInOutlookClientId = "810f58c0-460f-4523-b197-6484fdcf8307"
    private static let legacyThirdPartyOutlookClientId = "9e5f94bc-e8a4-4e73-b8be-63364c29d753"

    private static func loadSavedOutlookClientId(forKey key: String) -> String {
        let saved = UserDefaults.standard.string(forKey: key)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if saved.isEmpty || saved.caseInsensitiveCompare(legacyThirdPartyOutlookClientId) == .orderedSame {
            return builtInOutlookClientId
        }
        return saved
    }

    @State private var step: Step = .chooseProvider
    @State private var outlookAuthMode: OutlookAuthMode = .imapDeviceCode
    @State private var quickEmail: String = ""
    @State private var hoveredPresetId: String? = nil

    @State private var selectedPreset: ProviderPreset? = nil
    @State private var emailAddr: String = ""
    @State private var secret: String = ""
    @State private var showSecret: Bool = false
    @State private var oauthClientId: String = AddAccountWizardView.loadSavedOutlookClientId(forKey: "plume.outlook.clientId")
    @State private var imapOAuthClientId: String = AddAccountWizardView.loadSavedOutlookClientId(forKey: "plume.outlook.imapClientId")
    @State private var oauthSessionId: String? = nil
    @State private var oauthAuthorizeUrl: String? = nil
    @State private var deviceUserCode: String? = nil
    @State private var deviceVerificationUrl: String? = nil
    @State private var copiedDeviceCode: Bool = false
    @State private var oauthStatusText: String? = nil
    @State private var isAuthorizingOAuth: Bool = false
    @State private var oauthPollTask: Task<Void, Never>? = nil
    @State private var displayName: String = ""
    @State private var signature: String = ""
    @State private var proxy: String = ""
    @State private var imapHost: String = ""
    @State private var imapPort: String = "993"
    @State private var smtpHost: String = ""
    @State private var smtpPort: String = "465"
    @State private var color: AccountColor = .blue
    @State private var showAdvanced: Bool = false
    @State private var hoveringAdvanced: Bool = false
    @State private var userEditedServer: Bool = false
    @State private var dismissedSuggestedPresetId: String? = nil

    @State private var isConnecting: Bool = false
    @State private var errorMessage: String? = nil
    @State private var canSaveAnyway: Bool = false

    @FocusState private var isQuickEmailFocused: Bool
    @FocusState private var isEmailFocused: Bool
    @FocusState private var isSecretFocused: Bool
    @FocusState private var isClientIdFocused: Bool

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

    private func stepIndicatorPill(current: Int, total: Int = 2) -> some View {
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
                            } else if isOutlookGraphOAuthMode(preset) {
                                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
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

    // MARK: - Helpers

    private var canSubmit: Bool {
        AccountOnboardingHelper.isValidEmail(emailAddr)
    }

    private func wizardTextField(placeholder: String, text: Binding<String>) -> some View {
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

    private func providerBadge(profile: ProviderUIProfile, tint: Color, size: CGFloat) -> some View {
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

    private func isOutlookOAuthMode(_ preset: ProviderPreset) -> Bool {
        preset.id == "outlook"
    }

    private func isOutlookDeviceImapMode(_ preset: ProviderPreset) -> Bool {
        preset.id == "outlook" && outlookAuthMode == .imapDeviceCode
    }

    private func isOutlookGraphOAuthMode(_ preset: ProviderPreset) -> Bool {
        preset.id == "outlook" && outlookAuthMode == .graphOAuth
    }

    private func cancelPendingOAuth() {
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

    private func startOutlookImapDeviceOAuth(preset: ProviderPreset) async {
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

    private func startOutlookBrowserOAuth(preset: ProviderPreset) async {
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

    private func switchToSuggestedPreset(_ matched: ProviderPreset) {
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

    private func saveDirect(preset: ProviderPreset) async {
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

private struct WizardButtonStyle: ButtonStyle {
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
