import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// 760x560 Atelier studio sheet for Inbox Language Mix & Selective Batch Translation,
/// AI Cross-Language Pulse briefing, and Sender Auto-Translate Policy Radar.
package struct InboxLanguageRadarStudioSheetView: View {
    @Bindable package var store: AppStore
    package let onWillEnableSelectiveSync: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum StudioTab: String, CaseIterable, Identifiable {
        case mix, pulse, senders
        var id: String { rawValue }
    }

    @State private var selectedTab: StudioTab = .mix
    @State private var selectedLanguages: Set<InboxDetectedLanguage> = []
    @State private var didInitializeSelection: Bool = false
    @State private var isSelectiveTranslating: Bool = false
    @State private var selectiveStatusMessage: String? = nil

    @State private var pulseResult: InboxLanguagePulseResult? = nil
    @State private var isGeneratingPulse: Bool = false
    @State private var pulseErrorMessage: String? = nil
    @State private var pulseAiDisabled: Bool = false

    @State private var busySenderAddress: String? = nil
    @State private var selectiveTask: Task<Void, Never>? = nil
    @State private var pulseTask: Task<Void, Never>? = nil

    package init(store: AppStore, onWillEnableSelectiveSync: @escaping () -> Void = {}) {
        self.store = store
        self.onWillEnableSelectiveSync = onWillEnableSelectiveSync
    }

    private var controller: InboxListTranslationController { InboxListTranslationController.shared }
    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }

    private var cachedMessageIds: Set<String> {
        let target = controller.targetLanguage
        return Set(store.messages.compactMap { msg in
            let key = ListRowTranslation.cacheKey(messageId: msg.id, target: target)
            return controller.translationsByKey[key] != nil ? msg.id : nil
        })
    }

    private var census: InboxLanguageCensus {
        InboxLanguageRadarEngine.buildCensus(
            messages: store.messages,
            targetLanguage: controller.targetLanguage,
            cachedMessageIds: cachedMessageIds,
            senderPreferencesByAddress: store.senderPreferencesByAddress
        )
    }

    private func l(_ key: String) -> String { InboxLanguageRadarL10n.string(key, localeCode: localeCode) }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let locale = Locale(identifier: localeCode.lowercased().hasPrefix("zh") ? "zh_Hans" : "en")
        return String(format: l(key), locale: locale, arguments: args)
    }

    package var body: some View {
        let currentCensus = census
        VStack(spacing: 0) {
            headerBar(census: currentCensus)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            tabBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            Group {
                switch selectedTab {
                case .mix: mixTabView(census: currentCensus)
                case .pulse: pulseTabView(census: currentCensus)
                case .senders: sendersTabView(census: currentCensus)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar(census: currentCensus)
        }
        .frame(width: 760, height: 560)
        .background(palette.canvasDetail)
        .onAppear { initializeDefaultLanguageSelection(from: currentCensus) }
        .onChange(of: selectedTab) { _, nextTab in
            if nextTab == .pulse && pulseResult == nil && !isGeneratingPulse && !pulseAiDisabled {
                triggerPulseGeneration(census: currentCensus)
            }
        }
        .onDisappear { selectiveTask?.cancel(); pulseTask?.cancel() }
    }

    // MARK: - Chrome

    private func headerBar(census: InboxLanguageCensus) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                RoundedRectangle(cornerRadius: PlumeMetrics.radiusSm + 2, style: .continuous)
                    .fill(palette.accentPrimarySoft)
                    .frame(width: 34, height: 34)
                Image(systemName: "globe.badge.chevron.backward")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(l("lang_radar.sheet.title"))
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(lf("lang_radar.sheet.subtitle", census.targetLanguage.nativeName, Int64(census.totalCount), Int64(census.foreignCount)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(palette.surfaceSubtle))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(l("lang_radar.sheet.close"))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            tabButton(.mix, icon: "chart.bar.xaxis", title: l("lang_radar.tab.mix"))
            tabButton(.pulse, icon: "sparkles", title: l("lang_radar.tab.pulse"))
            tabButton(.senders, icon: "person.badge.shield.checkmark", title: l("lang_radar.tab.senders"))
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasList)
    }

    private func tabButton(_ tab: StudioTab, icon: String, title: String) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedTab = tab }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 11.5, weight: .semibold))
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
            }
            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentPrimarySoft : Color.clear))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(isSelected ? palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.22) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    private func footerBar(census: InboxLanguageCensus) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            Text(lf("lang_radar.mix.overview_stats", Int64(census.totalCount), Int64(census.foreignCount), Int64(census.totalCachedCount)))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
            Spacer()
            Button(l("lang_radar.sheet.close")) { dismiss() }
                .keyboardShortcut(.cancelAction)
                .buttonStyle(.bordered)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Tab 1: Language Mix & Selective Batch Translation

    private func mixTabView(census: InboxLanguageCensus) -> some View {
        VStack(spacing: 0) {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if census.buckets.isEmpty {
                        emptyCard(icon: "tray", title: l("lang_radar.mix.empty"), subtitle: nil)
                    } else {
                        proportionBarCard(census: census)
                        bucketGridHeader(census: census)
                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: PlumeMetrics.space2),
                                GridItem(.flexible(), spacing: PlumeMetrics.space2),
                            ],
                            spacing: PlumeMetrics.space2
                        ) {
                            ForEach(census.buckets) { bucket in
                                bucketCard(bucket: bucket, nativeLanguage: census.nativeLanguage)
                            }
                        }
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            selectiveActionFooter(census: census)
        }
    }

    private func proportionBarCard(census: InboxLanguageCensus) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack {
                Text(l("lang_radar.mix.overview_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(lf("lang_radar.mix.overview_stats", Int64(census.totalCount), Int64(census.foreignCount), Int64(census.totalCachedCount)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            }
            GeometryReader { geo in
                let spacing: CGFloat = 2
                let usableWidth = max(1, geo.size.width - spacing * CGFloat(max(0, census.buckets.count - 1)))
                HStack(spacing: spacing) {
                    ForEach(census.buckets) { bucket in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(bucket.language.badgeAccentColor(in: palette))
                            .frame(width: max(4, usableWidth * bucket.share), height: 10)
                    }
                }
                .frame(width: geo.size.width, height: 10, alignment: .leading)
                .clipShape(Capsule())
            }
            .frame(height: 10)

            HStack(spacing: PlumeMetrics.space3) {
                ForEach(census.buckets.prefix(6)) { bucket in
                    HStack(spacing: 4) {
                        Circle().fill(bucket.language.badgeAccentColor(in: palette)).frame(width: 6, height: 6)
                        Text("\(bucket.language.badgeCode) \(Int((bucket.share * 100).rounded()))%")
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
                Spacer()
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func bucketGridHeader(census: InboxLanguageCensus) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(l("lang_radar.mix.select_foreign")) {
                selectedLanguages = Set(census.buckets.map(\.language).filter { $0 != census.nativeLanguage })
                selectiveStatusMessage = nil
            }
            .buttonStyle(.borderless)
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.accentPrimary)

            Text("·").foregroundStyle(palette.inkTertiary)

            Button(l("lang_radar.mix.clear_selection")) {
                selectedLanguages.removeAll()
                selectiveStatusMessage = nil
            }
            .buttonStyle(.borderless)
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkSecondary)

            Spacer()
        }
    }

    private func bucketCard(bucket: InboxLanguageBucket, nativeLanguage: InboxDetectedLanguage) -> some View {
        let isSelected = selectedLanguages.contains(bucket.language)
        let isNative = bucket.language == nativeLanguage
        let color = bucket.language.badgeAccentColor(in: palette)
        let pct = Int64((bucket.share * 100).rounded())

        return Button {
            if isSelected { selectedLanguages.remove(bucket.language) } else { selectedLanguages.insert(bucket.language) }
            selectiveStatusMessage = nil
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    pillTag(bucket.language.badgeCode, fg: color, bg: color.opacity(palette.isDark ? 0.22 : 0.13), font: PlumeTypography.keycap)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(bucket.language.nativeName).plumeFont(PlumeTypography.rowSenderUnread).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        Text(bucket.language.localizedName(localeCode: localeCode)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                    }
                    Spacer()
                    pillTag(
                        l(isNative ? "lang_radar.mix.native_badge" : "lang_radar.mix.foreign_badge"),
                        fg: isNative ? palette.inkTertiary : palette.accentPrimary,
                        bg: isNative ? palette.surfaceSubtle : palette.accentPrimarySoft
                    )
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                }

                HStack(spacing: 8) {
                    Text(lf("lang_radar.mix.bucket_count", Int64(bucket.count), pct))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    if bucket.unreadCount > 0 {
                        Text(lf("lang_radar.mix.bucket_unread", Int64(bucket.unreadCount)))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning)
                    }
                    if bucket.vipCount > 0 {
                        Text(lf("lang_radar.mix.bucket_vip", Int64(bucket.vipCount)))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentStar)
                    }
                    Spacer()
                    if !isNative {
                        Text(lf("lang_radar.mix.bucket_cached", Int64(bucket.cachedCount), Int64(bucket.count)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(bucket.cachedCount == bucket.count ? palette.accentSuccess : palette.inkTertiary)
                    }
                }
            }
            .padding(PlumeMetrics.space3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(isSelected ? palette.surfaceSelection : palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    private func selectiveActionFooter(census: InboxLanguageCensus) -> some View {
        let matchedCount = census.buckets.filter { selectedLanguages.contains($0.language) }.reduce(0) { $0 + $1.count }
        return VStack(alignment: .leading, spacing: 6) {
            if controller.isEnabled && controller.needsAiConfig {
                aiDisabledInlineBanner
            } else if controller.isEnabled, let err = controller.lastError, !err.isEmpty {
                Text(err).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger)
            } else if let status = selectiveStatusMessage {
                Text(status).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
            }

            HStack(spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 2) {
                    if selectedLanguages.isEmpty {
                        Text(l("lang_radar.mix.none_selected")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    } else {
                        Text(lf("lang_radar.mix.selected_summary", Int64(selectedLanguages.count), Int64(matchedCount)))
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    }
                    if isSelectiveTranslating || controller.isTranslating {
                        Text(lf("lang_radar.mix.translating_progress", Int64(controller.translatedCount), Int64(max(controller.pendingCount, controller.translatedCount))))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary)
                    }
                }
                Spacer()
                Button { runSelectiveBatchTranslation(census: census) } label: {
                    HStack(spacing: 6) {
                        if isSelectiveTranslating || controller.isTranslating {
                            ProgressView().controlSize(.small).scaleEffect(0.75)
                        } else {
                            Image(systemName: "translate").font(.system(size: 12, weight: .semibold))
                        }
                        Text(l("lang_radar.mix.translate_button")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(selectedLanguages.isEmpty ? palette.inkTertiary.opacity(0.4) : palette.accentPrimary))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(selectedLanguages.isEmpty || isSelectiveTranslating || controller.isTranslating)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Tab 2: AI Cross-Language Pulse

    private func pulseTabView(census: InboxLanguageCensus) -> some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                pulseHeaderControls(census: census)
                if pulseAiDisabled && !isDemoActive { aiDisabledInlineBanner }
                if let pulseErrorMessage { errorBannerCard(message: pulseErrorMessage) }

                if isGeneratingPulse {
                    loadingCard(title: l("lang_radar.pulse.generating"))
                } else if let result = pulseResult {
                    pulseResultContent(result: result)
                } else if census.foreignCount == 0 {
                    emptyCard(icon: "checkmark.seal", title: l("lang_radar.pulse.empty_title"), subtitle: lf("lang_radar.pulse.no_foreign", census.targetLanguage.nativeName))
                } else {
                    emptyCard(icon: "sparkles", title: l("lang_radar.pulse.empty_title"), subtitle: l("lang_radar.pulse.empty_subtitle"))
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func pulseHeaderControls(census: InboxLanguageCensus) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button { triggerPulseGeneration(census: census) } label: {
                HStack(spacing: 6) {
                    Image(systemName: pulseResult == nil ? "sparkles" : "arrow.clockwise").font(.system(size: 11.5, weight: .semibold))
                    Text(l(pulseResult == nil ? "lang_radar.pulse.generate" : "lang_radar.pulse.regenerate"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(isGeneratingPulse)

            if let result = pulseResult {
                pillTag(l(result.usedDemoFallback ? "lang_radar.pulse.demo_badge" : "lang_radar.pulse.live_badge"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
            Spacer()
        }
    }

    private func pulseResultContent(result: InboxLanguagePulseResult) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 6) {
                Text(result.executiveHeadline).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(result.executiveSummary).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PlumeMetrics.space3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentAiSoft))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1))

            if !result.highlights.isEmpty {
                Text(l("lang_radar.pulse.highlights_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                ForEach(result.highlights) { item in pulseHighlightCard(item) }
            }

            if !result.senderPolicyTips.isEmpty {
                Text(l("lang_radar.pulse.tips_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                ForEach(result.senderPolicyTips) { tip in
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(tip.senderAddress).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        pillTag(
                            l(tip.recommendedAutoTranslate ? "lang_radar.pulse.tip_always" : "lang_radar.pulse.tip_never"),
                            fg: tip.recommendedAutoTranslate ? palette.accentPrimary : palette.accentWarning,
                            bg: tip.recommendedAutoTranslate ? palette.accentPrimarySoft : palette.accentWarningSoft
                        )
                        Text(tip.rationale).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(2)
                        Spacer(minLength: 4)
                    }
                    .padding(PlumeMetrics.space2)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
    }

    private func pulseHighlightCard(_ item: InboxLanguagePulseHighlight) -> some View {
        let urgencyColor: Color = switch item.urgency {
        case .urgent: palette.accentDanger
        case .actionNeeded: palette.accentWarning
        case .fyi: palette.inkSecondary
        }
        let urgencyBg: Color = switch item.urgency {
        case .urgent: palette.accentDangerSoft
        case .actionNeeded: palette.accentWarningSoft
        case .fyi: palette.surfaceSubtle
        }
        let detected = InboxDetectedLanguage.from(code: item.languageCode)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                pillTag(item.urgency.localizedTitle(localeCode: localeCode), fg: urgencyColor, bg: urgencyBg)
                pillTag(detected.badgeCode, fg: detected.badgeAccentColor(in: palette), bg: palette.surfaceSubtle, font: PlumeTypography.keycap)
                Text(item.senderLabel).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
                Spacer()
                Button {
                    store.selectSingleMessage(item.messageId)
                    Task { await store.loadMessageDetail(id: item.messageId, allowRemote: false) }
                    dismiss()
                } label: {
                    HStack(spacing: 4) {
                        Text(l("lang_radar.pulse.open_message"))
                        Image(systemName: "arrow.up.right").font(.system(size: 9.5, weight: .semibold))
                    }
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
            Text(item.titleBilingual).plumeFont(PlumeTypography.rowSenderUnread).foregroundStyle(palette.inkPrimary)
            Text(item.summaryBilingual).plumeFont(PlumeTypography.rowSnippet).foregroundStyle(palette.inkSecondary)
            if !item.recommendedAction.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.turn.down.right").font(.system(size: 10, weight: .medium))
                    Text(item.recommendedAction).plumeFont(PlumeTypography.timestamp)
                }
                .foregroundStyle(palette.accentPrimary)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 3: Sender Auto-Translate Radar

    private func sendersTabView(census: InboxLanguageCensus) -> some View {
        let tipsByAddress = Dictionary((pulseResult?.senderPolicyTips ?? []).map { ($0.senderAddress, $0) }, uniquingKeysWith: { _, latest in latest })
        return ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("lang_radar.senders.header")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(l("lang_radar.senders.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                if census.foreignSenders.isEmpty {
                    emptyCard(icon: "person.2.slash", title: l("lang_radar.senders.empty"), subtitle: nil)
                } else {
                    ForEach(census.foreignSenders) { sender in
                        senderRowCard(sender: sender, aiTip: tipsByAddress[sender.senderAddress])
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func senderRowCard(sender: InboxForeignSenderCandidate, aiTip: InboxLanguageSenderPolicyTip?) -> some View {
        let liveAutoTranslate = store.senderPreference(for: sender.senderAddress)?.autoTranslate ?? sender.currentAutoTranslate
        let isBusy = busySenderAddress == sender.senderAddress
        let langColor = sender.primaryLanguage.badgeAccentColor(in: palette)
        let statusText = switch liveAutoTranslate {
        case true: l("lang_radar.senders.status_always")
        case false: l("lang_radar.senders.status_never")
        default: l("lang_radar.senders.status_default")
        }
        let statusColor: Color = switch liveAutoTranslate {
        case true: palette.accentSuccess
        case false: palette.accentWarning
        default: palette.inkTertiary
        }

        return HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    pillTag(sender.primaryLanguage.badgeCode, fg: langColor, bg: langColor.opacity(palette.isDark ? 0.22 : 0.12), font: PlumeTypography.keycap)
                    Text(sender.senderName).plumeFont(PlumeTypography.rowSenderUnread).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    Text("<\(sender.senderAddress)>").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                }
                HStack(spacing: 8) {
                    Text(lf("lang_radar.senders.stats", Int64(sender.messageCount), Int64(sender.unreadCount)))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    pillTag(statusText, fg: statusColor, bg: palette.surfaceSubtle)
                    if let aiTip {
                        pillTag(l(aiTip.recommendedAutoTranslate ? "lang_radar.senders.ai_rec_always" : "lang_radar.senders.ai_rec_never"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                }
                if !sender.sampleSubject.isEmpty {
                    Text(sender.sampleSubject).plumeFont(PlumeTypography.rowSnippet).foregroundStyle(palette.inkSecondary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                senderPolicyButton(title: l("lang_radar.senders.btn_always"), isActive: liveAutoTranslate == true, activeColor: palette.accentPrimary, isDisabled: isBusy) {
                    updateSenderPolicy(address: sender.senderAddress, autoTranslate: true)
                }
                senderPolicyButton(title: l("lang_radar.senders.btn_never"), isActive: liveAutoTranslate == false, activeColor: palette.accentWarning, isDisabled: isBusy) {
                    updateSenderPolicy(address: sender.senderAddress, autoTranslate: false)
                }
                if liveAutoTranslate != nil {
                    Button(l("lang_radar.senders.btn_reset")) { resetSenderPolicy(address: sender.senderAddress) }
                        .buttonStyle(.borderless).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).disabled(isBusy)
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func senderPolicyButton(title: String, isActive: Bool, activeColor: Color, isDisabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(isActive ? .semibold : .medium)
                .foregroundStyle(isActive ? palette.inkOnAccent : palette.inkPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isActive ? activeColor : palette.surfaceSubtle))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(isDisabled)
    }

    // MARK: - Shared Components

    private func pillTag(_ text: String, fg: Color, bg: Color, font: PlumeTextStyle = PlumeTypography.timestamp) -> some View {
        Text(text)
            .plumeFont(font)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
    }

    private var aiDisabledInlineBanner: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "sparkles").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi)
            VStack(alignment: .leading, spacing: 2) {
                Text(l("lang_radar.pulse.ai_disabled_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(l("lang_radar.pulse.ai_disabled_subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            }
            Spacer()
            Button(l("lang_radar.pulse.open_settings")) { store.selectedSettingsTab = .ai; dismiss(); openSettings() }
                .buttonStyle(.borderedProminent).controlSize(.small)
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentAiSoft))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1))
    }

    private func errorBannerCard(message: String) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
            Spacer()
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentDangerSoft))
    }

    private func loadingCard(title: String) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            ProgressView().controlSize(.small)
            Text(title).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(PlumeMetrics.space4)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func emptyCard(icon: String, title: String, subtitle: String?) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon).font(.system(size: 22, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            if let subtitle {
                Text(subtitle).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(PlumeMetrics.space6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Actions

    private func initializeDefaultLanguageSelection(from census: InboxLanguageCensus) {
        guard !didInitializeSelection else { return }
        didInitializeSelection = true
        selectedLanguages = Set(census.buckets.map(\.language).filter { $0 != census.nativeLanguage })
    }

    private func runSelectiveBatchTranslation(census: InboxLanguageCensus) {
        let langs = selectedLanguages
        guard !langs.isEmpty else { return }
        let target = controller.targetLanguage
        let filtered = store.messages.filter { msg in
            guard let detected = census.detectedLanguagesByMessageId[msg.id], langs.contains(detected) else { return false }
            return ListTranslationEngine.needsTranslation(message: msg, target: target)
        }
        selectiveTask?.cancel()
        if filtered.isEmpty {
            if !controller.isEnabled { onWillEnableSelectiveSync(); controller.setEnabled(true) }
            selectiveStatusMessage = l("lang_radar.mix.no_pending_in_selection")
            return
        }
        isSelectiveTranslating = true
        selectiveStatusMessage = nil
        if !controller.isEnabled { onWillEnableSelectiveSync(); controller.setEnabled(true) }

        selectiveTask = Task { @MainActor in
            await controller.syncVisibleMessages(filtered, store: store, forceRefresh: false)
            guard !Task.isCancelled else { return }
            isSelectiveTranslating = false
            if !controller.needsAiConfig && controller.lastError == nil {
                selectiveStatusMessage = lf("lang_radar.mix.translate_done", Int64(filtered.count))
            }
        }
    }

    private func triggerPulseGeneration(census: InboxLanguageCensus) {
        pulseTask?.cancel()
        pulseErrorMessage = nil
        pulseAiDisabled = false

        if census.foreignCount == 0 || (isDemoActive && !isAiEnabled) {
            pulseResult = InboxLanguageRadarEngine.buildDemoPulse(census: census, messages: store.messages, localeCode: localeCode)
            return
        }
        guard isAiEnabled else { pulseAiDisabled = true; return }

        isGeneratingPulse = true
        let snapshotMessages = store.messages
        let target = controller.targetLanguage
        let currentLocale = localeCode
        let validIds = Set(snapshotMessages.map(\.id))
        let prompts = InboxLanguageRadarEngine.buildPulsePrompt(census: census, messages: snapshotMessages, targetLanguage: target, localeCode: currentLocale)
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        pulseTask = Task { @MainActor in
            do {
                let res = try await store.client.aiCompleteText(
                    system: prompts.system, prompt: prompts.prompt, scenario: "analysis",
                    outputLanguage: target.aiLanguageCode, responseFormat: "json",
                    glossary: glossaryParams.isEmpty ? nil : glossaryParams
                )
                guard !Task.isCancelled else { return }
                if let parsed = InboxLanguageRadarEngine.parsePulseResponse(res.text, validMessageIds: validIds) {
                    pulseResult = parsed
                } else {
                    pulseErrorMessage = l("lang_radar.pulse.parse_error")
                }
            } catch {
                guard !Task.isCancelled else { return }
                if AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                    if isDemoActive {
                        pulseResult = InboxLanguageRadarEngine.buildDemoPulse(census: census, messages: snapshotMessages, localeCode: currentLocale)
                    } else {
                        pulseAiDisabled = true
                    }
                } else {
                    pulseErrorMessage = error.localizedDescription
                }
            }
            isGeneratingPulse = false
        }
    }

    private func updateSenderPolicy(address: String, autoTranslate: Bool) {
        busySenderAddress = address
        Task { @MainActor in
            await store.rememberSenderTranslationPreference(
                for: address, autoTranslate: autoTranslate, displayMode: autoTranslate ? .bilingual : nil, engine: nil
            )
            if busySenderAddress == address { busySenderAddress = nil }
        }
    }

    private func resetSenderPolicy(address: String) {
        busySenderAddress = address
        Task { @MainActor in
            await store.resetSenderPreference(for: address)
            if busySenderAddress == address { busySenderAddress = nil }
        }
    }
}
