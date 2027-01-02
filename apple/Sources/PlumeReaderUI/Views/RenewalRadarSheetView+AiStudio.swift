import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// AI Renewal Spend Coach drawer wiring, SQLite cache + Responses API orchestration,
/// and Cross-Language Negotiation Studio sheet launch helpers for `RenewalRadarSheetView`.
extension RenewalRadarSheetView {
    var aiCoachToggleButton: some View {
        Button {
            toggleAiCoachDrawer()
        } label: {
            HStack(spacing: 5) {
                if aiAuditLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.72)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isAiCoachExpanded ? palette.inkOnAccent : palette.accentAi)
                }
                Text(RenewalAiStudioL10n.string("renewal_ai.trigger.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(isAiCoachExpanded ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(isAiCoachExpanded ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(isAiCoachExpanded ? 0 : 0.32), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(RenewalAiStudioL10n.string("renewal_ai.trigger.help", localeCode: localeCode))
    }

    var aiAuditDrawerSlot: some View {
        RenewalAiAuditDrawerView(
            report: aiAuditReport,
            isLoading: aiAuditLoading,
            errorMessage: aiAuditError,
            hasActiveItems: !allItems.filter { !$0.isCancelled && !$0.isDismissed }.isEmpty,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            localeCode: localeCode,
            outputLanguage: $aiAuditLanguage,
            didCopyBrief: didCopyAiBrief,
            onRunAudit: { force in
                triggerAiSpendAudit(forceRefresh: force)
            },
            onCopyBrief: {
                copyAiAuditBrief()
            },
            onDraftAction: { action in
                if let matched = matchItem(for: action) {
                    openNegotiationStudio(for: matched, intent: action.suggestedPlaybook)
                }
            },
            onOpenAiSettings: {
                openAiSettingsFromRadar()
            }
        )
    }

    func resolvedDefaultAiAuditLanguage() -> RenewalAiLanguage {
        let configured = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty && configured.lowercased() != "auto" {
            return RenewalAiLanguage.from(code: configured)
        }
        return RenewalAiLanguage.from(code: localeCode)
    }

    func toggleAiCoachDrawer() {
        if !aiAuditLanguageInitialized {
            aiAuditLanguage = resolvedDefaultAiAuditLanguage()
            aiAuditLanguageInitialized = true
        }
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            isAiCoachExpanded.toggle()
        }
        if isAiCoachExpanded && aiAuditReport == nil && !aiAuditLoading {
            triggerAiSpendAudit(forceRefresh: false)
        }
    }

    func triggerAiSpendAudit(forceRefresh: Bool) {
        aiAuditTask?.cancel()
        aiAuditTask = Task { @MainActor in
            await runAiSpendAudit(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiSpendAudit(forceRefresh: Bool) async {
        let activeItems = allItems.filter { !$0.isCancelled && !$0.isDismissed }
        guard !activeItems.isEmpty else {
            aiAuditReport = nil
            return
        }

        aiAuditError = nil
        let targetLang = aiAuditLanguage

        if !store.settings.ai.enabled {
            if isDemoActive {
                aiAuditReport = RenewalAiStudioEngine.demoSpendAuditReport(
                    items: activeItems,
                    outputLanguage: targetLang,
                    localeCode: localeCode
                )
            }
            return
        }

        let glossaryTexts = activeItems.flatMap { [$0.vendorName, $0.planHint, $0.sourceSubject] }
        let glossary = RenewalAiStudioEngine.activeGlossaryEntries(
            matching: glossaryTexts,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let cacheKey = RenewalAiStudioEngine.auditCacheKey(
            items: activeItems,
            outputLanguage: targetLang,
            glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = RenewalAiStudioEngine.decodeAuditCache(cachedJson, skipDemoEntries: true) {
            aiAuditReport = cached
            return
        }

        aiAuditLoading = true
        defer { aiAuditLoading = false }

        guard let anchorId = resolveAuditAnchorMessageId(from: activeItems) else {
            if isDemoActive {
                aiAuditReport = RenewalAiStudioEngine.demoSpendAuditReport(
                    items: activeItems,
                    outputLanguage: targetLang,
                    localeCode: localeCode
                )
            } else {
                let parsed = RenewalAiStudioEngine.parseSpendAuditResponse(
                    rawText: "",
                    items: activeItems,
                    outputLanguage: targetLang,
                    localeCode: localeCode
                )
                aiAuditReport = parsed
            }
            return
        }

        let prompt = RenewalAiStudioEngine.buildSpendAuditPrompt(
            items: activeItems,
            outputLanguage: targetLang,
            glossaryEntries: glossary.entries
        )

        do {
            let reply = try await store.client.aiDraftReply(
                messageId: anchorId,
                instruction: prompt,
                outputLanguage: targetLang.aiLanguageCode
            )
            guard !Task.isCancelled else { return }
            let report = RenewalAiStudioEngine.parseSpendAuditResponse(
                rawText: reply.body,
                items: activeItems,
                outputLanguage: targetLang,
                localeCode: localeCode
            )
            aiAuditReport = report
            if let encoded = RenewalAiStudioEngine.encodeAuditCache(report) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiAuditError = error.localizedDescription
        }
    }

    func resolveAuditAnchorMessageId(from items: [RenewalRadarItem]) -> String? {
        let mailboxIds = Set(store.messages.map(\.id))
        if let matched = items.first(where: { mailboxIds.contains($0.sourceMessageId) }) {
            return matched.sourceMessageId
        }
        return store.messages.first?.id
    }

    func matchItem(for action: RenewalAiActionRecommendation) -> RenewalRadarItem? {
        if let itemId = action.itemId, let exact = allItems.first(where: { $0.id == itemId }) {
            return exact
        }
        let lowerVendor = action.vendorName.lowercased()
        return allItems.first(where: { !$0.isCancelled && !$0.isDismissed && $0.vendorName.lowercased() == lowerVendor })
            ?? allItems.first(where: { !$0.isCancelled && !$0.isDismissed && $0.vendorName.lowercased().contains(lowerVendor) })
            ?? allItems.first(where: { !$0.isCancelled && !$0.isDismissed })
    }

    func openNegotiationStudio(for item: RenewalRadarItem, intent: RenewalAiPlaybookIntent? = nil) {
        let resolvedIntent = intent ?? RenewalAiStudioEngine.defaultPlaybookIntent(for: item)
        activeAiNegotiationRequest = RenewalAiNegotiationRequest(item: item, initialIntent: resolvedIntent)
    }

    func copyAiAuditBrief() {
        guard let report = aiAuditReport else { return }
        let md = RenewalAiStudioEngine.renderMarkdownAuditBrief(report: report, localeCode: localeCode)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyAiBrief = true }
        aiBriefCopyTask?.cancel()
        aiBriefCopyTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyAiBrief = false }
        }
    }

    func openAiSettingsFromRadar() {
        dismiss()
        store.selectedSettingsTab = .ai
        openSettings()
    }
}
