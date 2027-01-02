import PlumeModels
import PlumeAppCore
import PlumePrivacyUI
import PlumeTriageUI
import SwiftUI

// MARK: - Connection

struct ConnectionSettingsTab: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isApplying: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            SettingsScrollContainer {
                StorageAndSyncHealthView(store: store)

                SyncActivityLogEntryCardView(store: store)

                LocalArchiveSettingsCardView(store: store)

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

struct PrivacySettingsTab: View {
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

                AppLockSettingsCardView(store: store)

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

                PrivacyTranslationGuardCardView(store: store)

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
