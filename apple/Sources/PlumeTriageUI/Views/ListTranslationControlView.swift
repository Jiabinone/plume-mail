import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

private struct ListTranslationSyncTrigger: Equatable {
    let isEnabled: Bool
    let targetLanguage: TranslationTargetLanguage
    let localeCode: String
    let isDemo: Bool
    let aiEnabled: Bool
    let messageIds: [String]
}

/// Compact split-capsule control for toggling inbox list inline translation and switching
/// display mode (`Translated` / `Bilingual`) or target language.
package struct ListTranslationControlView: View {
    @Bindable package var store: AppStore
    package let compact: Bool

    @Environment(\.plumePalette) private var palette
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showLanguageRadarSheet: Bool = false
    @State private var suppressNextAutoSync: Bool = false

    package init(store: AppStore, compact: Bool = false) {
        self.store = store
        self.compact = compact
    }

    private var controller: InboxListTranslationController {
        InboxListTranslationController.shared
    }

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    private var foreignMessageCount: Int {
        let target = controller.targetLanguage
        return store.messages.reduce(0) { count, msg in
            let detected = InboxLanguageRadarEngine.detectLanguage(subject: msg.subject, snippet: msg.snippet)
            return count + (detected != InboxDetectedLanguage.from(targetLanguage: target) ? 1 : 0)
        }
    }

    private var syncTrigger: ListTranslationSyncTrigger {
        ListTranslationSyncTrigger(
            isEnabled: controller.isEnabled,
            targetLanguage: controller.targetLanguage,
            localeCode: localeCode,
            isDemo: store.isDemoMode || store.launchDemoMode,
            aiEnabled: store.settings.ai.enabled,
            messageIds: store.messages.map(\.id)
        )
    }

    private var toggleHelpText: String {
        if controller.isTranslating {
            return ListTranslationL10n.format(
                "list_translation.button.progress_help",
                localeCode: localeCode,
                Int64(controller.translatedCount),
                Int64(controller.pendingCount)
            )
        }
        if controller.isEnabled {
            return ListTranslationL10n.format(
                "list_translation.button.help_on",
                localeCode: localeCode,
                controller.targetLanguage.nativeName
            )
        }
        return ListTranslationL10n.string("list_translation.button.help_off", localeCode: localeCode)
    }

    package var body: some View {
        let isActive = controller.isEnabled
        let hasWarning = isActive && (controller.needsAiConfig || controller.lastError != nil)
        let foreground = isActive ? palette.accentPrimary : palette.inkSecondary
        let fill = isActive ? palette.accentPrimarySoft : palette.surfaceSubtle
        let border = isActive
            ? palette.accentPrimary.opacity(palette.isDark ? 0.38 : 0.26)
            : (palette.increasedContrast ? palette.borderStrong : palette.borderSubtle)

        HStack(spacing: 0) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    controller.toggleEnabled()
                }
            } label: {
                Group {
                    if compact {
                        toggleLabel(showsText: false, hasWarning: hasWarning)
                            .fixedSize(horizontal: true, vertical: false)
                    } else {
                        ViewThatFits(in: .horizontal) {
                            toggleLabel(showsText: true, hasWarning: hasWarning)
                                .fixedSize(horizontal: true, vertical: false)
                            toggleLabel(showsText: false, hasWarning: hasWarning)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                }
                .foregroundStyle(foreground)
                .padding(.leading, compact ? 7 : 8)
                .padding(.trailing, compact ? 5 : 6)
                .frame(minHeight: 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97, pressedOpacity: 0.90))
            .focusEffectDisabled()
            .help(toggleHelpText)
            .accessibilityLabel(toggleHelpText)
            .accessibilityAddTraits(isActive ? .isSelected : [])

            Rectangle()
                .fill(isActive ? palette.accentPrimary.opacity(0.24) : palette.borderSubtle)
                .frame(width: 1, height: 11)

            Menu {
                menuContent
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(foreground.opacity(0.85))
                    .frame(width: compact ? 17 : 19, height: 22)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize(horizontal: true, vertical: false)
            .help(ListTranslationL10n.string("list_translation.button.menu_help", localeCode: localeCode))
            .accessibilityLabel(ListTranslationL10n.string("list_translation.button.menu_help", localeCode: localeCode))
        }
        .background(Capsule().fill(fill))
        .overlay(Capsule().strokeBorder(border, lineWidth: 1))
        .clipShape(Capsule())
        .fixedSize(horizontal: true, vertical: false)
        .animation(
            PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion),
            value: isActive
        )
        .task(id: syncTrigger) {
            if suppressNextAutoSync {
                suppressNextAutoSync = false
                return
            }
            await controller.syncVisibleMessages(store.messages, store: store)
        }
        .sheet(isPresented: $showLanguageRadarSheet) {
            InboxLanguageRadarStudioSheetView(
                store: store,
                onWillEnableSelectiveSync: {
                    if !controller.isEnabled {
                        suppressNextAutoSync = true
                    }
                }
            )
        }
    }

    @ViewBuilder
    private func toggleLabel(showsText: Bool, hasWarning: Bool) -> some View {
        HStack(spacing: compact && controller.isTranslating ? 3 : 4) {
            if controller.isTranslating {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.60)
                    .frame(width: 11, height: 11)
            } else {
                Image(systemName: "translate")
                    .font(.system(size: 10.5, weight: controller.isEnabled ? .semibold : .medium))
            }

            if controller.isTranslating {
                if !compact || controller.pendingCount > 0 {
                    Text(
                        ListTranslationL10n.format(
                            "list_translation.button.progress",
                            localeCode: localeCode,
                            Int64(controller.translatedCount),
                            Int64(controller.pendingCount)
                        )
                    )
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .lineLimit(1)
                }
            } else if showsText {
                Text(
                    controller.isEnabled
                        ? controller.displayMode.compactBadgeTitle(localeCode: localeCode)
                        : ListTranslationL10n.string("list_translation.button.title", localeCode: localeCode)
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(controller.isEnabled ? .semibold : .medium)
                .lineLimit(1)
            }

            if hasWarning {
                Circle()
                    .fill(controller.needsAiConfig ? palette.accentWarning : palette.accentDanger)
                    .frame(width: 5, height: 5)
            }
        }
    }

    @ViewBuilder
    private var menuContent: some View {
        Button {
            showLanguageRadarSheet = true
        } label: {
            let foreign = foreignMessageCount
            let title = foreign > 0
                ? InboxLanguageRadarL10n.format("lang_radar.menu.open_count", localeCode: localeCode, Int64(foreign))
                : InboxLanguageRadarL10n.string("lang_radar.menu.open", localeCode: localeCode)
            Label(title, systemImage: "globe.badge.chevron.backward")
        }

        Divider()

        if controller.isTranslating {
            Button(role: .destructive) {
                Task {
                    await controller.cancelActiveBatchTranslation(store: store)
                }
            } label: {
                Label(
                    localeCode.lowercased().hasPrefix("zh") ? "停止翻译" : "Stop Translating",
                    systemImage: "stop.circle"
                )
            }

            Divider()
        }

        Button {
            controller.toggleEnabled()
        } label: {
            Label(
                ListTranslationL10n.string(
                    controller.isEnabled
                        ? "list_translation.menu.toggle_off"
                        : "list_translation.menu.toggle_on",
                    localeCode: localeCode
                ),
                systemImage: controller.isEnabled ? "checkmark.circle.fill" : "translate"
            )
        }

        Divider()

        Section(ListTranslationL10n.string("list_translation.menu.mode_section", localeCode: localeCode)) {
            ForEach(ListTranslationDisplayMode.allCases) { mode in
                Button {
                    controller.setDisplayMode(mode)
                    if !controller.isEnabled {
                        controller.setEnabled(true)
                    }
                } label: {
                    if controller.displayMode == mode {
                        Label(mode.localizedTitle(localeCode: localeCode), systemImage: "checkmark")
                    } else {
                        Text(mode.localizedTitle(localeCode: localeCode))
                    }
                }
            }
        }

        Menu(ListTranslationL10n.string("list_translation.menu.target_section", localeCode: localeCode)) {
            let appDefaultLang = TranslationTargetLanguage.from(code: localeCode)
            Button {
                controller.setFollowAppLanguage()
                if !controller.isEnabled {
                    controller.setEnabled(true)
                }
            } label: {
                let label = ListTranslationL10n.format(
                    "list_translation.menu.follow_app",
                    localeCode: localeCode,
                    appDefaultLang.nativeName
                )
                if controller.followsAppLanguage {
                    Label(label, systemImage: "checkmark")
                } else {
                    Text(label)
                }
            }

            Divider()

            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    controller.setTargetLanguage(lang)
                    if !controller.isEnabled {
                        controller.setEnabled(true)
                    }
                } label: {
                    if !controller.followsAppLanguage && controller.explicitTargetLanguage == lang {
                        Label(lang.nativeName, systemImage: "checkmark")
                    } else {
                        Text(lang.nativeName)
                    }
                }
            }
        }

        Divider()

        Button {
            if !controller.isEnabled {
                controller.setEnabled(true)
            }
            Task {
                await controller.syncVisibleMessages(store.messages, store: store, forceRefresh: true)
            }
        } label: {
            Label(
                ListTranslationL10n.string("list_translation.menu.retranslate", localeCode: localeCode),
                systemImage: "arrow.clockwise"
            )
        }
        .disabled(store.messages.isEmpty || controller.isTranslating)

        if !controller.translationsByKey.isEmpty {
            Button {
                controller.clearSessionTranslations()
                controller.setEnabled(false)
            } label: {
                Label(
                    ListTranslationL10n.string("list_translation.menu.clear_memory", localeCode: localeCode),
                    systemImage: "eraser"
                )
            }
        }

        if controller.needsAiConfig {
            Divider()
            Button {
                store.selectedSettingsTab = .ai
                openSettings()
            } label: {
                Label(
                    ListTranslationL10n.string("list_translation.ai_setup.action", localeCode: localeCode),
                    systemImage: "gearshape"
                )
            }
        } else if controller.lastError != nil {
            Divider()
            Button {
                Task {
                    await controller.syncVisibleMessages(store.messages, store: store, forceRefresh: false)
                }
            } label: {
                Label(
                    ListTranslationL10n.string("list_translation.error.retry", localeCode: localeCode),
                    systemImage: "exclamationmark.arrow.circlepath"
                )
            }
        }
    }
}

