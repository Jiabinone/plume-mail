import AppKit
import PlumeModels
import SwiftUI
import Translation
import UniformTypeIdentifiers

struct ComposeWindowView: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var draftSaved: Bool = false
    @State private var isSending: Bool = false
    @State private var sendError: String? = nil
    @State private var followUpEnabled: Bool = false
    @State private var followUpDays: Int = 3
    @State private var showSchedulePicker: Bool = false
    @State private var scheduleDate: Date = Date().addingTimeInterval(3600)
    @State private var autosaveTask: Task<Void, Never>? = nil
    @State private var showBccField: Bool = false
    @State private var isDropTargeted: Bool = false
    @State private var pasteMonitor: Any? = nil
    @State private var showTemplatesPopover: Bool = false

    // Markdown Rich Compose state
    @State private var formatPreferenceStore = ComposeFormatPreferenceStore()
    @State private var formatMode: ComposeFormatMode = .plain
    @State private var previewLayout: ComposePreviewLayout = .split
    @State private var hasAppliedDemoMarkdownSample: Bool = false

    // Contact Autocomplete & Local Draft Recovery state
    @State private var contactStore = ContactAutocompleteStore()
    @State private var recoveryStore = LocalDraftRecoveryStore()
    @State private var recoveryStatus: DraftRecoveryStatus = .none
    @State private var localSnapshotTask: Task<Void, Never>? = nil
    @State private var activeComposeSessionKey: String = ""
    @State private var skipSnapshotForSessionId: UUID? = nil
    @State private var mirroredDraftSnapshot: LocalDraftSnapshot? = nil
    @State private var mirroredDraftSignature: String? = nil
    @State private var autocompleteRevision: Int = 0

    // Compose Translation state
    @State private var selectedEngine: TranslationEngine = .system
    @State private var targetLanguage: TranslationTargetLanguage = .en
    @State private var includeSubject: Bool = true
    @State private var isTranslating: Bool = false
    @State private var translationError: String? = nil
    @State private var previewResult: ComposeTranslationPreview? = nil
    @State private var copiedPreview: Bool = false
    @State private var undoSnapshot: ComposeUndoSnapshot? = nil

    // Cloud AI confirmation alert
    @State private var showCloudConfirmAlert: Bool = false
    @State private var pendingCloudTarget: TranslationTargetLanguage? = nil

    // Compose AI Polish state
    @State private var selectedPolishStyle: ComposePolishStyle = .clarity
    @State private var polishIncludeSubject: Bool = false
    @State private var copiedPolishPreview: Bool = false
    @State private var showCloudPolishConfirmAlert: Bool = false
    @State private var pendingCloudPolishStyle: ComposePolishStyle? = nil

    // Apple on-device TranslationSession state
    @State private var translationConfiguration: TranslationSession.Configuration? = nil
    @State private var pendingSystemRequest: PendingSystemComposeTranslation? = nil
    @State private var aiTranslationTask: Task<Void, Never>? = nil
    @State private var translationRequestId: Int = 0

    private struct ComposeTranslationPreview: Equatable {
        let engine: TranslationEngine
        let isLocalAI: Bool
        let endpointHost: String
        let targetLanguage: TranslationTargetLanguage
        let originalSubject: String
        let originalBody: String
        let translatedSubject: String?
        let translatedBody: String
    }

    private enum ApplyMode: Equatable {
        case replace(TranslationTargetLanguage)
        case bilingual(TranslationTargetLanguage)
        case polish(ComposePolishStyle)
    }

    private struct ComposeUndoSnapshot: Equatable {
        let subject: String
        let body: String
        let mode: ApplyMode
    }

    private struct PendingSystemComposeTranslation {
        let requestId: Int
        let originalSubject: String
        let body: String
        let includeSubject: Bool
        let target: TranslationTargetLanguage
    }

    private struct SendableSessionBox: @unchecked Sendable {
        let session: TranslationSession
    }

    private var defaultTargetLanguage: TranslationTargetLanguage {
        store.composeState.suggestedTranslateLanguage
            ?? (store.effectiveLocaleCode.hasPrefix("zh") ? .en : .zhHans)
    }

    private var isLocalEndpoint: Bool {
        store.settings.ai.isLocalEndpoint
    }

    private var endpointHost: String {
        store.settings.ai.endpointDisplayHost
    }

    private var isAiConfigured: Bool {
        store.settings.ai.enabled || store.isDemoMode
    }

    private var isCloudAi: Bool {
        !isLocalEndpoint
    }

    private var isRealCloudAi: Bool {
        store.settings.ai.enabled && !isLocalEndpoint
    }

    private var isCloudBlockedByPrivacy: Bool {
        store.composeTranslateLocalOnly && isCloudAi
    }

    private var isPolishCloudBlockedByPrivacy: Bool {
        store.composeTranslateLocalOnly && isRealCloudAi
    }

    private var canUseAiEngine: Bool {
        isAiConfigured && !isCloudBlockedByPrivacy
    }

    private var hasTranslatableContent: Bool {
        !store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasValidRecipient: Bool {
        ComposeRecipientValidation.validate(
            to: store.composeState.to,
            cc: store.composeState.cc,
            bcc: store.composeState.bcc
        ).isValid
    }

    private var hasUploadingAttachments: Bool {
        store.composeState.attachments.contains(where: \.isUploading)
    }

    private var hasFailedAttachments: Bool {
        store.composeState.attachments.contains(where: { $0.error != nil })
    }

    private var canSendNow: Bool {
        !isSending && hasValidRecipient && !hasUploadingAttachments && !hasFailedAttachments
    }

    private var pendingSlashExpansion: (token: String, template: ReplyTemplate)? {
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

    private var privacyAccentColor: Color {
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
        VStack(spacing: 0) {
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

            // Header fields (Tier-1 recessed metadata studio strip)
            VStack(spacing: 0) {
                headerRow(label: store.l("compose.from")) {
                    HStack(spacing: PlumeMetrics.space2) {
                        fromAccountMenu
                        Spacer(minLength: PlumeMetrics.space2)
                    }
                }

                hairlineDivider

                headerRow(label: store.l("compose.to"), topAlignLabel: true) {
                    PlumeRecipientField(
                        text: $store.composeState.to,
                        placeholder: store.l("compose.to_placeholder"),
                        removeAccessibilityFormat: { store.lf("compose.recipient.remove", $0) },
                        localeCode: store.effectiveLocaleCode,
                        contactStore: contactStore,
                        autocompleteRevision: $autocompleteRevision
                    ) {
                        draftSaved = false
                        scheduleDraftAutosave()
                    }
                }
                .zIndex(4)

                hairlineDivider

                headerRow(label: store.l("compose.cc"), topAlignLabel: true) {
                    HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
                        PlumeRecipientField(
                            text: $store.composeState.cc,
                            placeholder: store.l("compose.cc_placeholder"),
                            removeAccessibilityFormat: { store.lf("compose.recipient.remove", $0) },
                            localeCode: store.effectiveLocaleCode,
                            contactStore: contactStore,
                            autocompleteRevision: $autocompleteRevision
                        ) {
                            draftSaved = false
                            scheduleDraftAutosave()
                        }

                        if !showBccField {
                            Button {
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    showBccField = true
                                }
                            } label: {
                                Text(store.l("compose.bcc_toggle"))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.inkSecondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                                            .fill(palette.surfaceSubtle)
                                    )
                                    .overlay(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                            .help(store.l("compose.bcc_toggle_help"))
                            .fixedSize()
                        }
                    }
                }
                .zIndex(3)

                if showBccField {
                    hairlineDivider

                    headerRow(label: store.l("compose.bcc"), topAlignLabel: true) {
                        PlumeRecipientField(
                            text: $store.composeState.bcc,
                            placeholder: store.l("compose.bcc_placeholder"),
                            removeAccessibilityFormat: { store.lf("compose.recipient.remove", $0) },
                            localeCode: store.effectiveLocaleCode,
                            contactStore: contactStore,
                            autocompleteRevision: $autocompleteRevision
                        ) {
                            draftSaved = false
                            scheduleDraftAutosave()
                        }
                    }
                    .zIndex(2)
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                }

                hairlineDivider

                headerRow(label: store.l("compose.subject")) {
                    ZStack(alignment: .leading) {
                        if store.composeState.subject.isEmpty {
                            Text(store.l("compose.subject_placeholder"))
                                .plumeFont(PlumeTypography.cardTitle)
                                .foregroundStyle(palette.isDark ? palette.inkTertiary.opacity(0.95) : palette.inkTertiary)
                                .allowsHitTesting(false)
                        }
                        TextField("", text: $store.composeState.subject)
                            .textFieldStyle(.plain)
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                            .onChange(of: store.composeState.subject) { _, _ in
                                draftSaved = false
                                scheduleDraftAutosave()
                            }
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.top, 2)
            .padding(.bottom, PlumeMetrics.space1)
            .background(palette.canvasList)
            .zIndex(20)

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
                    if !(store.isDemoMode && ProcessInfo.processInfo.environment["PLUME_DEMO_MARKDOWN"] == "1") {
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
            nonisolated(unsafe) let nonIsolatedSession = session
            guard let pending = pendingSystemRequest else { return }
            pendingSystemRequest = nil
            let requestId = pending.requestId
            guard requestId == translationRequestId else { return }

            let lines = pending.body.components(separatedBy: "\n")
            var requests: [TranslationSession.Request] = []
            let trimmedSubject = pending.originalSubject.trimmingCharacters(in: .whitespacesAndNewlines)
            let shouldTranslateSubject = pending.includeSubject && !trimmedSubject.isEmpty
            if shouldTranslateSubject {
                requests.append(TranslationSession.Request(sourceText: pending.originalSubject, clientIdentifier: "subject"))
            }
            for (idx, line) in lines.enumerated() {
                if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                    requests.append(TranslationSession.Request(sourceText: line, clientIdentifier: "l-\(idx)"))
                }
            }

            guard !requests.isEmpty else {
                guard requestId == translationRequestId else { return }
                isTranslating = false
                translationError = store.l("compose.translate.error.empty")
                return
            }

            do {
                let responses = try await Self.performTranslations(nonIsolatedSession, requests: requests)
                guard !Task.isCancelled, requestId == translationRequestId else { return }
                var translatedSubject: String? = nil
                var translatedLines = lines

                for resp in responses {
                    if resp.clientIdentifier == "subject" {
                        translatedSubject = resp.targetText
                    } else if let cid = resp.clientIdentifier, cid.hasPrefix("l-"),
                              let idx = Int(cid.dropFirst(2)),
                              translatedLines.indices.contains(idx) {
                        translatedLines[idx] = resp.targetText
                    }
                }

                let joinedBody = translatedLines.joined(separator: "\n")
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isTranslating = false
                    translationError = nil
                    copiedPreview = false
                    previewResult = ComposeTranslationPreview(
                        engine: .system,
                        isLocalAI: false,
                        endpointHost: "",
                        targetLanguage: pending.target,
                        originalSubject: pending.originalSubject,
                        originalBody: pending.body,
                        translatedSubject: shouldTranslateSubject ? translatedSubject : nil,
                        translatedBody: joinedBody
                    )
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, requestId == translationRequestId else { return }
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isTranslating = false
                    translationError = store.lf("compose.translate.error.failed", error.localizedDescription)
                }
            }
        }
    }

    // MARK: - Header Helpers

    private var selectedComposeAccount: AccountInfo? {
        store.accounts.first(where: { $0.id == store.composeState.accountId }) ?? store.accounts.first
    }

    private static func accountMenuDotImage(for color: AccountColor) -> NSImage {
        let size = NSSize(width: 8, height: 8)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor(color.swiftUIColor).setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    private var fromAccountMenu: some View {
        let current = selectedComposeAccount
        let displayLabel = current.map { "\($0.displayName) <\($0.email.address)>" } ?? ""
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let accountSelection = Binding<String>(
            get: { store.composeState.accountId },
            set: { newAccountId in
                store.switchComposeAccount(to: newAccountId)
                draftSaved = false
                scheduleDraftAutosave()
            }
        )
        return Menu {
            Picker(selection: accountSelection) {
                ForEach(store.accounts) { acct in
                    Label {
                        Text("\(acct.displayName) <\(acct.email.address)>")
                    } icon: {
                        Image(nsImage: Self.accountMenuDotImage(for: acct.color))
                    }
                    .tag(acct.id)
                }
            } label: {
                EmptyView()
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 7) {
                if let current {
                    Circle()
                        .fill(current.color.swiftUIColor)
                        .frame(width: 7.5, height: 7.5)
                }
                Text(displayLabel)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(pillShape.fill(palette.surfaceCard))
            .overlay(pillShape.strokeBorder(palette.borderStrong.opacity(palette.isDark ? 0.72 : 0.65), lineWidth: 1))
            .contentShape(pillShape)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(palette.borderSubtle)
            .frame(height: 1)
    }

    @ViewBuilder
    private func headerRow<Content: View>(
        label: String,
        topAlignLabel: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: topAlignLabel ? .firstTextBaseline : .center, spacing: PlumeMetrics.space2) {
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)
                .frame(width: 56, alignment: .leading)
                .padding(.top, topAlignLabel ? 4 : 0)

            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, PlumeMetrics.space2)
    }

    // MARK: - Floating Footer Toolbar

    private var footerToolbar: some View {
        PlumeFloatingBar(
            shape: .rounded(PlumeMetrics.radiusMd),
            borderColor: palette.isDark ? nil : palette.borderSubtle,
            horizontalPadding: 9,
            verticalPadding: PlumeMetrics.space2
        ) {
            HStack(spacing: 5) {
                HStack(spacing: 6) {
                    Toggle(store.lf("compose.followup_toggle", Int64(followUpDays)), isOn: $followUpEnabled)
                        .toggleStyle(.checkbox)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.isDark ? palette.inkPrimary.opacity(0.84) : palette.inkSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    if followUpEnabled {
                        Picker("", selection: $followUpDays) {
                            ForEach([1, 3, 5, 7], id: \.self) { days in
                                Text(store.lf("compose.followup_days", Int64(days))).tag(days)
                            }
                        }
                        .labelsHidden()
                        .controlSize(.small)
                        .frame(width: 60)
                    }
                }
                .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 6)

                if store.isStreamingDraft {
                    HStack(spacing: 6) {
                        if reduceMotion {
                            Circle()
                                .fill(palette.accentAi)
                                .frame(width: 6, height: 6)
                        } else {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.75)
                                .frame(width: 12, height: 12)
                        }
                        Text(store.l("ai.stream.drafting"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentAi)
                        Button {
                            store.cancelActiveDraftStream()
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "stop.fill")
                                    .font(.system(size: 8.5, weight: .semibold))
                                Text(store.l("ai.stream.stop"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.medium)
                            }
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                                    .fill(palette.accentAi.opacity(palette.isDark ? 0.22 : 0.14))
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                        .keyboardShortcut(.cancelAction)
                        .help(store.l("ai.stream.stop_help"))
                        .accessibilityLabel(store.l("ai.stream.stop_help"))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                            .fill(palette.accentAiSoft)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                            .strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1)
                    )
                    .transition(.opacity)
                }

                if isSending {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text(store.l("compose.sending"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .transition(.opacity)
                }

                attachButton

                templatesButton

                polishMenu

                translateMenu

                if showSchedulePicker {
                    DatePicker("", selection: $scheduleDate, in: Date()...)
                        .labelsHidden()
                        .controlSize(.small)

                    Button {
                        Task {
                            await performSend(sendAt: scheduleDate)
                        }
                    } label: {
                        Text(store.l("compose.confirm_schedule"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.accentPrimarySoft)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1)
                            )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .disabled(!canSendNow)
                    .opacity(canSendNow ? 1 : 0.45)
                }

                scheduleMenu

                sendPrimaryButton
            }
        }
    }

    private var attachButton: some View {
        let count = store.composeState.attachments.count
        let isActive = count > 0
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Button {
            openAttachmentPicker()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "paperclip")
                    .font(.system(size: 12, weight: .medium))
                if isActive {
                    Text("\(count)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            Capsule()
                                .fill(palette.accentPrimary.opacity(palette.isDark ? 0.22 : 0.14))
                        )
                }
            }
            .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, isActive ? 7 : 8)
            .padding(.vertical, 6)
            .background(
                pillShape.fill(isActive ? palette.accentPrimarySoft : palette.surfaceSubtle)
            )
            .overlay(
                pillShape.strokeBorder(
                    isActive
                        ? palette.accentPrimary.opacity(0.32)
                        : palette.borderStrong.opacity(0.72),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .fixedSize()
        .help(store.l("compose.attach.button_help"))
        .accessibilityLabel(store.l("compose.attach.button_help"))
    }

    private var templatesButton: some View {
        let isActive = showTemplatesPopover
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Button {
            showTemplatesPopover.toggle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "text.insert")
                    .font(.system(size: 12, weight: .medium))
                Text(store.l("compose.templates.button"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
            }
            .foregroundStyle(isActive ? palette.accentPrimary : palette.inkPrimary)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 6)
            .background(
                pillShape.fill(isActive ? palette.accentPrimarySoft : palette.surfaceSubtle)
            )
            .overlay(
                pillShape.strokeBorder(
                    isActive
                        ? palette.accentPrimary.opacity(0.32)
                        : palette.borderStrong.opacity(0.72),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize()
        .help(store.l("compose.templates.help"))
        .accessibilityLabel(store.l("compose.templates.help"))
        .popover(isPresented: $showTemplatesPopover, arrowEdge: .top) {
            ReplyTemplatesPopover(
                store: store,
                onInsert: { template in
                    store.insertReplyTemplateIntoCompose(template)
                    draftSaved = false
                    scheduleDraftAutosave()
                },
                onDismiss: {
                    showTemplatesPopover = false
                }
            )
        }
    }

    private func slashExpansionBar(
        token: String,
        template: ReplyTemplate
    ) -> some View {
        let pillShape = Capsule()
        return HStack(spacing: PlumeMetrics.space2) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    if store.expandTrailingSlashInCompose() {
                        draftSaved = false
                        scheduleDraftAutosave()
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "text.insert")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)

                    Text(store.lf("compose.templates.expand_slash", token, template.title))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(pillShape.fill(palette.accentPrimarySoft))
                .overlay(
                    pillShape.strokeBorder(
                        palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.28),
                        lineWidth: 1
                    )
                )
                .contentShape(pillShape)
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()

            Spacer()
        }
    }

    private var attachmentStrip: some View {
        let attachments = store.composeState.attachments
        let totalSize = ComposeAttachmentLimits.totalBytes(of: attachments)
        return HStack(spacing: PlumeMetrics.space2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PlumeMetrics.space2) {
                    ForEach(attachments) { att in
                        attachmentPill(att)
                    }
                }
                .padding(.vertical, 1)
            }

            if attachments.count > 1 {
                Text(store.lf(
                    "compose.attach.total_size",
                    Int64(attachments.count),
                    ComposeAttachment.formattedByteSize(totalSize)
                ))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .fixedSize()
            }
        }
    }

    private func attachmentPill(_ att: ComposeAttachment) -> some View {
        let hasError = att.error != nil
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return HStack(spacing: 6) {
            if att.isUploading {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.72)
                    .frame(width: 12, height: 12)
            } else {
                Image(systemName: hasError ? "exclamationmark.triangle.fill" : att.sfSymbolName)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(hasError ? palette.accentDanger : palette.accentPrimary)
            }

            Text(att.filename)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(hasError ? palette.accentDanger : palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 160, alignment: .leading)

            Text(att.formattedSize)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(hasError ? palette.accentDanger.opacity(0.85) : palette.inkTertiary)
                .fixedSize()

            Button {
                Task {
                    await store.removeComposeAttachment(id: att.id)
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(hasError ? palette.accentDanger : palette.inkTertiary)
                    .frame(width: 15, height: 15)
                    .contentShape(Circle())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.90))
            .help(store.lf("compose.attach.remove_help", att.filename))
            .accessibilityLabel(store.lf("compose.attach.remove_help", att.filename))
        }
        .padding(.leading, 8)
        .padding(.trailing, 5)
        .padding(.vertical, 5)
        .background(
            pillShape.fill(hasError ? palette.accentDangerSoft : palette.surfaceCard)
        )
        .overlay(
            pillShape.strokeBorder(
                hasError
                    ? palette.accentDanger.opacity(palette.isDark ? 0.45 : 0.34)
                    : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .help(att.error ?? "\(att.filename) (\(att.formattedSize))")
    }

    private var dropTargetOverlay: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return ZStack {
            shape
                .fill(palette.accentPrimarySoft.opacity(palette.isDark ? 0.48 : 0.62))
                .overlay(
                    shape.strokeBorder(
                        palette.accentPrimary.opacity(0.75),
                        style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])
                    )
                )
                .padding(10)

            HStack(spacing: 8) {
                Image(systemName: "paperclip")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(store.l("compose.attach.drop_hint"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(palette.surfaceCard)
            )
            .overlay(
                Capsule()
                    .strokeBorder(palette.accentPrimary.opacity(0.35), lineWidth: 1)
            )
            .plumeShadow(palette.shadowAmbient)
        }
        .allowsHitTesting(false)
        .transition(.opacity)
    }

    private var sendPrimaryButton: some View {
        let isDisabled = !canSendNow
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        return Button {
            Task {
                await performSend(sendAt: nil)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                Text(store.l("compose.send"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(
                isDisabled
                    ? palette.inkOnAccent.opacity(palette.isDark ? 0.68 : 0.88)
                    : palette.inkOnAccent
            )
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                pillShape.fill(
                    isDisabled
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.45)
                        : palette.accentPrimary
                )
            )
            .overlay(
                pillShape.strokeBorder(
                    isDisabled
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.32 : 0.24)
                        : Color.white.opacity(palette.isDark ? 0.20 : 0.14),
                    lineWidth: 1
                )
            )
            .plumeShadow(palette.shadowContact)
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .fixedSize()
        .keyboardShortcut(.return, modifiers: .command)
        .disabled(isDisabled)
    }

    private var scheduleMenu: some View {
        let isDisabled = !canSendNow
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Menu {
            Button(store.l("compose.send_in_1h")) {
                Task {
                    await performSend(sendAt: Date().addingTimeInterval(3600))
                }
            }
            Button(store.l("compose.tomorrow_9am")) {
                let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
                let nineAm = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
                Task {
                    await performSend(sendAt: nineAm)
                }
            }
            Button(store.l("compose.pick_custom_time")) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showSchedulePicker.toggle()
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 12, weight: .medium))
                Text(store.l("compose.schedule"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(isDisabled ? palette.inkSecondary : palette.inkTertiary)
            }
            .foregroundStyle(
                showSchedulePicker
                    ? palette.accentPrimary
                    : (isDisabled ? (palette.isDark ? Color.white : palette.inkPrimary) : palette.inkPrimary)
            )
            .padding(.horizontal, 8.5)
            .padding(.vertical, 6)
            .background(
                pillShape.fill(
                    showSchedulePicker
                        ? palette.accentPrimarySoft
                        : (isDisabled && palette.isDark ? Color.white.opacity(0.11) : palette.surfaceSubtle)
                )
            )
            .overlay(
                pillShape.strokeBorder(
                    showSchedulePicker
                        ? palette.accentPrimary.opacity(0.32)
                        : (isDisabled && palette.isDark ? Color.white.opacity(0.20) : palette.borderStrong.opacity(0.72)),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
        .disabled(isDisabled)
    }

    // MARK: - AI Polish Menu & Preview Panel

    private var polishMenu: some View {
        let isPolishActive = store.isPolishingDraft || store.polishPreviewVisible
        let isSubtleIdle = !isPolishActive && !hasTranslatableContent
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        return Menu {
            if !isAiConfigured {
                Button {
                    store.selectedSettingsTab = .ai
                    openSettings()
                } label: {
                    Label(store.l("compose.polish.menu.open_ai_settings"), systemImage: "gearshape")
                }
            } else {
                Section(store.l("compose.polish.menu.styles_section")) {
                    ForEach(ComposePolishStyle.allCases) { style in
                        Button {
                            selectedPolishStyle = style
                            triggerPolish(style: style)
                        } label: {
                            Label(
                                style.localizedTitle(localeCode: store.effectiveLocaleCode),
                                systemImage: style.sfSymbol
                            )
                        }
                        .disabled(isPolishCloudBlockedByPrivacy)
                    }
                }

                Divider()

                Toggle(store.l("compose.polish.menu.include_subject"), isOn: $polishIncludeSubject)

                if isPolishCloudBlockedByPrivacy {
                    Divider()
                    Text(store.l("compose.translate.menu.ai_blocked_local_only"))
                }
            }
        } label: {
            HStack(spacing: 5) {
                if store.isPolishingDraft && !reduceMotion {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.7)
                        .frame(width: 12, height: 12)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11.5, weight: .medium))
                }
                Text(store.l("compose.polish.button"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(isPolishActive ? palette.accentAi.opacity(0.85) : palette.inkTertiary)
            }
            .foregroundStyle(
                isPolishActive
                    ? palette.accentAi
                    : (isSubtleIdle ? palette.inkSecondary : palette.inkPrimary)
            )
            .padding(.horizontal, 8.5)
            .padding(.vertical, 6)
            .background(
                pillShape.fill(isPolishActive ? palette.accentAiSoft : palette.surfaceSubtle)
            )
            .overlay(
                pillShape.strokeBorder(
                    isPolishActive
                        ? palette.accentAi.opacity(0.34)
                        : palette.borderStrong.opacity(0.72),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
        .help(store.l("compose.polish.button_help"))
    }

    private var polishPreviewPanel: some View {
        let isLocalOrDemo = store.polishStreamIsLocalAI || (!store.settings.ai.enabled && store.isDemoMode)
        let host = store.polishStreamEndpointHost.isEmpty ? "Demo" : store.polishStreamEndpointHost
        let accentColor = isLocalOrDemo ? palette.accentAi : palette.accentWarning
        let hasPreviewText = !store.polishPreviewBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !(store.polishPreviewSubject?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: accentColor
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(store.lf(
                        "compose.polish.preview.title",
                        store.polishStreamStyle.localizedTitle(localeCode: store.effectiveLocaleCode)
                    ))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                    if isLocalOrDemo {
                        Label(store.lf("compose.translate.badge.local_ai", host), systemImage: "desktopcomputer")
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.accentSuccess)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(palette.accentSuccessSoft)
                            .clipShape(Capsule())
                    } else {
                        Label(store.lf("compose.translate.badge.cloud_ai", host), systemImage: "cloud")
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(palette.accentWarningSoft)
                            .clipShape(Capsule())
                    }

                    Spacer()

                    if store.isPolishingDraft {
                        Button {
                            store.cancelComposePolishStream()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "stop.fill")
                                    .font(.system(size: 8.5, weight: .semibold))
                                Text(store.l("compose.polish.preview.stop"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.medium)
                            }
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.accentAiSoft)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(palette.accentAi.opacity(0.30), lineWidth: 1)
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    }

                    PlumeIconButton(
                        systemImage: "xmark",
                        size: 22,
                        iconSize: 10,
                        helpText: store.l("compose.translate.preview.close")
                    ) {
                        dismissPolishPreview()
                    }
                }

                if let err = store.polishStreamError {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accentWarning)
                        Text(err)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(3)
                    }
                    .padding(.vertical, PlumeMetrics.space1)
                } else {
                    if store.isPolishingDraft && !hasPreviewText {
                        HStack(spacing: PlumeMetrics.space2) {
                            ProgressView()
                                .controlSize(.small)
                            Text(store.l("compose.polish.preview.streaming"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                        }
                        .padding(.vertical, PlumeMetrics.space1)
                    }

                    if let polishedSubj = store.polishPreviewSubject,
                       !polishedSubj.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(store.lf("compose.translate.preview.subject_prefix", polishedSubj))
                            .plumeFont(PlumeTypography.rowSubjectUnread)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .lineLimit(2)
                    }

                    if !store.polishPreviewBody.isEmpty {
                        ScrollView {
                            Text(store.polishPreviewBody)
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 132)
                        .padding(PlumeMetrics.space2 + 2)
                        .background(palette.canvasDetail.opacity(palette.isDark ? 0.72 : 0.90))
                        .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                    }

                    if !store.isPolishingDraft && hasPreviewText {
                        HStack(spacing: PlumeMetrics.space2) {
                            Button {
                                applyPolishReplacement()
                            } label: {
                                Text(store.l("compose.polish.preview.replace"))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkOnAccent)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .fill(palette.accentPrimary)
                                    )
                            }
                            .buttonStyle(PlumePressButtonStyle())

                            Button {
                                copyPolishPreviewToPasteboard()
                            } label: {
                                HStack(spacing: 4) {
                                    if copiedPolishPreview {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                    }
                                    Text(
                                        copiedPolishPreview
                                            ? store.l("compose.translate.preview.copied")
                                            : store.l("compose.translate.preview.copy")
                                    )
                                }
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(copiedPolishPreview ? palette.accentSuccess : palette.inkSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(copiedPolishPreview ? palette.accentSuccessSoft : palette.surfaceSubtle)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(
                                            copiedPolishPreview ? palette.accentSuccess.opacity(0.32) : palette.borderSubtle,
                                            lineWidth: 1
                                        )
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle())

                            Button {
                                triggerPolish(style: store.polishStreamStyle)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 10, weight: .semibold))
                                    Text(store.l("compose.polish.preview.retry"))
                                }
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.surfaceSubtle)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle())

                            Spacer()
                        }
                        .padding(.top, 2)
                    }
                }
            }
        }
    }

    // MARK: - Translate Menu

    private var translateMenu: some View {
        let isTranslateActive = isTranslating || previewResult != nil
        let isSubtleIdle = !isTranslateActive && !hasTranslatableContent
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Menu {
            Button {
                triggerTranslation(target: targetLanguage, engine: selectedEngine)
            } label: {
                Label(
                    "\(store.l("compose.translate.menu.translate_now")) → \(targetLanguage.nativeName)",
                    systemImage: "translate"
                )
            }

            Divider()

            Section(store.l("compose.translate.menu.target_section")) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    let labelText: String = {
                        if store.composeState.suggestedTranslateLanguage == lang {
                            return "\(lang.nativeName) · \(store.l("compose.translate.menu.suggested_badge"))"
                        }
                        return lang.nativeName
                    }()
                    Button {
                        targetLanguage = lang
                        triggerTranslation(target: lang, engine: selectedEngine)
                    } label: {
                        if targetLanguage == lang {
                            Label(labelText, systemImage: "checkmark")
                        } else {
                            Text(labelText)
                        }
                    }
                }
            }

            Section(store.l("compose.translate.menu.engine_section")) {
                Button {
                    switchEngine(to: .system)
                } label: {
                    if selectedEngine == .system {
                        Label(store.l("compose.translate.menu.system_offline"), systemImage: "checkmark")
                    } else {
                        Text(store.l("compose.translate.menu.system_offline"))
                    }
                }

                Button {
                    switchEngine(to: .ai)
                } label: {
                    let aiLabel: String = {
                        if !isAiConfigured {
                            return store.l("compose.translate.menu.ai_disabled")
                        } else if isLocalEndpoint {
                            return store.lf("compose.translate.menu.ai_local", endpointHost)
                        } else if isCloudBlockedByPrivacy {
                            return store.l("compose.translate.menu.ai_blocked_local_only")
                        } else {
                            return store.lf("compose.translate.menu.ai_cloud", endpointHost)
                        }
                    }()
                    if selectedEngine == .ai && canUseAiEngine {
                        Label(aiLabel, systemImage: "checkmark")
                    } else {
                        Text(aiLabel)
                    }
                }
                .disabled(!canUseAiEngine)
            }

            Divider()

            Toggle(store.l("compose.translate.menu.include_subject"), isOn: $includeSubject)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "translate")
                    .font(.system(size: 12, weight: .medium))
                Text(store.l("compose.translate.button"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(isTranslateActive ? palette.accentPrimary.opacity(0.85) : palette.inkTertiary)
            }
            .foregroundStyle(
                isTranslateActive
                    ? palette.accentPrimary
                    : (isSubtleIdle ? palette.inkSecondary : palette.inkPrimary)
            )
            .padding(.horizontal, 8.5)
            .padding(.vertical, 6)
            .background(
                pillShape.fill(isTranslateActive ? palette.accentPrimarySoft : palette.surfaceSubtle)
            )
            .overlay(
                pillShape.strokeBorder(
                    isTranslateActive
                        ? palette.accentPrimary.opacity(0.32)
                        : palette.borderStrong.opacity(0.72),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
        .help(store.l("compose.translate.button_help"))
    }

    // MARK: - Translation Preview Panel

    private var translationPreviewPanel: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: privacyAccentColor
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "translate")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                    Text(store.lf(
                        "compose.translate.preview.title",
                        (previewResult?.targetLanguage ?? targetLanguage).nativeName
                    ))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                    privacyBadge

                    Spacer()

                    PlumeIconButton(
                        systemImage: "xmark",
                        size: 22,
                        iconSize: 10,
                        helpText: store.l("compose.translate.preview.close")
                    ) {
                        dismissTranslationPreview()
                    }
                }

                if isTranslating {
                    HStack(spacing: PlumeMetrics.space2) {
                        ProgressView()
                            .controlSize(.small)
                        Text(
                            selectedEngine == .system
                                ? store.l("compose.translate.loading_offline")
                                : store.lf("compose.translate.loading_ai", endpointHost)
                        )
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.vertical, PlumeMetrics.space1)
                } else if let err = translationError {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accentWarning)
                        Text(err)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(3)
                    }
                    .padding(.vertical, PlumeMetrics.space1)
                } else if let preview = previewResult {
                    if let translatedSubject = preview.translatedSubject,
                       !translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(store.lf("compose.translate.preview.subject_prefix", translatedSubject))
                            .plumeFont(PlumeTypography.rowSubjectUnread)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .lineLimit(2)
                    }

                    ScrollView {
                        Text(preview.translatedBody)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 132)
                    .padding(PlumeMetrics.space2 + 2)
                    .background(palette.canvasDetail.opacity(palette.isDark ? 0.72 : 0.90))
                    .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )

                    HStack(spacing: PlumeMetrics.space2) {
                        Button {
                            applyReplacement(preview)
                        } label: {
                            Text(store.l("compose.translate.preview.replace"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkOnAccent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.accentPrimary)
                                )
                        }
                        .buttonStyle(PlumePressButtonStyle())

                        Button {
                            applyBilingual(preview)
                        } label: {
                            Text(store.l("compose.translate.preview.insert_bilingual"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.surfaceSubtle)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                                )
                        }
                        .buttonStyle(PlumePressButtonStyle())

                        Button {
                            copyPreviewToPasteboard(preview)
                        } label: {
                            HStack(spacing: 4) {
                                if copiedPreview {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .bold))
                                }
                                Text(
                                    copiedPreview
                                        ? store.l("compose.translate.preview.copied")
                                        : store.l("compose.translate.preview.copy")
                                )
                            }
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(copiedPreview ? palette.accentSuccess : palette.inkSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(copiedPreview ? palette.accentSuccessSoft : palette.surfaceSubtle)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(
                                        copiedPreview ? palette.accentSuccess.opacity(0.32) : palette.borderSubtle,
                                        lineWidth: 1
                                    )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())

                        Spacer()
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    @ViewBuilder
    private var privacyBadge: some View {
        let activeEngine = previewResult?.engine ?? selectedEngine
        let activeIsLocal = previewResult?.isLocalAI ?? isLocalEndpoint
        let activeHost = previewResult?.endpointHost ?? endpointHost

        if activeEngine == .system {
            Label(store.l("compose.translate.badge.offline"), systemImage: "lock.shield.fill")
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.accentOtp)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(palette.accentOtpSoft)
                .clipShape(Capsule())
        } else if activeIsLocal {
            Label(store.lf("compose.translate.badge.local_ai", activeHost), systemImage: "desktopcomputer")
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.accentSuccess)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(palette.accentSuccessSoft)
                .clipShape(Capsule())
        } else {
            Label(store.lf("compose.translate.badge.cloud_ai", activeHost), systemImage: "cloud")
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.accentWarning)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(palette.accentWarningSoft)
                .clipShape(Capsule())
        }
    }

    // MARK: - Post-Apply Undo Strip & Send Error Banner

    private func undoStrip(_ undo: ComposeUndoSnapshot) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 10),
            elevation: .flat,
            accentBarColor: palette.accentPrimary,
            tint: palette.accentPrimary
        ) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "arrow.uturn.backward.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(palette.accentPrimary)
                Text(undoDescription(for: undo))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                Spacer()
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        store.composeState.subject = undo.subject
                        store.composeState.body = undo.body
                        undoSnapshot = nil
                    }
                } label: {
                    Text(store.l("compose.translate.undo.restore"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentPrimarySoft)
                        )
                }
                .buttonStyle(PlumePressButtonStyle())

                PlumeIconButton(
                    systemImage: "xmark",
                    size: 22,
                    iconSize: 10,
                    helpText: store.l("compose.translate.preview.close")
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        undoSnapshot = nil
                    }
                }
            }
        }
    }

    private func draftStreamErrorBanner(_ err: String) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 10),
            elevation: .flat,
            accentBarColor: palette.accentDanger,
            tint: palette.accentDanger
        ) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentDanger)
                Text(err)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: PlumeMetrics.space2)
                if store.canRetryDraftStream {
                    PlumeSubtlePillButton(title: store.l("translation.retry")) {
                        Task { await store.retryLastDraftReplyStream() }
                    }
                }
                PlumeIconButton(
                    systemImage: "xmark",
                    size: 22,
                    iconSize: 10,
                    helpText: store.l("compose.translate.preview.close"),
                    accessibilityLabelText: store.l("compose.translate.preview.close")
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        store.draftStreamError = nil
                    }
                }
            }
        }
    }

    private func sendErrorBanner(_ err: String) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 10),
            elevation: .flat,
            accentBarColor: palette.accentDanger,
            tint: palette.accentDanger
        ) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentDanger)
                Text(err)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: PlumeMetrics.space2)
                PlumeIconButton(
                    systemImage: "xmark",
                    size: 22,
                    iconSize: 10,
                    helpText: store.l("compose.translate.preview.close")
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        sendError = nil
                        store.lastComposeError = nil
                    }
                }
            }
        }
    }

    // MARK: - AI Polish Actions

    private func undoDescription(for undo: ComposeUndoSnapshot) -> String {
        switch undo.mode {
        case .replace(let lang):
            return store.lf("compose.translate.undo.applied_replace", lang.nativeName)
        case .bilingual(let lang):
            return store.lf("compose.translate.undo.applied_bilingual", lang.nativeName)
        case .polish(let style):
            return store.lf(
                "compose.polish.undo.applied",
                style.localizedTitle(localeCode: store.effectiveLocaleCode)
            )
        }
    }

    private func triggerPolish(style: ComposePolishStyle) {
        // Keep drawer area mutually exclusive with Translation preview
        dismissTranslationPreview()

        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        let hasBody = !split.editableBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasSubject = polishIncludeSubject && !store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasBody || hasSubject else {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                store.clearComposePolishState()
                store.polishStreamStyle = style
                store.polishPreviewVisible = true
                store.polishStreamError = store.l("compose.polish.error.empty")
            }
            return
        }

        if isPolishCloudBlockedByPrivacy {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                store.clearComposePolishState()
                store.polishStreamStyle = style
                store.polishPreviewVisible = true
                store.polishStreamError = store.l("compose.polish.error.local_only_blocked")
            }
            return
        }

        if !isAiConfigured {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                store.clearComposePolishState()
                store.polishStreamStyle = style
                store.polishPreviewVisible = true
                store.polishStreamError = store.l("compose.polish.error.ai_not_enabled")
            }
            return
        }

        if isRealCloudAi && !store.composeCloudTranslateConfirmed {
            pendingCloudPolishStyle = style
            showCloudPolishConfirmAlert = true
            return
        }

        runAiPolish(style: style)
    }

    private func runAiPolish(style: ComposePolishStyle) {
        copiedPolishPreview = false
        Task {
            await store.startComposePolish(style: style, includeSubject: polishIncludeSubject)
        }
    }

    private func dismissPolishPreview() {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.clearComposePolishState()
            copiedPolishPreview = false
        }
    }

    private func applyPolishReplacement() {
        let snapshot = ComposeUndoSnapshot(
            subject: store.composeState.subject,
            body: store.composeState.body,
            mode: .polish(store.polishStreamStyle)
        )
        store.applyComposePolishPreview()
        draftSaved = false
        scheduleDraftAutosave()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            copiedPolishPreview = false
        }
    }

    private func copyPolishPreviewToPasteboard() {
        var pieces: [String] = []
        if let subj = store.polishPreviewSubject,
           !subj.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pieces.append(subj)
        }
        if !store.polishPreviewBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pieces.append(store.polishPreviewBody)
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(pieces.joined(separator: "\n\n"), forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedPolishPreview = true
        }
    }

    // MARK: - Translation Actions

    private func cancelInFlightTranslation() {
        translationRequestId += 1
        aiTranslationTask?.cancel()
        aiTranslationTask = nil
        pendingSystemRequest = nil
        translationConfiguration = nil
        isTranslating = false
    }

    private func resetTranslationStateForNewSession() {
        cancelInFlightTranslation()
        pendingCloudTarget = nil
        showCloudConfirmAlert = false
        previewResult = nil
        translationError = nil
        undoSnapshot = nil
        copiedPreview = false
        targetLanguage = defaultTargetLanguage
    }

    private func switchEngine(to newEngine: TranslationEngine) {
        let wasActive = isTranslating || previewResult != nil || translationError != nil
        if isTranslating {
            cancelInFlightTranslation()
        }
        selectedEngine = newEngine
        if wasActive {
            triggerTranslation(target: targetLanguage, engine: newEngine)
        }
    }

    private func triggerTranslation(target: TranslationTargetLanguage, engine: TranslationEngine) {
        if store.polishPreviewVisible {
            store.clearComposePolishState()
        }
        let originalSubject = store.composeState.subject
        let originalBody = store.composeState.body
        let hasBody = !originalBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasSubject = includeSubject && !originalSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        guard hasBody || hasSubject else {
            cancelInFlightTranslation()
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isTranslating = false
                previewResult = nil
                translationError = store.l("compose.translate.error.empty")
            }
            return
        }

        switch engine {
        case .system:
            translationRequestId += 1
            let requestId = translationRequestId
            aiTranslationTask?.cancel()
            aiTranslationTask = nil
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isTranslating = true
                translationError = nil
                copiedPreview = false
            }
            pendingSystemRequest = PendingSystemComposeTranslation(
                requestId: requestId,
                originalSubject: originalSubject,
                body: originalBody,
                includeSubject: includeSubject,
                target: target
            )
            let localeLang = target.localeLanguage
            if translationConfiguration == nil || translationConfiguration?.target != localeLang {
                translationConfiguration = TranslationSession.Configuration(source: nil, target: localeLang)
            } else {
                translationConfiguration?.invalidate()
            }

        case .ai:
            if isCloudBlockedByPrivacy {
                cancelInFlightTranslation()
                selectedEngine = .system
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isTranslating = false
                    previewResult = nil
                    translationError = store.l("compose.translate.error.local_only_blocked")
                }
                return
            }
            if !isAiConfigured {
                cancelInFlightTranslation()
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isTranslating = false
                    previewResult = nil
                    translationError = store.l("compose.translate.error.ai_not_enabled")
                }
                return
            }
            if isCloudAi && !store.composeCloudTranslateConfirmed {
                cancelInFlightTranslation()
                pendingCloudTarget = target
                showCloudConfirmAlert = true
                return
            }
            runAiTranslation(target: target)
        }
    }

    private func runAiTranslation(target: TranslationTargetLanguage) {
        if isCloudBlockedByPrivacy {
            cancelInFlightTranslation()
            selectedEngine = .system
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isTranslating = false
                previewResult = nil
                translationError = store.l("compose.translate.error.local_only_blocked")
            }
            return
        }

        translationRequestId += 1
        let requestId = translationRequestId
        aiTranslationTask?.cancel()
        pendingSystemRequest = nil
        translationConfiguration = nil

        let originalSubject = store.composeState.subject
        let originalBody = store.composeState.body
        let shouldTranslateSubject = includeSubject && !originalSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let subjectToSend = shouldTranslateSubject ? originalSubject : ""
        let localAI = isLocalEndpoint
        let host = endpointHost

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isTranslating = true
            translationError = nil
            copiedPreview = false
        }

        aiTranslationTask = Task {
            do {
                let res = try await store.client.aiTranslateText(
                    subject: subjectToSend,
                    body: originalBody,
                    targetLanguage: target.aiLanguageCode
                )
                guard !Task.isCancelled, requestId == translationRequestId else { return }
                let translatedSubj = shouldTranslateSubject && !res.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? res.translatedSubject
                    : nil
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isTranslating = false
                    translationError = nil
                    copiedPreview = false
                    previewResult = ComposeTranslationPreview(
                        engine: .ai,
                        isLocalAI: localAI,
                        endpointHost: host,
                        targetLanguage: target,
                        originalSubject: originalSubject,
                        originalBody: originalBody,
                        translatedSubject: translatedSubj,
                        translatedBody: res.translatedBody
                    )
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, requestId == translationRequestId else { return }
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isTranslating = false
                    translationError = store.lf("compose.translate.error.failed", error.localizedDescription)
                }
            }
        }
    }

    private func applyReplacement(_ preview: ComposeTranslationPreview) {
        let snapshot = ComposeUndoSnapshot(
            subject: store.composeState.subject,
            body: store.composeState.body,
            mode: .replace(preview.targetLanguage)
        )
        if let translatedSubject = preview.translatedSubject,
           !translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.composeState.subject = translatedSubject
        }
        store.composeState.body = preview.translatedBody
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            previewResult = nil
            translationError = nil
        }
    }

    private func applyBilingual(_ preview: ComposeTranslationPreview) {
        let snapshot = ComposeUndoSnapshot(
            subject: store.composeState.subject,
            body: store.composeState.body,
            mode: .bilingual(preview.targetLanguage)
        )
        if let translatedSubject = preview.translatedSubject,
           !translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let trimmedCurrentSubject = store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedCurrentSubject.isEmpty {
                store.composeState.subject = translatedSubject
            } else if trimmedCurrentSubject != translatedSubject {
                store.composeState.subject = "\(trimmedCurrentSubject) / \(translatedSubject)"
            }
        }
        let trimmedOrig = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTrans = preview.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedOrig.isEmpty {
            store.composeState.body = trimmedTrans
        } else {
            store.composeState.body = "\(trimmedOrig)\n\n---\n\n\(trimmedTrans)"
        }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            previewResult = nil
            translationError = nil
        }
    }

    private func copyPreviewToPasteboard(_ preview: ComposeTranslationPreview) {
        var pieces: [String] = []
        if let subj = preview.translatedSubject,
           !subj.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pieces.append(subj)
        }
        if !preview.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pieces.append(preview.translatedBody)
        }
        let text = pieces.joined(separator: "\n\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedPreview = true
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                copiedPreview = false
            }
        }
    }

    private func dismissTranslationPreview() {
        cancelInFlightTranslation()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isTranslating = false
            translationError = nil
            previewResult = nil
            copiedPreview = false
        }
    }

    nonisolated private static func performTranslations(
        _ session: TranslationSession,
        requests: [TranslationSession.Request]
    ) async throws -> [TranslationSession.Response] {
        let box = SendableSessionBox(session: session)
        let chunkSize = 60
        if requests.count <= chunkSize {
            nonisolated(unsafe) let reqs = requests
            return try await box.session.translations(from: reqs)
        }
        var allResponses: [TranslationSession.Response] = []
        allResponses.reserveCapacity(requests.count)
        var start = 0
        while start < requests.count {
            let end = min(start + chunkSize, requests.count)
            nonisolated(unsafe) let batch = Array(requests[start..<end])
            let batchResponses = try await box.session.translations(from: batch)
            allResponses.append(contentsOf: batchResponses)
            start = end
        }
        return allResponses
    }

    private func openAttachmentPicker() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.prompt = store.l("compose.attach.panel_prompt")
        if panel.runModal() == .OK {
            let urls = panel.urls
            guard !urls.isEmpty else { return }
            Task {
                await store.addComposeAttachments(urls: urls)
            }
        }
    }

    private func handleFileDrop(_ providers: [NSItemProvider]) -> Bool {
        let fileProviders = providers.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        }
        guard !fileProviders.isEmpty else { return false }

        let appStore = store
        for provider in fileProviders {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let resolvedURL: URL? = {
                    if let url = item as? URL {
                        return url
                    }
                    if let data = item as? Data {
                        return URL(dataRepresentation: data, relativeTo: nil)
                    }
                    if let raw = item as? String {
                        return URL(string: raw)
                    }
                    return nil
                }()
                guard let url = resolvedURL, url.isFileURL else { return }
                Task { @MainActor in
                    await appStore.addComposeAttachment(url: url)
                }
            }
        }
        return true
    }

    private func installImagePasteMonitor() {
        guard pasteMonitor == nil else { return }
        let appStore = store
        pasteMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard mods == .command,
                  event.charactersIgnoringModifiers?.lowercased() == "v" else {
                return event
            }
            guard let keyWindow = NSApp.keyWindow,
                  let rawId = keyWindow.identifier?.rawValue,
                  rawId == "compose" || rawId.hasPrefix("compose-") else {
                return event
            }
            let pb = NSPasteboard.general
            let hasPlainText = pb.availableType(from: [.string]) != nil
            let hasImage = pb.availableType(from: [.png, .tiff]) != nil
            guard !hasPlainText, hasImage else {
                return event
            }
            Task { @MainActor in
                _ = await appStore.pasteComposeAttachmentFromPasteboard(pb)
            }
            return nil
        }
    }

    private func removeImagePasteMonitor() {
        if let monitor = pasteMonitor {
            NSEvent.removeMonitor(monitor)
            pasteMonitor = nil
        }
    }

    private func performSend(sendAt: Date?) async {
        guard !isSending else { return }
        guard !hasUploadingAttachments else {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                sendError = store.l("compose.attach.error.uploading")
            }
            return
        }
        guard !hasFailedAttachments else {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                sendError = store.l("compose.attach.error.failed_items")
            }
            return
        }
        guard hasValidRecipient else {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                sendError = store.l("compose.error.invalid_recipient")
            }
            return
        }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isSending = true
            sendError = nil
        }
        let sentSessionId = store.composeState.sessionId
        let sentSessionKey = sentSessionId.uuidString
        let sentAccountId = store.composeState.accountId
        let sentDraftUid = store.composeState.draftUid
        let sentRecipients = [store.composeState.to, store.composeState.cc, store.composeState.bcc]
        skipSnapshotForSessionId = sentSessionId

        let ok: Bool
        let trimmedBody = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
        if formatMode == .markdown && !trimmedBody.isEmpty {
            ok = await performRichMarkdownSend(
                sendAt: sendAt,
                followUpDays: followUpEnabled ? followUpDays : nil
            )
        } else {
            ok = await store.sendComposedEmail(
                sendAt: sendAt,
                followUpDays: followUpEnabled ? followUpDays : nil
            )
        }
        if ok {
            contactStore.recordSentRecipients(sentRecipients)
            autocompleteRevision += 1
            localSnapshotTask?.cancel()
            localSnapshotTask = nil
            mirroredDraftSnapshot = nil
            mirroredDraftSignature = nil
            recoveryStore.clearSnapshot(sessionKey: sentSessionKey)
            if let uid = sentDraftUid {
                recoveryStore.clearSnapshot(remoteDraftId: "\(sentAccountId):\(uid)")
            }
            recoveryStatus = .none
            isSending = false
            dismiss()
        } else {
            skipSnapshotForSessionId = nil
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isSending = false
                sendError = store.lastComposeError ?? store.l("compose.error.invalid_recipient")
            }
        }
    }

    private var composeBodyEditor: some View {
        ZStack(alignment: .topLeading) {
            if store.composeState.body.isEmpty {
                Text(store.l("compose.body_placeholder"))
                    .plumeFont(PlumeTypography.body)
                    .foregroundStyle(palette.isDark ? palette.inkTertiary.opacity(0.95) : palette.inkTertiary)
                    .padding(.horizontal, PlumeMetrics.space5)
                    .padding(.vertical, PlumeMetrics.space4)
                    .allowsHitTesting(false)
            }

            TextEditor(text: $store.composeState.body)
                .plumeFont(PlumeTypography.body)
                .foregroundStyle(palette.inkPrimary)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, PlumeMetrics.space5 - 5)
                .padding(.vertical, PlumeMetrics.space4)
                .onChange(of: store.composeState.body) { _, newValue in
                    if store.isStreamingDraft {
                        if newValue != store.lastStreamedDraftBody {
                            store.notifyUserEditedDraftBody()
                            draftSaved = false
                            scheduleDraftAutosave()
                        }
                    } else {
                        draftSaved = false
                        scheduleDraftAutosave()
                    }
                }
        }
    }

    @ViewBuilder
    private var composeBodyStudio: some View {
        if formatMode == .plain || previewLayout == .edit {
            composeBodyEditor
        } else if previewLayout == .preview {
            ComposeMarkdownPreviewView(
                markdown: store.composeState.body,
                localeCode: store.effectiveLocaleCode
            )
        } else {
            HStack(spacing: 0) {
                composeBodyEditor
                    .frame(minWidth: 240, maxWidth: .infinity, maxHeight: .infinity)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(width: 1)

                ComposeMarkdownPreviewView(
                    markdown: store.composeState.body,
                    localeCode: store.effectiveLocaleCode
                )
                .frame(minWidth: 240, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func applyMarkdownFormatting(_ action: MarkdownFormattingAction) {
        if previewLayout == .preview {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                previewLayout = .split
            }
        }

        let activeTextView = (NSApp.keyWindow?.firstResponder as? NSTextView)
            .flatMap { tv in tv.string == store.composeState.body ? tv : nil }
        let selection = activeTextView?.selectedRange()
        let result = MarkdownFormattingHelper.apply(
            action,
            to: store.composeState.body,
            selection: selection
        )
        store.composeState.body = result.text
        draftSaved = false
        scheduleDraftAutosave()

        if let textView = activeTextView, let newRange = result.selectedRange {
            DispatchQueue.main.async {
                let len = (textView.string as NSString).length
                if newRange.location <= len, newRange.location + newRange.length <= len {
                    textView.setSelectedRange(newRange)
                }
            }
        }
    }

    private func applyLaunchMarkdownDemoIfNeeded() {
        let isDemoLaunch = store.isDemoMode || CommandLine.arguments.contains("--demo")
        if isDemoLaunch,
           ProcessInfo.processInfo.environment["PLUME_DEMO_MARKDOWN"] == "1" {
            formatMode = .markdown
            previewLayout = .split
            insertDemoMarkdownSampleIfDefault()
        } else {
            formatMode = formatPreferenceStore.loadDefaultMode()
        }
    }

    private func insertDemoMarkdownSampleIfDefault() {
        guard !hasAppliedDemoMarkdownSample else { return }
        let current = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
        let isDefaultEn = current.hasPrefix("Hi Alex,") && current.contains("product launch review")
        let isDefaultZh = current.hasPrefix("Alex 你好") && current.contains("产品发布评审议程")
        if current.isEmpty || isDefaultEn || isDefaultZh {
            hasAppliedDemoMarkdownSample = true
            insertDemoMarkdownSample()
        }
    }

    private func insertDemoMarkdownSample() {
        let isZh = store.effectiveLocaleCode.hasPrefix("zh")
        if isZh {
            if store.composeState.to.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                store.composeState.to = "alex.chen@acme-partner.com"
            }
            if store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || store.composeState.subject == "关于下周产品发布会议的时间确认" {
                store.composeState.subject = "Q4 发布评审议程与检查清单（Markdown 富文本）"
            }
            store.composeState.body = """
            ## 发布评审议程

            你好 **Alex**，已整理好下周二 *10:00* 的关键确认项：

            - 完成 `send.enqueue` 多格式邮件端到端验证
            - 核对 [发布说明](https://example.com/releases) 与回滚预案
            - 确认客户端亮/暗色预览可读性

            > 提示：正式发出前请确认附件与收件人列表无误。

            ```bash
            cargo test --workspace
            ```

            祝好，
            **Jiabin**
            """
        } else {
            if store.composeState.to.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                store.composeState.to = "alex.chen@acme-partner.com"
            }
            if store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || store.composeState.subject == "Confirming Next Week's Product Launch Sync" {
                store.composeState.subject = "Q4 Launch Review Agenda & Checklist"
            }
            store.composeState.body = """
            ## Launch Review Agenda

            Hi **Alex**, here are the key items for *Tuesday at 10:00 AM*:

            - Verify `send.enqueue` multipart delivery
            - Review the [Release Notes](https://example.com/releases) and rollback plan
            - Confirm Light & Dark mode email readability

            > Note: Please double-check recipients and attachments before final sign-off.

            ```bash
            cargo test --workspace
            ```

            Best regards,
            **Jiabin**
            """
        }
        draftSaved = false
        scheduleDraftAutosave()
    }

    private func performRichMarkdownSend(sendAt: Date?, followUpDays: Int?) async -> Bool {
        store.lastComposeError = nil
        let recipients = ComposeRecipientValidation.validate(
            to: store.composeState.to,
            cc: store.composeState.cc,
            bcc: store.composeState.bcc
        )
        guard recipients.isValid else {
            let errMsg = store.l("compose.error.invalid_recipient")
            store.lastComposeError = errMsg
            store.showError(errMsg)
            return false
        }

        let acctId = store.composeState.accountId.isEmpty
            ? (store.accounts.first?.id ?? "work")
            : store.composeState.accountId
        let sendAtTs = sendAt.map { Int64($0.timeIntervalSince1970) }
        let followUpSecs = followUpDays.map { UInt64($0 * 86400) }
        let attachmentRefs = store.composeState.attachments.compactMap(\.outboxRef)
        let htmlBody = MarkdownEmailRenderer.renderEmailHTML(markdown: store.composeState.body)

        do {
            let item = try await store.client.enqueueRichSend(
                accountId: acctId,
                to: recipients.to,
                cc: recipients.cc,
                bcc: recipients.bcc,
                subject: store.composeState.subject,
                textBody: store.composeState.body,
                htmlBody: htmlBody,
                inReplyTo: store.composeState.inReplyTo,
                references: store.composeState.references,
                attachments: attachmentRefs,
                undoWindowSecs: sendAtTs == nil ? store.settings.defaultUndoWindowSecs : nil,
                sendAtTs: sendAtTs,
                followUpAfterSecs: followUpSecs
            )
            Self.applyEnqueuedRichOutboxItem(item, to: store, reduceMotion: reduceMotion)
            store.composeState = ComposeDraftState(accountId: acctId)
            await Self.refreshStoreCounts(store)
            return true
        } catch {
            store.lastComposeError = error.localizedDescription
            store.showError(error.localizedDescription)
            return false
        }
    }

    @MainActor
    private static func applyEnqueuedRichOutboxItem(
        _ item: OutboxItem,
        to store: AppStore,
        reduceMotion: Bool
    ) {
        let toastId = item.id
        let toastSubject = item.subject

        func scheduleAutoDismiss(delaySeconds: Double) {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
                guard store.activeUndoToast?.id == toastId else { return }
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    store.activeUndoToast = nil
                }
            }
        }

        func trackAfterUndo(initialDelaySecs: Int64) {
            Task { @MainActor in
                if initialDelaySecs > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(initialDelaySecs) * 1_000_000_000)
                }
                guard store.activeUndoToast?.id == toastId else { return }
                if store.activeUndoToast?.phase == .undoWindow {
                    PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                        store.activeUndoToast?.phase = .sending
                    }
                }
                for _ in 0..<20 {
                    guard store.activeUndoToast?.id == toastId else { return }
                    if let items = try? await store.client.listOutbox(pendingOnly: false) {
                        if case .smart(.scheduled) = store.selection {
                            store.outboxItems = items.filter {
                                [.undoWindow, .scheduled, .queued, .sending].contains($0.status)
                            }
                        } else {
                            store.outboxItems = items
                        }
                        if let current = items.first(where: { $0.id == toastId }) {
                            switch current.status {
                            case .sent, .archivedInSent:
                                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                                    store.activeUndoToast?.phase = .sent
                                }
                                await Self.refreshStoreCounts(store)
                                scheduleAutoDismiss(delaySeconds: 1.8)
                                return
                            case .failed:
                                let err = current.lastError?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                                    store.activeUndoToast?.phase = .failed(err)
                                }
                                await Self.refreshStoreCounts(store)
                                return
                            case .canceled:
                                store.dismissUndoToast()
                                return
                            case .undoWindow, .queued, .sending, .scheduled:
                                break
                            }
                        }
                    }
                    try? await Task.sleep(nanoseconds: 600_000_000)
                }
                if store.activeUndoToast?.id == toastId {
                    store.dismissUndoToast()
                }
            }
        }

        switch item.status {
        case .undoWindow:
            let until = item.undoUntilTs
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                store.activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: until, phase: .undoWindow)
            }
            let waitSecs = max(1, (until ?? Int64(Date().timeIntervalSince1970)) - Int64(Date().timeIntervalSince1970) + 1)
            trackAfterUndo(initialDelaySecs: waitSecs)
        case .scheduled:
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                store.activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: nil, phase: .scheduled)
            }
            scheduleAutoDismiss(delaySeconds: 2.0)
        case .sent, .archivedInSent:
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                store.activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: nil, phase: .sent)
            }
            scheduleAutoDismiss(delaySeconds: 1.8)
        case .failed:
            let err = item.lastError?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                store.activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: nil, phase: .failed(err))
            }
        case .queued, .sending:
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                store.activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: nil, phase: .sending)
            }
            trackAfterUndo(initialDelaySecs: 0)
        case .canceled:
            break
        }

        if case .smart(.scheduled) = store.selection,
           [.undoWindow, .scheduled, .queued, .sending].contains(item.status) {
            Task { @MainActor in
                store.outboxItems = (try? await store.client.listOutbox(pendingOnly: true)) ?? store.outboxItems
            }
        }
    }

    @MainActor
    private static func refreshStoreCounts(_ store: AppStore) async {
        if let st = try? await store.client.status() {
            store.totalUnread = st.totalUnread
            store.smartCounts = st.smartCounts
            NSApplication.shared.dockTile.badgeLabel = st.totalUnread > 0 ? "\(st.totalUnread)" : nil
        }
    }

    private func scheduleDraftAutosave() {
        scheduleLocalDraftSnapshot()
        autosaveTask?.cancel()
        autosaveTask = Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            if await store.saveCurrentComposeDraft() {
                draftSaved = true
            }
        }
    }

    private func syncContactAutocompleteIndex() {
        var combined = store.messages
        combined.append(contentsOf: store.recentUnreadMessages)
        contactStore.ingestMessages(combined)
        if let detail = store.selectedDetail {
            contactStore.ingestMessageDetails([detail])
        }
        autocompleteRevision += 1
    }

    private func currentRemoteDraftId() -> String? {
        guard let uid = store.composeState.draftUid else { return nil }
        return "\(store.composeState.accountId):\(uid)"
    }

    private func refreshDraftRecoveryStatus() {
        let status = recoveryStore.evaluateRecovery(
            for: store.composeState.sessionId.uuidString,
            remoteDraftId: currentRemoteDraftId(),
            remoteUpdatedAtTs: store.composeState.remoteDraftUpdatedAtTs
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            recoveryStatus = status
        }
    }

    private func captureCurrentDraftSnapshotMirror() {
        let currentSessionKey = store.composeState.sessionId.uuidString
        guard currentSessionKey == activeComposeSessionKey else { return }
        mirroredDraftSnapshot = LocalDraftSnapshot(
            sessionKey: currentSessionKey,
            accountId: store.composeState.accountId,
            to: store.composeState.to,
            cc: store.composeState.cc,
            bcc: store.composeState.bcc,
            subject: store.composeState.subject,
            body: store.composeState.body,
            updatedAtTs: Int64(Date().timeIntervalSince1970),
            remoteDraftId: currentRemoteDraftId(),
            remoteDraftUpdatedAtTs: store.composeState.remoteDraftUpdatedAtTs
        )
        mirroredDraftSignature = store.activeComposeSignature
    }

    private func flushMirroredDraftSnapshot(expectedSessionKey: String) {
        guard let snapshot = mirroredDraftSnapshot,
              snapshot.sessionKey == expectedSessionKey else {
            return
        }
        _ = recoveryStore.saveSnapshot(snapshot, ignoringSignature: mirroredDraftSignature)
    }

    private func scheduleLocalDraftSnapshot() {
        let targetSessionId = store.composeState.sessionId
        let targetSessionKey = targetSessionId.uuidString
        captureCurrentDraftSnapshotMirror()
        localSnapshotTask?.cancel()
        localSnapshotTask = Task {
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled,
                  store.composeState.sessionId == targetSessionId,
                  skipSnapshotForSessionId != targetSessionId else {
                return
            }
            captureCurrentDraftSnapshotMirror()
            flushMirroredDraftSnapshot(expectedSessionKey: targetSessionKey)
        }
    }

    private func restoreDraftSnapshot(_ snapshot: LocalDraftSnapshot) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if !snapshot.accountId.isEmpty,
               store.accounts.contains(where: { $0.id == snapshot.accountId }) {
                store.composeState.accountId = snapshot.accountId
            }
            store.composeState.to = snapshot.to
            store.composeState.cc = snapshot.cc
            store.composeState.bcc = snapshot.bcc
            store.composeState.subject = snapshot.subject
            store.composeState.body = snapshot.body
            if !snapshot.bcc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                showBccField = true
            }
            if snapshot.sessionKey != store.composeState.sessionId.uuidString {
                recoveryStore.clearSnapshot(sessionKey: snapshot.sessionKey)
            }
            recoveryStatus = .none
            draftSaved = false
        }
        scheduleDraftAutosave()
    }

    private func discardDraftSnapshot(_ snapshot: LocalDraftSnapshot) {
        localSnapshotTask?.cancel()
        recoveryStore.clearSnapshot(sessionKey: snapshot.sessionKey)
        if let remoteId = snapshot.remoteDraftId {
            recoveryStore.clearSnapshot(remoteDraftId: remoteId)
        }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            recoveryStatus = .none
        }
    }
}

