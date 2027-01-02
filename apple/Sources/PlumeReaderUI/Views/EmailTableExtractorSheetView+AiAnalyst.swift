import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI
import UniformTypeIdentifiers

/// AI Bilingual Translator, Executive Analyst, Table Q&A orchestration, SQLite cache codec,
/// bilingual cell rendering, and Inquiry Studio wiring for `EmailTableExtractorSheetView`.
extension EmailTableExtractorSheetView {
    var isAiEnabled: Bool { store?.settings.ai.enabled ?? false }

    var isDemoActive: Bool {
        (store?.isDemoMode ?? false)
            || (store?.launchDemoMode ?? false)
            || CommandLine.arguments.contains("--demo")
    }

    var isAiBusy: Bool {
        isTranslatingTable || isAnalyzingBrief || isAnsweringQa
    }

    // MARK: - Header Controls

    @ViewBuilder
    var aiAnalystHeaderControls: some View {
        if activeTable != nil {
            if aiTranslation != nil {
                HStack(spacing: 2) {
                    ForEach(EmailTableAiDisplayMode.allCases) { mode in
                        let isSelected = aiDisplayMode == mode
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                aiDisplayMode = mode
                            }
                        } label: {
                            Text(mode.localizedTitle(localeCode: localeCode))
                                .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? palette.inkOnAccent : palette.inkSecondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3.5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                        .fill(isSelected ? palette.accentPrimary : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                    }
                }
                .padding(2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }

            Button {
                toggleAiAnalystDrawer()
            } label: {
                HStack(spacing: 5) {
                    if isAiBusy {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.72)
                            .frame(width: 11, height: 11)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(showAiDrawer ? palette.inkOnAccent : palette.accentAi)
                    }
                    Text(EmailTableAiL10n.string("table_ai.trigger.title", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(showAiDrawer ? palette.inkOnAccent : palette.inkPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(showAiDrawer ? palette.accentAi : palette.accentAiSoft)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.accentAi.opacity(showAiDrawer ? 0 : 0.32), lineWidth: 1)
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .help(EmailTableAiL10n.string("table_ai.trigger.help", localeCode: localeCode))
        }
    }

    // MARK: - Inline Bilingual Grid Cell Helpers

    func headerDisplayTitle(for col: EmailTableColumn) -> (primary: String, secondary: String?) {
        let orig = col.header.isEmpty ? "Col \(col.index + 1)" : col.header
        guard let tr = aiTranslation, aiDisplayMode != .original else { return (orig, nil) }
        let translated = tr.translatedHeader(at: col.index, fallback: orig)
        switch aiDisplayMode {
        case .original:
            return (orig, nil)
        case .translated:
            return (translated, nil)
        case .bilingual:
            if translated.caseInsensitiveCompare(orig) == .orderedSame {
                return (orig, nil)
            }
            return (translated, orig)
        }
    }

    @ViewBuilder
    func dataCellView(
        col: EmailTableColumn,
        originalValue: String,
        sourceRowIndex: Int?
    ) -> some View {
        let isNumeric = col.inferredType.isNumeric
        let font = col.inferredType == .date || isNumeric ? PlumeTypography.timestamp : PlumeTypography.caption
        let alignment: HorizontalAlignment = isNumeric ? .trailing : .leading

        if let tr = aiTranslation, aiDisplayMode != .original, !originalValue.isEmpty {
            let translated = tr.translatedCell(
                original: originalValue,
                rowIndex: sourceRowIndex,
                columnIndex: col.index
            )
            let differs = translated.caseInsensitiveCompare(originalValue) != .orderedSame
            if aiDisplayMode == .bilingual && differs {
                VStack(alignment: alignment, spacing: 1.5) {
                    Text(translated)
                        .plumeFont(font)
                        .monospacedDigit()
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)
                        .textSelection(.enabled)
                    Text(originalValue)
                        .font(.system(size: 10))
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            } else {
                Text(translated)
                    .plumeFont(font)
                    .monospacedDigit()
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(2)
                    .textSelection(.enabled)
            }
        } else {
            Text(originalValue)
                .plumeFont(font)
                .monospacedDigit()
                .foregroundStyle(originalValue.isEmpty ? palette.inkTertiary : palette.inkPrimary)
                .lineLimit(2)
                .textSelection(.enabled)
        }
    }

    func toggleRowSelectionForInquiry(_ sourceRowIdx: Int) {
        if selectedInquiryRowIndices.contains(sourceRowIdx) {
            selectedInquiryRowIndices.remove(sourceRowIdx)
        } else {
            selectedInquiryRowIndices.insert(sourceRowIdx)
        }
    }

    // MARK: - Drawer & Inquiry Sheet Slots

    @ViewBuilder
    func aiAnalystDrawerPane(_ table: ExtractedEmailTable) -> some View {
        if showAiDrawer {
            Divider().overlay(palette.borderSubtle)
            EmailTableAiAnalystDrawerView(
                table: table,
                localeCode: localeCode,
                isAiEnabled: isAiEnabled,
                isDemoActive: isDemoActive,
                activeTab: $aiDrawerTab,
                displayMode: $aiDisplayMode,
                targetLanguage: $aiTargetLanguage,
                qaInput: $aiQaInput,
                translation: aiTranslation,
                brief: aiBrief,
                qaTurns: aiQaTurns,
                highlightedRowIndex: highlightedRowIndex,
                selectedAnomalyIds: selectedAnomalyIds,
                selectedRowIndices: selectedInquiryRowIndices,
                isTranslating: isTranslatingTable,
                isAnalyzingBrief: isAnalyzingBrief,
                isAnsweringQa: isAnsweringQa,
                errorMessage: aiErrorMessage,
                onSelectLanguage: { lang in
                    aiTargetLanguage = lang
                    aiTranslation = nil
                    aiBrief = nil
                    aiQaTurns = []
                    triggerLoadPersistedQaTurns()
                    if aiDrawerTab == .bilingual {
                        triggerAiTableTranslation(forceRefresh: false)
                    } else {
                        triggerAiTableBrief(forceRefresh: false)
                    }
                },
                onRunBrief: { force in triggerAiTableBrief(forceRefresh: force) },
                onRunTranslation: { force in triggerAiTableTranslation(forceRefresh: force) },
                onAskQuestion: { q in triggerAiTableQuestion(q) },
                onClearQa: { clearAndPersistQaTurns(for: table) },
                onHighlightRow: { rowIdx in
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        highlightedRowIndex = rowIdx
                    }
                },
                onToggleAnomaly: { id in
                    if selectedAnomalyIds.contains(id) { selectedAnomalyIds.remove(id) }
                    else { selectedAnomalyIds.insert(id) }
                },
                onClearSelection: {
                    selectedAnomalyIds.removeAll()
                    selectedInquiryRowIndices.removeAll()
                },
                onCopyBilingualMarkdown: { copyBilingualMarkdown(table) },
                onExportTranslatedCSV: { saveTranslatedCSV(table) },
                onOpenInquiryStudio: { showAiInquirySheet = true },
                onOpenAiSettings: { openAiSettings() },
                onClose: {
                    PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                        showAiDrawer = false
                    }
                }
            )
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }

    @ViewBuilder
    var aiInquirySheetContent: some View {
        if let table = activeTable {
            EmailTableAiInquirySheetView(
                store: store,
                table: table,
                subject: subject,
                messageId: messageId,
                senderName: senderName,
                senderEmail: senderEmail,
                localeCode: localeCode,
                anomalies: aiBrief?.anomalies ?? [],
                initialSelectedAnomalyIds: selectedAnomalyIds,
                initialSelectedRowIndices: selectedInquiryRowIndices
            )
            .environment(\.plumePalette, palette)
        }
    }

    // MARK: - Lifecycle & Orchestration

    func initializeDefaultAiLanguageIfNeeded() {
        guard !didInitializeAiLanguage, let table = activeTable else { return }
        didInitializeAiLanguage = true
        let sample = ([subject] + table.headers + (table.rows.first ?? [])).joined(separator: " ")
        let uiTarget = TranslationTargetLanguage.from(code: localeCode)
        aiTargetLanguage = EmailTranslationHelper.smartTargetLanguage(for: sample, preferredDefault: uiTarget)
    }

    func toggleAiAnalystDrawer() {
        initializeDefaultAiLanguageIfNeeded()
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiDrawer.toggle()
        }
        if showAiDrawer && aiBrief == nil && !isAnalyzingBrief {
            triggerAiTableBrief(forceRefresh: false)
        }
    }

    func resetAiStateForTableSwitch() {
        cancelAiTasks()
        aiTranslation = nil
        aiBrief = nil
        aiQaTurns = []
        aiQaInput = ""
        aiDisplayMode = .original
        highlightedRowIndex = nil
        selectedAnomalyIds.removeAll()
        selectedInquiryRowIndices.removeAll()
        aiErrorMessage = nil
        didInitializeAiLanguage = false
        initializeDefaultAiLanguageIfNeeded()
        triggerLoadPersistedQaTurns()
        if showAiDrawer {
            if aiDrawerTab == .bilingual {
                triggerAiTableTranslation(forceRefresh: false)
            } else {
                triggerAiTableBrief(forceRefresh: false)
            }
        }
    }

    func cancelAiTasks() {
        aiTranslateTask?.cancel(); aiTranslateTask = nil
        aiBriefTask?.cancel(); aiBriefTask = nil
        aiQaTask?.cancel(); aiQaTask = nil
        aiQaLoadTask?.cancel(); aiQaLoadTask = nil
    }

    func triggerLoadPersistedQaTurns() {
        guard !isDemoActive, let store, let table = activeTable else { return }
        aiQaLoadTask?.cancel()
        let expectedTableId = table.id
        let targetLang = aiTargetLanguage
        let cacheKey = EmailTableAiEngine.qaCacheKey(for: table, subject: subject, targetLanguage: targetLang)
        aiQaLoadTask = Task { @MainActor in
            guard let rawJson = try? await store.client.getTranslationCache(key: cacheKey),
                  let restored = EmailTableAiEngine.decodeQaTurns(rawJson, skipDemoEntries: true),
                  !Task.isCancelled,
                  activeTable?.id == expectedTableId,
                  aiTargetLanguage == targetLang else {
                return
            }
            if aiQaTurns.isEmpty {
                aiQaTurns = restored
            }
        }
    }

    func persistQaTurns(_ turns: [EmailTableAiQaTurn], for table: ExtractedEmailTable, targetLanguage: TranslationTargetLanguage) {
        guard !isDemoActive, let store else { return }
        guard let encoded = EmailTableAiEngine.encodeQaTurns(turns, isDemo: false) else { return }
        let cacheKey = EmailTableAiEngine.qaCacheKey(for: table, subject: subject, targetLanguage: targetLanguage)
        Task { [client = store.client] in
            try? await client.setTranslationCache(key: cacheKey, contentJson: encoded)
        }
    }

    func clearAndPersistQaTurns(for table: ExtractedEmailTable) {
        aiQaTurns.removeAll()
        persistQaTurns([], for: table, targetLanguage: aiTargetLanguage)
    }

    func triggerAiTableTranslation(forceRefresh: Bool) {
        aiTranslateTask?.cancel()
        aiTranslateTask = Task { @MainActor in
            await runAiTableTranslation(forceRefresh: forceRefresh)
        }
    }

    func triggerAiTableBrief(forceRefresh: Bool) {
        aiBriefTask?.cancel()
        aiBriefTask = Task { @MainActor in
            await runAiTableBrief(forceRefresh: forceRefresh)
        }
    }

    func triggerAiTableQuestion(_ question: String) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        aiQaTask?.cancel()
        aiQaTask = Task { @MainActor in
            await runAiTableQuestion(trimmed)
        }
    }

    @MainActor
    func runAiTableTranslation(forceRefresh: Bool) async {
        guard let table = activeTable else { return }
        aiErrorMessage = nil
        let targetLang = aiTargetLanguage
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint

        if !isAiEnabled {
            guard isDemoActive else { return }
            let demo = EmailTableAiEngine.demoTranslation(
                table: table,
                targetLanguage: targetLang,
                glossaryEntries: glossaryEntries
            )
            aiTranslation = demo
            if aiDisplayMode == .original { aiDisplayMode = .bilingual }
            showFeedback(
                EmailTableAiL10n.format("table_ai.feedback.translated", localeCode: localeCode, targetLang.nativeName, Int64(demo.skippedNumericCount)),
                isError: false
            )
            return
        }

        let cacheKey = EmailTableAiEngine.translationCacheKey(
            table: table,
            subject: subject,
            targetLanguage: targetLang,
            glossaryFingerprint: glossaryFp
        )

        if !forceRefresh,
           let store,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = EmailTableAiEngine.decodeCache(cachedJson, as: EmailTableTranslationResult.self, skipDemoEntries: !isDemoActive) {
            cached.fromCache = true
            aiTranslation = cached
            if aiDisplayMode == .original { aiDisplayMode = .bilingual }
            return
        }

        let batch = EmailTableAiEngine.prepareTranslationBatch(table: table, glossaryEntries: glossaryEntries)
        guard !batch.uniqueSegments.isEmpty else {
            aiTranslation = EmailTableTranslationResult(
                targetLanguage: targetLang,
                translatedHeaders: table.headers,
                translatedRows: table.rows,
                skippedNumericCount: batch.skippedNumericCount,
                glossaryTermsApplied: 0,
                verifiedCellCount: 0
            )
            return
        }

        guard let store else { return }
        isTranslatingTable = true
        defer { isTranslatingTable = false }

        let prompt = EmailTableAiEngine.buildBatchTranslationPrompt(batch: batch, targetLanguage: targetLang)
        do {
            let res = try await store.client.aiTranslateText(
                subject: subject.isEmpty ? "Email Table" : subject,
                body: prompt,
                targetLanguage: targetLang.aiLanguageCode
            )
            guard !Task.isCancelled else { return }
            let parsed = EmailTableAiEngine.parseBatchTranslationResponse(
                res.translatedBody,
                batch: batch,
                table: table,
                targetLanguage: targetLang
            )
            aiTranslation = parsed
            if aiDisplayMode == .original { aiDisplayMode = .bilingual }
            if let encoded = EmailTableAiEngine.encodeCache(parsed, isDemo: false) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            showFeedback(
                EmailTableAiL10n.format("table_ai.feedback.translated", localeCode: localeCode, targetLang.nativeName, Int64(parsed.skippedNumericCount)),
                isError: false
            )
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive {
                let demo = EmailTableAiEngine.demoTranslation(table: table, targetLanguage: targetLang, glossaryEntries: glossaryEntries)
                aiTranslation = demo
                if aiDisplayMode == .original { aiDisplayMode = .bilingual }
            } else {
                aiErrorMessage = error.localizedDescription
            }
        }
    }

    @MainActor
    func runAiTableBrief(forceRefresh: Bool) async {
        guard let table = activeTable else { return }
        aiErrorMessage = nil
        let targetLang = aiTargetLanguage

        if !isAiEnabled {
            aiBrief = isDemoActive
                ? EmailTableAiEngine.demoBrief(table: table, subject: subject, targetLanguage: targetLang, localeCode: localeCode)
                : EmailTableAiEngine.heuristicBrief(table: table, subject: subject, targetLanguage: targetLang, localeCode: localeCode)
            return
        }

        let cacheKey = EmailTableAiEngine.briefCacheKey(table: table, subject: subject, targetLanguage: targetLang)
        if !forceRefresh,
           let store,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = EmailTableAiEngine.decodeCache(cachedJson, as: EmailTableAiBrief.self, skipDemoEntries: !isDemoActive) {
            cached.fromCache = true
            aiBrief = cached
            return
        }

        guard let store else { return }
        isAnalyzingBrief = true
        defer { isAnalyzingBrief = false }

        let prompt = EmailTableAiEngine.buildBriefPrompt(table: table, subject: subject, targetLanguage: targetLang)
        do {
            let anchorId = messageId ?? store.messages.first?.id
            let resolved: EmailTableAiBrief
            if let anchorId {
                let reply = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: targetLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                resolved = EmailTableAiEngine.parseBriefResponse(
                    reply.body,
                    table: table,
                    subject: subject,
                    targetLanguage: targetLang
                ) ?? fallbackTableBrief(table: table, targetLanguage: targetLang)
            } else {
                let digest = EmailTableAiEngine.buildCompactTableDigest(table: table, subject: subject)
                let tr = try await store.client.aiTranslateText(
                    subject: "Table Executive Brief",
                    body: digest,
                    targetLanguage: targetLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                let base = fallbackTableBrief(table: table, targetLanguage: targetLang)
                let translated = tr.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                resolved = EmailTableAiBrief(
                    targetLanguage: targetLang,
                    headline: base.headline,
                    summary: translated.isEmpty ? base.summary : String(translated.prefix(320)),
                    recommendedAction: base.recommendedAction,
                    detectedSourceLanguage: base.detectedSourceLanguage,
                    takeaways: base.takeaways,
                    anomalies: base.anomalies,
                    generatedAt: Date(),
                    fromCache: false,
                    isHeuristicFallback: base.isHeuristicFallback,
                    isDemoFallback: base.isDemoFallback
                )
            }

            aiBrief = resolved
            if !resolved.isHeuristicFallback && !resolved.isDemoFallback,
               let encoded = EmailTableAiEngine.encodeCache(resolved, isDemo: false) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive {
                aiBrief = EmailTableAiEngine.demoBrief(table: table, subject: subject, targetLanguage: targetLang, localeCode: localeCode)
            } else {
                aiBrief = EmailTableAiEngine.heuristicBrief(table: table, subject: subject, targetLanguage: targetLang, localeCode: localeCode)
                aiErrorMessage = error.localizedDescription
            }
        }
    }

    @MainActor
    func runAiTableQuestion(_ question: String) async {
        guard let table = activeTable else { return }
        aiErrorMessage = nil
        let targetLang = aiTargetLanguage

        if !isAiEnabled {
            guard isDemoActive else { return }
            let turn = EmailTableAiEngine.demoQaAnswer(
                question: question,
                table: table,
                targetLanguage: targetLang,
                localeCode: localeCode
            )
            aiQaTurns.append(turn)
            if let firstRow = turn.citedRows.first { highlightedRowIndex = firstRow }
            return
        }

        guard let store else { return }
        isAnsweringQa = true
        defer { isAnsweringQa = false }

        let prompt = EmailTableAiEngine.buildQaPrompt(
            question: question,
            table: table,
            subject: subject,
            priorTurns: aiQaTurns,
            targetLanguage: targetLang
        )

        do {
            let anchorId = messageId ?? store.messages.first?.id
            let turn: EmailTableAiQaTurn
            if let anchorId {
                let reply = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: targetLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                turn = EmailTableAiEngine.parseQaResponse(reply.body, question: question, rowCount: table.rowCount)
            } else {
                turn = EmailTableAiEngine.demoQaAnswer(question: question, table: table, targetLanguage: targetLang, localeCode: localeCode)
            }
            aiQaTurns.append(turn)
            persistQaTurns(aiQaTurns, for: table, targetLanguage: targetLang)
            if let firstRow = turn.citedRows.first { highlightedRowIndex = firstRow }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive {
                let turn = EmailTableAiEngine.demoQaAnswer(question: question, table: table, targetLanguage: targetLang, localeCode: localeCode)
                aiQaTurns.append(turn)
            } else {
                aiErrorMessage = error.localizedDescription
            }
        }
    }

    private func fallbackTableBrief(table: ExtractedEmailTable, targetLanguage: TranslationTargetLanguage) -> EmailTableAiBrief {
        isDemoActive
            ? EmailTableAiEngine.demoBrief(table: table, subject: subject, targetLanguage: targetLanguage, localeCode: localeCode)
            : EmailTableAiEngine.heuristicBrief(table: table, subject: subject, targetLanguage: targetLanguage, localeCode: localeCode)
    }

    // MARK: - Bilingual Exports & Settings

    func copyBilingualMarkdown(_ table: ExtractedEmailTable) {
        guard let tr = aiTranslation else { return }
        let md = EmailTableAiEngine.exportBilingualMarkdown(
            table: table,
            rows: displayedRows,
            translation: tr,
            displayMode: .bilingual
        )
        copyToPasteboard(
            md,
            feedback: EmailTableAiL10n.format("table_ai.feedback.copied_bilingual_md", localeCode: localeCode, Int64(displayedRows.count))
        )
    }

    func saveTranslatedCSV(_ table: ExtractedEmailTable) {
        guard let tr = aiTranslation else { return }
        let panel = NSSavePanel()
        panel.title = EmailTableAiL10n.string("table_ai.save_panel.translated_csv", localeCode: localeCode)
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.commaSeparatedText]
        let baseName = EmailTableExporter.suggestedFilename(for: subject, tableIndex: selectedTableIndex, totalTables: tables.count)
            .replacingOccurrences(of: ".csv", with: "")
        panel.nameFieldStringValue = "\(baseName)-\(tr.targetLanguage.rawValue).csv"
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        let csv = EmailTableAiEngine.exportTranslatedCSV(
            table: table,
            rows: displayedRows,
            translation: tr,
            displayMode: aiDisplayMode == .original ? .translated : aiDisplayMode,
            neutralizeFormulas: neutralizeFormulas,
            includeUTF8BOM: true
        )
        do {
            try Data(csv.utf8).write(to: destURL, options: .atomic)
            showFeedback(
                EmailTableAiL10n.format("table_ai.feedback.saved_translated_csv", localeCode: localeCode, destURL.lastPathComponent),
                isError: false
            )
        } catch {
            showFeedback(
                EmailTableAiL10n.format("table_ai.feedback.save_failed", localeCode: localeCode, error.localizedDescription),
                isError: true
            )
        }
    }

    func openAiSettings() {
        guard let store else { return }
        dismiss()
        store.selectedSettingsTab = .ai
        openSettings()
    }
}
