import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// AI Multi-Currency Audit drawer wiring, SQLite cache + Responses API orchestration,
/// category reclassification application, memo copy, and Reimbursement Studio sheet launch
/// for `ReceiptExpenseLedgerSheetView`.
extension ReceiptExpenseLedgerSheetView {
    var aiAuditHeaderButton: some View {
        Button {
            toggleAiAuditDrawer()
        } label: {
            HStack(spacing: 5) {
                if isRunningAiAudit {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.72)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(showAiAuditDrawer ? palette.inkOnAccent : palette.accentAi)
                }
                Text(ReceiptLedgerAiL10n.string("receipt_ai.trigger.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(showAiAuditDrawer ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(showAiAuditDrawer ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(showAiAuditDrawer ? 0 : 0.32), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .disabled(filteredEntries.isEmpty || isExportingBundle)
        .help(ReceiptLedgerAiL10n.string("receipt_ai.trigger.help", localeCode: localeCode))
    }

    var aiAuditDrawerSlot: some View {
        let auditEntries = includedFilteredEntries.isEmpty ? filteredEntries : includedFilteredEntries
        return ReceiptLedgerAiAuditDrawerView(
            report: aiAuditReport,
            isLoading: isRunningAiAudit,
            errorMessage: aiAuditError,
            hasEntries: !auditEntries.isEmpty,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            localeCode: localeCode,
            targetLanguage: $aiTargetLanguage,
            onRunAudit: { force in
                triggerAiLedgerAudit(forceRefresh: force)
            },
            onApplySuggestion: { suggestion in
                applyAiCategorySuggestion(suggestion)
            },
            onApplyAllSuggestions: {
                applyAllAiCategorySuggestions()
            },
            onCopyMemo: {
                copyBilingualExpenseMemo()
            },
            onOpenReimbursementStudio: {
                showAiReimbursementSheet = true
            },
            onOpenAiSettings: {
                openAiSettingsFromLedger()
            },
            onClose: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiAuditDrawer = false
                }
            }
        )
    }

    var aiReimbursementSheetSlot: some View {
        let activeEntries = includedFilteredEntries.isEmpty ? filteredEntries : includedFilteredEntries
        let activeSummary = ReceiptExpenseLedgerEngine.summarize(activeEntries)
        return ReceiptLedgerAiReimbursementSheetView(
            store: store,
            entries: activeEntries,
            summary: activeSummary,
            auditReport: aiAuditReport
        )
    }

    func toggleAiAuditDrawer() {
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiAuditDrawer.toggle()
        }
        if showAiAuditDrawer && aiAuditReport == nil && !isRunningAiAudit {
            triggerAiLedgerAudit(forceRefresh: false)
        }
    }

