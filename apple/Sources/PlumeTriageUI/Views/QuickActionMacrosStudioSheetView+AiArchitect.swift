import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension QuickActionMacrosStudioSheetView {
    var isDemoActive: Bool {
        store.isQuickMacroDemoActive || CommandLine.arguments.contains("--demo")
    }

    var existingLabelNames: [String] {
        store.labels.map(\.name)
    }

    func aiText(_ key: String) -> String {
        QuickMacroAiL10n.string(key, localeCode: localeCode)
    }

    func initializeAiAuditLanguage() {
        aiAuditLanguage = QuickMacroAiL10n.isChineseLocale(localeCode) ? .zhHans : .en
    }

    var aiHeaderPills: some View {
        HStack(spacing: 6) {
            Button {
                showAiArchitectSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 11, weight: .semibold))
                    Text(aiText("macro_ai.entry.architect"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentAi)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .help(aiText("macro_ai.entry.architect_help"))

            Button {
                toggleAiAuditDrawer()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                    Text(aiText("macro_ai.entry.audit"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                .foregroundStyle(showAiAuditDrawer ? palette.inkOnAccent : palette.accentAi)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: showAiAuditDrawer ? .primary : .secondary, compact: true))
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .help(aiText("macro_ai.entry.audit_help"))
        }
    }

    var aiAuditorDrawerSection: some View {
        QuickMacroAiAuditorDrawerView(
            localeCode: localeCode,
            isDemoActive: isDemoActive,
            isAiEnabled: store.settings.ai.enabled,
            targetLanguage: $aiAuditLanguage,
            showSecondarySummary: $showSecondaryAuditSummary,
            report: aiAuditReport,
            isLoading: isRunningAiAudit,
            errorMessage: aiAuditError,
            copiedPlaybook: copiedPlaybookFeedback,
            onRefresh: { scheduleAiAudit(forceRefresh: true) },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiAuditDrawer = false
                }
            },
            onApplyAutoFix: { patch in
                applyAutoFixPatch(patch)
            },
            onApplySuggestedName: { suggested in
                applySuggestedMacroName(suggested)
            },
            onCopyPlaybook: {
                copyBilingualPlaybook()
            },
            onOpenAiSettings: {
                openAiSettingsFromMacroStudio()
            }
        )
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }

    var aiArchitectSheetContent: some View {
        QuickMacroAiArchitectSheetView(
            store: store,
            localeCode: localeCode,
            isDemoActive: isDemoActive,
            onLoadIntoEditor: { compiled in
                loadCompiledMacroIntoEditor(compiled)
            },
            onSaveMacro: { compiled in
                saveCompiledMacroDirectly(compiled)
            },
            onOpenAiSettings: {
                openAiSettingsFromMacroStudio()
            }
        )
    }

    func toggleAiAuditDrawer() {
        let opening = !showAiAuditDrawer
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiAuditDrawer = opening
        }
        if opening {
            scheduleAiAudit(forceRefresh: false)
        }
    }

    func scheduleAiAudit(forceRefresh: Bool) {
        aiAuditTask?.cancel()
        aiAuditTask = Task {
            await runAiAudit(forceRefresh: forceRefresh)
        }
    }

    func runAiAudit(forceRefresh: Bool) async {
        aiAuditError = nil
        let cacheKey = QuickMacroAiEngine.auditCacheKey(
            draft: draft,
            allMacros: macros,
            existingLabels: existingLabelNames,
            targetLanguage: aiAuditLanguage,
            localeCode: localeCode
        )

        if !forceRefresh,
           !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = QuickMacroAiEngine.decodeCache(QuickMacroAuditReport.self, from: cachedJson),
           (cached.sourceMode == .ai || !store.settings.ai.enabled) {
            cached.fromCache = true
            aiAuditReport = cached
            return
        }

        guard !Task.isCancelled else { return }

        if isDemoActive {
            aiAuditReport = QuickMacroAiEngine.demoAuditReport(
                draft: draft,
                allMacros: macros,
                existingLabels: existingLabelNames,
                targetLanguage: aiAuditLanguage,
                localeCode: localeCode
            )
            return
        }

        let baseline = QuickMacroAiEngine.auditDeterministically(
            draft: draft,
            allMacros: macros,
            existingLabels: existingLabelNames,
            targetLanguage: aiAuditLanguage,
            localeCode: localeCode
        )

        if store.settings.ai.enabled {
            isRunningAiAudit = true
            defer { isRunningAiAudit = false }

            let prompt = QuickMacroAiEngine.buildAuditPrompt(
                draft: draft,
                allMacros: macros,
                existingLabels: existingLabelNames,
                targetLanguage: aiAuditLanguage,
                uiLocale: localeCode
            )

            do {
                let rawResponse: String
                if let anchorId = store.selectedMessageId ?? store.messages.first?.id, !anchorId.isEmpty {
                    let reply = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: aiAuditLanguage.aiLanguageCode
                    )
                    rawResponse = reply.body
                } else {
                    let completed = try await store.client.aiCompleteText(
                        system: "Plume Quick Action Macro Suite Audit",
                        prompt: prompt,
                        scenario: "analysis",
                        outputLanguage: aiAuditLanguage.aiLanguageCode,
                        responseFormat: "json",
                        glossary: nil
                    )
                    rawResponse = completed.text
                }

                guard !Task.isCancelled else { return }

                let enriched = QuickMacroAiEngine.parseAuditEnrichment(
                    from: rawResponse,
                    baseline: baseline,
                    draft: draft,
                    localeCode: localeCode
                )
                aiAuditReport = enriched
                if let encoded = QuickMacroAiEngine.encodeCache(enriched) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiAuditError = error.localizedDescription
            }
        }

        aiAuditReport = baseline
    }

    func applyAutoFixPatch(_ patch: QuickMacroAutoFixPatch) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            draft.steps = patch.patchedSteps
            if let patchedName = patch.patchedName?.trimmingCharacters(in: .whitespacesAndNewlines),
               !patchedName.isEmpty {
                draft.name = patchedName
            }
        }
        store.showActionToast(
            QuickMacroAiL10n.format("macro_ai.drawer.fix_applied_toast", localeCode: localeCode, patch.label)
        )
        if showAiAuditDrawer {
            scheduleAiAudit(forceRefresh: true)
        }
    }

    func applySuggestedMacroName(_ suggested: String) {
        let trimmed = suggested.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        draft.name = trimmed
        store.showActionToast(
            QuickMacroAiL10n.format("macro_ai.drawer.name_applied_toast", localeCode: localeCode, trimmed)
        )
    }

    func loadCompiledMacroIntoEditor(_ compiled: QuickActionMacro) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isCreatingNew = true
            selectedMacroId = nil
            draft = compiled
        }
        store.showActionToast(
            QuickMacroAiL10n.format("macro_ai.architect.loaded_toast", localeCode: localeCode, compiled.name)
        )
        if showAiAuditDrawer {
            scheduleAiAudit(forceRefresh: false)
        }
    }

    func saveCompiledMacroDirectly(_ compiled: QuickActionMacro) {
        let result = store.saveQuickMacro(compiled)
        guard result.isValid else { return }
        isCreatingNew = false
        selectedMacroId = compiled.id
        if let saved = store.quickActionMacros.first(where: { $0.id == compiled.id }) {
            draft = saved
        } else {
            draft = compiled
        }
    }

    func copyBilingualPlaybook() {
        let markdown = QuickMacroAiEngine.buildBilingualPlaybookMarkdown(
            macros: macros,
            targetLanguage: aiAuditLanguage,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        copiedPlaybookFeedback = true
        store.showActionToast(aiText("macro_ai.drawer.playbook_toast"))
        playbookCopyTask?.cancel()
        playbookCopyTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            copiedPlaybookFeedback = false
        }
    }

    func openAiSettingsFromMacroStudio() {
        showAiArchitectSheet = false
        store.selectedSettingsTab = .ai
        dismiss()
        openSettings()
    }
}
