import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

package struct SpotlightSettingsSectionView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) var palette
    @State var spotlight = SpotlightIndexingService.shared
    @State var showAiBilingualStudio: Bool = false
    @State private var actionFeedback: (message: String, isError: Bool)? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil

    var localeCode: String {
        store.effectiveLocaleCode
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    private func l(_ key: String) -> String {
        SpotlightIndexingL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = SpotlightIndexingL10n.string(key, localeCode: localeCode)
        let resolved = SpotlightIndexingL10n.resolvedLocaleCode(from: localeCode)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { spotlight.preferences.isEnabled },
            set: { newValue in
                Task {
                    await spotlight.setEnabled(
                        newValue,
                        messages: store.messages,
                        localeCode: localeCode
                    )
                    if let err = spotlight.lastError, !err.isEmpty {
                        showFeedback(err, isError: true)
                    } else if newValue {
                        showFeedback(
                            lf("spotlight.toast.reindexed", Int64(spotlight.indexedCount)),
                            isError: false
                        )
                    } else {
                        showFeedback(l("spotlight.toast.disabled_cleared"), isError: false)
                    }
                }
            }
        )
    }

    private var privacyBinding: Binding<Bool> {
        Binding(
            get: { spotlight.preferences.privacySubjectAndSenderOnly },
            set: { newValue in
                Task {
                    await spotlight.setPrivacySubjectAndSenderOnly(
                        newValue,
                        messages: store.messages,
                        localeCode: localeCode
                    )
                    if let err = spotlight.lastError, !err.isEmpty {
                        showFeedback(err, isError: true)
                    } else if spotlight.preferences.isEnabled {
                        showFeedback(
                            lf("spotlight.toast.reindexed", Int64(spotlight.indexedCount)),
                            isError: false
                        )
                    }
                }
            }
        )
    }

    private var formattedLastIndexed: String {
        guard let date = spotlight.lastIndexedAt else {
            return l("spotlight.status.never_updated")
        }
        return date.formatted(
            Date.FormatStyle(
                date: .abbreviated,
                time: .shortened,
                locale: Locale(identifier: SpotlightIndexingL10n.resolvedLocaleCode(from: localeCode))
            )
        )
    }

    package var body: some View {
        SettingsSectionCard(
            title: l("spotlight.settings.section"),
            footer: l("spotlight.settings.footer"),
            headerAccessory: {
                HStack(spacing: 6) {
                    if spotlight.isDemoMode {
                        Text(l("spotlight.status.demo_badge"))
                            .plumeFont(PlumeTypography.badgeCount)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(palette.surfaceSubtle)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
                            )
                    }
                    statusCapsule
                }
            }
        ) {
            SettingsToggleRow(label: l("spotlight.toggle.enabled"), isOn: enabledBinding)

            SettingsRowDivider()

            SpotlightPrivacySettingsRow(
                localeCode: localeCode,
                isOn: privacyBinding,
                isSpotlightEnabled: spotlight.preferences.isEnabled,
                isIndexing: spotlight.isIndexing
            )

            SettingsRowDivider()

            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("spotlight.status.last_updated"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                    Text(formattedLastIndexed)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .monospacedDigit()
                }

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: PlumeMetrics.space2) {
                    Button {
                        Task {
                            await spotlight.reindexNow(
                                messages: store.messages,
                                localeCode: localeCode
                            )
                            if let err = spotlight.lastError, !err.isEmpty {
                                showFeedback(err, isError: true)
                            } else {
                                showFeedback(
                                    lf("spotlight.toast.reindexed", Int64(spotlight.indexedCount)),
                                    isError: false
                                )
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if spotlight.isIndexing {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            Text(l("spotlight.action.reindex"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(!spotlight.preferences.isEnabled || spotlight.isIndexing)

                    Button(l("spotlight.action.clear")) {
                        Task {
                            await spotlight.clearIndex(localeCode: localeCode)
                            if let err = spotlight.lastError, !err.isEmpty {
                                showFeedback(err, isError: true)
                            } else {
                                showFeedback(l("spotlight.toast.cleared"), isError: false)
                            }
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                    .disabled(spotlight.indexedCount == 0 || spotlight.isIndexing)
                }
            }

            SettingsRowDivider()

            aiBilingualEnrichmentStrip

            if spotlight.isDemoMode {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.inkSecondary)
                    Text(l("spotlight.status.demo_note"))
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

            if let feedback = actionFeedback {
                HStack(spacing: 6) {
                    Image(systemName: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(feedback.isError ? palette.accentWarning : palette.accentSuccess)
                        .font(.system(size: 12))
                    Text(feedback.message)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(feedback.isError ? palette.accentWarning : palette.accentSuccess)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if let err = spotlight.lastError, !err.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(palette.accentDanger)
                        .font(.system(size: 12))
                        .padding(.top, 1)
                    Text(err)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentDanger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .task {
            spotlight.configureForDemoIfNeeded(isDemo: store.isDemoMode || store.launchDemoMode)
            if spotlight.preferences.isEnabled && spotlight.indexedCount == 0 && !store.messages.isEmpty {
                await spotlight.syncMessages(store.messages, localeCode: localeCode)
            }
        }
        .onDisappear {
            feedbackTask?.cancel()
            feedbackTask = nil
        }
        .sheet(isPresented: $showAiBilingualStudio) {
            aiBilingualStudioSheet
        }
    }

    private var statusCapsule: some View {
        let style: (fg: Color, bg: Color, border: Color, label: String) = if spotlight.isIndexing {
            (
                palette.accentPrimary,
                palette.accentPrimarySoft,
                palette.accentPrimary.opacity(0.28),
                l("spotlight.status.indexing")
            )
        } else if !spotlight.preferences.isEnabled {
            (
                palette.inkTertiary,
                palette.surfaceSubtle,
                palette.borderSubtle,
                l("spotlight.status.disabled")
            )
        } else {
            (
                palette.accentSuccess,
                palette.accentSuccessSoft,
                palette.accentSuccess.opacity(0.28),
                lf("spotlight.status.indexed", Int64(spotlight.indexedCount))
            )
        }

        return HStack(spacing: 5) {
            if spotlight.isIndexing {
                ProgressView()
                    .controlSize(.mini)
            } else {
                Circle()
                    .fill(style.fg)
                    .frame(width: 6, height: 6)
            }
            Text(style.label)
                .plumeFont(PlumeTypography.badgeCount)
                .monospacedDigit()
        }
        .foregroundStyle(style.fg)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule(style: .continuous).fill(style.bg))
        .overlay(Capsule(style: .continuous).strokeBorder(style.border, lineWidth: 1))
    }

    private func showFeedback(_ message: String, isError: Bool) {
        feedbackTask?.cancel()
        actionFeedback = (message, isError)
        feedbackTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            guard !Task.isCancelled else { return }
            actionFeedback = nil
        }
    }
}

package struct SpotlightPrivacySettingsRow: View {
    let localeCode: String
    @Binding var isOn: Bool
    let isSpotlightEnabled: Bool
    let isIndexing: Bool

    @Environment(\.plumePalette) private var palette

    package init(localeCode: String, isOn: Binding<Bool>, isSpotlightEnabled: Bool, isIndexing: Bool) {
        self.localeCode = localeCode
        self._isOn = isOn
        self.isSpotlightEnabled = isSpotlightEnabled
        self.isIndexing = isIndexing
    }

    package var body: some View {
        let title = SpotlightIndexingL10n.string("spotlight.toggle.privacy_mode", localeCode: localeCode)
        let hint = SpotlightIndexingL10n.string("spotlight.toggle.privacy_hint", localeCode: localeCode)
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                Text(hint)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityHidden(true)
            Spacer(minLength: PlumeMetrics.space3)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityLabel(Text(verbatim: title))
                .accessibilityHint(Text(verbatim: hint))
        }
        .disabled(!isSpotlightEnabled || isIndexing)
        .opacity(isSpotlightEnabled ? 1 : 0.48)
    }
}
