import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI
import UniformTypeIdentifiers

/// AI Architect drawer wiring, Live Sandbox trigger, inline row editing, JSON import/export,
/// Responses API term mining & domain pack orchestration, and 1-click conflict auto-fixes
/// for `TranslationGlossarySheetView`.
extension TranslationGlossarySheetView {
    var effectiveDemoMode: Bool {
        isDemoMode
            || (store?.isDemoMode ?? false)
            || (store?.launchDemoMode ?? false)
            || CommandLine.arguments.contains("--demo")
    }

    var isAiEnabled: Bool { store?.settings.ai.enabled ?? false }

    var hasMailboxContext: Bool {
        activeMessageContext != nil || !(store?.messages.isEmpty ?? true)
    }

    var isAnyAiTaskRunning: Bool {
        isRunningAiMine || isRunningAiPack || isRunningAiAudit
    }

    private func aiL(_ key: String) -> String {
        GlossaryAiL10n.string(key, localeCode: localeCode)
    }

    private func aiLF(_ key: String, _ args: CVarArg...) -> String {
        String(format: GlossaryAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    // MARK: - Header Controls

    @ViewBuilder
    var architectHeaderControls: some View {
        Menu {
            Button {
                copyEntriesAsJson()
            } label: {
                Label(aiL("glossary_ai.btn.json.copy"), systemImage: "doc.on.doc")
            }
            .disabled(glossaryStore.entries.isEmpty)

            Button {
                exportEntriesToJsonFile()
            } label: {
                Label(aiL("glossary_ai.btn.json.export"), systemImage: "square.and.arrow.up")
            }
            .disabled(glossaryStore.entries.isEmpty)

            Divider()

            Button {
                importEntriesFromJsonFile()
            } label: {
                Label(aiL("glossary_ai.btn.json.import"), systemImage: "square.and.arrow.down")
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "curlybraces")
                    .font(.system(size: 11, weight: .semibold))
                Text(aiL("glossary_ai.btn.json"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(aiL("glossary_ai.btn.json.help"))

        PlumeSubtlePillButton(
            title: aiL("glossary_ai.btn.sandbox"),
            systemImage: "arrow.left.arrow.right.square",
            horizontalPadding: 9
        ) {
            showSandboxSheet = true
        }
        .help(aiL("glossary_ai.btn.sandbox.help"))

        Button {
            toggleAiArchitectDrawer()
        } label: {
            HStack(spacing: 5) {
                if isAnyAiTaskRunning {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.72)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(showAiDrawer ? palette.inkOnAccent : palette.accentAi)
                }
                Text(aiL("glossary_ai.btn.architect"))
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
                    .strokeBorder(palette.accentAi.opacity(showAiDrawer ? 0 : 0.34), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize()
        .help(aiL("glossary_ai.btn.architect.help"))
    }

    // MARK: - Drawer & Sandbox Slots

    @ViewBuilder
    var aiDrawerPane: some View {
        if showAiDrawer {
            Divider().overlay(palette.borderSubtle)
            GlossaryAiArchitectDrawerView(
                localeCode: localeCode,
                isAiEnabled: isAiEnabled,
                isDemoActive: effectiveDemoMode,
                hasMailboxContext: hasMailboxContext,
                entriesCount: glossaryStore.entries.count,
                activeTab: $aiDrawerTab,
                miningScope: $aiMiningScope,
                targetLanguage: $aiTargetLanguage,
                domainBrief: $aiDomainBrief,
                selectedCandidateIds: $selectedCandidateIds,
                miningResult: aiMinedResult,
                domainPackResult: aiDomainPackResult,
                auditReport: aiAuditReport,
                isRunningMine: isRunningAiMine,
                isRunningPack: isRunningAiPack,
                isRunningAudit: isRunningAiAudit,
                errorMessage: aiErrorMessage,
                onMineTerms: { force in triggerTermMining(forceRefresh: force) },
                onGenerateDomainPack: { force in triggerDomainPack(forceRefresh: force) },
                onRunAudit: { withAi in triggerAudit(withAi: withAi) },
                onImportCandidate: { candidate in importSingleCandidate(candidate) },
                onImportSelected: { list in importCandidateBatch(list) },
                onAutoFixIssue: { issue in applyAutoFix(issue: issue) },
                onAutoFixAll: { applyAllAutoFixes() },
                onOpenAiSettings: { openAiSettingsFromGlossary() },
                onClose: {
                    PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                        showAiDrawer = false
                    }
                }
            )
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }

    var sandboxSheetContent: some View {
        GlossaryAiSandboxSheetView(
            store: store,
            activeMessageContext: activeMessageContext,
            entries: glossaryStore.entries,
            defaultTargetLanguage: aiTargetLanguage,
            localeCode: localeCode,
            isDemoMode: effectiveDemoMode,
            onOpenAiSettings: { openAiSettingsFromGlossary() }
        )
        .environment(\.plumePalette, palette)
    }

    // MARK: - Inline Row Editing

    func beginEditing(_ entry: TranslationGlossaryEntry) {
        editingEntryId = entry.id
        editSourceTerm = entry.source
        editTargetTerm = entry.target
        editPreserveOriginal = entry.preserveOriginal
        editNote = entry.note
    }

    func cancelEditing() {
        editingEntryId = nil
    }

    func saveEditedEntry(_ entry: TranslationGlossaryEntry) {
        let trimmedSource = editSourceTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSource.isEmpty else { return }
        if !editPreserveOriginal && editTargetTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return
        }
        glossaryStore.updateEntry(
            id: entry.id,
            source: trimmedSource,
            target: editTargetTerm,
            preserveOriginal: editPreserveOriginal,
            note: editNote
        )
        editingEntryId = nil
        refreshAuditIfVisible()
        showTransientFeedback(aiLF("glossary_ai.feedback.updated_rule", trimmedSource))
    }

    func inlineEditRow(_ entry: TranslationGlossaryEntry) -> some View {
        let canSave = !editSourceTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (editPreserveOriginal || !editTargetTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField(aiL("glossary_ai.row.source_placeholder"), text: $editSourceTerm)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))

                if !editPreserveOriginal {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)

                    TextField(aiL("glossary_ai.row.target_placeholder"), text: $editTargetTerm)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                Toggle(aiL("glossary_ai.row.preserve"), isOn: $editPreserveOriginal)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }

            HStack(spacing: 8) {
                TextField(aiL("glossary_ai.row.note_placeholder"), text: $editNote)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))

                PlumeSubtlePillButton(title: aiL("glossary_ai.row.cancel"), horizontalPadding: 9) {
                    cancelEditing()
                }

                PlumeSubtlePillButton(
                    title: aiL("glossary_ai.row.save"),
                    prominentTint: palette.accentPrimary,
                    horizontalPadding: 10,
                    isDisabled: !canSave
                ) {
                    saveEditedEntry(entry)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3 + 2)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(palette.accentPrimary.opacity(0.45), lineWidth: 1)
        )
    }

    // MARK: - Lifecycle & Orchestration

    func initializeDefaultAiTargetLanguage() {
        guard !didInitLanguage else { return }
        didInitLanguage = true
        let uiTarget = TranslationTargetLanguage.from(code: localeCode)
        if let hint = activeMessageContext?.detectedLanguageHint {
            let detected = TranslationTargetLanguage.from(code: hint)
            if detected == uiTarget {
                aiTargetLanguage = (uiTarget == .en) ? .zhHans : .en
                return
            }
        }
        aiTargetLanguage = uiTarget
    }

    func toggleAiArchitectDrawer() {
        initializeDefaultAiTargetLanguage()
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiDrawer.toggle()
        }
        if showAiDrawer && aiDrawerTab == .audit && aiAuditReport == nil && !glossaryStore.entries.isEmpty {
            triggerAudit(withAi: false)
        }
    }

    func openAiSettingsFromGlossary() {
        guard let store else { return }
        dismiss()
        store.selectedSettingsTab = .ai
        openSettings()
    }

    // MARK: - Term Mining

    func triggerTermMining(forceRefresh: Bool) {
        aiTask?.cancel()
        aiErrorMessage = nil
        aiTask = Task { @MainActor in
            await runTermMining(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    private func runTermMining(forceRefresh: Bool) async {
        let existing = glossaryStore.entries
        let recent = store?.messages ?? []
        let scope = aiMiningScope
        let target = aiTargetLanguage

        if effectiveDemoMode && (!isAiEnabled || !(store?.isConnected ?? false)) {
            let demo = GlossaryAiEngine.demoMinedCandidates(scope: scope, targetLanguage: target, existingEntries: existing, localeCode: localeCode)
            applyMiningResult(demo, isDomainPack: false)
            return
        }

        if !isAiEnabled {
            let heuristic = GlossaryAiEngine.mineHeuristicTerms(
                activeContext: activeMessageContext,
                recentMessages: recent,
                scope: scope,
                existingEntries: existing,
                targetLanguage: target,
                localeCode: localeCode
            )
            applyMiningResult(heuristic, isDomainPack: false)
            return
        }

        isRunningAiMine = true
        defer { isRunningAiMine = false }

        let (digest, fp) = GlossaryAiEngine.buildTermMiningDigest(
            activeContext: activeMessageContext,
            recentMessages: recent,
            scope: scope,
            existingEntries: existing
        )
        let key = GlossaryAiEngine.cacheKey(mode: "mine", targetLanguage: target, fingerprint: fp)

        if !forceRefresh,
           let cachedRaw = try? await store?.client.getTranslationCache(key: key),
           var cached = GlossaryAiEngine.decodeCache(cachedRaw, as: GlossaryMiningResult.self) {
            cached.sourceMode = .cached
            applyMiningResult(refreshExistingFlags(cached), isDomainPack: false)
            return
        }

        let prompt = GlossaryAiEngine.buildTermMiningPrompt(digest: digest, scope: scope, targetLanguage: target, uiLocale: localeCode)
        do {
            let rawText = try await executeAiPrompt(prompt, subject: "Term Mining", targetLanguage: target)
            try Task.checkCancellation()
            let parsed = GlossaryAiEngine.parseTermCandidates(from: rawText, existingEntries: existing, sourceMode: .ai)
                ?? GlossaryAiEngine.mineHeuristicTerms(
                    activeContext: activeMessageContext, recentMessages: recent,
                    scope: scope, existingEntries: existing, targetLanguage: target, localeCode: localeCode
                )
            applyMiningResult(parsed, isDomainPack: false)
            if !effectiveDemoMode, parsed.sourceMode == .ai, let encoded = GlossaryAiEngine.encodeCache(parsed) {
                try? await store?.client.setTranslationCache(key: key, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiErrorMessage = error.localizedDescription
        }
    }

    // MARK: - Domain Pack Generation

    func triggerDomainPack(forceRefresh: Bool) {
        let brief = aiDomainBrief.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !brief.isEmpty else { return }
        aiTask?.cancel()
        aiErrorMessage = nil
        aiTask = Task { @MainActor in
            await runDomainPack(brief: brief, forceRefresh: forceRefresh)
        }
    }

    @MainActor
    private func runDomainPack(brief: String, forceRefresh: Bool) async {
        let existing = glossaryStore.entries
        let target = aiTargetLanguage

        if effectiveDemoMode && (!isAiEnabled || !(store?.isConnected ?? false)) {
            let demo = GlossaryAiEngine.demoDomainPack(brief: brief, targetLanguage: target, existingEntries: existing, localeCode: localeCode)
            applyMiningResult(demo, isDomainPack: true)
            return
        }

        guard isAiEnabled else { return }
        isRunningAiPack = true
        defer { isRunningAiPack = false }

        let fp = GlossaryAiEngine.fnv1a64Hex(brief.lowercased())
        let key = GlossaryAiEngine.cacheKey(mode: "pack", targetLanguage: target, fingerprint: fp)

        if !forceRefresh,
           let cachedRaw = try? await store?.client.getTranslationCache(key: key),
           var cached = GlossaryAiEngine.decodeCache(cachedRaw, as: GlossaryMiningResult.self) {
            cached.sourceMode = .cached
            applyMiningResult(refreshExistingFlags(cached), isDomainPack: true)
            return
        }

        let prompt = GlossaryAiEngine.buildDomainPackPrompt(brief: brief, targetLanguage: target, existingEntries: existing, uiLocale: localeCode)
        do {
            let rawText = try await executeAiPrompt(prompt, subject: "Domain Glossary Pack", targetLanguage: target)
            try Task.checkCancellation()
            if let parsed = GlossaryAiEngine.parseTermCandidates(from: rawText, existingEntries: existing, sourceMode: .ai) {
                applyMiningResult(parsed, isDomainPack: true)
                if !effectiveDemoMode, let encoded = GlossaryAiEngine.encodeCache(parsed) {
                    try? await store?.client.setTranslationCache(key: key, contentJson: encoded)
                }
            } else {
                let fallback = GlossaryAiEngine.demoDomainPack(brief: brief, targetLanguage: target, existingEntries: existing, localeCode: localeCode)
                applyMiningResult(fallback, isDomainPack: true)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiErrorMessage = error.localizedDescription
        }
    }

    // MARK: - Conflict & Hygiene Audit

    func triggerAudit(withAi: Bool) {
        aiErrorMessage = nil
        let base = GlossaryAiEngine.auditDeterministically(entries: glossaryStore.entries, localeCode: localeCode)
        aiAuditReport = base
        guard withAi, isAiEnabled, !(effectiveDemoMode && !(store?.isConnected ?? false)), !glossaryStore.entries.isEmpty else {
            return
        }
        aiTask?.cancel()
        aiTask = Task { @MainActor in
            isRunningAiAudit = true
            defer { isRunningAiAudit = false }
            let prompt = GlossaryAiEngine.buildAiAuditPrompt(entries: glossaryStore.entries, deterministicReport: base, uiLocale: localeCode)
            do {
                let raw = try await executeAiPrompt(prompt, subject: "Glossary Audit", targetLanguage: aiTargetLanguage)
                try Task.checkCancellation()
                aiAuditReport = GlossaryAiEngine.mergeAiAuditEnrichment(raw: raw, baseReport: base, entries: glossaryStore.entries)
            } catch {
                guard !Task.isCancelled else { return }
                aiErrorMessage = error.localizedDescription
            }
        }
    }

    func applyAutoFix(issue: GlossaryAuditIssue) {
        let fixed = performFix(for: issue)
        if fixed > 0 {
            triggerAudit(withAi: false)
            syncCandidateExistingFlags()
            showTransientFeedback(aiLF("glossary_ai.feedback.autofixed", Int64(fixed)))
        }
    }

    func applyAllAutoFixes() {
        guard let issues = aiAuditReport?.issues else { return }
        var total = 0
        for issue in issues where issue.canAutoFix {
            total += performFix(for: issue)
        }
        if total > 0 {
            triggerAudit(withAi: false)
            syncCandidateExistingFlags()
            showTransientFeedback(aiLF("glossary_ai.feedback.autofixed", Int64(total)))
        }
    }

    private func performFix(for issue: GlossaryAuditIssue) -> Int {
        switch issue.kind {
        case .duplicateSource:
            let idsToDrop = Array(issue.affectedEntryIds.dropFirst())
            for id in idsToDrop { glossaryStore.deleteEntry(id: id) }
            return idsToDrop.count
        case .emptyTarget:
            var count = 0
            for id in issue.affectedEntryIds {
                if let entry = glossaryStore.entries.first(where: { $0.id == id }) {
                    glossaryStore.updateEntry(id: id, source: entry.source, target: "", preserveOriginal: true, note: entry.note)
                    count += 1
                }
            }
            return count
        case .genericStopword:
            var count = 0
            for id in issue.affectedEntryIds {
                if let entry = glossaryStore.entries.first(where: { $0.id == id }), entry.isEnabled {
                    glossaryStore.toggleEntry(id: id)
                    count += 1
                }
            }
            return count
        case .substringMasking, .inconsistentCase, .literalDrift:
            return 0
        }
    }

    // MARK: - Candidate Import & Sync

    func importSingleCandidate(_ candidate: GlossaryTermCandidate) {
        importCandidateBatch([candidate])
    }

    func importCandidateBatch(_ candidates: [GlossaryTermCandidate]) {
        var added = 0
        for c in candidates {
            let ok = glossaryStore.addEntry(
                source: c.source,
                target: c.effectivePreserveOriginal ? "" : c.suggestedTarget,
                preserveOriginal: c.effectivePreserveOriginal,
                note: c.rationale
            )
            if ok {
                added += 1
                selectedCandidateIds.remove(c.id)
            }
        }
        if added > 0 {
            syncCandidateExistingFlags()
            refreshAuditIfVisible()
            showTransientFeedback(aiLF("glossary_ai.feedback.imported_count", Int64(added)))
        }
    }

    private func applyMiningResult(_ result: GlossaryMiningResult, isDomainPack: Bool) {
        if isDomainPack {
            aiDomainPackResult = result
        } else {
            aiMinedResult = result
        }
        let freshIds = result.candidates.filter { !$0.alreadyInGlossary }.map(\.id)
        selectedCandidateIds.formUnion(freshIds)
    }

    private func refreshExistingFlags(_ result: GlossaryMiningResult) -> GlossaryMiningResult {
        let existingKeys = Set(glossaryStore.entries.map { $0.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        var updated = result
        updated.candidates = result.candidates.map { c in
            var copy = c
            copy.alreadyInGlossary = existingKeys.contains(c.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            return copy
        }
        return updated
    }

    func syncCandidateExistingFlags() {
        if let mined = aiMinedResult { aiMinedResult = refreshExistingFlags(mined) }
        if let pack = aiDomainPackResult { aiDomainPackResult = refreshExistingFlags(pack) }
    }

    func refreshAuditIfVisible() {
        if showAiDrawer && aiDrawerTab == .audit {
            triggerAudit(withAi: false)
        }
    }

    // MARK: - JSON Portability

    func copyEntriesAsJson() {
        guard let json = GlossaryAiEngine.exportEntriesJson(glossaryStore.entries) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(json, forType: .string)
        showTransientFeedback(aiLF("glossary_ai.feedback.json_copied", Int64(glossaryStore.entries.count)))
    }

    func exportEntriesToJsonFile() {
        guard let json = GlossaryAiEngine.exportEntriesJson(glossaryStore.entries) else { return }
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "plume-glossary.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Data(json.utf8).write(to: url, options: .atomic)
            showTransientFeedback(aiLF("glossary_ai.feedback.json_exported", Int64(glossaryStore.entries.count), url.lastPathComponent))
        } catch {
            aiErrorMessage = aiLF("glossary_ai.error.io_failed", error.localizedDescription)
        }
    }

    func importEntriesFromJsonFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            guard let decoded = GlossaryAiEngine.decodeEntriesJson(data) else {
                aiErrorMessage = aiL("glossary_ai.error.json_invalid")
                return
            }
            let existingKeys = Set(glossaryStore.entries.map { $0.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
            var added = 0
            var updated = 0
            for item in decoded {
                let key = item.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let existed = existingKeys.contains(key)
                if glossaryStore.addEntry(source: item.source, target: item.target, preserveOriginal: item.effectivePreserveOriginal, note: item.note) {
                    if existed { updated += 1 } else { added += 1 }
                }
            }
            syncCandidateExistingFlags()
            refreshAuditIfVisible()
            showTransientFeedback(aiLF("glossary_ai.feedback.json_imported", Int64(added), Int64(updated)))
        } catch {
            aiErrorMessage = aiLF("glossary_ai.error.io_failed", error.localizedDescription)
        }
    }

    // MARK: - Responses API Execution Helper

    private func executeAiPrompt(
        _ prompt: String,
        subject: String,
        targetLanguage: TranslationTargetLanguage
    ) async throws -> String {
        guard let store else {
            throw NSError(domain: "GlossaryAi", code: -1, userInfo: [NSLocalizedDescriptionKey: aiL("glossary_ai.disabled.banner")])
        }
        if let anchorId = activeMessageContext?.messageId ?? store.selectedMessageId ?? store.messages.first?.id {
            let reply = try await store.client.aiDraftReply(
                messageId: anchorId,
                instruction: prompt,
                outputLanguage: targetLanguage.aiLanguageCode
            )
            return reply.body
        }
        let completed = try await store.client.aiCompleteText(
            system: subject,
            prompt: prompt,
            scenario: "analysis",
            outputLanguage: targetLanguage.aiLanguageCode,
            responseFormat: "json",
            glossary: nil
        )
        return completed.text
    }
}
