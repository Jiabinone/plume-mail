import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

// MARK: - Settings → General Summary Card

package struct NotificationRulesSettingsCard: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @State private var rulesStore = NotificationRulesStore.shared
    @State private var showStudioSheet: Bool = false

    private var locale: String { store.effectiveLocaleCode }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    private func l(_ key: String) -> String {
        NotificationRulesL10n.string(key, localeCode: locale)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = NotificationRulesL10n.resolvedLocaleCode(from: locale)
        let template = NotificationRulesL10n.string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    private var summaryPills: [(text: String, fg: Color, bg: Color)] {
        var pills: [(String, Color, Color)] = []
        let cfg = rulesStore.config

        let privacyTitle = cfg.contentPrivacy.localizedTitle(localeCode: locale)
        let privacyTint: Color = cfg.contentPrivacy == .full ? palette.inkSecondary : palette.accentAi
        let privacyBg: Color = cfg.contentPrivacy == .full ? palette.surfaceSubtle : palette.accentAiSoft
        pills.append((lf("notif_rules.pill.privacy", privacyTitle), privacyTint, privacyBg))

        let offCats = NotificationRuleCategory.allCases.filter { cfg.deliveryMode(for: $0) == .off }
        for cat in offCats.prefix(2) {
            pills.append((
                lf("notif_rules.pill.cat_off", cat.localizedTitle(localeCode: locale)),
                palette.inkSecondary,
                palette.surfaceSubtle
            ))
        }

        if offCats.count < 2 {
            let silentCats = NotificationRuleCategory.allCases.filter { cfg.deliveryMode(for: $0) == .silentBanner }
            for cat in silentCats.prefix(2 - offCats.count) {
                pills.append((
                    lf("notif_rules.pill.cat_silent", cat.localizedTitle(localeCode: locale)),
                    palette.accentWarning,
                    palette.accentWarningSoft
                ))
            }
        }

        let enabledRulesCount = cfg.senderRules.filter(\.isEnabled).count
        if enabledRulesCount > 0 {
            pills.append((
                lf("notif_rules.pill.exceptions_count", Int64(enabledRulesCount)),
                palette.accentPrimary,
                palette.accentPrimarySoft
            ))
        }

        let accountOverrideCount = cfg.accountModes.values.filter { $0 != .inherit }.count
        if accountOverrideCount > 0 {
            pills.append((
                lf("notif_rules.pill.accounts_count", Int64(accountOverrideCount)),
                palette.accentSuccess,
                palette.accentSuccessSoft
            ))
        }

        return pills
    }

    package var body: some View {
        SettingsSectionCard(
            title: l("notif_rules.card.section"),
            footer: l("notif_rules.card.footer")
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(palette.accentPrimarySoft)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
                    Image(systemName: "bell.badge.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(l("notif_rules.card.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("notif_rules.card.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button(l("notif_rules.card.configure")) {
                    showStudioSheet = true
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .padding(.vertical, 2)

            SettingsRowDivider()

            NotificationPillFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(Array(summaryPills.enumerated()), id: \.offset) { _, pill in
                    Text(pill.text)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(pill.fg)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Capsule(style: .continuous).fill(pill.bg))
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(pill.fg.opacity(palette.isDark ? 0.28 : 0.18), lineWidth: 1)
                        )
                }
            }

            if !store.settings.notificationsEnabled {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "bell.slash")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.inkSecondary)
                    Text(l("notif_rules.card.global_off_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, PlumeMetrics.space2 + 2)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceSubtle)
                )
            }
        }
        .task(id: store.accounts.count) {
            rulesStore.configureDemoModeIfNeeded(
                isDemo: store.isDemoMode || store.launchDemoMode,
                accountIds: store.accounts.map(\.id)
            )
        }
        .sheet(isPresented: $showStudioSheet) {
            NotificationRulesStudioSheetView(store: store, rulesStore: rulesStore)
        }
    }
}

// MARK: - Notification Rules Studio Sheet (680×560)

struct NotificationRulesStudioSheetView: View {
    @Bindable var store: AppStore
    @Bindable var rulesStore: NotificationRulesStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var newPatternInput: String = ""
    @State private var newPatternAction: SenderNotificationAction = .always
    @State private var patternValidationError: String? = nil

    @State private var simAccountId: String = ""
    @State private var simCategory: MailCategory = .primary
    @State private var simSenderAddress: String = "ceo@acme.io"
    @State private var simIsVip: Bool = false
    @State private var simIsOtp: Bool = false

