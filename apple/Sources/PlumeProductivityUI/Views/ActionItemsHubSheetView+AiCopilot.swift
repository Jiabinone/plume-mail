import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

extension ActionItemsHubSheetView {
    // MARK: - AI Copilot Slot

    @ViewBuilder
    var aiCopilotDrawerSlot: some View {
        if showAiDrawer {
            ActionItemsAiCopilotDrawerView(
                plan: aiPlan,
                entries: allEntries,
                isLoading: isGeneratingAiPlan,
                isStale: isAiPlanStale,
                errorMessage: aiPlanError,
                isAiEnabled: isAiLive,
                isDemoActive: isDemoActive,
                localeCode: localeCode,
                targetLanguage: $aiTargetLanguage,
                onChangeLanguage: { _ in
                    Task { await runAiExecutionPlan(forceRefresh: false) }
                },
                onRefresh: {
                    Task { await runAiExecutionPlan(forceRefresh: true) }
                },
                onCopyPlan: { copyAiExecutionPlan() },
                onFocusEntry: { entryId in focusEntryFromAiPlan(entryId) },
                onDraftFollowUp: { entry, intent in
                    openFollowUpStudio(for: entry, intent: intent)
                },
                onOpenSettings: { openAiSettings() },
                onCollapse: {
                    PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                        showAiDrawer = false
                    }
                }
            )
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.top, PlumeMetrics.space3)
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    // MARK: - AI Lifecycle & Actions

    func initializeAiCopilotIfNeeded() {
        if !hasInitializedAiLanguage {
            hasInitializedAiLanguage = true
            aiTargetLanguage = TranslationTargetLanguage.from(code: localeCode)
        }
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        Task { await hydrateCachedAiPlan() }
    }