// MARK: - Tokenized Recipient Field

private struct PlumeRecipientField: View {
    @Binding var text: String
    let placeholder: String
    let removeAccessibilityFormat: (String) -> String
    let localeCode: String
    let contactStore: ContactAutocompleteStore
    @Binding var autocompleteRevision: Int
    let onValueChanged: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tokens: [String] = []
    @State private var draftInput: String = ""
    @State private var lastSyncedRaw: String = ""
    @State private var highlightedIndex: Int = 0
    @State private var dismissedQuery: String? = nil
    @State private var isHoveringPopover: Bool = false
    @FocusState private var isFocused: Bool

    private var activeSuggestions: [ContactSuggestion] {
        _ = autocompleteRevision
        let query = draftInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, dismissedQuery != query else { return [] }
        return contactStore.search(query: query, excluding: Set(tokens), limit: 6)
    }

    private var isPopoverVisible: Bool {
        (isFocused || isHoveringPopover) && !activeSuggestions.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlumeRecipientFlowLayout(horizontalSpacing: 6, verticalSpacing: 5, minTrailingFieldWidth: 120) {
                ForEach(tokens, id: \.self) { token in
                    recipientChip(token)
                }

                ZStack(alignment: .leading) {
                    if tokens.isEmpty && draftInput.isEmpty {
                        Text(placeholder)
                            .plumeFont(PlumeTypography.body)
                            .foregroundStyle(palette.isDark ? palette.inkTertiary.opacity(0.95) : palette.inkTertiary)
                            .lineLimit(1)
                            .allowsHitTesting(false)
                    }
                    TextField("", text: $draftInput)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.body)
                        .foregroundStyle(palette.inkPrimary)
                        .focused($isFocused)
                        .onSubmit {
                            let suggestions = activeSuggestions
                            if isPopoverVisible, !suggestions.isEmpty {
                                let safeIndex = min(max(0, highlightedIndex), suggestions.count - 1)
                                acceptSuggestion(suggestions[safeIndex])
                            } else {
                                commitDraftInput()
                            }
                        }
                        .onKeyPress(.downArrow) {
                            let suggestions = activeSuggestions
                            guard isPopoverVisible, !suggestions.isEmpty else { return .ignored }
                            PlumeMotion.perform(PlumeMotion.keyboard) {
                                highlightedIndex = (highlightedIndex + 1) % suggestions.count
                            }
                            return .handled
                        }
                        .onKeyPress(.upArrow) {
                            let suggestions = activeSuggestions
                            guard isPopoverVisible, !suggestions.isEmpty else { return .ignored }
                            PlumeMotion.perform(PlumeMotion.keyboard) {
                                highlightedIndex = (highlightedIndex - 1 + suggestions.count) % suggestions.count
                            }
                            return .handled
                        }
                        .onKeyPress(.tab) {
                            let suggestions = activeSuggestions
                            guard isPopoverVisible, !suggestions.isEmpty else { return .ignored }
                            let safeIndex = min(max(0, highlightedIndex), suggestions.count - 1)
                            acceptSuggestion(suggestions[safeIndex])
                            return .handled
                        }
                        .onKeyPress(.escape) {
                            guard isPopoverVisible else { return .ignored }
                            PlumeMotion.perform(PlumeMotion.keyboard) {
                                dismissedQuery = draftInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            }
                            return .handled
                        }
                        .onKeyPress(.delete) {
                            guard draftInput.isEmpty, !tokens.isEmpty else { return .ignored }
                            // Strictly 0ms on keyboard backspace delete
                            PlumeMotion.perform(PlumeMotion.keyboard) {
                                _ = tokens.popLast()
                            }
                            publishCombined()
                            return .handled
                        }
                        .onChange(of: draftInput) { _, newValue in
                            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                            if dismissedQuery != trimmed {
                                dismissedQuery = nil
                            }
                            highlightedIndex = 0
                            if AccountOnboardingHelper.hasUnquotedRecipientDelimiter(newValue) {
                                commitDelimitedDraft(newValue)
                            } else {
                                publishCombined()
                            }
                        }
                        .onChange(of: isFocused) { _, focused in
                            if !focused && !isHoveringPopover && !draftInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                commitDraftInput()
                            }
                        }
                }
            }
            .frame(minHeight: 24, alignment: .leading)

            Color.clear
                .frame(height: 0)
                .overlay(alignment: .topLeading) {
                    if isPopoverVisible {
                        let suggestions = activeSuggestions
                        let safeIndex = min(max(0, highlightedIndex), max(0, suggestions.count - 1))
                        ContactAutocompletePopoverView(
                            suggestions: suggestions,
                            highlightedIndex: safeIndex,
                            localeCode: localeCode,
                            onSelect: { suggestion in
                                acceptSuggestion(suggestion)
                            },
                            onTogglePin: { suggestion in
                                contactStore.togglePin(email: suggestion.email)
                                autocompleteRevision += 1
                                isFocused = true
                            }
                        )
                        .padding(.top, 6)
                        .onHover { hovering in
                            isHoveringPopover = hovering
                        }
                        .transition(PlumeMotion.scaleRevealTransition(anchor: .topLeading, reduceMotion: reduceMotion))
                    }
                }
        }
        .onAppear {
            syncFromExternalIfNeeded(text)
        }
        .onChange(of: text) { _, newValue in
            syncFromExternalIfNeeded(newValue)
        }
    }

    private func acceptSuggestion(_ suggestion: ContactSuggestion) {
        PlumeMotion.perform(PlumeMotion.keyboard) {
            _ = appendTokenIfNeeded(suggestion.formattedRecipient)
            draftInput = ""
            dismissedQuery = nil
            highlightedIndex = 0
            isHoveringPopover = false
        }
        publishCombined()
        isFocused = true
    }

    @ViewBuilder
    private func recipientChip(_ token: String) -> some View {
        let parsed = AccountOnboardingHelper.parseRecipientAddress(token)
        let isValid = parsed.map { AccountOnboardingHelper.isValidEmail($0.address) } ?? false
        let bg = isValid ? palette.accentPrimarySoft : palette.accentDangerSoft
        let border = isValid
            ? palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22)
            : palette.accentDanger.opacity(palette.isDark ? 0.45 : 0.32)
        let fg = isValid ? palette.inkPrimary : palette.accentDanger

        HStack(spacing: 4) {
            Text(token)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(fg)
                .lineLimit(1)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    tokens.removeAll { $0 == token }
                }
                publishCombined()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(isValid ? palette.inkSecondary : palette.accentDanger)
                    .frame(width: 14, height: 14)
                    .contentShape(Circle())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.92))
            .accessibilityLabel(removeAccessibilityFormat(token))
        }
        .padding(.leading, 8)
        .padding(.trailing, 5)
        .padding(.vertical, 3)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
                .fill(bg)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
                .strokeBorder(border, lineWidth: 1)
        )
    }

    private func syncFromExternalIfNeeded(_ raw: String) {
        guard raw != lastSyncedRaw else { return }
        let parsed = parseTokens(raw)
        tokens = parsed
        draftInput = ""
        lastSyncedRaw = raw
    }

    private func commitDelimitedDraft(_ raw: String) {
        let endsWithDelimiter = AccountOnboardingHelper.endsWithUnquotedRecipientDelimiter(raw)
        let parts = AccountOnboardingHelper.splitRecipientList(raw)

        if endsWithDelimiter {
            for part in parts {
                _ = appendTokenIfNeeded(part)
            }
            draftInput = ""
        } else {
            for part in parts.dropLast() {
                _ = appendTokenIfNeeded(part)
            }
            draftInput = (parts.last ?? "").trimmingCharacters(in: .whitespaces)
        }

        publishCombined()
    }

    private func commitDraftInput() {
        let trimmed = draftInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let parts = AccountOnboardingHelper.splitRecipientList(trimmed)
        // Strictly 0ms on keyboard Enter/Return commit
        PlumeMotion.perform(PlumeMotion.keyboard) {
            for part in parts {
                _ = appendTokenIfNeeded(part)
            }
            draftInput = ""
        }
        publishCombined()
    }

    private func appendTokenIfNeeded(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if !tokens.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            tokens.append(trimmed)
            return true
        }
        return false
    }

    private func parseTokens(_ raw: String) -> [String] {
        var result: [String] = []
        for part in AccountOnboardingHelper.splitRecipientList(raw) {
            let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if !result.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                result.append(trimmed)
            }
        }
        return result
    }

    private func publishCombined() {
        var all = tokens
        let pending = draftInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !pending.isEmpty {
            all.append(pending)
        }
        let combined = all.joined(separator: ", ")
        lastSyncedRaw = combined
        if text != combined {
            text = combined
            onValueChanged()
        }
    }
}

