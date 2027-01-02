import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// 720x600 Atelier Studio sheet for Starred Pinboard AI Bilingual Action Review & Resolution:
/// target language selector, focus lens switcher, live `ai.complete_text` + `--demo` fallback,
/// bucket cards, batch unstar resolved items, jump-to-message, cross-language follow-up handoff,
/// and Markdown digest export.
package struct StarredPinboardAiStudioSheetView: View {
    @Bindable package var store: AppStore
    package let onBatchUnstar: (Set<String>) async -> Set<String>
    package let onJumpToMessage: (String) -> Void
    package let onDraftFollowUp: (StarredPinboardItemReview) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var targetLanguage: TranslationTargetLanguage
    @State private var focus: StarredPinboardFocus = .actionTriage
    @State private var selectedBucket: StarredPinboardBucket? = nil
    @State private var selectedUnstarIds: Set<String> = []
    @State private var aiState: StarredPinboardAiState = .idle
    @State private var isBatchUnstarring: Bool = false
    @State private var transientToast: String? = nil
    @State private var analysisTask: Task<Void, Never>? = nil
    @State private var toastTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        onBatchUnstar: @escaping (Set<String>) async -> Set<String>,
        onJumpToMessage: @escaping (String) -> Void,
        onDraftFollowUp: @escaping (StarredPinboardItemReview) -> Void
    ) {
        self.store = store
        self.onBatchUnstar = onBatchUnstar
        self.onJumpToMessage = onJumpToMessage
        self.onDraftFollowUp = onDraftFollowUp
        let initialTarget: TranslationTargetLanguage = store.effectiveLocaleCode
            .lowercased().hasPrefix("zh") ? .zhHans : .en
        self._targetLanguage = State(initialValue: initialTarget)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }

    private var quickMetrics: StarredPinboardQuickMetrics {
        StarredPinboardAiEngine.computeMetrics(messages: store.messages, uiLocale: localeCode)
    }

    private func l(_ key: String) -> String { StarredPinboardAiL10n.string(key, localeCode: localeCode) }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = StarredPinboardAiL10n.resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en_US")
        return String(format: l(key), locale: locale, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            focusSelectorBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            studioContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvasDetail)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 720, height: 600)
        .background(palette.canvasDetail)
        .task { triggerAnalysis(forceRefresh: false) }
        .onDisappear {
            analysisTask?.cancel()
            toastTask?.cancel()
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        let metrics = quickMetrics
        return HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                            .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                    )
                Image(systemName: "sparkles").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("starred.ai.studio.title")).plumeFont(PlumeTypography.windowTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(lf("starred.ai.studio.subtitle", Int64(metrics.totalStarred), Int64(metrics.foreignCount), Int64(metrics.staleOver14dCount)))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)
            targetLanguageMenu

            PlumeIconButton(
                systemImage: "arrow.clockwise", isDisabled: aiState == .loading,
                size: 26, iconSize: 11.5, helpText: l("starred.ai.studio.refresh_help"),
                accessibilityLabelText: l("starred.ai.studio.refresh")
            ) { triggerAnalysis(forceRefresh: true) }

            PlumeIconButton(
                systemImage: "xmark", size: 26, iconSize: 11,
                helpText: l("starred.ai.studio.close"), accessibilityLabelText: l("starred.ai.studio.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var targetLanguageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    guard targetLanguage != lang else { return }
                    targetLanguage = lang
                    triggerAnalysis(forceRefresh: false)
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if targetLanguage == lang { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                Text(targetLanguage.nativeName).font(.system(size: 11.5, weight: .medium)).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: true, vertical: false)
        .help(l("starred.ai.studio.target_language"))
    }

    private var focusSelectorBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(StarredPinboardFocus.allCases) { item in
                let isSelected = focus == item
                Button {
                    guard focus != item else { return }
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { focus = item }
                    triggerAnalysis(forceRefresh: false)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: item.systemImage).font(.system(size: 11, weight: .semibold))
                        Text(item.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                    }
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentAiSoft : Color.clear))
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(isSelected ? palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24) : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }

            Spacer()

            if store.messages.count > StarredPinboardAiEngine.maxItemsPerReview {
                Text(lf("starred.ai.badge.capped_note", Int64(StarredPinboardAiEngine.maxItemsPerReview)))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasList)
    }

    // MARK: - Studio Body

    @ViewBuilder
    private var studioContent: some View {
        switch aiState {
        case .idle, .loading:
            loadingStateView
        case .aiDisabled:
            aiDisabledView
        case .failed(let message):
            errorStateView(message: message)
        case .ready(let report):
            readyStateView(report: report)
        }
    }

    private var loadingStateView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ProgressView().controlSize(.regular)
            Text(l("starred.ai.loading.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(l("starred.ai.loading.subtitle"))
                .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    private var aiDisabledView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "sparkles").font(.system(size: 26, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text(l("starred.ai.disabled.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(l("starred.ai.disabled.subtitle"))
                .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: 430)
            PlumeSubtlePillButton(
                title: l("starred.ai.action.open_settings"), systemImage: "gearshape.fill", prominentTint: palette.accentPrimary
            ) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    private func errorStateView(message: String) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 24, weight: .semibold)).foregroundStyle(palette.accentDanger)
            Text(lf("starred.ai.error.generic", message))
                .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                .multilineTextAlignment(.center).frame(maxWidth: 440)
            PlumeSubtlePillButton(
                title: l("starred.ai.action.retry"), systemImage: "arrow.clockwise", prominentTint: palette.accentPrimary
            ) { triggerAnalysis(forceRefresh: true) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    private func readyStateView(report: StarredPinboardReviewReport) -> some View {
        let filteredItems = report.items(in: selectedBucket)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            StarredPinboardExecutiveCardView(report: report, localeCode: localeCode)

            StarredPinboardBucketFilterBar(
                report: report, selectedBucket: $selectedBucket,
                selectedUnstarIds: $selectedUnstarIds, localeCode: localeCode
            )

            if filteredItems.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "tray").font(.system(size: 22, weight: .medium)).foregroundStyle(palette.inkTertiary)
                    Text(l("starred.ai.empty_bucket.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(l("starred.ai.empty_bucket.subtitle")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                    if selectedBucket != nil {
                        PlumeSubtlePillButton(title: l("starred.ai.action.show_all")) { selectedBucket = nil }
                            .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: PlumeMetrics.space2) {
                        ForEach(filteredItems) { item in
                            StarredPinboardItemCardView(
                                item: item,
                                isSelectedForUnstar: selectedUnstarIds.contains(item.messageId),
                                localeCode: localeCode,
                                onToggleUnstar: { toggleUnstarSelection(item.messageId) },
                                onJumpToMessage: { onJumpToMessage(item.messageId); dismiss() },
                                onDraftFollowUp: { onDraftFollowUp(item); dismiss() }
                            )
                        }
                    }
                    .padding(.bottom, PlumeMetrics.space2)
                }
            }
        }
        .padding(PlumeMetrics.space4)
    }

    // MARK: - Footer

    private var footerBar: some View {
        let activeReport: StarredPinboardReviewReport? = {
            if case .ready(let report) = aiState { return report }
            return nil
        }()
        let unstarCount = selectedUnstarIds.count

        return HStack(spacing: PlumeMetrics.space2) {
            PlumeSubtlePillButton(
                title: l("starred.ai.action.copy_digest"), systemImage: "doc.on.doc", isDisabled: activeReport == nil
            ) {
                guard let activeReport else { return }
                let markdown = StarredPinboardAiEngine.renderMarkdownDigest(activeReport, localeCode: localeCode)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(markdown, forType: .string)
                showToast(l("starred.ai.toast.copied"))
            }

            if let transientToast {
                Text(transientToast)
                    .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentSuccess)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(palette.accentSuccessSoft)).transition(.opacity)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(
                title: lf("starred.ai.action.batch_unstar", Int64(unstarCount)),
                systemImage: "star.slash.fill",
                prominentTint: unstarCount > 0 ? palette.accentWarning : nil,
                isLoading: isBatchUnstarring,
                isDisabled: unstarCount == 0
            ) { performBatchUnstar() }

            Button(l("starred.ai.studio.close")) { dismiss() }
                .keyboardShortcut(.cancelAction)
                .buttonStyle(.bordered)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Async Pipeline & Actions

    private func triggerAnalysis(forceRefresh: Bool) {
        analysisTask?.cancel()
        analysisTask = Task { await runAnalysis(forceRefresh: forceRefresh) }
    }

    private func runAnalysis(forceRefresh: Bool) async {
        let snapshotMessages = Array(store.messages.prefix(StarredPinboardAiEngine.maxItemsPerReview))
        guard !snapshotMessages.isEmpty else {
            aiState = .ready(StarredPinboardAiEngine.buildDemoReport(
                messages: [], detailsById: [:], targetLanguage: targetLanguage, focus: focus, uiLocaleCode: localeCode
            ))
            selectedUnstarIds = []
            return
        }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint

        let cacheKey = StarredPinboardAiEngine.cacheKey(
            messageIds: snapshotMessages.map(\.id), targetLanguage: targetLanguage,
            focus: focus, uiLocale: localeCode, glossaryFingerprint: glossaryFp
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = StarredPinboardAiEngine.decodeCache(cachedJson) {
            applyReport(cached)
            return
        }

        aiState = .loading
        var detailsById: [String: MessageDetail] = [:]
        if let selected = store.selectedDetail { detailsById[selected.summary.id] = selected }
        for msg in snapshotMessages where detailsById[msg.id] == nil {
            if Task.isCancelled { return }
            if let detail = try? await store.client.readMessage(id: msg.id, allowRemote: false) {
                detailsById[msg.id] = detail
            }
        }

        if isAiLive {
            let startedAt = Date()
            let prompts = StarredPinboardAiEngine.buildPrompt(
                messages: snapshotMessages, detailsById: detailsById, targetLanguage: targetLanguage,
                focus: focus, uiLocaleCode: localeCode, glossaryEntries: glossaryEntries
            )
            do {
                let result = try await store.client.aiCompleteText(
                    system: prompts.system, prompt: prompts.prompt, scenario: "analysis",
                    outputLanguage: targetLanguage.aiLanguageCode, responseFormat: "json",
                    glossary: glossaryParams.isEmpty ? nil : glossaryParams
                )
                guard !Task.isCancelled else { return }
                let elapsedMs = max(1, Int(Date().timeIntervalSince(startedAt) * 1000.0))
                if let parsed = StarredPinboardAiEngine.parseResponse(
                    rawText: result.text, messages: snapshotMessages, targetLanguage: targetLanguage,
                    focus: focus, uiLocaleCode: localeCode, latencyMs: elapsedMs
                ) {
                    applyReport(parsed)
                    if let encoded = StarredPinboardAiEngine.encodeCache(parsed) {
                        try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                    }
                } else {
                    aiState = .failed(l("starred.ai.error.parse"))
                }
            } catch {
                guard !Task.isCancelled else { return }
                if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                    applyReport(StarredPinboardAiEngine.buildDemoReport(
                        messages: snapshotMessages, detailsById: detailsById,
                        targetLanguage: targetLanguage, focus: focus, uiLocaleCode: localeCode
                    ))
                } else {
                    aiState = .failed(error.localizedDescription)
                }
            }
        } else if isDemoActive {
            let demo = StarredPinboardAiEngine.buildDemoReport(
                messages: snapshotMessages, detailsById: detailsById,
                targetLanguage: targetLanguage, focus: focus, uiLocaleCode: localeCode
            )
            guard !Task.isCancelled else { return }
            applyReport(demo)
            if let encoded = StarredPinboardAiEngine.encodeCache(demo) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } else {
            aiState = .aiDisabled
        }
    }

    private func applyReport(_ report: StarredPinboardReviewReport) {
        aiState = .ready(report)
        selectedUnstarIds = Set(report.resolvedUnstarIds)
    }

    private func toggleUnstarSelection(_ messageId: String) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if selectedUnstarIds.contains(messageId) { selectedUnstarIds.remove(messageId) }
            else { selectedUnstarIds.insert(messageId) }
        }
    }

    private func performBatchUnstar() {
        let targets = selectedUnstarIds
        guard !targets.isEmpty, !isBatchUnstarring else { return }
        isBatchUnstarring = true
        Task { @MainActor in
            let unstarredIds = await onBatchUnstar(targets)
            isBatchUnstarring = false
            guard !unstarredIds.isEmpty else { return }
            selectedUnstarIds.subtract(unstarredIds)
            if case .ready(var report) = aiState {
                report.items.removeAll { unstarredIds.contains($0.messageId) }
                aiState = .ready(report)
            }
            showToast(
                unstarredIds.count == targets.count
                    ? l("starred.ai.toast.all_cleared")
                    : lf("starred.ai.toast.unstarred", Int64(unstarredIds.count))
            )
        }
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { transientToast = text }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { transientToast = nil }
        }
    }
}
