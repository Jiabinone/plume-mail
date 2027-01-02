import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// 3-tab Atelier Studio Sheet (`780×640`) for Compose Cross-Inbox Bilingual RAG Grounding,
/// Prior-Commitment Consistency Audit, and Evidence-Grounded Bilingual Paragraph Drafting.
package struct ComposeRagGroundingStudioSheetView: View {
    @Bindable package var store: AppStore
    package let hasUndoSnapshot: Bool
    package let onInsertAtEnd: (String) -> Void
    package let onReplaceDraftBody: (String) -> Void
    package let onUndoLastInsert: () -> Void
    package let onLoadDemoDraft: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette

    @State private var selectedTab: ComposeRagStudioTab = .evidence
    @State private var searchQuery: String = ""
    @State private var queryChips: [ComposeRagQueryChip] = []
    @State private var evidenceItems: [ComposeRagEvidenceItem] = []
    @State private var askSummaryAnswer: String? = nil
    @State private var isSearching: Bool = false
    @State private var searchError: String? = nil
    @State private var searchTask: Task<Void, Never>? = nil

    @State private var targetLanguage: TranslationTargetLanguage
    @State private var draftTone: ComposeRagDraftTone = .professional
    @State private var draftIntent: ComposeRagDraftIntent = .confirmWithCitation
    @State private var customNote: String = ""
    @State private var includeBackTranslation: Bool = true

    @State private var auditSnapshot = ComposeRagStreamSnapshot()
    @State private var draftSnapshot = ComposeRagStreamSnapshot()
    @State private var ownedStreamId: String? = nil
    @State private var ownedStreamTab: ComposeRagStudioTab? = nil
    @State private var awaitingStreamOwnershipTab: ComposeRagStudioTab? = nil
    @State private var isStreamingAudit: Bool = false
    @State private var isStreamingDraft: Bool = false
    @State private var isReasoningAudit: Bool = false
    @State private var isReasoningDraft: Bool = false
    @State private var demoStreamTask: Task<Void, Never>? = nil
    @State private var statusBanner: String? = nil
    @State private var copiedFlag: Bool = false

    private var hub: AiCompleteStreamHub { AiCompleteStreamHub.shared }
    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || CommandLine.arguments.contains("--demo") }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool { store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint }
    private var canRunAiStream: Bool { (isAiEnabled && !isCloudBlockedByPrivacy) || isDemoActive }
    private var pinnedEvidence: [ComposeRagEvidenceItem] { evidenceItems.filter(\.isPinned) }

    private var currentDraftSnapshot: ComposeRagDraftSnapshot {
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        return ComposeRagDraftSnapshot(
            to: store.composeState.to, cc: store.composeState.cc,
            subject: store.composeState.subject, body: split.editableBody,
            suggestedTargetLanguage: store.composeState.suggestedTranslateLanguage
        )
    }

    package init(
        store: AppStore,
        hasUndoSnapshot: Bool,
        onInsertAtEnd: @escaping (String) -> Void,
        onReplaceDraftBody: @escaping (String) -> Void,
        onUndoLastInsert: @escaping () -> Void,
        onLoadDemoDraft: (() -> Void)? = nil
    ) {
        self.store = store
        self.hasUndoSnapshot = hasUndoSnapshot
        self.onInsertAtEnd = onInsertAtEnd
        self.onReplaceDraftBody = onReplaceDraftBody
        self.onUndoLastInsert = onUndoLastInsert
        self.onLoadDemoDraft = onLoadDemoDraft

        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        let snapshot = ComposeRagDraftSnapshot(
            to: store.composeState.to, cc: store.composeState.cc,
            subject: store.composeState.subject, body: split.editableBody,
            suggestedTargetLanguage: store.composeState.suggestedTranslateLanguage
        )
        _targetLanguage = State(initialValue: ComposeRagGroundingEngine.resolveDefaultTargetLanguage(
            draft: snapshot, localeCode: store.effectiveLocaleCode
        ))
    }

    private func l(_ key: String) -> String { ComposeRagGroundingL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeRagGroundingL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                ComposeRagGroundingContextTabsView(
                    localeCode: localeCode,
                    draft: currentDraftSnapshot,
                    evidenceCount: evidenceItems.count,
                    pinnedCount: pinnedEvidence.count,
                    isDemoActive: isDemoActive,
                    selectedTab: $selectedTab,
                    onLoadDemoDraft: onLoadDemoDraft.map { loadAction in
                        {
                            loadAction()
                            refreshChipsAndInitialRecall()
                        }
                    }
                )
                if selectedTab != .evidence && !canRunAiStream { aiNoticeBanner }

                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        switch selectedTab {
                        case .evidence: evidenceTabView
                        case .consistencyAudit: consistencyAuditTabView
                        case .groundedDraft: groundedDraftTabView
                        }
                    }
                    .padding(.bottom, PlumeMetrics.space2)
                }
            }
            .padding(PlumeMetrics.space4)
            .background(palette.canvasDetail)

            SettingsFooterBar { footerContent }
        }
        .frame(minWidth: 740, idealWidth: 780, minHeight: 580, idealHeight: 640)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            refreshChipsAndInitialRecall()
        }
        .onChange(of: hub.activeStreamId) { _, newId in handleHubActiveStreamChanged(newId) }
        .onChange(of: hub.streamedText) { _, _ in syncFromOwnedHubIfActive() }
        .onChange(of: hub.reasoningText) { _, _ in syncFromOwnedHubIfActive() }
        .onChange(of: hub.isStreaming) { _, _ in syncFromOwnedHubIfActive() }
        .onChange(of: hub.errorMessage) { _, _ in syncFromOwnedHubIfActive() }
        .onDisappear { cleanupOnDisappear() }
    }

    // MARK: - Header & Notices

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "text.magnifyingglass")
                    .font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("rag.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("rag.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)

            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            pillBadge(
                glossaryCount > 0 ? lf("rag.badge.glossary_fmt", Int64(glossaryCount)) : l("rag.badge.glossary_none"),
                icon: glossaryCount > 0 ? "lock.doc" : "doc.text",
                fg: glossaryCount > 0 ? palette.accentPrimary : palette.inkSecondary,
                bg: glossaryCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle
            )
            aiModeBadge

            Button(l("rag.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled().keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var aiModeBadge: some View {
        let info: (String, String, Color, Color)
        if isAiEnabled && !isCloudBlockedByPrivacy {
            info = isLocalEndpoint
                ? (lf("rag.badge.local_ai_fmt", endpointHost), "desktopcomputer", palette.accentSuccess, palette.accentSuccessSoft)
                : (lf("rag.badge.cloud_ai_fmt", endpointHost), "sparkles", palette.accentAi, palette.accentAiSoft)
        } else if isDemoActive {
            info = (l("rag.badge.demo"), "play.circle.fill", palette.accentSuccess, palette.accentSuccessSoft)
        } else {
            info = (l("rag.badge.ai_off"), "bolt.slash", palette.inkSecondary, palette.surfaceSubtle)
        }
        return pillBadge(info.0, icon: info.1, fg: info.2, bg: info.3)
    }

    private func pillBadge(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).lineLimit(1)
        }
        .foregroundStyle(fg).padding(.horizontal, 8).padding(.vertical, 3.5).background(bg).clipShape(Capsule())
    }

    private var aiNoticeBanner: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat, accentBarColor: palette.accentWarning, tint: palette.accentWarning
        ) {
            HStack(spacing: 10) {
                Image(systemName: isCloudBlockedByPrivacy ? "lock.shield.fill" : "sparkles")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentWarning)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l(isCloudBlockedByPrivacy ? "rag.notice.privacy_title" : "rag.notice.ai_disabled_title"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(l(isCloudBlockedByPrivacy ? "rag.notice.privacy_subtitle" : "rag.notice.ai_disabled_subtitle"))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                }
                Spacer()
                PlumeSubtlePillButton(title: l("rag.action.open_ai_settings"), systemImage: "gearshape") {
                    store.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                }
            }
        }
    }

    // MARK: - Tab Views

    private var evidenceTabView: some View {
        ComposeRagGroundingEvidenceCardsView(
            localeCode: localeCode, searchQuery: $searchQuery, queryChips: queryChips,
            evidenceItems: evidenceItems, isSearching: isSearching, searchError: searchError,
            pinnedCount: pinnedEvidence.count, maxPinnedCount: ComposeRagGroundingEngine.maxPinnedEvidenceCount,
            askSummaryAnswer: askSummaryAnswer,
            onSearch: { runEvidenceRecall(query: $0) },
            onSelectChip: { chip in searchQuery = chip.query; runEvidenceRecall(query: chip.query) },
            onTogglePin: { togglePin(id: $0) },
            onTranslateEvidence: { translateEvidence(id: $0) },
            onInsertQuote: { item, includeTranslation in
                let quote = ComposeRagGroundingEngine.formatReferenceQuote(
                    for: item, includeTranslation: includeTranslation, localeCode: localeCode
                )
                onInsertAtEnd(quote)
                statusBanner = l("rag.status.inserted")
            }
        )
    }

    private var consistencyAuditTabView: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 11, leading: 12, bottom: 11, trailing: 12),
                elevation: .flat
            ) {
                HStack(spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("rag.audit.intro")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        if pinnedEvidence.isEmpty {
                            Text(l("rag.audit.no_pinned_subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning)
                        }
                    }
                    Spacer()
                    if pinnedEvidence.isEmpty {
                        PlumeSubtlePillButton(
                            title: l("rag.audit.go_evidence"), systemImage: "pin", prominentTint: palette.accentPrimary
                        ) { selectedTab = .evidence }
                    } else {
                        PlumeSubtlePillButton(
                            title: auditSnapshot.hasContent ? l("rag.audit.rerun") : l("rag.audit.run"),
                            systemImage: "checkmark.shield", prominentTint: palette.accentAi,
                            horizontalPadding: 12, isLoading: isStreamingAudit, isDisabled: !canRunAiStream
                        ) { startConsistencyAuditStream() }
                    }
                }
            }

            ComposeRagGroundingStreamPanelView(
                localeCode: localeCode, isStreaming: isStreamingAudit, isReasoningActive: isReasoningAudit,
                streamedText: auditSnapshot.text, reasoningText: auditSnapshot.reasoningText,
                ttftMs: auditSnapshot.ttftMs, elapsedMs: auditSnapshot.elapsedMs,
                charsPerSecond: auditSnapshot.charsPerSecond, glossaryInjectedCount: auditSnapshot.glossaryInjectedCount,
                isDemoStream: auditSnapshot.isDemo, wasCanceled: auditSnapshot.wasCanceled,
                errorMessage: auditSnapshot.errorMessage,
                emptyTitle: pinnedEvidence.isEmpty ? l("rag.audit.no_pinned_title") : l("rag.audit.empty_title"),
                emptySubtitle: pinnedEvidence.isEmpty ? l("rag.audit.no_pinned_subtitle") : l("rag.audit.empty_subtitle"),
                emptySystemImage: "checkmark.shield",
                onStop: { stopActiveStream() }, onRetry: { startConsistencyAuditStream() }
            )

            if !isStreamingAudit,
               let suggestion = ComposeRagGroundingEngine.extractAuditCorrectionSnippet(from: auditSnapshot.text) {
                HStack(spacing: PlumeMetrics.space2) {
                    PlumeSubtlePillButton(
                        title: l("rag.audit.append_fix"), systemImage: "text.insert", prominentTint: palette.accentPrimary
                    ) { onInsertAtEnd(suggestion); statusBanner = l("rag.status.inserted") }
                    PlumeSubtlePillButton(
                        title: copiedFlag ? l("rag.stream.copied") : l("rag.audit.copy_report"),
                        systemImage: copiedFlag ? "checkmark" : "doc.on.doc"
                    ) { copyTextToPasteboard(auditSnapshot.text) }
                    Spacer()
                }
            }
        }
    }

    private var groundedDraftTabView: some View {
        let extracted = ComposeRagGroundingEngine.parseGroundedDraftOutput(draftSnapshot.text)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            ComposeRagGroundingDraftControlsView(
                localeCode: localeCode, targetLanguage: $targetLanguage,
                draftTone: $draftTone, draftIntent: $draftIntent,
                customNote: $customNote, includeBackTranslation: $includeBackTranslation,
                hasPinnedEvidence: !pinnedEvidence.isEmpty, hasExistingDraft: draftSnapshot.hasContent,
                isStreaming: isStreamingDraft, canRunAiStream: canRunAiStream,
                onSelectEvidence: { selectedTab = .evidence }, onGenerate: { startGroundedDraftStream() }
            )

            ComposeRagGroundingStreamPanelView(
                localeCode: localeCode, isStreaming: isStreamingDraft, isReasoningActive: isReasoningDraft,
                streamedText: draftSnapshot.text, reasoningText: draftSnapshot.reasoningText,
                ttftMs: draftSnapshot.ttftMs, elapsedMs: draftSnapshot.elapsedMs,
                charsPerSecond: draftSnapshot.charsPerSecond, glossaryInjectedCount: draftSnapshot.glossaryInjectedCount,
                isDemoStream: draftSnapshot.isDemo, wasCanceled: draftSnapshot.wasCanceled,
                errorMessage: draftSnapshot.errorMessage,
                emptyTitle: pinnedEvidence.isEmpty ? l("rag.audit.no_pinned_title") : l("rag.draft.empty_title"),
                emptySubtitle: pinnedEvidence.isEmpty ? l("rag.audit.no_pinned_subtitle") : l("rag.draft.empty_subtitle"),
                emptySystemImage: "text.bubble",
                onStop: { stopActiveStream() }, onRetry: { startGroundedDraftStream() }
            )

            if !isStreamingDraft && extracted.hasTargetParagraph {
                ComposeRagGroundingExtractedDraftCardView(
                    localeCode: localeCode, extracted: extracted, copiedFlag: copiedFlag,
                    onInsertAtEnd: {
                        store.composeState.suggestedTranslateLanguage = targetLanguage
                        onInsertAtEnd(extracted.targetParagraph)
                        statusBanner = l("rag.status.inserted")
                    },
                    onReplaceBody: {
                        store.composeState.suggestedTranslateLanguage = targetLanguage
                        onReplaceDraftBody(extracted.targetParagraph)
                        statusBanner = l("rag.status.inserted")
                    },
                    onCopy: { copyTextToPasteboard(extracted.targetParagraph) }
                )
            }
        }
    }

    private var footerContent: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let statusBanner {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentSuccess)
                    Text(statusBanner).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
            }
            if hasUndoSnapshot {
                PlumeSubtlePillButton(title: l("rag.action.undo_last"), systemImage: "arrow.uturn.backward") {
                    onUndoLastInsert()
                    statusBanner = l("rag.status.undone")
                }
            }
            Spacer()
            Button(l("rag.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()
        }
    }

    // MARK: - Evidence Recall & Inline Translation

    private func refreshChipsAndInitialRecall() {
        let draft = currentDraftSnapshot
        queryChips = ComposeRagGroundingEngine.deriveQueryChips(from: draft, localeCode: localeCode)
        if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            searchQuery = ComposeRagGroundingEngine.defaultSearchQuery(from: draft, localeCode: localeCode)
        }
        runEvidenceRecall(query: searchQuery)
    }

    private func runEvidenceRecall(query: String) {
        let draft = currentDraftSnapshot
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveQuery = trimmed.isEmpty
            ? ComposeRagGroundingEngine.defaultSearchQuery(from: draft, localeCode: localeCode) : trimmed

        searchTask?.cancel()
        searchError = nil
        isSearching = true

        let existingPinned = Set(evidenceItems.filter(\.isPinned).map(\.messageId))
        let existingTranslations = Dictionary(uniqueKeysWithValues: evidenceItems.compactMap { item -> (String, String)? in
            guard let tr = item.translatedExcerpt, !tr.isEmpty else { return nil }
            return (item.messageId, tr)
        })

        if isDemoActive && (!isAiEnabled || isCloudBlockedByPrivacy) {
            let demoItems = ComposeRagGroundingEngine.demoEvidenceItems(for: draft, localeCode: localeCode)
            let localMerged = ComposeRagGroundingEngine.mergeAndRankEvidence(
                askCitations: [], searchHits: filterDemoStoreMessages(query: effectiveQuery),
                draft: draft, existingPinnedIds: existingPinned, localeCode: localeCode
            )
            let localIds = Set(localMerged.map(\.messageId))
            evidenceItems = (demoItems.filter { !localIds.contains($0.messageId) } + localMerged).map { item in
                var updated = item
                if !existingPinned.isEmpty { updated.isPinned = existingPinned.contains(item.messageId) }
                updated.translatedExcerpt = existingTranslations[item.messageId]
                return updated
            }
            askSummaryAnswer = nil
            isSearching = false
            return
        }

        let client = store.client
        let senderHint = ComposeRagGroundingEngine.primaryRecipientAddress(from: draft)
        let locale = localeCode
        let allowAskAi = isAiEnabled && !isCloudBlockedByPrivacy
        let demoFallback = isDemoActive

        searchTask = Task { @MainActor in
            async let askTask = Self.fetchAskInbox(
                client: client, allowAskAi: allowAskAi,
                query: effectiveQuery, locale: locale, sender: senderHint
            )
            async let searchHitsTask = Self.fetchSearchHits(client: client, query: effectiveQuery)
            let (askResult, searchHits) = await (askTask, searchHitsTask)
            guard !Task.isCancelled else { return }

            var ranked = ComposeRagGroundingEngine.mergeAndRankEvidence(
                askCitations: askResult?.citations ?? [], searchHits: searchHits,
                draft: draft, existingPinnedIds: existingPinned, localeCode: locale
            )
            if ranked.isEmpty && demoFallback {
                ranked = ComposeRagGroundingEngine.demoEvidenceItems(for: draft, localeCode: locale)
            }
            evidenceItems = ranked.map { item in
                var updated = item
                updated.translatedExcerpt = existingTranslations[item.messageId]
                return updated
            }
            let summary = askResult?.answer.trimmingCharacters(in: .whitespacesAndNewlines)
            askSummaryAnswer = (summary?.isEmpty == false) ? summary : nil
            isSearching = false
        }
    }

    private nonisolated static func fetchAskInbox(
        client: PlumeAPIClient, allowAskAi: Bool,
        query: String, locale: String, sender: String?
    ) async -> AiAskInboxConversationalResult? {
        guard allowAskAi else { return nil }
        return try? await client.aiAskInboxConversational(question: query, locale: locale, sender: sender)
    }

    private nonisolated static func fetchSearchHits(
        client: PlumeAPIClient, query: String
    ) async -> [MessageSummary] {
        (try? await client.searchMessages(query: query, limit: 20)) ?? []
    }

    private func filterDemoStoreMessages(query: String) -> [MessageSummary] {
        let tokens = query.lowercased().split(whereSeparator: { $0.isWhitespace || $0 == "," })
            .map(String.init).filter { $0.count >= 2 }
        guard !tokens.isEmpty else { return Array(store.messages.prefix(4)) }
        return Array(store.messages.filter { msg in
            let haystack = "\(msg.subject) \(msg.snippet) \(msg.from.displayLabel) \(msg.from.address)".lowercased()
            return tokens.contains(where: { haystack.contains($0) })
        }.prefix(4))
    }

    private func togglePin(id: String) {
        guard let idx = evidenceItems.firstIndex(where: { $0.id == id }) else { return }
        if evidenceItems[idx].isPinned { evidenceItems[idx].isPinned = false; return }
        if pinnedEvidence.count >= ComposeRagGroundingEngine.maxPinnedEvidenceCount {
            store.showActionToast(lf("rag.toast.pin_limit_fmt", Int64(ComposeRagGroundingEngine.maxPinnedEvidenceCount)))
            return
        }
        evidenceItems[idx].isPinned = true
    }

    private func translateEvidence(id: String) {
        guard let idx = evidenceItems.firstIndex(where: { $0.id == id }) else { return }
        let item = evidenceItems[idx]
        guard !item.isTranslating else { return }

        evidenceItems[idx].isTranslating = true
        let targetLang = TranslationTargetLanguage.from(code: localeCode)
        let locale = localeCode

        if isDemoActive && (!isAiEnabled || isCloudBlockedByPrivacy) {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(220))
                guard let liveIdx = evidenceItems.firstIndex(where: { $0.id == id }) else { return }
                evidenceItems[liveIdx].translatedExcerpt = ComposeRagGroundingEngine.demoTranslatedExcerpt(for: item, targetLocaleCode: locale)
                evidenceItems[liveIdx].isTranslating = false
            }
            return
        }

        let client = store.client
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let demoActive = isDemoActive

        Task { @MainActor in
            do {
                let res = try await client.aiTranslateText(
                    subject: item.subject, body: item.excerpt,
                    targetLanguage: targetLang.aiLanguageCode, tone: "accurate",
                    glossary: glossaryParams.isEmpty ? nil : glossaryParams
                )
                guard let liveIdx = evidenceItems.firstIndex(where: { $0.id == id }) else { return }
                let bodyText = res.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                evidenceItems[liveIdx].translatedExcerpt = bodyText.isEmpty ? res.translatedSubject : bodyText
                evidenceItems[liveIdx].isTranslating = false
            } catch {
                guard let liveIdx = evidenceItems.firstIndex(where: { $0.id == id }) else { return }
                if demoActive {
                    evidenceItems[liveIdx].translatedExcerpt = ComposeRagGroundingEngine.demoTranslatedExcerpt(for: item, targetLocaleCode: locale)
                } else {
                    searchError = error.localizedDescription
                }
                evidenceItems[liveIdx].isTranslating = false
            }
        }
    }

    // MARK: - Streaming Ownership & Tab Execution

    private func startConsistencyAuditStream() {
        guard !pinnedEvidence.isEmpty else { return }
        stopActiveStream()
        auditSnapshot = ComposeRagStreamSnapshot()
        isStreamingAudit = true; isReasoningAudit = true

        if isDemoActive && (!isAiEnabled || isCloudBlockedByPrivacy) { runDemoStream(for: .consistencyAudit); return }
        let prompts = ComposeRagGroundingEngine.buildConsistencyAuditPrompts(
            draft: currentDraftSnapshot, pinnedEvidence: pinnedEvidence, uiLocaleCode: localeCode
        )
        launchHubStream(
            tab: .consistencyAudit, prompt: prompts.prompt, system: prompts.system,
            scenario: .analysis, outputLanguage: TranslationTargetLanguage.from(code: localeCode).aiLanguageCode
        )
    }

    private func startGroundedDraftStream() {
        guard !pinnedEvidence.isEmpty else { return }
        stopActiveStream()
        draftSnapshot = ComposeRagStreamSnapshot()
        isStreamingDraft = true; isReasoningDraft = true

        if isDemoActive && (!isAiEnabled || isCloudBlockedByPrivacy) { runDemoStream(for: .groundedDraft); return }
        let prompts = ComposeRagGroundingEngine.buildGroundedDraftPrompts(
            draft: currentDraftSnapshot, pinnedEvidence: pinnedEvidence,
            targetLanguage: targetLanguage, tone: draftTone, intent: draftIntent,
            customNote: customNote, includeBackTranslation: includeBackTranslation, uiLocaleCode: localeCode
        )
        launchHubStream(
            tab: .groundedDraft, prompt: prompts.prompt, system: prompts.system,
            scenario: .compose, outputLanguage: targetLanguage.aiLanguageCode
        )
    }

    private func launchHubStream(
        tab: ComposeRagStudioTab, prompt: String, system: String,
        scenario: AiStreamingScenarioOption, outputLanguage: String
    ) {
        awaitingStreamOwnershipTab = tab; ownedStreamTab = tab; ownedStreamId = nil
        let client = store.client
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        Task { @MainActor in
            let started = await hub.start(
                client: client, prompt: prompt, system: system, scenario: scenario,
                outputLanguage: outputLanguage, glossary: glossaryParams.isEmpty ? nil : glossaryParams,
                injectStoredGlossary: true
            )
            if !started {
                awaitingStreamOwnershipTab = nil
                if ownedStreamId == nil {
                    setStreamingFlags(for: tab, isStreaming: false, isReasoning: false)
                    mutateSnapshot(for: tab) { $0.errorMessage = hub.errorMessage }
                }
            }
        }
    }

    private func runDemoStream(for tab: ComposeRagStudioTab) {
        let draft = currentDraftSnapshot
        let pinned = pinnedEvidence
        let locale = localeCode
        let targetLang = targetLanguage
        let tone = draftTone
        let intent = draftIntent
        let note = customNote
        let withBack = includeBackTranslation
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount

        let reasoningSteps = tab == .consistencyAudit
            ? ComposeRagGroundingEngine.demoAuditReasoningSteps(localeCode: locale)
            : ComposeRagGroundingEngine.demoDraftReasoningSteps(targetLanguage: targetLang, localeCode: locale)
        let fullOutput = tab == .consistencyAudit
            ? ComposeRagGroundingEngine.demoConsistencyAuditText(draft: draft, pinnedEvidence: pinned, localeCode: locale)
            : ComposeRagGroundingEngine.demoGroundedDraftText(
                targetLanguage: targetLang, tone: tone, intent: intent, customNote: note,
                includeBackTranslation: withBack, pinnedEvidence: pinned, localeCode: locale
            )

        mutateSnapshot(for: tab) { $0.isDemo = true; $0.glossaryInjectedCount = glossaryCount }

        demoStreamTask = Task { @MainActor in
            let start = Date()
            for (idx, step) in reasoningSteps.enumerated() {
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
                let elapsed = max(1, Int(Date().timeIntervalSince(start) * 1000))
                mutateSnapshot(for: tab) { snap in
                    if snap.ttftMs == nil { snap.ttftMs = max(48, elapsed) }
                    snap.reasoningText += (idx == 0 ? "" : "\n") + step
                    snap.elapsedMs = elapsed
                    snap.charsPerSecond = Double(snap.reasoningText.count) / max(0.1, Double(elapsed) / 1000.0)
                }
            }
            setStreamingFlags(for: tab, isStreaming: true, isReasoning: false)
            for chunk in splitIntoStreamChunks(fullOutput, chunkSize: 42) {
                try? await Task.sleep(for: .milliseconds(42))
                guard !Task.isCancelled else { return }
                let elapsed = max(1, Int(Date().timeIntervalSince(start) * 1000))
                mutateSnapshot(for: tab) { snap in
                    snap.text.append(chunk)
                    snap.elapsedMs = elapsed
                    snap.charsPerSecond = Double(snap.text.count) / max(0.1, Double(elapsed) / 1000.0)
                }
            }
            setStreamingFlags(for: tab, isStreaming: false, isReasoning: false)
        }
    }

    private func stopActiveStream() {
        demoStreamTask?.cancel(); demoStreamTask = nil
        if let sid = ownedStreamId, hub.activeStreamId == sid {
            let client = store.client
            Task { @MainActor in await hub.cancel(using: client) }
        }
        if let tab = ownedStreamTab {
            mutateSnapshot(for: tab) { $0.wasCanceled = true }
            setStreamingFlags(for: tab, isStreaming: false, isReasoning: false)
        } else {
            if isStreamingAudit { auditSnapshot.wasCanceled = true; isStreamingAudit = false; isReasoningAudit = false }
            if isStreamingDraft { draftSnapshot.wasCanceled = true; isStreamingDraft = false; isReasoningDraft = false }
        }
        ownedStreamId = nil; ownedStreamTab = nil; awaitingStreamOwnershipTab = nil
    }

    private func handleHubActiveStreamChanged(_ newId: String?) {
        if let awaitingTab = awaitingStreamOwnershipTab, let newId {
            ownedStreamId = newId; ownedStreamTab = awaitingTab; awaitingStreamOwnershipTab = nil
            syncFromOwnedHubIfActive()
            return
        }
        if let owned = ownedStreamId, let newId, newId != owned {
            if let tab = ownedStreamTab { setStreamingFlags(for: tab, isStreaming: false, isReasoning: false) }
            ownedStreamId = nil; ownedStreamTab = nil
            return
        }
        if ownedStreamId != nil && newId == nil {
            syncFromOwnedHubIfActive()
            ownedStreamId = nil; ownedStreamTab = nil
        }
    }

    private func syncFromOwnedHubIfActive() {
        guard let owned = ownedStreamId, let tab = ownedStreamTab else { return }
        guard hub.activeStreamId == owned || hub.activeStreamId == nil else { return }
        mutateSnapshot(for: tab) { snap in
            snap.text = hub.streamedText; snap.reasoningText = hub.reasoningText
            snap.ttftMs = hub.ttftMs; snap.elapsedMs = hub.elapsedMs
            snap.charsPerSecond = hub.charsPerSecond; snap.glossaryInjectedCount = hub.glossaryInjectedCount
            snap.isDemo = hub.isDemoStream; snap.wasCanceled = hub.wasCanceled; snap.errorMessage = hub.errorMessage
        }
        setStreamingFlags(for: tab, isStreaming: hub.isStreaming, isReasoning: hub.isReasoningActive)
    }

    private func cleanupOnDisappear() {
        searchTask?.cancel(); searchTask = nil
        demoStreamTask?.cancel(); demoStreamTask = nil
        if let sid = ownedStreamId, hub.activeStreamId == sid, hub.isStreaming {
            let client = store.client
            Task { @MainActor in await AiCompleteStreamHub.shared.cancel(using: client) }
        }
        ownedStreamId = nil; ownedStreamTab = nil; awaitingStreamOwnershipTab = nil
    }

    private func mutateSnapshot(for tab: ComposeRagStudioTab, _ update: (inout ComposeRagStreamSnapshot) -> Void) {
        if tab == .consistencyAudit { update(&auditSnapshot) } else if tab == .groundedDraft { update(&draftSnapshot) }
    }

    private func setStreamingFlags(for tab: ComposeRagStudioTab, isStreaming: Bool, isReasoning: Bool) {
        if tab == .consistencyAudit {
            isStreamingAudit = isStreaming; isReasoningAudit = isReasoning
        } else if tab == .groundedDraft {
            isStreamingDraft = isStreaming; isReasoningDraft = isReasoning
        }
    }

    private func copyTextToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedFlag = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1400))
            copiedFlag = false
        }
    }

    private func splitIntoStreamChunks(_ text: String, chunkSize: Int) -> [String] {
        guard !text.isEmpty, chunkSize > 0 else { return [] }
        var chunks: [String] = []
        var idx = text.startIndex
        while idx < text.endIndex {
            let next = text.index(idx, offsetBy: chunkSize, limitedBy: text.endIndex) ?? text.endIndex
            chunks.append(String(text[idx..<next]))
            idx = next
        }
        return chunks
    }
}