    func toggleAiDrawer() {
        let opening = !showAiDrawer
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiDrawer = opening
        }
        if opening && (aiPlan == nil || aiPlan?.targetLanguage != aiTargetLanguage) {
            Task { await runAiExecutionPlan(forceRefresh: false) }
        }
    }

    func hydrateCachedAiPlan() async {
        let openEntries = ActionItemsAiCopilotEngine.cappedOpenEntries(from: allEntries)
        guard !openEntries.isEmpty else {
            aiPlan = nil
            isAiPlanStale = false
            return
        }
        let cacheKey = ActionItemsAiCopilotEngine.cacheKey(
            entries: openEntries,
            targetLanguage: aiTargetLanguage,
            glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint
        )
        if let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = ActionItemsAiCopilotEngine.decodePlanCache(cachedJson) {
            cached.fromCache = true
            aiPlan = cached
            isAiPlanStale = false
        }
    }

    func runAiExecutionPlan(forceRefresh: Bool) async {
        aiPlanError = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let openEntries = ActionItemsAiCopilotEngine.cappedOpenEntries(from: allEntries)
        guard !openEntries.isEmpty else {
            aiPlan = nil
            isAiPlanStale = false
            return
        }

        let cacheKey = ActionItemsAiCopilotEngine.cacheKey(
            entries: openEntries,
            targetLanguage: aiTargetLanguage,
            glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = ActionItemsAiCopilotEngine.decodePlanCache(cachedJson) {
            cached.fromCache = true
            aiPlan = cached
            isAiPlanStale = false
            return
        }

        if isAiLive {
            let anchorId = resolveAnchorMessageId(for: openEntries)
            if let anchorId {
                isGeneratingAiPlan = true
                defer { isGeneratingAiPlan = false }
                do {
                    let prompt = ActionItemsAiCopilotEngine.buildExecutionPlanPrompt(
                        entries: openEntries,
                        targetLanguage: aiTargetLanguage,
                        glossaryEntries: TranslationGlossaryStore.shared.enabledEntries
                    )
                    let reply = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: aiTargetLanguage.aiLanguageCode
                    )
                    let parsed = ActionItemsAiCopilotEngine.parseExecutionPlanResponse(
                        reply.body,
                        entries: openEntries,
                        targetLanguage: aiTargetLanguage,
                        localeCode: localeCode
                    )
                    aiPlan = parsed
                    isAiPlanStale = false
                    if let encoded = ActionItemsAiCopilotEngine.encodePlanCache(parsed) {
                        try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                    }
                    return
                } catch {
                    if !isDemoActive {
                        aiPlanError = ActionItemsAiCopilotL10n.format(
                            "action_ai.drawer.error_prefix",
                            localeCode: localeCode,
                            error.localizedDescription
                        )
                        aiPlan = ActionItemsAiCopilotEngine.heuristicPlan(
                            entries: openEntries,
                            targetLanguage: aiTargetLanguage,
                            localeCode: localeCode
                        )
                        isAiPlanStale = false
                        return
                    }
                }
            }
        }

        if isDemoActive {
            let demo = ActionItemsAiCopilotEngine.demoPlan(
                entries: openEntries,
                targetLanguage: aiTargetLanguage,
                localeCode: localeCode
            )
            aiPlan = demo
            isAiPlanStale = false
            if let encoded = ActionItemsAiCopilotEngine.encodePlanCache(demo) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } else {
            aiPlan = ActionItemsAiCopilotEngine.heuristicPlan(
                entries: openEntries,
                targetLanguage: aiTargetLanguage,
                localeCode: localeCode
            )
            isAiPlanStale = false
        }
    }

    func markAiPlanStaleIfNeeded() {
        guard aiPlan != nil else { return }
        isAiPlanStale = true
        if showAiDrawer && !isGeneratingAiPlan {
            aiPlanError = nil
        }
    }

    func followUpCacheKey(entryId: String, intent: ActionAiFollowUpIntent) -> String {
        "\(entryId)::\(intent.rawValue)"
    }

    func cachedDraftsByIntent(for entryId: String) -> [ActionAiFollowUpIntent: ActionAiFollowUpDraft] {
        var result: [ActionAiFollowUpIntent: ActionAiFollowUpDraft] = [:]
        for intent in ActionAiFollowUpIntent.allCases {
            if let cached = cachedFollowUpDrafts[followUpCacheKey(entryId: entryId, intent: intent)] {
                result[intent] = cached
            }
        }
        return result
    }

    func focusEntryFromAiPlan(_ entryId: String) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if !displayedEntries.contains(where: { $0.id == entryId }) {
                searchQuery = ""
                activeFilter = .open
            }
            highlightedEntryId = entryId
            scrollToEntryId = entryId
        }
    }

    func copyAiExecutionPlan() {
        guard let aiPlan else { return }
        let markdown = ActionItemsAiCopilotEngine.exportPlanMarkdown(
            plan: aiPlan,
            entries: allEntries,
            localeCode: localeCode
        )
        store.copyWithToast(
            value: markdown,
            label: ActionItemsAiCopilotL10n.string("action_ai.drawer.toast_copied", localeCode: localeCode)
        )
    }

    func openFollowUpStudio(for entry: ActionHubEntry, intent: ActionAiFollowUpIntent? = nil) {
        let resolvedIntent = intent ?? aiPlan?.insightsByEntryId[entry.id]?.recommendedIntent ?? .statusUpdate
        activeFollowUpIntent = resolvedIntent
        activeAiFollowUpEntry = entry
    }

    func openAiSettings() {
        store.selectedSettingsTab = .ai
        dismiss()
        openSettings()
    }

    func openFollowUpInCompose(draft: ActionAiFollowUpDraft, entry: ActionHubEntry) {
        store.prepareNewCompose()
        if let accountId = entry.accountId, !accountId.isEmpty, accountId != "demo" {
            store.composeState.accountId = accountId
        }
        let recipient = draft.recipientHint.trimmingCharacters(in: .whitespacesAndNewlines)
        if !recipient.isEmpty {
            store.composeState.to = recipient
        }
        store.composeState.subject = draft.subject
        store.composeState.body = draft.body + (store.composeState.body.isEmpty ? "" : "\n\n" + store.composeState.body)
        store.composeState.suggestedTranslateLanguage = draft.targetLanguage
        activeAiFollowUpEntry = nil
        dismiss()
        openWindow(id: "compose")
    }

    private func resolveAnchorMessageId(for openEntries: [ActionHubEntry]) -> String? {
        for entry in openEntries where store.messages.contains(where: { $0.id == entry.messageId }) {
            return entry.messageId
        }
        return store.selectedMessageId ?? store.messages.first?.id
    }

    // MARK: - Styling Helpers

    func aiPriorityTint(for level: ActionAiPriorityLevel) -> Color {
        switch level {
        case .critical: palette.accentDanger
        case .high: palette.accentWarning
        case .normal: palette.accentPrimary
        }
    }

    func aiPrioritySoftTint(for level: ActionAiPriorityLevel) -> Color {
        switch level {
        case .critical: palette.accentDangerSoft
        case .high: palette.accentWarningSoft
        case .normal: palette.accentPrimarySoft
        }
    }

    func bucketTint(for bucket: ActionItemBucket) -> Color {
        switch bucket {
        case .overdue: palette.accentDanger
        case .dueToday: palette.accentWarning
        case .dueThisWeek: palette.accentPrimary
        case .noDueDate: palette.inkSecondary
        case .completed: palette.accentSuccess
        }
    }

    func bucketSoftTint(for bucket: ActionItemBucket) -> Color {
        switch bucket {
        case .overdue: palette.accentDangerSoft
        case .dueToday: palette.accentWarningSoft
        case .dueThisWeek: palette.accentPrimarySoft
        case .noDueDate: palette.surfaceSubtle
        case .completed: palette.accentSuccessSoft
        }
    }

    func feedbackDisplay(for result: RemindersExportResult) -> (icon: String, message: String, tint: Color, softTint: Color, showFallbackCopy: Bool) {
        switch result {
        case .exported(let count):
            if count == 0 {
                return ("checkmark.circle.fill", ActionItemsHubL10n.string("hub.reminders.none_pending", localeCode: localeCode), palette.accentPrimary, palette.accentPrimarySoft, false)
            }
            return ("checkmark.circle.fill", ActionItemsHubL10n.format("hub.reminders.exported", localeCode: localeCode, Int64(count)), palette.accentSuccess, palette.accentSuccessSoft, false)
        case .demoSimulated(let count):
            return ("sparkles", ActionItemsHubL10n.format("hub.reminders.demo_simulated", localeCode: localeCode, Int64(count)), palette.accentPrimary, palette.accentPrimarySoft, false)
        case .permissionDenied:
            return ("exclamationmark.triangle.fill", ActionItemsHubL10n.string("hub.reminders.permission_denied", localeCode: localeCode), palette.accentWarning, palette.accentWarningSoft, true)
        case .unavailable:
            return ("info.circle.fill", ActionItemsHubL10n.string("hub.reminders.unavailable", localeCode: localeCode), palette.accentWarning, palette.accentWarningSoft, true)
        }
    }

    // MARK: - Footer, Feedback & Reminders Export

    var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 5) {
                Image(systemName: "bell.badge.fill").font(.system(size: 11, weight: .medium)).foregroundStyle(palette.accentSuccess)
                Text(ActionItemsHubL10n.format("hub.footer.synced_count", localeCode: localeCode, Int64(summary.exportedCount)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(
                title: ActionItemsHubL10n.string(justCopiedMarkdown ? "hub.footer.copied_markdown" : "hub.footer.copy_markdown", localeCode: localeCode),
                systemImage: justCopiedMarkdown ? "checkmark" : "doc.on.doc",
                prominentTint: justCopiedMarkdown ? palette.accentSuccess : nil,
                isDisabled: displayedEntries.isEmpty
            ) { copyMarkdownChecklist() }
            .fixedSize(horizontal: true, vertical: false)

            PlumeSubtlePillButton(
                title: ActionItemsHubL10n.string(isExporting ? "hub.footer.exporting_reminders" : "hub.footer.export_reminders", localeCode: localeCode),
                systemImage: "bell.badge",
                prominentTint: pendingExportEntries.isEmpty ? nil : palette.accentPrimary,
                isLoading: isExporting,
                isDisabled: pendingExportEntries.isEmpty
            ) { exportPendingToReminders() }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    func feedbackBanner(_ result: RemindersExportResult) -> some View {
        let info = feedbackDisplay(for: result)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: info.icon).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(info.tint)
            Text(info.message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(2)
            Spacer(minLength: PlumeMetrics.space2)
            if info.showFallbackCopy {
                PlumeSubtlePillButton(
                    title: ActionItemsHubL10n.string("hub.reminders.fallback_copy", localeCode: localeCode),
                    systemImage: "doc.on.doc",
                    horizontalPadding: 8
                ) { copyMarkdownChecklist() }
                .fixedSize(horizontal: true, vertical: false)
            }
            PlumeIconButton(systemImage: "xmark", size: 18, iconSize: 9, accessibilityLabelText: store.l("action.close")) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { exportFeedback = nil }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(shape.fill(info.softTint))
        .overlay(shape.strokeBorder(info.tint.opacity(0.24), lineWidth: 1))
    }

    func copyMarkdownChecklist() {
        let markdown = ActionItemsHubEngine.exportMarkdown(entries: displayedEntries, localeCode: localeCode)
        store.copyWithToast(value: markdown, label: ActionItemsHubL10n.string("hub.footer.toast_copied", localeCode: localeCode))
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { justCopiedMarkdown = true }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { justCopiedMarkdown = false }
        }
    }

    func exportPendingToReminders() {
        guard !isExporting else { return }
        let targets = pendingExportEntries
        guard !targets.isEmpty else {
            exportFeedback = .exported(count: 0)
            return
        }

        isExporting = true
        let bridge = AppleRemindersBridge()
        let demoMode = isDemoActive
        let grouped = Dictionary(grouping: targets, by: \.messageId)

        Task { @MainActor in
            var exportedTotal = 0
            var simulatedTotal = 0
            var terminalError: RemindersExportResult? = nil

            for (messageId, group) in grouped {
                guard let first = group.first else { continue }
                let tasksToExport = group.map(\.task)
                let result = await bridge.exportTasks(
                    tasksToExport,
                    subject: first.messageSubject,
                    senderDisplay: first.senderDisplay,
                    messageId: messageId,
                    accountId: first.accountId,
                    isDemoMode: demoMode
                )

                switch result {
                case .exported(let count):
                    exportedTotal += count
                    if count > 0 && !first.isDemoEntry {
                        _ = taskStore.markExported(messageId: messageId, taskIds: Set(tasksToExport.map(\.id)), currentTasks: tasksSnapshot(for: messageId))
                    }
                case .demoSimulated(let count):
                    simulatedTotal += count
                    let taskIds = Set(tasksToExport.map(\.id))
                    if first.isDemoEntry {
                        allEntries = allEntries.map { entry in
                            guard entry.messageId == messageId, taskIds.contains(entry.task.id) else { return entry }
                            var copy = entry
                            copy.task.exportedToReminders = true
                            return copy
                        }
                    } else {
                        _ = taskStore.markExported(messageId: messageId, taskIds: taskIds, currentTasks: tasksSnapshot(for: messageId))
                    }
                case .permissionDenied, .unavailable:
                    terminalError = result
                }

                if terminalError != nil { break }
            }

            if !isShowingDemoSamples || !demoMode {
                reloadEntries()
            }

            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isExporting = false
                if let terminalError {
                    exportFeedback = terminalError
                } else if simulatedTotal > 0 {
                    exportFeedback = .demoSimulated(count: simulatedTotal)
                } else {
                    exportFeedback = .exported(count: exportedTotal)
                }
            }
        }
    }
}