    func triggerAiLedgerAudit(forceRefresh: Bool) {
        aiAuditTask?.cancel()
        aiAuditTask = Task { @MainActor in
            await runAiLedgerAudit(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiLedgerAudit(forceRefresh: Bool) async {
        let targetEntries = includedFilteredEntries.isEmpty ? filteredEntries : includedFilteredEntries
        guard !targetEntries.isEmpty else {
            aiAuditReport = nil
            return
        }

        aiAuditError = nil
        let lang = aiTargetLanguage
        let activeSummary = ReceiptExpenseLedgerEngine.summarize(targetEntries)

        if !store.settings.ai.enabled {
            aiAuditReport = isDemoActive
                ? ReceiptLedgerAiEngine.demoAuditReport(
                    entries: targetEntries,
                    summary: activeSummary,
                    targetLanguage: lang,
                    localeCode: localeCode
                )
                : ReceiptLedgerAiEngine.heuristicAuditReport(
                    entries: targetEntries,
                    summary: activeSummary,
                    targetLanguage: lang,
                    localeCode: localeCode
                )
            return
        }

        let cacheKey = ReceiptLedgerAiEngine.cacheKey(
            period: selectedPeriod,
            category: selectedCategory,
            targetLanguage: lang,
            entries: targetEntries
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = ReceiptLedgerAiEngine.decodeAuditCache(cachedJson, skipDemoEntries: !isDemoActive) {
            aiAuditReport = cached
            return
        }

        isRunningAiAudit = true
        defer { isRunningAiAudit = false }

        let prompt = ReceiptLedgerAiEngine.buildAuditPrompt(
            entries: targetEntries,
            summary: activeSummary,
            targetLanguage: lang
        )

        do {
            let anchorId = resolveLedgerAnchorMessageId(from: targetEntries)
            let report: ReceiptLedgerAiAuditReport
            if let anchorId {
                let reply = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: lang.rawValue
                )
                guard !Task.isCancelled else { return }
                report = ReceiptLedgerAiEngine.parseAuditResponse(
                    reply.body,
                    entries: targetEntries,
                    targetLanguage: lang
                ) ?? fallbackAuditReport(entries: targetEntries, summary: activeSummary, targetLanguage: lang)
            } else if isDemoActive && !store.isConnected {
                report = ReceiptLedgerAiEngine.demoAuditReport(
                    entries: targetEntries,
                    summary: activeSummary,
                    targetLanguage: lang,
                    localeCode: localeCode
                )
            } else {
                let digest = ReceiptLedgerAiEngine.buildCompactLedgerDigest(
                    entries: targetEntries,
                    summary: activeSummary
                )
                let tr = try await store.client.aiTranslateText(
                    subject: "Expense Ledger Audit",
                    body: digest,
                    targetLanguage: lang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                let base = fallbackAuditReport(entries: targetEntries, summary: activeSummary, targetLanguage: lang)
                let translatedSummary = tr.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                report = ReceiptLedgerAiAuditReport(
                    targetLanguageCode: lang.rawValue,
                    readinessScore: base.readinessScore,
                    executiveSummary: translatedSummary.isEmpty ? base.executiveSummary : String(translatedSummary.prefix(360)),
                    taxReadinessNote: base.taxReadinessNote,
                    anomalies: base.anomalies,
                    categorySuggestions: base.categorySuggestions,
                    translatedItems: base.translatedItems,
                    isHeuristicFallback: base.isHeuristicFallback
                )
            }

            aiAuditReport = report
            if !report.isHeuristicFallback,
               let encoded = ReceiptLedgerAiEngine.encodeAuditCache(report) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive {
                aiAuditReport = ReceiptLedgerAiEngine.demoAuditReport(
                    entries: targetEntries,
                    summary: activeSummary,
                    targetLanguage: lang,
                    localeCode: localeCode
                )
            } else {
                aiAuditError = error.localizedDescription
            }
        }
    }

    private func fallbackAuditReport(
        entries: [ReceiptLedgerEntry],
        summary: ReceiptLedgerSummary,
        targetLanguage: TranslationTargetLanguage
    ) -> ReceiptLedgerAiAuditReport {
        isDemoActive
            ? ReceiptLedgerAiEngine.demoAuditReport(
                entries: entries,
                summary: summary,
                targetLanguage: targetLanguage,
                localeCode: localeCode
            )
            : ReceiptLedgerAiEngine.heuristicAuditReport(
                entries: entries,
                summary: summary,
                targetLanguage: targetLanguage,
                localeCode: localeCode
            )
    }

    private func resolveLedgerAnchorMessageId(from entries: [ReceiptLedgerEntry]) -> String? {
        let mailboxIds = Set(store.messages.map(\.id))
        if let matched = entries.first(where: { mailboxIds.contains($0.messageId) }) {
            return matched.messageId
        }
        return store.messages.first?.id
    }

    func applyAiCategorySuggestion(_ suggestion: ReceiptAiCategorySuggestion) {
        let entry = filteredEntries.first(where: { $0.id == suggestion.entryId })
        var ov = overrides[suggestion.entryId] ?? ReceiptLedgerOverride(
            amount: entry?.amount,
            currency: entry?.currency,
            category: entry?.category,
            isIncluded: entry?.isIncluded ?? true
        )
        ov.category = suggestion.suggestedCategory
        overrides[suggestion.entryId] = ov
        overrideStore.save(overrides)

        aiAuditReport?.categorySuggestions.removeAll { $0.entryId == suggestion.entryId }
        lastExportURL = nil
        let msg = ReceiptLedgerAiL10n.format(
            "receipt_ai.drawer.feedback.applied_one",
            localeCode: localeCode,
            suggestion.vendor,
            suggestion.suggestedCategory.localizedTitle(localeCode: localeCode)
        )
        setFeedback(msg, isError: false)
    }

    func applyAllAiCategorySuggestions() {
        guard let suggestions = aiAuditReport?.categorySuggestions, !suggestions.isEmpty else { return }
        var updated = overrides
        for suggestion in suggestions {
            let entry = filteredEntries.first(where: { $0.id == suggestion.entryId })
            var ov = updated[suggestion.entryId] ?? ReceiptLedgerOverride(
                amount: entry?.amount,
                currency: entry?.currency,
                category: entry?.category,
                isIncluded: entry?.isIncluded ?? true
            )
            ov.category = suggestion.suggestedCategory
            updated[suggestion.entryId] = ov
        }
        overrides = updated
        overrideStore.save(updated)

        let count = suggestions.count
        aiAuditReport?.categorySuggestions.removeAll()
        lastExportURL = nil
        let msg = ReceiptLedgerAiL10n.format(
            "receipt_ai.drawer.feedback.applied_all",
            localeCode: localeCode,
            Int64(count)
        )
        setFeedback(msg, isError: false)
    }

    func copyBilingualExpenseMemo() {
        let activeEntries = includedFilteredEntries.isEmpty ? filteredEntries : includedFilteredEntries
        guard !activeEntries.isEmpty else { return }
        let activeSummary = ReceiptExpenseLedgerEngine.summarize(activeEntries)
        let memo = ReceiptLedgerAiEngine.exportBilingualExpenseMemoMarkdown(
            entries: activeEntries,
            summary: activeSummary,
            auditReport: aiAuditReport,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(memo, forType: .string)
        lastExportURL = nil
        let msg = ReceiptLedgerAiL10n.format(
            "receipt_ai.drawer.feedback.copied_memo",
            localeCode: localeCode,
            Int64(activeEntries.count)
        )
        setFeedback(msg, isError: false)
    }

    func openAiSettingsFromLedger() {
        dismiss()
        store.selectedSettingsTab = .ai
        openSettings()
    }
}