/// Compact inline status / guidance banner rendered below the list toolbar when
/// list translation is enabled and requires AI configuration or error retry.
package struct ListTranslationStatusBannerView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showLanguageRadarSheet: Bool = false

    package init(store: AppStore) {
        self.store = store
    }

    private var controller: InboxListTranslationController {
        InboxListTranslationController.shared
    }

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    private var languageCensus: InboxLanguageCensus {
        let target = controller.targetLanguage
        let cachedIds = Set(store.messages.compactMap { msg in
            controller.translationsByKey[ListRowTranslation.cacheKey(messageId: msg.id, target: target)] != nil ? msg.id : nil
        })
        return InboxLanguageRadarEngine.buildCensus(
            messages: store.messages, targetLanguage: target,
            cachedMessageIds: cachedIds, senderPreferencesByAddress: store.senderPreferencesByAddress
        )
    }

    package var body: some View {
        if controller.isEnabled {
            let census = languageCensus
            let showStreamingBanner = controller.isTranslating
            let showAiBanner = controller.needsAiConfig
            let errorText = (controller.lastError?.isEmpty == false) ? controller.lastError : nil
            let showRadarStrip = census.distinctLanguageCount >= 2
            if showStreamingBanner || showAiBanner || errorText != nil || showRadarStrip {
                VStack(alignment: .leading, spacing: 6) {
                    if showStreamingBanner {
                        streamingBanner.transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                    } else if showAiBanner {
                        aiConfigBanner.transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                    } else if let error = errorText {
                        errorBanner(error).transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                    }
                    if showRadarStrip {
                        InboxLanguageRadarStripView(census: census, localeCode: localeCode) { showLanguageRadarSheet = true }
                            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                    }
                }
                .sheet(isPresented: $showLanguageRadarSheet) { InboxLanguageRadarStudioSheetView(store: store) }
            }
        }
    }

    private var streamingBanner: some View {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let total = max(controller.pendingCount, controller.translatedCount)
        let progressText = isZh
            ? "正在流式翻译 \(controller.translatedCount)/\(total)…"
            : "Streaming translation \(controller.translatedCount)/\(total)…"
        let stopLabel = isZh ? "停止" : "Stop"
        let stopHelp = isZh ? "停止当前批量列表翻译" : "Stop active batch list translation"

        return HStack(spacing: 8) {
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.72)
                .frame(width: 12, height: 12)

            Text(progressText)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .monospacedDigit()
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Button {
                Task {
                    await controller.cancelActiveBatchTranslation(store: store)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 8.5, weight: .bold))
                    Text(stopLabel)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.accentDanger)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.surfaceCardElevated))
                .overlay(
                    Capsule().strokeBorder(
                        palette.accentDanger.opacity(palette.isDark ? 0.38 : 0.26),
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .help(stopHelp)
            .accessibilityLabel(stopHelp)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5.5)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.accentPrimarySoft)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(
                    palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22),
                    lineWidth: 1
                )
        )
    }

    private var aiConfigBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            VStack(alignment: .leading, spacing: 1) {
                Text(ListTranslationL10n.string("list_translation.ai_setup.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(ListTranslationL10n.string("list_translation.ai_setup.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            Button {
                store.selectedSettingsTab = .ai
                openSettings()
            } label: {
                Text(ListTranslationL10n.string("list_translation.ai_setup.action", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(palette.accentPrimary))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.accentAiSoft)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(
                    palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22),
                    lineWidth: 1
                )
        )
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentDanger)

            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)

            Spacer(minLength: 4)

            Button {
                Task {
                    await controller.syncVisibleMessages(store.messages, store: store)
                }
            } label: {
                Text(ListTranslationL10n.string("list_translation.error.retry", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.surfaceCardElevated))
                    .overlay(
                        Capsule().strokeBorder(
                            palette.accentDanger.opacity(palette.isDark ? 0.38 : 0.26),
                            lineWidth: 1
                        )
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.accentDangerSoft)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(
                    palette.accentDanger.opacity(palette.isDark ? 0.34 : 0.22),
                    lineWidth: 1
                )
        )
    }
}
