import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI
import UniformTypeIdentifiers

/// Modal 840×680 Atelier Studio for Batch Bilingual Attachment Translation,
/// Cross-Document Shared Term Locking, Fact-Guard Verification, and Dossier Export.
package struct AttachmentBilingualPackStudioSheetView: View {
    @Bindable package var store: AppStore
    package let onJumpToAttachment: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    @State private var candidates: [AttachmentPackItemCandidate] = []
    @State private var hubAttachmentIds: Set<String> = []
    @State private var selectedIds: Set<String> = []
    @State private var activePreset: AttachmentPackSelectionPreset? = nil
    @State private var targetLanguage: TranslationTargetLanguage = .zhHans
    @State private var tone: TranslationTone = .formal
    @State private var sharedTerms: [AttachmentPackSharedTerm] = []
    @State private var translatedItems: [AttachmentPackTranslationItem] = []
    @State private var activeResultId: String? = nil
    @State private var progress: AttachmentPackRunProgress = AttachmentPackRunProgress()
    @State private var batchError: String? = nil
    @State private var batchTask: Task<Void, Never>? = nil
    @State private var didBootstrap: Bool = false

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isCloudPrivacyBlocked: Bool {
        store.composeTranslateLocalOnly && !store.settings.ai.isLocalEndpoint
    }
    private var canRunLiveAi: Bool {
        isAiLive && !isCloudPrivacyBlocked
    }
    private var glossaryCount: Int { TranslationGlossaryStore.shared.enabledCount }

    private var selectedCandidates: [AttachmentPackItemCandidate] {
        candidates.filter { selectedIds.contains($0.id) }
    }

    package init(
        store: AppStore,
        onJumpToAttachment: @escaping (String) -> Void
    ) {
        self.store = store
        self.onJumpToAttachment = onJumpToAttachment
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            if isDemoActive || !isAiLive || isCloudPrivacyBlocked {
                statusBanner
                Divider().overlay(palette.borderSubtle)
            }
            controlsBar
            Divider().overlay(palette.borderSubtle)
            workspaceScrollView
            if !translatedItems.isEmpty {
                Divider().overlay(palette.borderSubtle)
                footerExportBar
            }
        }
        .frame(width: 840, height: 680)
        .background(palette.canvasDetail)
        .onAppear { bootstrapIfNeeded() }
        .onDisappear {
            batchTask?.cancel()
            batchTask = nil
        }
        .onChange(of: selectedIds) { _, _ in
            guard didBootstrap else { return }
            rescanSharedTerms()
        }
        .onChange(of: targetLanguage) { _, _ in
            guard didBootstrap else { return }
            rescanSharedTerms()
        }
        .onExitCommand { dismiss() }
    }

    // MARK: - Header & Status Banner

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "doc.on.doc.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("bpack.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    headerPill(
                        lf("bpack.studio.selected_pill", Int64(selectedIds.count)),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )

                    headerPill(
                        glossaryCount > 0
                            ? lf("bpack.studio.glossary_pill", Int64(glossaryCount))
                            : l("bpack.studio.glossary_none"),
                        fg: glossaryCount > 0 ? palette.accentAi : palette.inkTertiary,
                        bg: glossaryCount > 0 ? palette.accentAiSoft : palette.surfaceSubtle
                    )
                }

                Text(l("bpack.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            headerPill(
                isDemoActive
                    ? l("bpack.studio.demo_badge")
                    : (canRunLiveAi ? l("bpack.studio.live_badge") : l("bpack.studio.local_badge")),
                fg: (isDemoActive || canRunLiveAi) ? palette.accentAi : palette.inkSecondary,
                bg: (isDemoActive || canRunLiveAi) ? palette.accentAiSoft : palette.surfaceSubtle
            )

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("bpack.studio.close"),
                accessibilityLabelText: l("bpack.studio.close")
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private var statusBanner: some View {
        let icon: String
        let text: String
        let tint: Color
        let bg: Color
        let showSettings: Bool

        if isDemoActive {
            icon = "sparkles"
            text = l("bpack.studio.demo_notice")
            tint = palette.accentAi
            bg = palette.accentAiSoft.opacity(0.65)
            showSettings = false
        } else if isCloudPrivacyBlocked {
            icon = "lock.shield"
            text = l("bpack.studio.privacy_local_only_notice")
            tint = palette.accentWarning
            bg = palette.accentWarningSoft.opacity(0.75)
            showSettings = true
        } else {
            icon = "bolt.slash"
            text = l("bpack.studio.ai_off_notice")
            tint = palette.accentWarning
            bg = palette.accentWarningSoft.opacity(0.75)
            showSettings = true
        }

        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)

            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            if showSettings {
                Button(l("bpack.studio.open_settings")) {
                    store.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(bg)
    }

    // MARK: - Controls Bar

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                Text(l("bpack.controls.target_language"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .frame(width: 120)
                .disabled(progress.isRunning)
            }

            HStack(spacing: 6) {
                Text(l("bpack.controls.tone"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $tone) {
                    ForEach(TranslationTone.allCases) { t in
                        Text(t.localizedTitle(localeCode: localeCode)).tag(t)
                    }
                }
                .labelsHidden()
                .frame(width: 118)
                .disabled(progress.isRunning)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                rescanSharedTerms()
            } label: {
                Label(l("bpack.controls.rescan_terms"), systemImage: "arrow.triangle.2.circlepath")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(selectedCandidates.isEmpty || progress.isRunning)

            if progress.isRunning {
                Button(l("bpack.controls.stop_batch")) {
                    stopBatchTranslation()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: false))
            } else {
                Button {
                    runBatchTranslation()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(lf("bpack.controls.run_batch", Int64(selectedCandidates.count)))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
                .disabled(selectedCandidates.isEmpty || (!isDemoActive && !canRunLiveAi))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.65))
    }

    // MARK: - Main Scrollable Workspace

    private var workspaceScrollView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if let batchError {
                    errorBanner(batchError)
                }

                AttachmentBilingualPackPickerCard(
                    candidates: candidates,
                    selectedIds: selectedIds,
                    activePreset: activePreset,
                    localeCode: localeCode,
                    isRunning: progress.isRunning,
                    onToggleCandidate: toggleCandidate,
                    onApplyPreset: applyPreset,
                    onSelectAll: selectAllCandidates,
                    onClearAll: clearAllCandidates,
                    onLoadDemo: loadDemoCatalog
                )

                AttachmentBilingualPackGlossaryCard(
                    sharedTerms: sharedTerms,
                    localeCode: localeCode,
                    isRunning: progress.isRunning,
                    onUpdateTarget: updateSharedTermTarget,
                    onLockTerm: lockSharedTermToGlossary
                )

                if progress.totalCount > 0 {
                    AttachmentBilingualPackProgressBar(
                        progress: progress,
                        localeCode: localeCode,
                        onStop: stopBatchTranslation
                    )
                }

                if translatedItems.isEmpty {
                    viewerEmptyStateCard
                } else {
                    AttachmentBilingualPackViewerCard(
                        items: translatedItems,
                        activeAttachmentId: $activeResultId,
                        localeCode: localeCode,
                        hubAttachmentIds: hubAttachmentIds,
                        onJumpToHub: { attachmentId in
                            onJumpToAttachment(attachmentId)
                            dismiss()
                        }
                    )
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var viewerEmptyStateCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4
            ),
            elevation: .flat
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "text.book.closed")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(palette.accentAi)
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("bpack.viewer.empty_state_title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("bpack.viewer.empty_state_subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Footer Export Bar

    private var footerExportBar: some View {
        let consistency = AttachmentBilingualPackEngine.computeConsistencyScore(
            items: translatedItems,
            sharedTerms: sharedTerms
        )
        return HStack(spacing: PlumeMetrics.space2) {
            headerPill(
                lf("bpack.glossary.consistency_score", Int64(consistency)),
                fg: palette.accentSuccess,
                bg: palette.accentSuccessSoft
            )

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                copyBilingualSummaryPack()
            } label: {
                Label(l("bpack.controls.copy_summary"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button {
                exportDossier(format: .markdown)
            } label: {
                Label(l("bpack.controls.export_md"), systemImage: "doc.text")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button {
                exportDossier(format: .html)
            } label: {
                Label(l("bpack.controls.export_html"), systemImage: "safari")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button {
                sendSummaryPackToCompose()
            } label: {
                Label(l("bpack.controls.send_to_compose"), systemImage: "square.and.pencil")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.8))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func headerPill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Actions & Batch Pipeline

    private func bootstrapIfNeeded() {
        guard !didBootstrap else { return }
        didBootstrap = true

        targetLanguage = TranslationTargetLanguage.from(code: store.settings.ai.targetLanguage.isEmpty ? localeCode : store.settings.ai.targetLanguage)
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)

        let visible = store.combinedVisibleAttachments()
        if isDemoActive, !visible.isEmpty {
            store.seedDemoAttachmentContentIfNeeded(items: visible)
        }
        hubAttachmentIds = Set(visible.map(\.id))

        let liveCandidates = AttachmentBilingualPackEngine.buildCandidates(from: visible) {
            store.attachmentContentRecord(for: $0)?.extractedText
        }
        if isDemoActive {
            let existingNames = Set(liveCandidates.map { $0.filename.lowercased() })
            let extra = AttachmentBilingualPackEngine.demoFallbackCandidates(localeCode: localeCode)
                .filter { !existingNames.contains($0.filename.lowercased()) }
            candidates = liveCandidates + extra
        } else {
            candidates = liveCandidates
        }

        if !candidates.isEmpty {
            applyPreset(.allForeign)
        }
    }

    private func loadDemoCatalog() {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: true, localeCode: localeCode)
        candidates = AttachmentBilingualPackEngine.demoFallbackCandidates(localeCode: localeCode)
        applyPreset(.allForeign)
    }

    private func toggleCandidate(_ id: String) {
        activePreset = nil
        if selectedIds.contains(id) {
            selectedIds.remove(id)
        } else {
            selectedIds.insert(id)
        }
    }

    private func applyPreset(_ preset: AttachmentPackSelectionPreset) {
        activePreset = preset
        selectedIds = AttachmentBilingualPackEngine.applyPreset(
            preset,
            to: candidates,
            targetLanguage: targetLanguage
        )
        rescanSharedTerms()
    }

    private func selectAllCandidates() {
        activePreset = nil
        selectedIds = Set(candidates.prefix(12).map(\.id))
    }

    private func clearAllCandidates() {
        activePreset = nil
        selectedIds.removeAll()
    }

    private func rescanSharedTerms() {
        let mined = AttachmentBilingualPackEngine.mineSharedTerms(
            across: selectedCandidates,
            existingGlossary: TranslationGlossaryStore.shared.entries,
            targetLanguage: targetLanguage,
            localeCode: localeCode
        )
        let previousTargets = Dictionary(uniqueKeysWithValues: sharedTerms.map { ($0.id, $0) })
        sharedTerms = mined.map { term in
            var updated = term
            if let prev = previousTargets[term.id], !prev.isLockedToGlossary {
                updated.suggestedTarget = prev.suggestedTarget
                updated.preserveOriginal = prev.preserveOriginal
            }
            return updated
        }
    }

    private func updateSharedTermTarget(_ termId: String, newTarget: String) {
        guard let idx = sharedTerms.firstIndex(where: { $0.id == termId }) else { return }
        let trimmed = newTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        sharedTerms[idx].suggestedTarget = newTarget
        sharedTerms[idx].preserveOriginal = trimmed.isEmpty
    }

    private func lockSharedTermToGlossary(_ term: AttachmentPackSharedTerm) {
        let trimmedTarget = term.suggestedTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        let preserve = term.preserveOriginal || trimmedTarget.isEmpty
        TranslationGlossaryStore.shared.addEntry(
            source: term.sourceTerm,
            target: trimmedTarget,
            preserveOriginal: preserve,
            note: "Cross-doc batch lock (\(term.documentIds.count) files)"
        )
        if let idx = sharedTerms.firstIndex(where: { $0.id == term.id }) {
            sharedTerms[idx].isLockedToGlossary = true
        }
        store.showActionToast(lf("bpack.toast.term_locked", term.sourceTerm))
    }

    private func stopBatchTranslation() {
        batchTask?.cancel()
        batchTask = nil
        progress.isRunning = false
        progress.wasCancelled = true
    }

    private func runBatchTranslation() {
        let queue = selectedCandidates
        guard !queue.isEmpty else { return }

        batchTask?.cancel()
        batchError = nil
        translatedItems = []
        activeResultId = nil
        progress = AttachmentPackRunProgress(
            completedCount: 0,
            totalCount: queue.count,
            currentFilename: queue.first?.filename ?? "",
            isRunning: true,
            wasCancelled: false
        )

        let chosenLang = targetLanguage
        let chosenTone = tone
        let uiLocale = localeCode
        let snapshotTerms = sharedTerms
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = AttachmentBilingualPackEngine.mergedGlossaryParams(
            existing: TranslationGlossaryStore.shared.rpcGlossaryParams,
            sharedTerms: snapshotTerms
        )
        let useDemo = isDemoActive || !canRunLiveAi

        batchTask = Task { @MainActor in
            var failedFiles: [String] = []
            for (idx, candidate) in queue.enumerated() {
                if Task.isCancelled {
                    progress.isRunning = false
                    progress.wasCancelled = true
                    return
                }
                progress.currentFilename = candidate.filename

                if useDemo {
                    try? await Task.sleep(for: .milliseconds(90))
                    if Task.isCancelled {
                        progress.isRunning = false
                        progress.wasCancelled = true
                        return
                    }
                    let demoItem = AttachmentBilingualPackEngine.buildDemoTranslationItem(
                        for: candidate,
                        targetLanguage: chosenLang,
                        tone: chosenTone,
                        sharedTerms: snapshotTerms,
                        glossary: glossaryEntries,
                        localeCode: uiLocale
                    )
                    translatedItems.append(demoItem)
                    if activeResultId == nil { activeResultId = demoItem.attachmentId }
                    progress.completedCount = idx + 1
                    continue
                }

                let startedAt = Date()
                do {
                    let built = AttachmentBilingualPackEngine.buildDocumentPrompt(
                        candidate: candidate,
                        targetLanguage: chosenLang,
                        tone: chosenTone,
                        glossary: glossaryEntries,
                        sharedTerms: snapshotTerms,
                        uiLocale: uiLocale
                    )
                    let response = try await store.client.aiCompleteText(
                        system: built.system,
                        prompt: built.prompt,
                        scenario: "translation",
                        outputLanguage: chosenLang.aiLanguageCode,
                        responseFormat: "json",
                        glossary: glossaryParams
                    )
                    if Task.isCancelled {
                        progress.isRunning = false
                        progress.wasCancelled = true
                        return
                    }
                    let latency = Int((Date().timeIntervalSince(startedAt) * 1000.0).rounded())
                    if let parsed = AttachmentBilingualPackEngine.parseAiResponse(
                        response.text,
                        candidate: candidate,
                        targetLanguage: chosenLang,
                        tone: chosenTone,
                        glossary: glossaryEntries,
                        sharedTerms: snapshotTerms,
                        latencyMs: latency
                    ) {
                        translatedItems.append(parsed)
                        if activeResultId == nil { activeResultId = parsed.attachmentId }
                    } else {
                        failedFiles.append(candidate.filename)
                    }
                } catch is CancellationError {
                    progress.isRunning = false
                    progress.wasCancelled = true
                    return
                } catch {
                    failedFiles.append(candidate.filename)
                    if queue.count == 1 {
                        batchError = lf("bpack.error.prefix", error.localizedDescription)
                    }
                }
                progress.completedCount = idx + 1
            }

            if !failedFiles.isEmpty && batchError == nil {
                batchError = lf("bpack.error.batch_partial", Int64(failedFiles.count), failedFiles.joined(separator: ", "))
            }
            progress.isRunning = false
            progress.currentFilename = ""
        }
    }

    // MARK: - Copy, Export & Compose Handoff

    private func copyBilingualSummaryPack() {
        guard !translatedItems.isEmpty else { return }
        let summary = AttachmentBilingualPackEngine.buildBatchSummary(
            items: translatedItems,
            sharedTerms: sharedTerms,
            targetLanguage: targetLanguage,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(summary, forType: .string)
        store.showActionToast(l("bpack.toast.summary_copied"))
    }

    private func exportDossier(format: AttachmentBilingualPackExportFormat) {
        guard !translatedItems.isEmpty else { return }
        let content: String
        let contentType: UTType
        switch format {
        case .markdown:
            content = AttachmentBilingualPackEngine.exportMarkdownDossier(
                items: translatedItems,
                targetLanguage: targetLanguage,
                sharedTerms: sharedTerms,
                localeCode: localeCode
            )
            contentType = UTType(filenameExtension: "md") ?? .plainText
        case .html:
            content = AttachmentBilingualPackEngine.exportHtmlDossier(
                items: translatedItems,
                targetLanguage: targetLanguage,
                sharedTerms: sharedTerms,
                localeCode: localeCode
            )
            contentType = .html
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [contentType]
        panel.nameFieldStringValue = "Plume_Bilingual_Dossier.\(format.fileExtension)"
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try content.write(to: url, atomically: true, encoding: .utf8)
                store.showActionToast(
                    format == .markdown ? l("bpack.toast.exported_md") : l("bpack.toast.exported_html")
                )
            } catch {
                batchError = lf("bpack.error.prefix", error.localizedDescription)
            }
        }
    }

    private func sendSummaryPackToCompose() {
        guard !translatedItems.isEmpty else { return }
        let summary = AttachmentBilingualPackEngine.buildBatchSummary(
            items: translatedItems,
            sharedTerms: sharedTerms,
            targetLanguage: targetLanguage,
            localeCode: localeCode
        )
        store.prepareNewCompose()
        let acctId = store.composeState.accountId.isEmpty
            ? (store.accounts.first?.id ?? "")
            : store.composeState.accountId
        store.composeState.subject = lf("bpack.export.compose_subject", Int64(translatedItems.count))
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: summary,
            signature: store.signatureForAccount(id: acctId, context: .newMessage)
        )
        store.composeState.suggestedTranslateLanguage = targetLanguage
        openWindow(id: "compose")
        dismiss()
        store.showActionToast(l("bpack.toast.compose_ready"))
    }

    private func l(_ key: String) -> String {
        AttachmentBilingualPackL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}
