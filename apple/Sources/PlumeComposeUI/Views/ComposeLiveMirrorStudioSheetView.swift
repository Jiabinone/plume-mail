import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Plume Atelier Studio Sheet for paragraph-aligned bilingual mirror drafting,
/// dirty-only incremental syncing, per-paragraph locking, and glossary/numeric fact guards.
package struct ComposeLiveMirrorStudioSheetView: View {
    @Bindable package var store: AppStore
    package let onDraftMutated: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var snapshot: ComposeMirrorSessionSnapshot
    @State private var applyMode: ComposeMirrorApplyMode = .targetOnly
    @State private var isSyncing: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copiedFeedback: Bool = false
    @State private var voiceSummary: ComposeMirrorVoiceSummary? = nil
    @State private var syncTask: Task<Void, Never>? = nil
    @State private var autoSyncTask: Task<Void, Never>? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil

    package init(store: AppStore, onDraftMutated: @escaping () -> Void) {
        self.store = store
        self.onDraftMutated = onDraftMutated
        let demoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        let seeded = ComposeLiveMirrorEngine.seedSession(
            sessionId: store.composeState.sessionId,
            subject: store.composeState.subject,
            body: store.composeState.body,
            signature: store.activeComposeSignature,
            suggestedTarget: store.composeState.suggestedTranslateLanguage,
            localeCode: store.effectiveLocaleCode,
            isDemo: demoActive
        )
        _snapshot = State(initialValue: seeded)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool { store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint }

    private func l(_ key: String) -> String { ComposeLiveMirrorL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeLiveMirrorL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                controlsStrip
                fidelitySummaryStrip
                statusBannerStack
                if snapshot.syncSubject {
                    subjectSplitRow
                }
                paragraphWorkspace
            }
            .padding(PlumeMetrics.space4)
            .background(palette.canvasDetail)
            SettingsFooterBar { footerContent }
        }
        .frame(minWidth: 880, idealWidth: 980, minHeight: 600, idealHeight: 680)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            voiceSummary = ComposeLiveMirrorEngine.loadActiveVoiceSummary(
                targetLanguage: snapshot.targetLanguage,
                isDemo: isDemoActive,
                localeCode: localeCode
            )
            reauditAllParagraphs()
            if isDemoActive && snapshot.dirtyCount > 0 && snapshot.paragraphs.allSatisfy({ $0.targetText.isEmpty }) {
                triggerDirtySync()
            }
        }
        .onChange(of: snapshot.targetLanguage) { _, newLang in
            handleLanguageOrRegisterChange(newTargetLanguage: newLang)
        }
        .onChange(of: snapshot.register) { _, _ in
            handleLanguageOrRegisterChange(newTargetLanguage: snapshot.targetLanguage)
        }
        .onChange(of: snapshot.autoSyncEnabled) { _, enabled in
            persistSnapshot()
            if enabled && snapshot.dirtyCount > 0 {
                scheduleAutoSyncDebounce()
            } else if !enabled {
                autoSyncTask?.cancel()
            }
        }
        .onDisappear {
            autoSyncTask?.cancel()
            syncTask?.cancel()
            feedbackTask?.cancel()
            persistSnapshot()
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "rectangle.split.2x1")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("mirror.sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(l("mirror.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let voiceSummary {
                pillBadge(
                    lf("mirror.badge.voice_fmt", voiceSummary.profileName),
                    icon: "waveform.path.ecg",
                    fg: palette.accentAi,
                    bg: palette.accentAiSoft
                )
            }

            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            pillBadge(
                glossaryCount > 0 ? lf("mirror.badge.glossary_fmt", Int64(glossaryCount)) : l("mirror.badge.glossary_none"),
                icon: glossaryCount > 0 ? "lock.doc" : "doc.text",
                fg: glossaryCount > 0 ? palette.accentPrimary : palette.inkSecondary,
                bg: glossaryCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle
            )

            modePill

            Button {
                reseedFromComposeDraft()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l("mirror.controls.reseed"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .help(l("mirror.controls.reseed_help"))

            Button(l("mirror.sheet.done")) {
                persistSnapshot()
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private var modePill: some View {
        if isAiEnabled && !isCloudBlockedByPrivacy {
            let text = isLocalEndpoint
                ? lf("mirror.badge.live_local_fmt", endpointHost)
                : lf("mirror.badge.live_cloud_fmt", endpointHost)
            pillBadge(
                text,
                icon: "sparkles",
                fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft
            )
        } else if isDemoActive {
            pillBadge(l("mirror.badge.demo"), icon: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
        } else {
            pillBadge(l("mirror.badge.ai_off"), icon: "bolt.slash", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    private var controlsStrip: some View {
        HStack(spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 3) {
                Text(l("mirror.controls.target_lang")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                Picker("", selection: $snapshot.targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in Text(lang.nativeName).tag(lang) }
                }
                .labelsHidden().controlSize(.small).frame(width: 150, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("mirror.controls.register")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                Picker("", selection: $snapshot.register) {
                    ForEach(ComposeMirrorRegister.allCases) { reg in Text(reg.localizedTitle(localeCode: localeCode)).tag(reg) }
                }
                .labelsHidden().controlSize(.small).frame(width: 176, alignment: .leading)
            }

            Toggle(l("mirror.controls.auto_sync"), isOn: $snapshot.autoSyncEnabled)
                .toggleStyle(.checkbox).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)

            Toggle(l("mirror.controls.sync_subject"), isOn: $snapshot.syncSubject)
                .toggleStyle(.checkbox).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)

            Spacer(minLength: PlumeMetrics.space2)

            let dirty = snapshot.dirtyCount
            Button { triggerDirtySync() } label: {
                HStack(spacing: 5) {
                    if isSyncing { ProgressView().controlSize(.mini) }
                    else { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 11, weight: .semibold)) }
                    Text(isSyncing ? l("mirror.controls.syncing") : (dirty > 0 ? lf("mirror.controls.sync_dirty_fmt", Int64(dirty)) : l("mirror.controls.sync_all_clean")))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isSyncing || dirty == 0)
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var fidelitySummaryStrip: some View {
        HStack(spacing: 6) {
            let dirty = snapshot.dirtyCount
            pillBadge(dirty > 0 ? lf("mirror.strip.dirty_fmt", Int64(dirty)) : l("mirror.strip.clean"), icon: dirty > 0 ? "pencil.circle.fill" : "checkmark.circle.fill", fg: dirty > 0 ? palette.accentWarning : palette.accentSuccess, bg: dirty > 0 ? palette.accentWarningSoft : palette.accentSuccessSoft)

            if snapshot.lockedCount > 0 {
                pillBadge(lf("mirror.strip.locked_fmt", Int64(snapshot.lockedCount)), icon: "lock.fill", fg: palette.accentAi, bg: palette.accentAiSoft)
            }
            if snapshot.matchedGlossaryCount > 0 {
                pillBadge(lf("mirror.strip.glossary_hits_fmt", Int64(snapshot.matchedGlossaryCount)), icon: "lock.doc", fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            }
            if snapshot.missingGlossaryCount > 0 {
                pillBadge(lf("mirror.strip.glossary_missing_fmt", Int64(snapshot.missingGlossaryCount)), icon: "exclamationmark.circle", fg: palette.accentWarning, bg: palette.accentWarningSoft)
            }

            let factWarnings = snapshot.factWarningCount
            pillBadge(factWarnings == 0 ? l("mirror.strip.fact_pass") : lf("mirror.strip.fact_warn_fmt", Int64(factWarnings)), icon: factWarnings == 0 ? "checkmark.seal.fill" : "exclamationmark.triangle.fill", fg: factWarnings == 0 ? palette.accentSuccess : palette.accentDanger, bg: factWarnings == 0 ? palette.accentSuccessSoft : palette.accentDangerSoft)

            Spacer(minLength: 0)
            if let syncedAt = snapshot.lastSyncedAt {
                Text(lf("mirror.strip.last_synced_fmt", syncedAt.formatted(date: .omitted, time: .shortened))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            }
        }
    }

    @ViewBuilder
    private var statusBannerStack: some View {
        if isCloudBlockedByPrivacy {
            inlineBanner(l("mirror.banner.privacy_blocked"), icon: "lock.shield", fg: palette.accentWarning, bg: palette.accentWarningSoft)
        } else if !isAiEnabled && !isDemoActive {
            inlineBanner(l("mirror.banner.ai_disabled"), icon: "info.circle", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
        if let errorMessage, !errorMessage.isEmpty {
            inlineBanner(errorMessage, icon: "exclamationmark.triangle.fill", fg: palette.accentDanger, bg: palette.accentDangerSoft)
        }
    }

    private func inlineBanner(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.caption).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(fg).padding(.horizontal, 10).padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg))
    }

    private var subjectSplitRow: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Text(l("mirror.subject.label")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary).frame(width: 56, alignment: .leading)

            TextField("", text: Binding(
                get: { snapshot.sourceSubject },
                set: { newVal in
                    snapshot.sourceSubject = newVal
                    persistSnapshot()
                    if snapshot.autoSyncEnabled { scheduleAutoSyncDebounce() }
                }
            ), prompt: Text(l("mirror.subject.source_placeholder")).foregroundStyle(palette.inkTertiary))
            .textFieldStyle(.plain).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(snapshot.isSubjectDirty ? palette.accentWarning.opacity(0.45) : palette.borderSubtle, lineWidth: 1))

            Image(systemName: "arrow.right").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)

            TextField("", text: Binding(
                get: { snapshot.targetSubject },
                set: { snapshot.targetSubject = $0; persistSnapshot() }
            ), prompt: Text(l("mirror.subject.target_placeholder")).foregroundStyle(palette.inkTertiary))
            .textFieldStyle(.plain).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.canvasList))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var paragraphWorkspace: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                ForEach(snapshot.paragraphs) { paragraph in
                    ComposeLiveMirrorParagraphRowView(
                        paragraph: paragraph, targetLanguage: snapshot.targetLanguage,
                        canDelete: snapshot.paragraphs.count > 1, localeCode: localeCode,
                        onSourceChanged: { updateSourceText(id: paragraph.id, text: $0) },
                        onTargetChanged: { updateTargetText(id: paragraph.id, text: $0) },
                        onRetranslate: { triggerSingleParagraphSync(id: paragraph.id) },
                        onToggleLock: { toggleLock(id: paragraph.id) },
                        onDelete: { deleteParagraph(id: paragraph.id) }
                    )
                }

                Button { addParagraph() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus.circle.fill").font(.system(size: 11.5, weight: .semibold))
                        Text(l("mirror.row.add_paragraph"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).padding(.top, 2)
            }
            .padding(.vertical, 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footerContent: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(l("mirror.footer.apply_mode")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)

            Picker("", selection: $applyMode) {
                ForEach(ComposeMirrorApplyMode.allCases) { mode in Text(mode.localizedTitle(localeCode: localeCode)).tag(mode) }
            }
            .pickerStyle(.segmented).labelsHidden().controlSize(.small).frame(maxWidth: 340)

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                copyBilingualMarkdown()
            } label: {
                Text(copiedFeedback ? l("mirror.footer.copied") : l("mirror.footer.copy_markdown"))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button(l("mirror.footer.apply_draft")) {
                applyToComposeDraft()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(snapshot.paragraphs.allSatisfy {
                $0.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && $0.targetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            })
        }
    }

    // MARK: - Paragraph Mutations & Sync Pipeline

    private func updateSourceText(id: UUID, text: String) {
        guard let idx = snapshot.paragraphs.firstIndex(where: { $0.id == id }) else { return }
        snapshot.paragraphs[idx].sourceText = text
        snapshot.paragraphs[idx].errorMessage = nil
        reauditParagraph(at: idx)
        persistSnapshot()
        if snapshot.autoSyncEnabled {
            scheduleAutoSyncDebounce()
        }
    }

    private func updateTargetText(id: UUID, text: String) {
        guard let idx = snapshot.paragraphs.firstIndex(where: { $0.id == id }) else { return }
        guard !snapshot.paragraphs[idx].isLocked else { return }
        snapshot.paragraphs[idx].targetText = text
        snapshot.paragraphs[idx].isManuallyEdited = true
        snapshot.paragraphs[idx].errorMessage = nil
        reauditParagraph(at: idx)
        persistSnapshot()
    }

    private func toggleLock(id: UUID) {
        guard let idx = snapshot.paragraphs.firstIndex(where: { $0.id == id }) else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            snapshot.paragraphs[idx].isLocked.toggle()
        }
        persistSnapshot()
    }

    private func addParagraph() {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            let nextIndex = snapshot.paragraphs.count + 1
            snapshot.paragraphs.append(ComposeMirrorParagraph(index: nextIndex, sourceText: "", targetText: ""))
        }
        persistSnapshot()
    }

    private func deleteParagraph(id: UUID) {
        guard snapshot.paragraphs.count > 1 else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            snapshot.paragraphs.removeAll { $0.id == id }
            reindexParagraphs()
        }
        persistSnapshot()
    }

    private func reindexParagraphs() {
        for idx in snapshot.paragraphs.indices {
            snapshot.paragraphs[idx].index = idx + 1
        }
    }

    private func handleLanguageOrRegisterChange(newTargetLanguage: TranslationTargetLanguage) {
        voiceSummary = ComposeLiveMirrorEngine.loadActiveVoiceSummary(
            targetLanguage: newTargetLanguage,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        // Clear sync hashes only on UNLOCKED paragraphs so locked paragraphs remain untouched verbatim.
        snapshot.lastSyncedSubjectHash = nil
        for idx in snapshot.paragraphs.indices where !snapshot.paragraphs[idx].isLocked {
            snapshot.paragraphs[idx].lastSyncedSourceHash = nil
            snapshot.paragraphs[idx].isManuallyEdited = false
            snapshot.paragraphs[idx].errorMessage = nil
        }
        reauditAllParagraphs()
        persistSnapshot()
    }

    private func reseedFromComposeDraft() {
        autoSyncTask?.cancel()
        syncTask?.cancel()
        let fresh = ComposeLiveMirrorEngine.seedSession(
            sessionId: store.composeState.sessionId,
            subject: store.composeState.subject,
            body: store.composeState.body,
            signature: store.activeComposeSignature,
            suggestedTarget: snapshot.targetLanguage,
            localeCode: localeCode,
            isDemo: isDemoActive,
            forceReseed: true
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            snapshot = fresh
        }
        reauditAllParagraphs()
        persistSnapshot()
    }

    private func scheduleAutoSyncDebounce() {
        autoSyncTask?.cancel()
        autoSyncTask = Task {
            try? await Task.sleep(for: .milliseconds(1400))
            guard !Task.isCancelled, snapshot.autoSyncEnabled, snapshot.dirtyCount > 0 else { return }
            await runSync(paragraphIds: nil)
        }
    }

    private func triggerDirtySync() {
        autoSyncTask?.cancel()
        syncTask?.cancel()
        syncTask = Task { await runSync(paragraphIds: nil) }
    }

    private func triggerSingleParagraphSync(id: UUID) {
        autoSyncTask?.cancel()
        syncTask?.cancel()
        syncTask = Task { await runSync(paragraphIds: [id]) }
    }

    @MainActor
    private func runSync(paragraphIds: Set<UUID>?) async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossary = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        let targetParagraphs: [ComposeMirrorParagraph]
        let syncSubjectFlag: Bool
        if let paragraphIds {
            targetParagraphs = snapshot.paragraphs.filter {
                paragraphIds.contains($0.id)
                    && !$0.isLocked
                    && !$0.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            syncSubjectFlag = false
        } else {
            targetParagraphs = snapshot.dirtyUnlockedParagraphs
            syncSubjectFlag = snapshot.isSubjectDirty
        }

        guard !targetParagraphs.isEmpty || syncSubjectFlag else {
            errorMessage = nil
            return
        }

        if !isAiEnabled || isCloudBlockedByPrivacy {
            if isDemoActive {
                applyDemoSync(targetParagraphs: targetParagraphs, syncSubjectFlag: syncSubjectFlag, glossary: glossary)
            } else {
                errorMessage = isCloudBlockedByPrivacy
                    ? l("mirror.banner.privacy_blocked")
                    : l("mirror.banner.ai_disabled")
            }
            return
        }

        errorMessage = nil
        isSyncing = true
        let targetIds = Set(targetParagraphs.map(\.id))
        let sourceHashSnapshot = Dictionary(uniqueKeysWithValues: targetParagraphs.map {
            ($0.id, ComposeLiveMirrorEngine.contentHash($0.sourceText))
        })
        let subjectHashSnapshot = syncSubjectFlag ? ComposeLiveMirrorEngine.contentHash(snapshot.sourceSubject) : nil

        for idx in snapshot.paragraphs.indices where targetIds.contains(snapshot.paragraphs[idx].id) {
            snapshot.paragraphs[idx].isTranslating = true
            snapshot.paragraphs[idx].errorMessage = nil
        }

        defer {
            isSyncing = false
            for idx in snapshot.paragraphs.indices {
                snapshot.paragraphs[idx].isTranslating = false
            }
        }

        let contextParagraphs = snapshot.paragraphs.filter { !targetIds.contains($0.id) }
        let prompt = ComposeLiveMirrorEngine.buildDirtySyncPrompt(
            targetLanguage: snapshot.targetLanguage,
            register: snapshot.register,
            subjectToSync: syncSubjectFlag ? snapshot.sourceSubject : nil,
            dirtyParagraphs: targetParagraphs,
            contextParagraphs: contextParagraphs,
            glossary: glossary,
            voiceSummary: voiceSummary,
            uiLocaleCode: localeCode
        )

        do {
            let response = try await store.client.aiCompleteText(
                system: prompt.system,
                prompt: prompt.user,
                scenario: "compose",
                outputLanguage: snapshot.targetLanguage.aiLanguageCode,
                responseFormat: nil,
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            guard !Task.isCancelled else { return }
            let parsed = ComposeLiveMirrorEngine.parseSegmentedResponse(
                response.text,
                expectedIndices: targetParagraphs.map(\.index),
                expectSubject: syncSubjectFlag
            )
            applyParsedSync(
                parsedSubject: parsed.subject,
                parsedSegments: parsed.segments,
                targetParagraphs: targetParagraphs,
                sourceHashSnapshot: sourceHashSnapshot,
                subjectHashSnapshot: subjectHashSnapshot,
                glossary: glossary
            )
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                applyDemoSync(targetParagraphs: targetParagraphs, syncSubjectFlag: syncSubjectFlag, glossary: glossary)
            } else {
                let errText = lf("mirror.error.sync_failed_fmt", error.localizedDescription)
                errorMessage = errText
                for idx in snapshot.paragraphs.indices where targetIds.contains(snapshot.paragraphs[idx].id) {
                    snapshot.paragraphs[idx].errorMessage = errText
                }
            }
        }
    }

    private func applyDemoSync(
        targetParagraphs: [ComposeMirrorParagraph],
        syncSubjectFlag: Bool,
        glossary: [TranslationGlossaryEntry]
    ) {
        let segments = targetParagraphs.map { ($0.index, $0.sourceText) }
        let sourceHashSnapshot = Dictionary(uniqueKeysWithValues: targetParagraphs.map {
            ($0.id, ComposeLiveMirrorEngine.contentHash($0.sourceText))
        })
        let subjectHashSnapshot = syncSubjectFlag ? ComposeLiveMirrorEngine.contentHash(snapshot.sourceSubject) : nil
        let demo = ComposeLiveMirrorEngine.demoTranslate(
            subject: syncSubjectFlag ? snapshot.sourceSubject : nil,
            segments: segments,
            target: snapshot.targetLanguage,
            register: snapshot.register,
            glossary: glossary,
            localeCode: localeCode
        )
        applyParsedSync(
            parsedSubject: demo.subject,
            parsedSegments: demo.segments,
            targetParagraphs: targetParagraphs,
            sourceHashSnapshot: sourceHashSnapshot,
            subjectHashSnapshot: subjectHashSnapshot,
            glossary: glossary
        )
    }

    private func applyParsedSync(
        parsedSubject: String?,
        parsedSegments: [Int: String],
        targetParagraphs: [ComposeMirrorParagraph],
        sourceHashSnapshot: [UUID: String],
        subjectHashSnapshot: String?,
        glossary: [TranslationGlossaryEntry]
    ) {
        if let parsedSubject, !parsedSubject.isEmpty, let subjectHashSnapshot {
            snapshot.targetSubject = parsedSubject
            snapshot.lastSyncedSubjectHash = subjectHashSnapshot
        }

        let idByIndex = Dictionary(uniqueKeysWithValues: targetParagraphs.map { ($0.index, $0.id) })
        for (segIndex, translatedText) in parsedSegments {
            guard let id = idByIndex[segIndex],
                  let idx = snapshot.paragraphs.firstIndex(where: { $0.id == id }),
                  !snapshot.paragraphs[idx].isLocked else {
                continue
            }
            snapshot.paragraphs[idx].targetText = translatedText
            snapshot.paragraphs[idx].lastSyncedSourceHash = sourceHashSnapshot[id]
            snapshot.paragraphs[idx].isManuallyEdited = false
            snapshot.paragraphs[idx].errorMessage = nil
            let audit = ComposeLiveMirrorEngine.auditParagraphFidelity(
                source: snapshot.paragraphs[idx].sourceText,
                target: translatedText,
                glossary: glossary,
                localeCode: localeCode
            )
            snapshot.paragraphs[idx].factWarnings = audit.factWarnings
            snapshot.paragraphs[idx].matchedGlossaryTerms = audit.matchedTerms
            snapshot.paragraphs[idx].missingGlossaryTerms = audit.missingTerms
        }
        snapshot.lastSyncedAt = Date()
        persistSnapshot()
    }

    private func reauditAllParagraphs() {
        for idx in snapshot.paragraphs.indices {
            reauditParagraph(at: idx)
        }
    }

    private func reauditParagraph(at idx: Int) {
        let glossary = TranslationGlossaryStore.shared.enabledEntries
        let audit = ComposeLiveMirrorEngine.auditParagraphFidelity(
            source: snapshot.paragraphs[idx].sourceText,
            target: snapshot.paragraphs[idx].targetText,
            glossary: glossary,
            localeCode: localeCode
        )
        snapshot.paragraphs[idx].factWarnings = audit.factWarnings
        snapshot.paragraphs[idx].matchedGlossaryTerms = audit.matchedTerms
        snapshot.paragraphs[idx].missingGlossaryTerms = audit.missingTerms
    }

    private func persistSnapshot() {
        ComposeLiveMirrorSessionCache.shared.save(snapshot)
    }

    private func copyBilingualMarkdown() {
        let markdown = ComposeLiveMirrorEngine.composeBilingualMarkdown(
            sourceSubject: snapshot.sourceSubject,
            targetSubject: snapshot.targetSubject,
            paragraphs: snapshot.paragraphs,
            targetLanguage: snapshot.targetLanguage,
            localeCode: localeCode
        )
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(markdown, forType: .string)
        copiedFeedback = true
        feedbackTask?.cancel()
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled {
                copiedFeedback = false
            }
        }
    }

    private func applyToComposeDraft() {
        let assembled = ComposeLiveMirrorEngine.composeFinalBody(
            paragraphs: snapshot.paragraphs,
            mode: applyMode,
            localeCode: localeCode
        )
        guard !assembled.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        let rebuilt = ComposeSignatureHelper.rejoin(
            editableBody: assembled,
            trailingSignatureBlock: split.trailingSignatureBlock
        )

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.body = rebuilt
            if snapshot.syncSubject {
                let tgtSubj = snapshot.targetSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                let srcSubj = snapshot.sourceSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                if !tgtSubj.isEmpty {
                    store.composeState.subject = (applyMode == .targetOnly || srcSubj.isEmpty || srcSubj == tgtSubj)
                        ? tgtSubj
                        : "\(tgtSubj) / \(srcSubj)"
                }
            }
            onDraftMutated()
        }
        persistSnapshot()
        dismiss()
    }

    private func pillBadge(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule(style: .continuous).fill(bg))
    }
}
