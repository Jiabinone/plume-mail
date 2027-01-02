import AppKit
import PlumeModels
import PlumeAppCore
import PlumeComposeUI
import PlumeComposeKit
import SwiftUI
import UniformTypeIdentifiers

extension ComposeWindowView {
    // MARK: - Attachments & Send Actions

    func openAttachmentPicker() {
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

    func handleFileDrop(_ providers: [NSItemProvider]) -> Bool {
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

    func installImagePasteMonitor() {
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

    func removeImagePasteMonitor() {
        if let monitor = pasteMonitor {
            NSEvent.removeMonitor(monitor)
            pasteMonitor = nil
        }
    }

    func performSend(sendAt: Date?) async {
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
        autosaveTask?.cancel()
        autosaveTask = nil
        localSnapshotTask?.cancel()
        localSnapshotTask = nil
        let sentSessionId = store.composeState.sessionId
        let sentSessionKey = sentSessionId.uuidString
        let sentAccountId = store.composeState.accountId
        let sentDraftUid = store.composeState.draftUid
        let sentRecipients = [store.composeState.to, store.composeState.cc, store.composeState.bcc]
        skipSnapshotForSessionId = sentSessionId

        if autoCleanLinksOnSend {
            let sanitized = OutboundLinkSanitizerEngine.sanitizeAll(in: store.composeState.body)
            if sanitized.replacedCount > 0 {
                store.composeState.body = sanitized.body
            }
        }

        let trimmedBody = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
        let htmlBody: String? = (formatMode == .markdown && !trimmedBody.isEmpty)
            ? MarkdownEmailRenderer.renderEmailHTML(markdown: store.composeState.body)
            : nil
        let ok = await store.sendComposedEmail(
            sendAt: sendAt,
            followUpDays: followUpEnabled ? followUpDays : nil,
            htmlBody: htmlBody
        )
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

    // MARK: - Body Editor & Markdown Studio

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

    var composeBodyStudio: some View {
        let layout = previewPresentation.visibleLayout(for: formatMode)
        let isPreviewDrawerOpen = isTranslating || translationError != nil || previewResult != nil || store.polishPreviewVisible
        // 单栏与分栏共用相同的编辑器，避免在缩放时丢失输入焦点和选区。
        return VStack(spacing: 0) {
            if !isPreviewDrawerOpen {
                HStack(spacing: 0) {
                    ComposeBulletsArchitectTriggerBarView(
                        store: store,
                        onApplyResult: { result, applySubject in
                            applyBulletsArchitectResult(result, applySubject: applySubject)
                        }
                    )
                    .frame(maxWidth: .infinity)
                    ComposePersuasionLabButtonView(
                        store: store,
                        onApplyDraft: { newSubject, newEditableBody in
                            applyPersuasionLabDraft(subject: newSubject, editableBody: newEditableBody)
                        },
                        onRestoreSnapshot: { beforeSubject, beforeBody in
                            restorePersuasionLabSnapshot(subject: beforeSubject, body: beforeBody)
                        }
                    )
                    .padding(.trailing, PlumeMetrics.space3)
                }
                .background(palette.canvasList.opacity(palette.isDark ? 0.55 : 0.72))
                Divider().overlay(palette.borderSubtle)
            }
            HStack(spacing: 0) {
                if layout != .preview {
                    composeBodyEditor
                        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                }
                if layout == .split {
                    Rectangle()
                        .fill(palette.borderSubtle)
                        .frame(width: 1)
                        .accessibilityHidden(true)
                }
                if layout != .edit {
                    ComposeMarkdownPreviewView(
                        markdown: store.composeState.body,
                        localeCode: store.effectiveLocaleCode,
                        store: store,
                        onApplyMarkdown: { updated in
                            store.composeState.body = updated
                            draftSaved = false
                            scheduleDraftAutosave()
                        }
                    )
                    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private func applyBulletsArchitectResult(_ result: ComposeBulletsArchitectResult, applySubject: Bool) {
        let assembledBody = ComposeBulletsArchitectEngine.assembleTargetBody(from: result)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !assembledBody.isEmpty else { return }
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        if !split.trailingSignatureBlock.isEmpty {
            store.composeState.body = ComposeSignatureHelper.rejoin(
                editableBody: assembledBody,
                trailingSignatureBlock: split.trailingSignatureBlock
            )
        } else {
            store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
                body: assembledBody,
                signature: store.activeComposeSignature
            )
        }
        if applySubject {
            let subj = result.generatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
            if !subj.isEmpty { store.composeState.subject = subj }
        }
        store.composeState.suggestedTranslateLanguage = result.targetLanguage
        draftSaved = false
        scheduleDraftAutosave()
    }

    private func applyPersuasionLabDraft(subject newSubject: String?, editableBody newEditableBody: String) {
        let trimmedBody = newEditableBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBody.isEmpty else { return }
        store.composeState.body = ComposeSignatureHelper.applyPolishedBody(
            trimmedBody,
            toCurrentBody: store.composeState.body,
            activeSignature: store.activeComposeSignature
        )
        if let newSubject {
            let trimmedSubject = newSubject.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedSubject.isEmpty {
                store.composeState.subject = trimmedSubject
            }
        }
        draftSaved = false
        scheduleDraftAutosave()
    }

    private func restorePersuasionLabSnapshot(subject beforeSubject: String, body beforeBody: String) {
        store.composeState.subject = beforeSubject
        store.composeState.body = beforeBody
        draftSaved = false
        scheduleDraftAutosave()
    }

    func applyMarkdownFormatting(_ action: MarkdownFormattingAction) {
        if previewPresentation.layout == .preview {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                previewPresentation.selection = nil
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
            let expectedWindow = textView.window
            let selectionWorkItem = DispatchWorkItem { [weak textView, weak expectedWindow] in
                guard let textView,
                      textView.superview != nil,
                      textView.isEditable,
                      let window = textView.window,
                      expectedWindow == nil || window === expectedWindow,
                      window.isVisible else {
                    return
                }
                let len = (textView.string as NSString).length
                if newRange.location <= len, newRange.location + newRange.length <= len {
                    textView.setSelectedRange(newRange)
                }
            }
            DispatchQueue.main.async(execute: selectionWorkItem)
        }
    }

    func applyLaunchMarkdownDemoIfNeeded() {
        let isDemoLaunch = store.isDemoMode || CommandLine.arguments.contains("--demo")
        if isDemoLaunch,
           ProcessInfo.processInfo.environment["PLUME_DEMO_MARKDOWN"] == "1" {
            formatMode = .markdown
            previewPresentation.selection = .split
            insertDemoMarkdownSampleIfDefault()
        } else {
            formatMode = formatPreferenceStore.loadDefaultMode()
        }
    }

    func insertDemoMarkdownSampleIfDefault() {
        guard !hasAppliedDemoMarkdownSample else { return }
        let current = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
        let isDefaultEn = current.hasPrefix("Hi Alex,") && current.contains("product launch review")
        let isDefaultZh = current.hasPrefix("Alex 你好") && current.contains("产品发布评审议程")
        if current.isEmpty || isDefaultEn || isDefaultZh {
            hasAppliedDemoMarkdownSample = true
            insertDemoMarkdownSample()
        }
    }

    func insertDemoMarkdownSample() {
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

    // MARK: - AI Deliverability Coach Studio

    func deliverabilityAiCoachSheetView() -> some View {
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        let canUndo = deliverabilityRewriteSnapshot.map {
            $0.afterSubject == store.composeState.subject && $0.afterBody == store.composeState.body
        } ?? false

        return ComposeDeliverabilityAiCoachSheetView(
            store: store,
            subject: store.composeState.subject,
            editableBody: split.editableBody,
            originalReport: deliverabilityReport,
            canUndoRewrite: canUndo,
            onApplyRewrite: { newSubject, newEditableBody in
                applyDeliverabilityAiRewrite(subject: newSubject, editableBody: newEditableBody)
            },
            onUndoRewrite: {
                undoDeliverabilityAiRewrite()
            },
            onLoadDemoSample: {
                applyDeliverabilityDemoSample()
            }
        )
        .plumeThemeScope()
    }

    func applyDeliverabilityAiRewrite(subject newSubject: String, editableBody newEditableBody: String) {
        let beforeSubject = store.composeState.subject
        let beforeBody = store.composeState.body
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            beforeBody,
            signature: store.activeComposeSignature
        )
        let rejoinedBody = ComposeSignatureHelper.rejoin(
            editableBody: newEditableBody,
            trailingSignatureBlock: split.trailingSignatureBlock
        )
        deliverabilityRewriteSnapshot = ComposeDeliverabilityRewriteSnapshot(
            beforeSubject: beforeSubject,
            beforeBody: beforeBody,
            afterSubject: newSubject,
            afterBody: rejoinedBody
        )
        deliverabilitySubjectSnapshot = nil
        store.composeState.subject = newSubject
        store.composeState.body = rejoinedBody
        draftSaved = false
        scheduleDraftAutosave()
    }

    func undoDeliverabilityAiRewrite() {
        guard let snapshot = deliverabilityRewriteSnapshot else { return }
        store.composeState.subject = snapshot.beforeSubject
        store.composeState.body = snapshot.beforeBody
        deliverabilityRewriteSnapshot = nil
        draftSaved = false
        scheduleDraftAutosave()
    }

    // MARK: - Draft Autosave & Local Recovery

    func scheduleDraftAutosave() {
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

    func syncContactAutocompleteIndex() {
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

    func refreshDraftRecoveryStatus() {
        let status = recoveryStore.evaluateRecovery(
            for: store.composeState.sessionId.uuidString,
            remoteDraftId: currentRemoteDraftId(),
            remoteUpdatedAtTs: store.composeState.remoteDraftUpdatedAtTs
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            recoveryStatus = status
        }
    }

    func captureCurrentDraftSnapshotMirror() {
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

    func flushMirroredDraftSnapshot(expectedSessionKey: String) {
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

    func restoreDraftSnapshot(_ snapshot: LocalDraftSnapshot) {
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

    func discardDraftSnapshot(_ snapshot: LocalDraftSnapshot) {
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

// MARK: - Seamless Compose Window Titlebar Chrome

/// Blends the native macOS titlebar seamlessly into the Tier-1 header surface
/// so Dark and Light modes avoid an abrupt gray-vs-canvas horizontal seam.
struct ComposeWindowChromeBridge: NSViewRepresentable {
    let isDark: Bool

    final class Coordinator {
        var pendingChromeWorkItem: DispatchWorkItem?
        var chromeUpdateGeneration: UInt64 = 0
    }

    private final class ChromeBridgeView: NSView {
        var isDark: Bool = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            ComposeWindowChromeBridge.applyChrome(to: window, isDark: isDark)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        let view = ChromeBridgeView()
        view.isDark = isDark
        scheduleChromeUpdate(for: view, coordinator: context.coordinator)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if let bridgeView = nsView as? ChromeBridgeView {
            bridgeView.isDark = isDark
        }
        scheduleChromeUpdate(for: nsView, coordinator: context.coordinator)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.chromeUpdateGeneration &+= 1
        coordinator.pendingChromeWorkItem?.cancel()
        coordinator.pendingChromeWorkItem = nil
    }

    private func scheduleChromeUpdate(for view: NSView, coordinator: Coordinator) {
        coordinator.pendingChromeWorkItem?.cancel()
        coordinator.pendingChromeWorkItem = nil
        coordinator.chromeUpdateGeneration &+= 1
        let expectedGeneration = coordinator.chromeUpdateGeneration
        let currentIsDark = isDark
        let workItem = DispatchWorkItem { [weak view, weak coordinator] in
            guard let coordinator,
                  coordinator.chromeUpdateGeneration == expectedGeneration else {
                return
            }
            coordinator.pendingChromeWorkItem = nil
            guard let view,
                  view.superview != nil,
                  let window = view.window,
                  window.isVisible else {
                return
            }
            Self.applyChrome(to: window, isDark: currentIsDark)
        }
        coordinator.pendingChromeWorkItem = workItem
        DispatchQueue.main.async(execute: workItem)
    }

    private static func applyChrome(to window: NSWindow?, isDark: Bool) {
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