    private var locale: String { store.effectiveLocaleCode }

    private func l(_ key: String) -> String {
        NotificationRulesL10n.string(key, localeCode: locale)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    categoryMatrixCard
                    privacyAndPreviewCard
                    accountOverridesCard
                    senderExceptionsCard
                    liveRuleSimulatorCard
                }
                .padding(PlumeMetrics.space4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 680, height: 560)
        .background(palette.canvasDetail)
    }

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("notif_rules.studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("notif_rules.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button(l("notif_rules.studio.reset")) {
                withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                    rulesStore.resetToDefaults(accountIds: store.accounts.map(\.id))
                    patternValidationError = nil
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button(l("notif_rules.studio.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: 1. Category Matrix

    private var categoryMatrixCard: some View {
        SettingsSectionCard(title: l("notif_rules.studio.categories_header")) {
            VStack(spacing: PlumeMetrics.space2) {
                ForEach(Array(NotificationRuleCategory.allCases.enumerated()), id: \.element.id) { index, category in
                    if index > 0 {
                        SettingsRowDivider()
                    }
                    HStack(spacing: PlumeMetrics.space2 + 2) {
                        Image(systemName: category.systemImage)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(categoryTint(for: category))
                            .frame(width: 22, height: 22)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                    .fill(categoryTint(for: category).opacity(palette.isDark ? 0.16 : 0.12))
                            )

                        Text(category.localizedTitle(localeCode: locale))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)

                        Spacer(minLength: PlumeMetrics.space2)

                        Picker("", selection: Binding(
                            get: { rulesStore.config.deliveryMode(for: category) },
                            set: { rulesStore.setDeliveryMode($0, for: category) }
                        )) {
                            ForEach(NotificationDeliveryMode.allCases) { mode in
                                Text(mode.localizedShortTitle(localeCode: locale))
                                    .tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 220)
                    }
                }
            }
        }
    }

    // MARK: 2. Lock-Screen Privacy & Live Banner Preview

    private var privacyAndPreviewCard: some View {
        let privacy = rulesStore.config.contentPrivacy
        let sampleInput = NotificationEvalInput(
            senderAddress: "elena@acme.io",
            senderName: l("notif_rules.studio.preview_sample_sender"),
            subject: l("notif_rules.studio.preview_sample_subject"),
            snippet: l("notif_rules.studio.preview_sample_snippet"),
            category: .primary,
            isVip: true,
            localeCode: locale
        )
        let rendered = NotificationRulesEngine.renderContent(for: sampleInput, privacy: privacy)

        return SettingsSectionCard(title: l("notif_rules.studio.privacy_header")) {
            Picker("", selection: Binding(
                get: { rulesStore.config.contentPrivacy },
                set: { newVal in
                    withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                        rulesStore.setContentPrivacy(newVal)
                    }
                }
            )) {
                ForEach(NotificationContentPrivacy.allCases) { mode in
                    Text(mode.localizedTitle(localeCode: locale)).tag(mode)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)

            Text(privacy.localizedDescription(localeCode: locale))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)

            // Live Mock macOS Banner
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .fill(palette.accentPrimary)
                    Image(systemName: "envelope.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.inkOnAccent)
                }
                .frame(width: 34, height: 34)
                .padding(.top, 2)

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 6) {
                        Text(rendered.title)
                            .plumeFont(PlumeTypography.rowSenderUnread)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        Spacer(minLength: PlumeMetrics.space2)

                        HStack(spacing: 4) {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(l("notif_rules.studio.preview_now"))
                                .plumeFont(PlumeTypography.timestamp)
                        }
                        .foregroundStyle(palette.inkTertiary)
                    }

                    if !rendered.subtitle.isEmpty {
                        Text(rendered.subtitle)
                            .plumeFont(PlumeTypography.rowSubjectUnread)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                    }

                    if !rendered.body.isEmpty {
                        Text(rendered.body)
                            .plumeFont(PlumeTypography.rowSnippet)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(2)
                    } else if privacy == .senderAndSubject {
                        HStack(spacing: 4) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 9.5))
                            Text(l("notif_rules.privacy.body_hidden_hint"))
                                .plumeFont(PlumeTypography.caption)
                                .italic()
                        }
                        .foregroundStyle(palette.inkTertiary)
                    }
                }
            }
            .padding(PlumeMetrics.space3)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(palette.surfaceFloating)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .strokeBorder(palette.borderStrong, lineWidth: 1)
            )
            .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: privacy)
        }
    }

    // MARK: 3. Per-Account Overrides

    private var accountOverridesCard: some View {
        SettingsSectionCard(title: l("notif_rules.studio.accounts_header")) {
            if store.accounts.isEmpty {
                Text(l("notif_rules.studio.accounts_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: PlumeMetrics.space2) {
                    ForEach(Array(store.accounts.enumerated()), id: \.element.id) { index, account in
                        if index > 0 {
                            SettingsRowDivider()
                        }
                        HStack(spacing: PlumeMetrics.space2 + 2) {
                            Circle()
                                .fill(account.color.swiftUIColor)
                                .frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(account.displayName)
                                    .plumeFont(PlumeTypography.callout)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                Text(account.email.address)
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkTertiary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: PlumeMetrics.space2)
                            Picker("", selection: Binding(
                                get: { rulesStore.config.accountMode(for: account.id) },
                                set: { rulesStore.setAccountMode($0, for: account.id) }
                            )) {
                                ForEach(AccountNotificationMode.allCases) { mode in
                                    Text(mode.localizedTitle(localeCode: locale)).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 170, alignment: .trailing)
                        }
                    }
                }
            }
        }
    }

    // MARK: 4. Sender & Domain Exceptions

    private var senderExceptionsCard: some View {
        SettingsSectionCard(title: l("notif_rules.studio.senders_header")) {
            HStack(spacing: PlumeMetrics.space2) {
                TextField(l("notif_rules.studio.sender_placeholder"), text: $newPatternInput)
                    .textFieldStyle(.roundedBorder)
                    .plumeFont(PlumeTypography.callout)
                    .onSubmit { addSenderRule() }
                    .onChange(of: newPatternInput) { _, _ in
                        if patternValidationError != nil {
                            patternValidationError = nil
                        }
                    }

                Picker("", selection: $newPatternAction) {
                    ForEach(SenderNotificationAction.allCases) { action in
                        Text(action.localizedTitle(localeCode: locale)).tag(action)
                    }
                }
                .labelsHidden()
                .frame(width: 132)

                Button(l("notif_rules.studio.sender_add")) {
                    addSenderRule()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(newPatternInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if let error = patternValidationError {
                Text(error)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
            }

            if rulesStore.config.senderRules.isEmpty {
                Text(l("notif_rules.studio.sender_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            } else {
                VStack(spacing: PlumeMetrics.space1 + 2) {
                    ForEach(rulesStore.config.senderRules) { rule in
                        senderRuleRow(rule)
                    }
                }
            }
        }
    }

    private func senderRuleRow(_ rule: SenderNotificationRule) -> some View {
        let isAlways = rule.action == .always
        let badgeFg = isAlways ? palette.accentSuccess : palette.accentDanger
        let badgeBg = isAlways ? palette.accentSuccessSoft : palette.accentDangerSoft

        return HStack(spacing: PlumeMetrics.space2) {
            Button {
                rulesStore.toggleSenderRuleEnabled(id: rule.id)
            } label: {
                Image(systemName: rule.isEnabled ? "checkmark.circle.fill" : "pause.circle")
                    .font(.system(size: 13.5))
                    .foregroundStyle(rule.isEnabled ? palette.accentPrimary : palette.inkTertiary)
            }
            .buttonStyle(.plain)
            .help(l("notif_rules.studio.sender_toggle_help"))

            Text(rule.pattern)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(rule.isEnabled ? palette.inkPrimary : palette.inkTertiary)
                .strikethrough(!rule.isEnabled, color: palette.inkTertiary)
                .lineLimit(1)

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                rulesStore.toggleSenderRuleAction(id: rule.id)
            } label: {
                Text(rule.action.localizedTitle(localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(badgeFg)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule(style: .continuous).fill(badgeBg))
            }
            .buttonStyle(PlumePressButtonStyle())
            .help(l("notif_rules.studio.sender_switch_help"))

            PlumeIconButton(
                systemImage: "xmark",
                isDestructive: true,
                size: 22,
                iconSize: 10,
                helpText: l("notif_rules.studio.sender_remove_help")
            ) {
                withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                    rulesStore.removeSenderRule(id: rule.id)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, 5)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
    }

    // MARK: 5. Live Rule Simulator

    private var liveRuleSimulatorCard: some View {
        let simInput = NotificationEvalInput(
            accountId: simAccountId.isEmpty ? nil : simAccountId,
            senderAddress: simSenderAddress,
            senderName: simSenderAddress,
            subject: l("notif_rules.studio.preview_sample_subject"),
            snippet: l("notif_rules.studio.preview_sample_snippet"),
            category: simCategory,
            isVip: simIsVip,
            isOtp: simIsOtp,
            otpCode: simIsOtp ? "482910" : nil,
            localeCode: locale
        )
        let eval = NotificationRulesEngine.evaluate(
            config: rulesStore.config,
            input: simInput,
            focusDecision: .deliver
        )

        let statusStyle: (label: String, icon: String, fg: Color, bg: Color) = if !eval.shouldNotify {
            (l("notif_rules.studio.sim_result_suppressed"), "bell.slash.fill", palette.accentDanger, palette.accentDangerSoft)
        } else if eval.shouldPlaySound {
            (l("notif_rules.studio.sim_result_banner_sound"), "bell.badge.fill", palette.accentSuccess, palette.accentSuccessSoft)
        } else {
            (l("notif_rules.studio.sim_result_silent"), "bell.fill", palette.accentWarning, palette.accentWarningSoft)
        }

        return SettingsSectionCard(title: l("notif_rules.studio.simulator_header")) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("notif_rules.studio.sim_account"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $simAccountId) {
                    Text(l("notif_rules.studio.sim_any_account")).tag("")
                    ForEach(store.accounts) { account in
                        Text(account.displayName).tag(account.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity)

                Text(l("notif_rules.studio.sim_category"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $simCategory) {
                    ForEach(MailCategory.allCases) { cat in
                        Text(cat.localizedTitle(localeCode: locale)).tag(cat)
                    }
                }
                .labelsHidden()
                .frame(width: 140)
            }

            HStack(spacing: PlumeMetrics.space2) {
                Text(l("notif_rules.studio.sim_sender"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                TextField("sender@domain.com", text: $simSenderAddress)
                    .textFieldStyle(.roundedBorder)
                    .plumeFont(PlumeTypography.callout)

                Toggle(l("notif_rules.studio.sim_vip"), isOn: $simIsVip)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)

                Toggle(l("notif_rules.studio.sim_otp"), isOn: $simIsOtp)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)
            }

            HStack(spacing: PlumeMetrics.space2) {
                ForEach(["ceo@acme.io", "deals@promo.example", "ci@github.com"], id: \.self) { sample in
                    Button(sample) {
                        simSenderAddress = sample
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule(style: .continuous).fill(palette.surfaceSubtle))
                    .overlay(Capsule(style: .continuous).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                Spacer()
            }

            HStack(spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: 5) {
                    Image(systemName: statusStyle.icon)
                        .font(.system(size: 11, weight: .semibold))
                    Text(statusStyle.label)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(statusStyle.fg)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule(style: .continuous).fill(statusStyle.bg))

                Text(eval.localizedReasonSummary(localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }
            .padding(PlumeMetrics.space2 + 2)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )
        }
    }

    private func addSenderRule() {
        if rulesStore.upsertSenderRule(pattern: newPatternInput, action: newPatternAction) != nil {
            newPatternInput = ""
            patternValidationError = nil
        } else {
            patternValidationError = l("notif_rules.studio.sender_invalid")
        }
    }

    private func categoryTint(for category: NotificationRuleCategory) -> Color {
        switch category {
        case .primary: return palette.accentPrimary
        case .vip: return palette.accentStar
        case .updates: return palette.accentWarning
        case .newsletters: return palette.accentAi
        case .promotions: return palette.inkSecondary
        case .otp: return palette.accentOtp
        }
    }
}

// MARK: - Wrapping Pill Layout

private struct NotificationPillFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        var maxUsedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if rowWidth > 0 && rowWidth + horizontalSpacing + size.width > maxWidth {
                totalHeight += rowHeight + verticalSpacing
                maxUsedWidth = max(maxUsedWidth, rowWidth)
                rowWidth = size.width
                rowHeight = size.height
            } else {
                rowWidth = rowWidth == 0 ? size.width : rowWidth + horizontalSpacing + size.width
                rowHeight = max(rowHeight, size.height)
            }
        }
        totalHeight += rowHeight
        maxUsedWidth = max(maxUsedWidth, rowWidth)
        return CGSize(width: maxWidth.isFinite ? maxWidth : maxUsedWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