private struct PlumeRecipientFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 5
    var minTrailingFieldWidth: CGFloat = 120

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let maxWidth = max(proposal.width ?? 400, 120)
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for idx in subviews.indices {
            let isLast = idx == subviews.indices.last
            if isLast {
                let remaining = maxWidth - x - (x > 0 ? horizontalSpacing : 0)
                let minNeeded = min(minTrailingFieldWidth, maxWidth)
                if x > 0 && remaining < minNeeded {
                    y += rowHeight + verticalSpacing
                    x = 0
                    rowHeight = 0
                }
                let fieldWidth = maxWidth - x - (x > 0 ? horizontalSpacing : 0)
                let size = subviews[idx].sizeThatFits(ProposedViewSize(width: max(fieldWidth, minNeeded), height: nil))
                rowHeight = max(rowHeight, size.height)
                x = maxWidth
            } else {
                let measured = subviews[idx].sizeThatFits(.unspecified)
                let itemWidth = min(measured.width, maxWidth)
                if x > 0 && x + horizontalSpacing + itemWidth > maxWidth {
                    y += rowHeight + verticalSpacing
                    x = 0
                    rowHeight = 0
                }
                x += (x > 0 ? horizontalSpacing : 0) + itemWidth
                rowHeight = max(rowHeight, measured.height)
            }
        }

        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let maxWidth = max(bounds.width, 120)
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for idx in subviews.indices {
            let isLast = idx == subviews.indices.last
            if isLast {
                let remaining = maxWidth - x - (x > 0 ? horizontalSpacing : 0)
                let minNeeded = min(minTrailingFieldWidth, maxWidth)
                if x > 0 && remaining < minNeeded {
                    y += rowHeight + verticalSpacing
                    x = 0
                    rowHeight = 0
                }
                let startX = x > 0 ? x + horizontalSpacing : 0
                let fieldWidth = max(maxWidth - startX, minNeeded)
                let size = subviews[idx].sizeThatFits(ProposedViewSize(width: fieldWidth, height: nil))
                let effectiveRowHeight = max(rowHeight, size.height)
                let centeredY = bounds.minY + y + max(0, (effectiveRowHeight - size.height) / 2)
                subviews[idx].place(
                    at: CGPoint(x: bounds.minX + startX, y: centeredY),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: fieldWidth, height: size.height)
                )
            } else {
                let measured = subviews[idx].sizeThatFits(.unspecified)
                let itemWidth = min(measured.width, maxWidth)
                if x > 0 && x + horizontalSpacing + itemWidth > maxWidth {
                    y += rowHeight + verticalSpacing
                    x = 0
                    rowHeight = 0
                }
                let startX = x > 0 ? x + horizontalSpacing : 0
                subviews[idx].place(
                    at: CGPoint(x: bounds.minX + startX, y: bounds.minY + y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: itemWidth, height: measured.height)
                )
                x = startX + itemWidth
                rowHeight = max(rowHeight, measured.height)
            }
        }
    }
}

// MARK: - Seamless Compose Window Titlebar Chrome

/// Blends the native macOS titlebar seamlessly into the Tier-1 header surface
/// so Dark and Light modes avoid an abrupt gray-vs-canvas horizontal seam.
private struct ComposeWindowChromeBridge: NSViewRepresentable {
    let isDark: Bool

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            applyChrome(to: view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            applyChrome(to: nsView.window)
        }
    }

    private func applyChrome(to window: NSWindow?) {
        guard let window else { return }
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.isMovableByWindowBackground = true
        window.backgroundColor = isDark
            ? NSColor(red: 0.082, green: 0.090, blue: 0.110, alpha: 1.0) // palette.canvasList (#15171C)
            : NSColor(red: 0.957, green: 0.953, blue: 0.937, alpha: 1.0) // palette.canvasList (#F4F3EF)
    }
}
