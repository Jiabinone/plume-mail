import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Self-contained Compose footer toolbar button for the Bilingual Reply-Coverage & Q&A Auditor Studio.
/// Shows a live semantic coverage badge when an audit report exists, anchors the compact popover drawer,
/// and expands into the full 2-pane studio sheet.
package struct ComposeReplyCoverageAiButtonView: View {
    @Bindable package var store: AppStore
    package var compact: Bool = false
    package let onDraftMutated: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showPopover: Bool = false
    @State private var showStudioSheet: Bool = false
    @State private var report: ReplyCoverageAuditReport? = nil
    @State private var isAuditing: Bool = false
    @State private var errorMessage: String? = nil
    @State private var selectedFilter: ReplyCoverageFilter = .all
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var selectedRegister: ComposeCulturalRegister = .formal
    @State private var auditTask: Task<Void, Never>? = nil
    @State private var lastAuditedFingerprint: String = ""

    package init(
        store: AppStore,
        compact: Bool = false,
        onDraftMutated: @escaping () -> Void
    ) {
        self.store = store
        self.compact = compact
        self.onDraftMutated = onDraftMutated
        let suggested = store.composeState.suggestedTranslateLanguage ?? .en
        _targetLanguage = State(initialValue: suggested)
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool { store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint }

    private var currentAuditFingerprint: String {
        let parentId = store.selectedDetail?.id ?? ""
        return "\(store.composeState.sessionId.uuidString)|\(parentId)|\(store.composeState.subject)|\(store.composeState.body)|\(targetLanguage.rawValue)"
    }

    private func l(_ key: String) -> String {
        ComposeReplyCoverageAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeReplyCoverageAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let isActive = showPopover || showStudioSheet
        let badge = toolbarBadgeMetrics

        Button {
            let willShow = !showPopover
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showPopover = willShow
            }
            if willShow && (report == nil || lastAuditedFingerprint != currentAuditFingerprint) {
                triggerAudit(forceRefresh: false)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: badge.icon)
                    .font(.system(size: 12, weight: .medium))

                if !compact && badge.text == nil {
                    Text(l("reply_cov.toolbar.label"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }

                if let badgeText = badge.text {
                    Text(badgeText)
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(isActive ? palette.accentPrimary : badge.tint)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 0.5)
                        .background(
                            Capsule().fill(
                                (isActive ? palette.accentPrimary : badge.tint)
                                    .opacity(palette.isDark ? 0.22 : 0.14)
                            )
                        )
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isActive ? palette.accentPrimary : badge.foreground)
            .padding(.horizontal, badge.text != nil ? (compact ? 6 : 7.5) : (compact ? 7 : 8.5))
            .padding(.vertical, 6)
            .background(
                pillShape.fill(isActive ? palette.accentPrimarySoft : badge.background)
            )
            .overlay(
                pillShape.strokeBorder(
                    isActive ? palette.accentPrimary.opacity(0.32) : badge.border,
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize()
        .help(l("reply_cov.toolbar.help"))
        .accessibilityLabel(l("reply_cov.toolbar.accessibility"))
        .onChange(of: store.composeState.sessionId) { _, _ in
            auditTask?.cancel()
            auditTask = nil
            report = nil
            errorMessage = nil
            lastAuditedFingerprint = ""
        }
        .onDisappear {
            auditTask?.cancel()
            auditTask = nil
        }
        .popover(isPresented: $showPopover, arrowEdge: .top) {
            ComposeReplyCoverageAiDrawerView(
                report: report,
                isAuditing: isAuditing,
                errorMessage: errorMessage,
                selectedFilter: $selectedFilter,
                localeCode: localeCode,
                isDemoActive: isDemoActive,
                isAiEnabled: isAiEnabled,
                isLocalEndpoint: isLocalEndpoint,
                isCloudBlockedByPrivacy: isCloudBlockedByPrivacy,
                endpointHost: endpointHost,
                onReaudit: { triggerAudit(forceRefresh: true) },
                onInsertSingleItem: { item in
                    insertSingleItemSuggestion(item)
                },
                onToggleDefer: { itemId in
                    toggleDeferItem(id: itemId)
                },
                onInsertAllMissing: {
                    insertAllMissingSuggestions()
                },
                onLoadDemoAudit: {
                    loadDemoReplyAndAudit()
                },
                onOpenStudio: {
                    showPopover = false
                    DispatchQueue.main.async {
                        showStudioSheet = true
                    }
                }
            )
        }
        .sheet(isPresented: $showStudioSheet) {
            ComposeReplyCoverageAiStudioSheetView(
                store: store,
                report: $report,
                targetLanguage: $targetLanguage,
                selectedRegister: $selectedRegister,
                isAuditing: isAuditing,
                errorMessage: errorMessage,
                isDemoActive: isDemoActive,
                onReaudit: { triggerAudit(forceRefresh: true) },
                onToggleDefer: { itemId in toggleDeferItem(id: itemId) },
                onLoadDemoReply: { loadDemoReplyAndAudit() },
                onInsertDraftText: { snippet, coveredIds, isDeferral in
                    applyInsertedSnippet(snippet, coveredItemIds: coveredIds, isDeferral: isDeferral)
                }
            )
        }
    }

    // MARK: - Toolbar Badge State

    private struct ToolbarBadgeMetrics {
        let icon: String
        let text: String?
        let tint: Color
        let foreground: Color
        let background: Color
        let border: Color
    }

    private var toolbarBadgeMetrics: ToolbarBadgeMetrics {
        guard let report else {
            return ToolbarBadgeMetrics(
                icon: "checklist.checked",
                text: nil,
                tint: palette.inkSecondary,
                foreground: palette.inkSecondary,
                background: palette.surfaceSubtle,
                border: palette.borderStrong.opacity(0.72)
            )
        }
        if report.conflictCount > 0 {
            let text = compact ? "\(report.conflictCount)" : lf("reply_cov.toolbar.badge_conflict_fmt", Int64(report.conflictCount))
            return ToolbarBadgeMetrics(
                icon: "exclamationmark.triangle.fill",
                text: text,
                tint: palette.accentDanger,
                foreground: palette.accentDanger,
                background: palette.accentDangerSoft,
                border: palette.accentDanger.opacity(0.36)
            )
        }
        let gaps = report.missingCount + report.partialCount
        if gaps > 0 {
            let text = compact ? "\(gaps)" : lf("reply_cov.toolbar.badge_missing_fmt", Int64(gaps))
            return ToolbarBadgeMetrics(
                icon: "checklist.checked",
                text: text,
                tint: palette.accentWarning,
                foreground: palette.accentWarning,
                background: palette.accentWarningSoft,
                border: palette.accentWarning.opacity(0.36)
            )
        }
        return ToolbarBadgeMetrics(
            icon: "checkmark.seal.fill",
            text: l("reply_cov.toolbar.badge_ready"),
            tint: palette.accentSuccess,
            foreground: palette.accentSuccess,
            background: palette.accentSuccessSoft,
            border: palette.accentSuccess.opacity(0.34)
        )
    }

    // MARK: - Audit Orchestration

    private func triggerAudit(forceRefresh: Bool) {
        auditTask?.cancel()
        auditTask = Task {
            await runAudit(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    private func runAudit(forceRefresh: Bool) async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        let parentContext = ComposeReplyCoverageAiEngine.extractParentContext(
            selectedDetail: store.selectedDetail,
            draftBody: store.composeState.body,
            draftSubject: store.composeState.subject
        )

        errorMessage = nil
        isAuditing = true
        defer { isAuditing = false }

        guard let parent = parentContext else {
            if isDemoActive {
                report = ComposeReplyCoverageAiEngine.demoAuditReport(
                    targetLanguage: targetLanguage,
                    localeCode: localeCode,
                    glossaryCount: glossaryEntries.count
                )
                lastAuditedFingerprint = currentAuditFingerprint
            } else {
                report = nil
            }
            return
        }

        if !isAiEnabled || isCloudBlockedByPrivacy {
            if isDemoActive && (parent.body.contains("PO-2027-019") || parent.body.contains("SOC 2 Type II")) {
                report = ComposeReplyCoverageAiEngine.demoAuditReport(
                    targetLanguage: targetLanguage,
                    localeCode: localeCode,
                    glossaryCount: glossaryEntries.count
                )
            } else {
                report = ComposeReplyCoverageAiEngine.localHeuristicAudit(
                    parentBody: parent.body,
                    draftBody: store.composeState.body,
                    targetLanguage: targetLanguage,
                    localeCode: localeCode
                )
            }
            lastAuditedFingerprint = currentAuditFingerprint
            return
        }

        let cacheKey = ComposeReplyCoverageAiEngine.cacheKey(
            parentBody: parent.body,
            draftBody: store.composeState.body,
            targetLanguage: targetLanguage,
            glossaryFingerprint: glossaryFp,
            uiLocale: localeCode
        )

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cachedReport = ComposeReplyCoverageAiEngine.decodeCacheEnvelope(from: cachedJson) {
            guard !Task.isCancelled else { return }
            report = cachedReport
            lastAuditedFingerprint = currentAuditFingerprint
            return
        }

        do {
            let prompt = ComposeReplyCoverageAiEngine.buildAuditPrompt(
                parentSubject: parent.subject,
                parentBody: parent.body,
                draftSubject: store.composeState.subject,
                draftBody: store.composeState.body,
                userLocaleCode: localeCode,
                targetReplyLanguage: targetLanguage,
                glossary: glossaryEntries
            )
            let uiLang = TranslationTargetLanguage.from(code: localeCode)
            let res = try await store.client.aiCompleteText(
                system: prompt.system,
                prompt: prompt.user,
                scenario: "analysis",
                outputLanguage: uiLang.aiLanguageCode,
                responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            guard !Task.isCancelled else { return }

            let parsed = ComposeReplyCoverageAiEngine.parseAuditResponse(
                rawText: res.text,
                parentBody: parent.body,
                draftBody: store.composeState.body,
                targetReplyLanguage: targetLanguage,
                localeCode: localeCode,
                glossaryCount: glossaryEntries.count
            )
            report = parsed
            lastAuditedFingerprint = currentAuditFingerprint

            if !isDemoActive, let encoded = ComposeReplyCoverageAiEngine.encodeCacheEnvelope(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                report = ComposeReplyCoverageAiEngine.demoAuditReport(
                    targetLanguage: targetLanguage,
                    localeCode: localeCode,
                    glossaryCount: glossaryEntries.count
                )
                lastAuditedFingerprint = currentAuditFingerprint
            } else {
                errorMessage = lf("reply_cov.error.prefix_fmt", error.localizedDescription)
                report = ComposeReplyCoverageAiEngine.localHeuristicAudit(
                    parentBody: parent.body,
                    draftBody: store.composeState.body,
                    targetLanguage: targetLanguage,
                    localeCode: localeCode
                )
                lastAuditedFingerprint = currentAuditFingerprint
            }
        }
    }

    // MARK: - Draft Mutation & Interactive Item Updates

    private func insertSingleItemSuggestion(_ item: ReplyCoverageItem) {
        let snippet: String
        if let suggested = item.suggestedAnswerTarget?.trimmingCharacters(in: .whitespacesAndNewlines), !suggested.isEmpty {
            snippet = suggested
        } else {
            snippet = ComposeReplyCoverageAiEngine.demoMissingAnswerDraft(
                items: [item],
                targetLanguage: targetLanguage,
                register: selectedRegister,
                localeCode: localeCode,
                isDeferral: false
            ).targetLanguageText
        }
        applyInsertedSnippet(snippet, coveredItemIds: [item.id], isDeferral: false)
    }

    private func insertAllMissingSuggestions() {
        guard let currentReport = report else { return }
        let actionable = currentReport.items.filter { $0.status.isActionable }
        guard !actionable.isEmpty else { return }
        let draft = ComposeReplyCoverageAiEngine.demoMissingAnswerDraft(
            items: actionable,
            targetLanguage: targetLanguage,
            register: selectedRegister,
            localeCode: localeCode,
            isDeferral: false
        )
        applyInsertedSnippet(draft.targetLanguageText, coveredItemIds: actionable.map(\.id), isDeferral: false)
    }

    private func applyInsertedSnippet(_ snippet: String, coveredItemIds: [String], isDeferral: Bool) {
        let updatedBody = ComposeReplyCoverageAiEngine.insertAnswerIntoDraft(
            snippet,
            draftBody: store.composeState.body,
            signature: store.activeComposeSignature
        )
        guard updatedBody != store.composeState.body else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.body = updatedBody
            if var current = report {
                let idSet = Set(coveredItemIds)
                for idx in current.items.indices where idSet.contains(current.items[idx].id) {
                    current.items[idx].status = isDeferral ? .deferred : .covered
                }
                report = current
            }
            lastAuditedFingerprint = currentAuditFingerprint
            onDraftMutated()
        }
    }

    private func toggleDeferItem(id: String) {
        guard var current = report,
              let idx = current.items.firstIndex(where: { $0.id == id }) else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if current.items[idx].status == .deferred {
                current.items[idx].status = current.items[idx].factMismatches.isEmpty ? .missing : .conflict
            } else {
                current.items[idx].status = .deferred
            }
            report = current
        }
    }

    private func loadDemoReplyAndAudit() {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                store.composeState.subject = "Re: PO-2027-019 Tokyo Cutover, SLA & SOC 2 Confirmation"
            }
            store.composeState.body = ComposeReplyCoverageAiEngine.demoSampleReplyDraft(localeCode: localeCode)
            onDraftMutated()
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: true, localeCode: localeCode)
            report = ComposeReplyCoverageAiEngine.demoAuditReport(
                targetLanguage: targetLanguage,
                localeCode: localeCode,
                glossaryCount: TranslationGlossaryStore.shared.enabledCount
            )
            lastAuditedFingerprint = currentAuditFingerprint
        }
    }
}
