import AppKit
import PlumeModels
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
    @State var previewLayout: ComposePreviewLayout = .split
    @State var hasAppliedDemoMarkdownSample: Bool = false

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

    // Compose Translation state
    @State var selectedEngine: TranslationEngine = .system
    @State var targetLanguage: TranslationTargetLanguage = .en
    @State var includeSubject: Bool = true
    @State var isTranslating: Bool = false
    @State var translationError: String? = nil
    @State var previewResult: ComposeTranslationPreview? = nil
    @State var copiedPreview: Bool = false
    @State var undoSnapshot: ComposeUndoSnapshot? = nil

    // Cloud AI confirmation alert
    @State var showCloudConfirmAlert: Bool = false
    @State var pendingCloudTarget: TranslationTargetLanguage? = nil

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

    struct ComposeTranslationPreview: Equatable {
        let engine: TranslationEngine
        let isLocalAI: Bool
        let endpointHost: String
        let targetLanguage: TranslationTargetLanguage
        let originalSubject: String
        let originalBody: String
        let translatedSubject: String?
        let translatedBody: String
    }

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

    var isCloudBlockedByPrivacy: Bool {
        store.composeTranslateLocalOnly && isCloudAi
    }

    var isPolishCloudBlockedByPrivacy: Bool {
        store.composeTranslateLocalOnly && isRealCloudAi
    }

    var canUseAiEngine: Bool {
        isAiConfigured && !isCloudBlockedByPrivacy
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

    var pendingSlashExpansion: (token: String, template: ReplyTemplate)? {
        guard let tokenMatch = ReplyTemplateRenderer.trailingSlashToken(in: store.composeState.body) else {
            return nil
        }
        guard let expansion = ReplyTemplateRenderer.expandTrailingSlash(
            in: store.composeState.body,
            templates: store.replyTemplates,
            context: store.composeTemplateContext()
        ) else {
            return nil
        }
        return (token: tokenMatch.token, template: expansion.matchedTemplate)
    }

    var privacyAccentColor: Color {
        let activeEngine = previewResult?.engine ?? selectedEngine
        let activeIsLocal = previewResult?.isLocalAI ?? isLocalEndpoint
        if activeEngine == .system {
            return palette.accentOtp
        } else if activeIsLocal {
            return palette.accentSuccess
        } else {
            return palette.accentWarning
        }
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
                previewLayout: $previewLayout,
                localeCode: store.effectiveLocaleCode,
                showDemoSampleButton: store.isDemoMode,
                onModeChanged: { newMode in
                    if ComposeFormatPreferenceStore.shouldPersistModeChange(isDemoMode: store.isDemoMode) {
                        formatPreferenceStore.saveDefaultMode(newMode)
                    }
                    if newMode == .plain && previewLayout == .preview {
                        previewLayout = .split
                    }
                },
                onFormattingAction: { action in
                    applyMarkdownFormatting(action)
                },
                onInsertDemoSample: {
                    insertDemoMarkdownSample()
                }
            )

            // Body writing studio (Plain or Markdown Edit / Split / Preview)
            composeBodyStudio
                .frame(minHeight: 220)
                .background(palette.canvasDetail)

            composeStatusPanels

            // Floating Frosted Footer Toolbar
            footerToolbar
                .padding(.horizontal, 12)
                .padding(.top, PlumeMetrics.space1)
                .padding(.bottom, PlumeMetrics.space3)
        }
        .background(palette.canvasDetail)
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
        // Seamless integrated titlebar strip (shares Tier-1 surface with header fields)
        ZStack {
            Text(store.l("window.compose"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)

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
        .frame(height: 36)
        .frame(maxWidth: .infinity)
        .background(palette.canvasList.ignoresSafeArea(.container, edges: .top))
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
        if !store.composeState.attachments.isEmpty {
            attachmentStrip
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.bottom, PlumeMetrics.space2)
                .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
        }

        // Trailing `/shortcut` Quick Template Expansion Pill
        if let slashMatch = pendingSlashExpansion {
            slashExpansionBar(
                token: slashMatch.token,
                template: slashMatch.template
            )
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.bottom, PlumeMetrics.space2)
            .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
        }
    }

    private func applyComposeLifecycle<Content: View>(_ content: Content) -> some View {
        content
            .onAppear {
                targetLanguage = defaultTargetLanguage
                applyLaunchMarkdownDemoIfNeeded()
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
                    contactStore = ContactAutocompleteStore(
                        storageURL: ContactAutocompleteStore.defaultStorageURL(isDemoMode: true)
                    )
                    recoveryStore = LocalDraftRecoveryStore(
                        storageURL: LocalDraftRecoveryStore.defaultStorageURL(isDemoMode: true)
                    )
                    syncContactAutocompleteIndex()
                    refreshDraftRecoveryStatus()
                    applyLaunchMarkdownDemoIfNeeded()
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
                localSnapshotTask?.cancel()
                localSnapshotTask = nil
                if skipSnapshotForSessionId != oldSessionId {
                    flushMirroredDraftSnapshot(expectedSessionKey: oldSessionId.uuidString)
                }
                draftSaved = false
                sendError = nil
                isSending = false
                showTemplatesPopover = false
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
                if localOnly && selectedEngine == .ai && isCloudAi {
                    cancelInFlightTranslation()
                    selectedEngine = .system
                }
                if localOnly && isRealCloudAi {
                    store.cancelComposePolishStream()
                }
            }
            .onDisappear {
                removeImagePasteMonitor()
                store.cancelActiveDraftStream()
                store.cancelComposePolishStream()
                translationRequestId += 1
                aiTranslationTask?.cancel()
                aiTranslationTask = nil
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
                    }
                }
                Button(store.l("compose.translate.cloud_alert.confirm_remember")) {
                    store.setComposeCloudTranslateConfirmed(true)
                    if let target = pendingCloudTarget {
                        pendingCloudTarget = nil
                        runAiTranslation(target: target)
                    }
                }
                Button(store.l("compose.translate.cloud_alert.cancel"), role: .cancel) {
                    pendingCloudTarget = nil
                }
            } message: {
                Text(store.lf("compose.translate.cloud_alert.message", endpointHost))
            }
            .translationTask(translationConfiguration) { session in
                await handleSystemTranslation(session)
            }
    }
}
