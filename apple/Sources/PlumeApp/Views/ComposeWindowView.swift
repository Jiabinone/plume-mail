import AppKit
import PlumeModels
import PlumeAppCore
import PlumeComposeUI
import PlumeComposeKit
import SwiftUI
import Translation
import UniformTypeIdentifiers

struct ComposeWindowView: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var draftSaved: Bool = false
    @State var isSending: Bool = false
    @State var sendError: String? = nil
    @State var followUpEnabled: Bool = false
    @State var followUpDays: Int = 3
    @State var showSchedulePicker: Bool = false
    @State var scheduleDate: Date = Date().addingTimeInterval(3600)
    @State var autosaveTask: Task<Void, Never>? = nil
    @State var showBccField: Bool = false
    @State var isDropTargeted: Bool = false
    @State var pasteMonitor: Any? = nil
    @State var showTemplatesPopover: Bool = false

    // Markdown Rich Compose state
    @State var formatPreferenceStore = ComposeFormatPreferenceStore()
    @State var formatMode: ComposeFormatMode = .plain
    @State var previewPresentation = ComposePreviewPresentationState()
    @State var hasAppliedDemoMarkdownSample: Bool = false
    @State var expandSnippetVariablesToken: Int = 0
    @State var hasAppliedDemoSlashSample: Bool = false
    @State var clarityAutoBreakSnapshot: (before: String, after: String)? = nil
    @State var deliverabilitySubjectSnapshot: (before: String, after: String)? = nil
    @State var hasAppliedDemoDeliverabilitySample: Bool = false
    @State var showDeliverabilityAiCoach: Bool = false
    @State var deliverabilityRewriteSnapshot: ComposeDeliverabilityRewriteSnapshot? = nil
    @State var showClarityAiStudio: Bool = false
    @State var clarityAiUndoSnapshot: ComposeClarityAiUndoSnapshot? = nil
    @State var showTableStudio: Bool = false
    @State var lastLinkSanitizeUndo: String? = nil
    @State var autoCleanLinksOnSend: Bool = false

    // Contact Autocomplete & Local Draft Recovery state
    @State var contactStore: ContactAutocompleteStore
    @State var recoveryStore: LocalDraftRecoveryStore

    init(store: AppStore) {
        self.store = store
        let demoActive = store.isDemoMode || CommandLine.arguments.contains("--demo")
        _contactStore = State(
            initialValue: ContactAutocompleteStore(
                storageURL: ContactAutocompleteStore.defaultStorageURL(isDemoMode: demoActive)
            )
        )
        _recoveryStore = State(
            initialValue: LocalDraftRecoveryStore(
                storageURL: LocalDraftRecoveryStore.defaultStorageURL(isDemoMode: demoActive)
            )
        )
    }

    @State var recoveryStatus: DraftRecoveryStatus = .none
    @State var localSnapshotTask: Task<Void, Never>? = nil
    @State var activeComposeSessionKey: String = ""
    @State var skipSnapshotForSessionId: UUID? = nil
    @State var mirroredDraftSnapshot: LocalDraftSnapshot? = nil
    @State var mirroredDraftSignature: String? = nil
    @State var autocompleteRevision: Int = 0

    // Compose Translation & Cross-Language Verify state
    @State var selectedEngine: TranslationEngine = .system
    @State var targetLanguage: TranslationTargetLanguage = .en
    @State var selectedCulturalRegister: ComposeCulturalRegister = .formal
    @State var includeSubject: Bool = true
    @State var isTranslating: Bool = false
    @State var translationError: String? = nil
    @State var previewResult: ComposeCrossLangPreviewData? = nil
    @State var copiedPreview: Bool = false
    @State var undoSnapshot: ComposeUndoSnapshot? = nil
    @State var backTranslation: ComposeBackTranslationVerification? = nil
    @State var isBackTranslating: Bool = false
    @State var backTranslationError: String? = nil
    @State var backTranslationTask: Task<Void, Never>? = nil
    @State var dismissedReplyLanguageBanner: String? = nil
    @State var pendingAutoVerifyAfterTranslation: Bool = false

    // Cloud AI confirmation alert
    @State var showCloudConfirmAlert: Bool = false
    @State var pendingCloudTarget: TranslationTargetLanguage? = nil
    @State var pendingCloudBackVerify: Bool = false

    // Compose AI Polish state
    @State var selectedPolishStyle: ComposePolishStyle = .clarity
    @State var polishIncludeSubject: Bool = false
    @State var copiedPolishPreview: Bool = false
    @State var showCloudPolishConfirmAlert: Bool = false
    @State var pendingCloudPolishStyle: ComposePolishStyle? = nil

    // Apple on-device TranslationSession state
    @State var translationConfiguration: TranslationSession.Configuration? = nil
    @State var pendingSystemRequest: PendingSystemComposeTranslation? = nil
    @State var aiTranslationTask: Task<Void, Never>? = nil
    @State var translationRequestId: Int = 0

    enum ApplyMode: Equatable {
        case replace(TranslationTargetLanguage)
        case bilingual(TranslationTargetLanguage)
        case polish(ComposePolishStyle)
    }

    struct ComposeUndoSnapshot: Equatable {
        let subject: String
        let body: String
        let mode: ApplyMode
    }

    struct PendingSystemComposeTranslation {
        let requestId: Int
        let originalSubject: String
        let body: String
        let includeSubject: Bool
        let target: TranslationTargetLanguage
    }

    struct SendableSessionBox: @unchecked Sendable {
        let session: TranslationSession
    }

    var defaultTargetLanguage: TranslationTargetLanguage {
        store.composeState.suggestedTranslateLanguage
            ?? (store.effectiveLocaleCode.hasPrefix("zh") ? .en : .zhHans)
    }

    var isLocalEndpoint: Bool {
        store.settings.ai.isLocalEndpoint
    }

    var endpointHost: String {
        store.settings.ai.endpointDisplayHost
    }

    var isAiConfigured: Bool {
        store.settings.ai.enabled || store.isDemoMode
    }

    var isCloudAi: Bool {
        !isLocalEndpoint
    }

    var isRealCloudAi: Bool {
        store.settings.ai.enabled && !isLocalEndpoint
    }

    var isDemoOnlyAi: Bool {
        (store.isDemoMode || CommandLine.arguments.contains("--demo")) && !store.settings.ai.enabled
    }

    var isCloudBlockedByPrivacy: Bool {
        store.composeTranslateLocalOnly && isRealCloudAi
    }

    var isPolishCloudBlockedByPrivacy: Bool {
        store.composeTranslateLocalOnly && isRealCloudAi
    }

    var canUseAiEngine: Bool {
        isAiConfigured && !isCloudBlockedByPrivacy
    }

    var activeReplyLanguageMismatch: ComposeReplyLanguageMismatch? {
        guard !isTranslating, previewResult == nil, !store.polishPreviewVisible else {
            return nil
        }
        guard let mismatch = ComposeCrossLangEngine.detectReplyLanguageMismatch(
            body: store.composeState.body,
            subject: store.composeState.subject,
            suggestedTarget: store.composeState.suggestedTranslateLanguage
        ) else {
            return nil
        }
        return dismissedReplyLanguageBanner == mismatch.dismissKey ? nil : mismatch
    }

    var hasTranslatableContent: Bool {
        !store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasValidRecipient: Bool {
        ComposeRecipientValidation.validate(
            to: store.composeState.to,
            cc: store.composeState.cc,
            bcc: store.composeState.bcc
        ).isValid
    }

    var hasUploadingAttachments: Bool {
        store.composeState.attachments.contains(where: \.isUploading)
    }

    var hasFailedAttachments: Bool {
        store.composeState.attachments.contains(where: { $0.error != nil })
    }

    var canSendNow: Bool {
        !isSending && hasValidRecipient && !hasUploadingAttachments && !hasFailedAttachments
    }

    var activeSignatureBlock: String {
        ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        ).trailingSignatureBlock
    }

    var clarityReport: ComposeClarityReport {
        ComposeClarityEngine.analyze(
            subject: store.composeState.subject,
            body: store.composeState.body,
            signature: store.activeComposeSignature
        )
    }

    var deliverabilityReport: ComposeDeliverabilityReport {
        ComposeDeliverabilityEngine.analyze(
            subject: store.composeState.subject,
            body: store.composeState.body,
            signature: store.activeComposeSignature
        )
    }

    var effectiveSnippetTemplates: [ReplyTemplate] {
        ComposeSnippetEngine.effectiveTemplates(
            base: store.replyTemplates,
            isDemoMode: store.isDemoMode || CommandLine.arguments.contains("--demo"),
            localeCode: store.effectiveLocaleCode
        )
    }

    var body: some View {
        applyComposeAlertsAndTranslation(
            applyComposeLifecycle(composeMainContent)
        )
    }

    private var composeMainContent: some View {
        VStack(spacing: 0) {
            composeTitlebarStrip
            composeHeaderFields
            hairlineDivider

            if recoveryStatus != .none {
                DraftRecoveryBannerView(
                    status: recoveryStatus,
                    localeCode: store.effectiveLocaleCode,
                    onRestore: { snapshot in
                        restoreDraftSnapshot(snapshot)
                    },
                    onDiscard: { snapshot in
                        discardDraftSnapshot(snapshot)
                    }
                )
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.top, PlumeMetrics.space3)
                .background(palette.canvasDetail)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }

            ComposeMarkdownToolbarView(
                mode: $formatMode,
                previewLayout: $previewPresentation.layout,
                localeCode: store.effectiveLocaleCode,
                showDemoSampleButton: store.isDemoMode,
                clarityReport: clarityReport,
                canUndoAutoBreak: clarityAutoBreakSnapshot?.after == store.composeState.body,
                deliverabilityReport: deliverabilityReport,
                canUndoDeliverabilitySubjectFix: deliverabilitySubjectSnapshot?.after == store.composeState.subject,
                isDemoMode: store.isDemoMode || CommandLine.arguments.contains("--demo"),
                onModeChanged: { newMode in
                    if ComposeFormatPreferenceStore.shouldPersistModeChange(isDemoMode: store.isDemoMode) {
                        formatPreferenceStore.saveDefaultMode(newMode)
                    }
                    if newMode == .plain && previewPresentation.layout == .preview {
                        previewPresentation.selection = nil
                    }
                },
                onFormattingAction: { action in
                    applyMarkdownFormatting(action)
                },
                onInsertDemoSample: {
                    insertDemoMarkdownSample()
                },
                onAutoBreakParagraphs: {
                    let before = store.composeState.body
                    let broken = ComposeClarityEngine.breakDenseParagraphs(in: before, signature: store.activeComposeSignature)
                    guard broken != before else { return }
                    clarityAutoBreakSnapshot = (before: before, after: broken)
                    store.composeState.body = broken
                    draftSaved = false; scheduleDraftAutosave()
                },
                onUndoAutoBreak: {
                    guard let snapshot = clarityAutoBreakSnapshot, snapshot.after == store.composeState.body else { return }
                    store.composeState.body = snapshot.before
                    clarityAutoBreakSnapshot = nil
                    draftSaved = false; scheduleDraftAutosave()
                },
                onNormalizeDeliverabilitySubject: {
                    let before = store.composeState.subject
                    let fixed = ComposeDeliverabilityEngine.normalizeSubject(before)
                    guard fixed != before else { return }
                    deliverabilitySubjectSnapshot = (before: before, after: fixed)
                    store.composeState.subject = fixed
                    draftSaved = false; scheduleDraftAutosave()
                },
                onUndoDeliverabilitySubjectFix: {
                    guard let snapshot = deliverabilitySubjectSnapshot, snapshot.after == store.composeState.subject else { return }
                    store.composeState.subject = snapshot.before
                    deliverabilitySubjectSnapshot = nil
                    draftSaved = false; scheduleDraftAutosave()
                },
                onLoadDeliverabilityDemoSample: {
                    applyDeliverabilityDemoSample()
                },
                onOpenDeliverabilityAiCoach: {
                    showDeliverabilityAiCoach = true
                },
                onOpenAiClarityStudio: {
                    showClarityAiStudio = true
                },
                onOpenTableStudio: {
                    showTableStudio = true
                }
            )

            if let mismatch = activeReplyLanguageMismatch {
                ComposeReplyLanguageBannerView(
                    mismatch: mismatch,
                    register: selectedCulturalRegister,
                    localeCode: store.effectiveLocaleCode,
                    onConvertAndVerify: {
                        convertReplyMismatchAndVerify(mismatch)
                    },
                    onDismiss: {
                        dismissedReplyLanguageBanner = mismatch.dismissKey
                    }
                )
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.top, PlumeMetrics.space2)
                .background(palette.canvasDetail)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }

            // Body writing studio (Plain or Markdown Edit / Split / Preview)
            composeBodyStudio
                .frame(
                    minHeight: (isTranslating || translationError != nil || previewResult != nil || store.polishPreviewVisible) ? 72 : 110,
                    maxHeight: .infinity
                )
                .layoutPriority(-1)
                .background(palette.canvasDetail)

            composeStatusPanels

            // Floating Frosted Footer Toolbar
            footerToolbar
                .padding(.horizontal, 12)
                .padding(.top, PlumeMetrics.space2)
                .padding(.bottom, PlumeMetrics.space3)
                .layoutPriority(1)
        }
        .background(palette.canvasDetail)
        // 每栏保留约 350 点。手动模式单独覆盖自动宽度策略。
        .onGeometryChange(for: ComposePreviewLayout.self) {
            ComposePreviewPresentationState.automaticLayout(width: $0.size.width)
        } action: { previewPresentation.automatic = $0 }
        // 窗口已使用隐藏标题栏，标题与系统窗口按钮共享顶部一行。
        .ignoresSafeArea(.container, edges: .top)
        .background(ComposeWindowChromeBridge(isDark: palette.isDark))
        .overlay {
            if isDropTargeted {
                dropTargetOverlay
            }
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $isDropTargeted) { providers in
            handleFileDrop(providers)
        }
        .frame(minWidth: 580, minHeight: 480)
    }

    private var composeTitlebarStrip: some View {
        ZStack {
            Text(store.l("window.compose"))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .accessibilityAddTraits(.isHeader)

            HStack {
                Spacer()
                if draftSaved {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(palette.accentSuccess)
                            .frame(width: 6, height: 6)
                        Text(store.l("compose.draft_saved"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, PlumeMetrics.space5)
        }
        .frame(height: 32)
        .frame(maxWidth: .infinity)
        .background(palette.canvasList)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var composeStatusPanels: some View {
        // Non-destructive AI Polish Preview Drawer
        if store.polishPreviewVisible {
            polishPreviewPanel
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.bottom, PlumeMetrics.space2)
                .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
        }

        // Non-destructive Translation Preview Drawer
        if isTranslating || translationError != nil || previewResult != nil {
            translationPreviewPanel
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.bottom, PlumeMetrics.space2)
                .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
        }

        // Post-apply Undo Strip
        if let undo = undoSnapshot,
           !isTranslating && previewResult == nil && !store.polishPreviewVisible {
            undoStrip(undo)
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.bottom, PlumeMetrics.space2)
                .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
        }

        // Inline AI Draft Stream Error Banner
        if let err = store.draftStreamError {
            draftStreamErrorBanner(err)
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.bottom, PlumeMetrics.space2)
                .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
        }

        // Inline Send / Attachment Error Banner
        if let err = sendError ?? store.lastComposeError {
            sendErrorBanner(err)
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.bottom, PlumeMetrics.space2)
                .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
        }

        // Compact Attachment Pill Strip
        if !store.composeState.attachments.isEmpty || shouldShowDemoAttachmentBudgetBar {
            attachmentStrip
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.bottom, PlumeMetrics.space2)
                .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
        }

        // Conditional Outbound Link Privacy Sanitizer (zero height on clean drafts)
        ComposeLinkSanitizerBarView(
            bodyText: $store.composeState.body,
            signatureBlock: activeSignatureBlock,
            localeCode: store.effectiveLocaleCode,
            isDemoMode: store.isDemoMode || CommandLine.arguments.contains("--demo"),
            autoCleanOnSend: $autoCleanLinksOnSend,
            undoBeforeBody: $lastLinkSanitizeUndo,
            onBodyCommitted: { draftSaved = false; scheduleDraftAutosave() },
            onSwitchToMarkdownMode: { if formatMode == .plain { formatMode = .markdown } },
            store: store,
            draftSubject: store.composeState.subject,
            recipientAddresses: ComposeIdentityMatcher.extractNormalizedRecipients(to: store.composeState.to, cc: store.composeState.cc, bcc: store.composeState.bcc)
        )

        // Inline `/` Slash-Command Snippets, Interactive Variable Studio & Unresolved Placeholder Guard
        ComposeSlashSnippetBarView(
            store: store,
            bodyText: $store.composeState.body,
            sessionId: store.composeState.sessionId,
            templates: effectiveSnippetTemplates,
            templateContext: store.composeTemplateContext(),
            signatureBlock: activeSignatureBlock,
            localeCode: store.effectiveLocaleCode,
            externalExpandVariablesToken: $expandSnippetVariablesToken,
            onRecordTemplateUse: { templateId in
                store.recordReplyTemplateUsageInBackground(templateId)
            },
            onBodyCommitted: {
                draftSaved = false
                scheduleDraftAutosave()
            }
        )
    }

    private func applyComposeLifecycle<Content: View>(_ content: Content) -> some View {
        content
            .onAppear {
                targetLanguage = defaultTargetLanguage
                autoCleanLinksOnSend = OutboundLinkSanitizerPreferences.load(
                    isDemoMode: store.isDemoMode || CommandLine.arguments.contains("--demo")
                ).autoCleanOnSend
                applyLaunchMarkdownDemoIfNeeded()
                applyLaunchSlashDemoIfNeeded()
                applyLaunchDeliverabilityDemoIfNeeded()
                activeComposeSessionKey = store.composeState.sessionId.uuidString
                captureCurrentDraftSnapshotMirror()
                if !store.composeState.bcc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    showBccField = true
                }
                syncContactAutocompleteIndex()
                refreshDraftRecoveryStatus()
                installImagePasteMonitor()
            }
            .onChange(of: store.isDemoMode) { _, isDemo in
                if isDemo {
                    autoCleanLinksOnSend = OutboundLinkSanitizerPreferences.load(isDemoMode: true).autoCleanOnSend
                    contactStore = ContactAutocompleteStore(
                        storageURL: ContactAutocompleteStore.defaultStorageURL(isDemoMode: true)
                    )
                    recoveryStore = LocalDraftRecoveryStore(
                        storageURL: LocalDraftRecoveryStore.defaultStorageURL(isDemoMode: true)
                    )
                    syncContactAutocompleteIndex()
                    refreshDraftRecoveryStatus()
                    applyLaunchMarkdownDemoIfNeeded()
                    applyLaunchSlashDemoIfNeeded()
                    applyLaunchDeliverabilityDemoIfNeeded()
                }
            }
            .onChange(of: store.composeState.body) { _, _ in
                if (store.isDemoMode || CommandLine.arguments.contains("--demo")),
                   ProcessInfo.processInfo.environment["PLUME_DEMO_MARKDOWN"] == "1",
                   formatMode == .markdown {
                    insertDemoMarkdownSampleIfDefault()
                }
            }
            .onChange(of: store.messages) { _, _ in
                syncContactAutocompleteIndex()
            }
            .onChange(of: store.composeState.sessionId) { oldSessionId, newSessionId in
                previewPresentation.selection = nil
                localSnapshotTask?.cancel()
                localSnapshotTask = nil
                if skipSnapshotForSessionId != oldSessionId {
                    flushMirroredDraftSnapshot(expectedSessionKey: oldSessionId.uuidString)
                }
                draftSaved = false
                sendError = nil
                isSending = false
                showTemplatesPopover = false
                clarityAutoBreakSnapshot = nil
                deliverabilitySubjectSnapshot = nil
                deliverabilityRewriteSnapshot = nil
                clarityAiUndoSnapshot = nil
                lastLinkSanitizeUndo = nil
                showBccField = !store.composeState.bcc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                resetTranslationStateForNewSession()
                store.clearComposePolishState()
                copiedPolishPreview = false
                pendingCloudPolishStyle = nil
                showCloudPolishConfirmAlert = false
                activeComposeSessionKey = newSessionId.uuidString
                mirroredDraftSnapshot = nil
                mirroredDraftSignature = nil
                captureCurrentDraftSnapshotMirror()
                if skipSnapshotForSessionId == oldSessionId {
                    skipSnapshotForSessionId = nil
                    recoveryStatus = .none
                } else {
                    refreshDraftRecoveryStatus()
                }
            }
            .onChange(of: store.composeState.bcc) { _, newValue in
                if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !showBccField {
                    showBccField = true
                }
            }
            .onChange(of: store.isStreamingDraft) { wasStreaming, isStreaming in
                if wasStreaming && !isStreaming
                    && !store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    draftSaved = false
                    scheduleDraftAutosave()
                }
            }
            .onChange(of: store.composeState.suggestedTranslateLanguage) { _, newValue in
                if let suggested = newValue {
                    targetLanguage = suggested
                }
            }
            .onChange(of: store.composeTranslateLocalOnly) { _, localOnly in
                if localOnly && selectedEngine == .ai && isRealCloudAi {
                    cancelInFlightTranslation()
                    selectedEngine = .system
                }
                if localOnly && isRealCloudAi {
                    store.cancelComposePolishStream()
                    cancelBackTranslation()
                }
            }
            .onDisappear {
                removeImagePasteMonitor()
                store.cancelActiveDraftStream()
                store.cancelComposePolishStream()
                translationRequestId += 1
                aiTranslationTask?.cancel()
                aiTranslationTask = nil
                backTranslationTask?.cancel()
                backTranslationTask = nil
                pendingSystemRequest = nil
                translationConfiguration = nil
                autosaveTask?.cancel()
                localSnapshotTask?.cancel()
                localSnapshotTask = nil
                if skipSnapshotForSessionId != store.composeState.sessionId {
                    captureCurrentDraftSnapshotMirror()
                    flushMirroredDraftSnapshot(expectedSessionKey: store.composeState.sessionId.uuidString)
                }
            }
    }

    private func applyComposeAlertsAndTranslation<Content: View>(_ content: Content) -> some View {
        content
            .alert(store.l("compose.polish.cloud_alert.title"), isPresented: $showCloudPolishConfirmAlert) {
                Button(store.l("compose.polish.cloud_alert.confirm_once")) {
                    if let style = pendingCloudPolishStyle {
                        pendingCloudPolishStyle = nil
                        runAiPolish(style: style)
                    }
                }
                Button(store.l("compose.polish.cloud_alert.confirm_remember")) {
                    store.setComposeCloudTranslateConfirmed(true)
                    if let style = pendingCloudPolishStyle {
                        pendingCloudPolishStyle = nil
                        runAiPolish(style: style)
                    }
                }
                Button(store.l("compose.translate.cloud_alert.cancel"), role: .cancel) {
                    pendingCloudPolishStyle = nil
                }
            } message: {
                Text(store.lf("compose.polish.cloud_alert.message", endpointHost))
            }
            .alert(store.l("compose.translate.cloud_alert.title"), isPresented: $showCloudConfirmAlert) {
                Button(store.l("compose.translate.cloud_alert.confirm_once")) {
                    if let target = pendingCloudTarget {
                        pendingCloudTarget = nil
                        runAiTranslation(target: target)
                    } else if pendingCloudBackVerify, let preview = previewResult {
                        pendingCloudBackVerify = false
                        runBackTranslationVerification(for: preview)
                    }
                }
                Button(store.l("compose.translate.cloud_alert.confirm_remember")) {
                    store.setComposeCloudTranslateConfirmed(true)
                    if let target = pendingCloudTarget {
                        pendingCloudTarget = nil
                        runAiTranslation(target: target)
                    } else if pendingCloudBackVerify, let preview = previewResult {
                        pendingCloudBackVerify = false
                        runBackTranslationVerification(for: preview)
                    }
                }
                Button(store.l("compose.translate.cloud_alert.cancel"), role: .cancel) {
                    pendingCloudTarget = nil
                    pendingCloudBackVerify = false
                    pendingAutoVerifyAfterTranslation = false
                }
            } message: {
                Text(store.lf("compose.translate.cloud_alert.message", endpointHost))
            }
            .translationTask(translationConfiguration) { session in
                await handleSystemTranslation(session)
            }
            .sheet(isPresented: $showTableStudio) {
                ComposeTableStudioSheetView(
                    store: store,
                    localeCode: store.effectiveLocaleCode,
                    isDemoMode: store.isDemoMode || CommandLine.arguments.contains("--demo"),
                    onInsertMarkdown: { markdown in
                        insertTableMarkdown(markdown)
                    }
                )
                .plumeThemeScope()
            }
            .sheet(isPresented: $showDeliverabilityAiCoach) {
                deliverabilityAiCoachSheetView()
            }
            .sheet(isPresented: $showClarityAiStudio) {
                clarityAiRewriterSheetView()
            }
    }

    func insertTableMarkdown(_ markdown: String) {
        let updated = ComposeTableStudioEngine.insertTableMarkdown(
            markdown,
            into: store.composeState.body,
            signature: store.activeComposeSignature
        )
        guard updated != store.composeState.body else { return }
        if formatMode == .plain {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                formatMode = .markdown
            }
        }
        store.composeState.body = updated
        draftSaved = false
        scheduleDraftAutosave()
    }

    private func applyLaunchSlashDemoIfNeeded() {
        let isDemoLaunch = store.isDemoMode || CommandLine.arguments.contains("--demo")
        guard isDemoLaunch,
              !hasAppliedDemoSlashSample,
              let mode = ProcessInfo.processInfo.environment["PLUME_DEMO_SLASH_SNIPPETS"],
              !mode.isEmpty else {
            return
        }
        hasAppliedDemoSlashSample = true
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        if mode == "slash" || mode == "1" {
            let prefix = split.editableBody.trimmingCharacters(in: .whitespacesAndNewlines)
            let updatedEditable = prefix.isEmpty ? "/in" : prefix + "\n\n/in"
            store.composeState.body = ComposeSignatureHelper.rejoin(
                editableBody: updatedEditable,
                trailingSignatureBlock: split.trailingSignatureBlock
            )
        } else if (mode == "variables" || mode == "guard"),
                  let sampleTemplate = ComposeSnippetEngine.demoTemplates(
                      localeCode: store.effectiveLocaleCode
                  ).first {
            let rendered = ReplyTemplateRenderer.render(
                body: sampleTemplate.body,
                context: store.composeTemplateContext()
            )
            store.composeState.body = ComposeSignatureHelper.rejoin(
                editableBody: rendered,
                trailingSignatureBlock: split.trailingSignatureBlock
            )
            if mode == "variables" {
                expandSnippetVariablesToken += 1
            }
        }
    }

    private func applyLaunchDeliverabilityDemoIfNeeded() {
        let isDemoLaunch = store.isDemoMode || CommandLine.arguments.contains("--demo")
        guard isDemoLaunch,
              !hasAppliedDemoDeliverabilitySample,
              ProcessInfo.processInfo.environment["PLUME_DEMO_DELIVERABILITY"] == "1" else {
            return
        }
        hasAppliedDemoDeliverabilitySample = true
        applyDeliverabilityDemoSample()
    }

    func applyDeliverabilityDemoSample() {
        let sample = ComposeDeliverabilityEngine.demoSample(localeCode: store.effectiveLocaleCode)
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        deliverabilitySubjectSnapshot = nil
        store.composeState.subject = sample.subject
        store.composeState.body = ComposeSignatureHelper.rejoin(
            editableBody: sample.body,
            trailingSignatureBlock: split.trailingSignatureBlock
        )
    }
}
