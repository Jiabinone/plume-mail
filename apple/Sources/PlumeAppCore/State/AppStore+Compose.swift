import AppKit
import Foundation
import PlumeClient
import PlumeModels
import PlumeComposeKit
import SwiftUI

package extension AppStore {
    func signatureForAccount(id: String, context: SignatureComposeContext = .newMessage) -> String? {
        let resolvedId = id.isEmpty ? (accounts.first?.id ?? "") : id
        guard !resolvedId.isEmpty else { return nil }
        let account = accounts.first(where: { $0.id == resolvedId })
        let trimmedEmailName = account?.email.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let accountName = trimmedEmailName.isEmpty ? (account?.displayName ?? "") : trimmedEmailName
        let accountEmail = account?.email.address ?? ""
        let studioStore = SignatureStudioStore.shared
        studioStore.syncDemoSession(
            isDemo: isDemoMode || launchDemoMode,
            accounts: accounts,
            localeCode: effectiveLocaleCode
        )
        return studioStore.resolvedSignature(
            accountId: resolvedId,
            context: context,
            accountFallback: account?.signature,
            accountName: accountName,
            accountEmail: accountEmail
        )
    }

    var currentComposeSignatureContext: SignatureComposeContext {
        if composeState.inReplyTo != nil {
            return .reply
        }
        let trimmedSubject = composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmedSubject.hasPrefix("re:") {
            return .reply
        }
        if trimmedSubject.hasPrefix("fwd:") || trimmedSubject.hasPrefix("fw:") {
            return .forward
        }
        return .newMessage
    }

    var activeComposeSignature: String? {
        signatureForAccount(id: composeState.accountId, context: currentComposeSignatureContext)
    }

    func switchComposeAccount(to newAccountId: String) {
        let oldAccountId = composeState.accountId
        guard oldAccountId != newAccountId else { return }
        let context = currentComposeSignatureContext
        let oldSig = signatureForAccount(id: oldAccountId, context: context)
        let newSig = signatureForAccount(id: newAccountId, context: context)
        composeState.accountId = newAccountId
        composeState.body = ComposeSignatureHelper.swapSignature(
            in: composeState.body,
            from: oldSig,
            to: newSig
        )
        if polishPreviewVisible {
            polishPreservedSignatureBlock = ComposeSignatureHelper.splitBodyAndSignature(
                composeState.body,
                signature: newSig
            ).trailingSignatureBlock
        } else {
            polishPreservedSignatureBlock = ""
        }
    }

    private func isUploadReferencedInSentCache(_ uploadId: String) -> Bool {
        sentDraftCache.values.contains { draft in
            draft.attachments.contains { $0.uploadId == uploadId }
        }
    }

    func addComposeAttachments(urls: [URL]) async {
        guard !urls.isEmpty else { return }
        lastComposeError = nil
        for url in urls {
            await addComposeAttachment(url: url, preserveExistingError: lastComposeError != nil)
        }
    }

    func addComposeAttachment(url: URL, preserveExistingError: Bool = false) async {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        let filename = url.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "attachment.bin"
            : url.lastPathComponent

        if let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey]) {
            if values.isDirectory == true {
                return
            }
            if let fileSize = values.fileSize,
               ComposeAttachmentLimits.wouldExceedLimit(
                   existingAttachments: composeState.attachments,
                   addingBytes: fileSize
               ) {
                let projected = ComposeAttachmentLimits.totalBytes(of: composeState.attachments) + max(0, fileSize)
                let errMsg = lf("compose.attach.error.too_large", ComposeAttachment.formattedByteSize(projected))
                lastComposeError = errMsg
                return
            }
        }

        let data: Data
        do {
            data = try await Task.detached(priority: .userInitiated) {
                try Data(contentsOf: url)
            }.value
        } catch {
            lastComposeError = lf("compose.attach.error.read_failed", filename, error.localizedDescription)
            return
        }

        let contentType = ComposeAttachment.inferContentType(forFilename: filename)
        await addComposeAttachmentData(
            filename: filename,
            contentType: contentType,
            data: data,
            preserveExistingError: preserveExistingError
        )
    }

    func addComposeAttachmentData(
        filename: String,
        contentType: String,
        data: Data,
        preserveExistingError: Bool = false
    ) async {
        if ComposeAttachmentLimits.wouldExceedLimit(
            existingAttachments: composeState.attachments,
            addingBytes: data.count
        ) {
            let projected = ComposeAttachmentLimits.totalBytes(of: composeState.attachments) + data.count
            lastComposeError = lf("compose.attach.error.too_large", ComposeAttachment.formattedByteSize(projected))
            return
        }

        let sessionId = composeState.sessionId
        let pending = ComposeAttachment(
            filename: filename,
            contentType: contentType,
            sizeBytes: data.count,
            isUploading: true
        )
        if !preserveExistingError {
            lastComposeError = nil
        }
        composeState.attachments.append(pending)

        do {
            let res = try await client.uploadAttachment(
                filename: pending.filename,
                contentType: pending.contentType,
                data: data
            )
            guard composeState.sessionId == sessionId else {
                Task { [client] in
                    _ = try? await client.deleteAttachment(uploadId: res.uploadId)
                }
                return
            }
            guard let idx = composeState.attachments.firstIndex(where: { $0.id == pending.id }) else {
                Task { [client] in
                    _ = try? await client.deleteAttachment(uploadId: res.uploadId)
                }
                return
            }
            composeState.attachments[idx].uploadId = res.uploadId
            composeState.attachments[idx].filename = res.filename
            composeState.attachments[idx].contentType = res.contentType
            composeState.attachments[idx].sizeBytes = res.sizeBytes
            composeState.attachments[idx].path = res.path
            composeState.attachments[idx].isUploading = false
            composeState.attachments[idx].error = nil
        } catch {
            guard composeState.sessionId == sessionId else { return }
            if let idx = composeState.attachments.firstIndex(where: { $0.id == pending.id }) {
                composeState.attachments[idx].isUploading = false
                composeState.attachments[idx].error = error.localizedDescription
            }
            lastComposeError = lf("compose.attach.error.upload_failed", pending.filename, error.localizedDescription)
        }
    }

    func removeComposeAttachment(id: UUID) async {
        guard let idx = composeState.attachments.firstIndex(where: { $0.id == id }) else {
            return
        }
        let removed = composeState.attachments.remove(at: idx)
        if !composeState.attachments.contains(where: { $0.error != nil }) {
            lastComposeError = nil
        }
        if let uploadId = removed.uploadId,
           !uploadId.isEmpty,
           !isUploadReferencedInSentCache(uploadId) {
            _ = try? await client.deleteAttachment(uploadId: uploadId)
        }
    }

    @discardableResult
    func pasteComposeAttachmentFromPasteboard(_ pasteboard: NSPasteboard = .general) async -> Bool {
        if let pngData = pasteboard.data(forType: .png), !pngData.isEmpty {
            await addComposeAttachmentData(
                filename: ComposeAttachment.clipboardImageFilename(),
                contentType: "image/png",
                data: pngData
            )
            return true
        }
        if let tiffData = pasteboard.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiffData),
           let pngData = rep.representation(using: .png, properties: [:]),
           !pngData.isEmpty {
            await addComposeAttachmentData(
                filename: ComposeAttachment.clipboardImageFilename(),
                contentType: "image/png",
                data: pngData
            )
            return true
        }
        return false
    }

    func saveCurrentComposeDraft() async -> Bool {
        let sessionId = composeState.sessionId
        let acctId = composeState.accountId.isEmpty ? (accounts.first?.id ?? "work") : composeState.accountId
        let toList = parseAddressList(composeState.to).filter { !$0.address.isEmpty }
        let ccList = parseAddressList(composeState.cc).filter { !$0.address.isEmpty }
        let bccList = parseAddressList(composeState.bcc).filter { !$0.address.isEmpty }
        guard let res = try? await client.saveDraft(
            accountId: acctId,
            replaceUid: composeState.draftUid,
            to: toList,
            cc: ccList,
            bcc: bccList,
            subject: composeState.subject,
            textBody: composeState.body
        ) else {
            return false
        }
        guard composeState.sessionId == sessionId else { return false }
        composeState.draftUid = res.uid
        return true
    }

    func sendComposedEmail(
        sendAt: Date? = nil,
        followUpDays: Int? = nil,
        htmlBody: String? = nil
    ) async -> Bool {
        lastComposeError = nil
        if composeState.attachments.contains(where: \.isUploading) {
            let errMsg = l("compose.attach.error.uploading")
            lastComposeError = errMsg
            showError(errMsg)
            return false
        }
        if composeState.attachments.contains(where: { $0.error != nil }) {
            let errMsg = l("compose.attach.error.failed_items")
            lastComposeError = errMsg
            showError(errMsg)
            return false
        }

        let recipients = ComposeRecipientValidation.validate(
            to: composeState.to,
            cc: composeState.cc,
            bcc: composeState.bcc
        )
        if !recipients.isValid {
            let errMsg = l("compose.error.invalid_recipient")
            lastComposeError = errMsg
            showError(errMsg)
            return false
        }

        let acctId = composeState.accountId.isEmpty ? (accounts.first?.id ?? "work") : composeState.accountId
        let sendAtTs = sendAt.map { Int64($0.timeIntervalSince1970) }
        let followUpSecs = followUpDays.map { UInt64($0 * 86400) }
        let attachmentRefs = composeState.attachments.compactMap(\.outboxRef)
        var draftSnapshot = composeState
        draftSnapshot.accountId = acctId

        do {
            let item: OutboxItem
            if let htmlBody, !htmlBody.isEmpty {
                item = try await client.enqueueRichSend(
                    accountId: acctId,
                    to: recipients.to,
                    cc: recipients.cc,
                    bcc: recipients.bcc,
                    subject: composeState.subject,
                    textBody: composeState.body,
                    htmlBody: htmlBody,
                    inReplyTo: composeState.inReplyTo,
                    references: composeState.references,
                    attachments: attachmentRefs,
                    undoWindowSecs: sendAtTs == nil ? settings.defaultUndoWindowSecs : nil,
                    sendAtTs: sendAtTs,
                    followUpAfterSecs: followUpSecs
                )
            } else {
                item = try await client.enqueueSend(
                    accountId: acctId,
                    to: recipients.to,
                    cc: recipients.cc,
                    bcc: recipients.bcc,
                    subject: composeState.subject,
                    textBody: composeState.body,
                    inReplyTo: composeState.inReplyTo,
                    references: composeState.references,
                    attachments: attachmentRefs,
                    undoWindowSecs: sendAtTs == nil ? settings.defaultUndoWindowSecs : nil,
                    sendAtTs: sendAtTs,
                    followUpAfterSecs: followUpSecs
                )
            }
            handleEnqueuedOutboxItem(item, draftSnapshot: draftSnapshot)
            composeState = ComposeDraftState(accountId: acctId)
            await refreshCounts()
            return true
        } catch {
            lastComposeError = error.localizedDescription
            showError(error.localizedDescription)
            return false
        }
    }

    private func handleEnqueuedOutboxItem(_ item: OutboxItem, draftSnapshot: ComposeDraftState) {
        sentDraftCache[item.id] = draftSnapshot
        let toastId = item.id
        let toastSubject = item.subject
        switch item.status {
        case .undoWindow:
            let until = item.undoUntilTs
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: until, phase: .undoWindow)
            }
            let waitSecs = max(1, (until ?? Int64(Date().timeIntervalSince1970)) - Int64(Date().timeIntervalSince1970) + 1)
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(waitSecs) * 1_000_000_000)
                await self?.trackOutboxDeliveryAfterUndo(outboxId: toastId)
            }
        case .scheduled:
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: nil, phase: .scheduled)
            }
            scheduleUndoToastAutoDismiss(outboxId: toastId, delaySeconds: 2.0)
        case .sent, .archivedInSent:
            sentDraftCache.removeValue(forKey: toastId)
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: nil, phase: .sent)
            }
            scheduleUndoToastAutoDismiss(outboxId: toastId, delaySeconds: 1.8)
        case .failed:
            let err = item.lastError?.trimmingCharacters(in: .whitespacesAndNewlines)
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: nil, phase: .failed(err ?? ""))
            }
        case .queued, .sending:
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: nil, phase: .sending)
            }
            Task { [weak self] in
                await self?.trackOutboxDeliveryAfterUndo(outboxId: toastId)
            }
        case .canceled:
            break
        }
        if case .smart(.scheduled) = selection, OutboxQueuePartition.isVisibleStatus(item.status) {
            Task { [weak self] in
                guard let self else { return }
                if let items = try? await self.client.listOutbox(pendingOnly: false) {
                    self.outboxItems = OutboxQueuePartition.partition(items).allVisible
                }
            }
        }
    }

    // MARK: - Inline Quick Reply & Calendar RSVP

    @discardableResult
    func sendQuickReply(
        detail: MessageDetail,
        replyAll: Bool,
        body: String,
        templateIdToRecord: String? = nil
    ) async -> Bool {
        let acctId = detail.summary.accountId.isEmpty ? preferredAccountId : detail.summary.accountId
        let selfEmail = accounts.first(where: { $0.id == acctId })?.email.address
        let plan = QuickReplyHelper.buildPlan(
            detail: detail,
            selfEmail: selfEmail,
            replyAll: replyAll,
            body: body
        )
        guard QuickReplyHelper.canSend(body: plan.body, to: plan.to) else {
            showError(l("compose.error.invalid_recipient"))
            return false
        }

        let draftSnapshot = ComposeDraftState(
            accountId: acctId,
            to: plan.to.map(\.address).joined(separator: ", "),
            cc: plan.cc.map(\.address).joined(separator: ", "),
            bcc: "",
            subject: plan.subject,
            body: plan.body,
            inReplyTo: plan.inReplyTo,
            references: plan.references
        )

        do {
            let item = try await client.enqueueSend(
                accountId: acctId,
                to: plan.to,
                cc: plan.cc,
                bcc: [],
                subject: plan.subject,
                textBody: plan.body,
                inReplyTo: plan.inReplyTo,
                references: plan.references,
                attachments: [],
                undoWindowSecs: settings.defaultUndoWindowSecs,
                sendAtTs: nil,
                followUpAfterSecs: nil
            )
            handleEnqueuedOutboxItem(item, draftSnapshot: draftSnapshot)
            if let templateId = templateIdToRecord, !templateId.isEmpty {
                recordReplyTemplateUsageInBackground(templateId)
            }
            quickReplyDrafts.removeValue(forKey: detail.summary.id)
            await refreshCounts()
            return true
        } catch {
            showError(error.localizedDescription)
            return false
        }
    }

    func expandQuickReplyToCompose(detail: MessageDetail, replyAll: Bool, body: String) {
        cancelActiveDraftStream()
        draftStreamError = nil
        lastDraftStreamRequest = nil
        let acctId = detail.summary.accountId.isEmpty ? preferredAccountId : detail.summary.accountId
        let selfEmail = accounts.first(where: { $0.id == acctId })?.email.address
        let plan = QuickReplyHelper.buildPlan(
            detail: detail,
            selfEmail: selfEmail,
            replyAll: replyAll,
            body: body
        )
        let formattedDate = detail.summary.date.formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: effectiveLocale)
        )
        let quoteHeader = lf("compose.reply_quote_header", formattedDate, detail.summary.from.displayLabel)
        let detectedLanguage = detectComposeTargetLanguage(
            from: detail.summary.subject + "\n" + detail.textBody
        )
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: "\n\n\(quoteHeader)\n\(detail.textBody)",
            signature: signatureForAccount(id: acctId, context: .reply)
        )
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalBody = trimmed.isEmpty ? bodyWithSignature : (body + bodyWithSignature)
        composeState = ComposeDraftState(
            accountId: acctId,
            to: plan.to.map(\.address).joined(separator: ", "),
            cc: plan.cc.map(\.address).joined(separator: ", "),
            bcc: "",
            subject: plan.subject,
            body: finalBody,
            inReplyTo: plan.inReplyTo,
            references: plan.references,
            attachments: [],
            suggestedTranslateLanguage: detectedLanguage
        )
        lastComposeError = nil
        quickReplyDrafts.removeValue(forKey: detail.summary.id)
        onRestoreComposeWindow?()
    }

    func prepareCalendarRsvpReply(
        detail: MessageDetail,
        invite: CalendarInvite,
        status: CalendarRsvpStatus
    ) {
        prepareReply(detail: detail, replyAll: false)
        if let safeOrganizer = CalendarInviteHelper.singleSafeEmail(invite.organizerEmail) {
            composeState.to = safeOrganizer
        } else {
            composeState.to = detail.summary.from.address
        }
        composeState.subject = CalendarInviteHelper.rsvpReplySubject(
            for: invite,
            status: status,
            localeCode: effectiveLocaleCode
        )
        let acctId = detail.summary.accountId.isEmpty ? preferredAccountId : detail.summary.accountId
        let account = accounts.first(where: { $0.id == acctId })
        let senderName = account?.email.name ?? account?.displayName
        let attendeeEmail = account?.email.address ?? ""
        let rsvpBody = CalendarInviteHelper.rsvpReplyBody(
            for: invite,
            status: status,
            senderName: senderName,
            localeCode: effectiveLocaleCode
        )
        composeState.body = rsvpBody + composeState.body

        let icsPayload = CalendarInviteHelper.buildClientRsvpICS(
            invite: invite,
            attendeeEmail: attendeeEmail,
            attendeeName: senderName,
            status: status
        )
        if let icsData = icsPayload.data(using: .utf8), !icsData.isEmpty {
            let targetSessionId = composeState.sessionId
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("plume-rsvp-\(targetSessionId.uuidString)", isDirectory: true)
            let icsURL = tempDir.appendingPathComponent("reply.ics")
            try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            try? icsData.write(to: icsURL, options: .atomic)
            Task { [weak self] in
                guard let self, self.composeState.sessionId == targetSessionId else { return }
                await self.addComposeAttachmentData(
                    filename: "reply.ics",
                    contentType: "text/calendar",
                    data: icsData,
                    preserveExistingError: false
                )
            }
        }
        onRestoreComposeWindow?()
    }

    func isPendingOutboxStatus(_ status: OutboxStatus) -> Bool {
        switch status {
        case .undoWindow, .scheduled, .queued, .sending:
            return true
        case .sent, .archivedInSent, .canceled, .failed:
            return false
        }
    }

    func dismissUndoToast() {
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
            activeUndoToast = nil
        }
    }

    private func scheduleUndoToastAutoDismiss(outboxId: String, delaySeconds: Double) {
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
            guard let self, self.activeUndoToast?.id == outboxId else { return }
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: self.shouldReduceMotion) {
                self.activeUndoToast = nil
            }
        }
    }

    private func trackOutboxDeliveryAfterUndo(outboxId: String) async {
        guard activeUndoToast?.id == outboxId else { return }
        if activeUndoToast?.phase == .undoWindow {
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                activeUndoToast?.phase = .sending
            }
        }

        // Poll outbox briefly until the daemon finishes SMTP delivery (up to ~12s).
        for _ in 0..<20 {
            guard activeUndoToast?.id == outboxId else { return }
            if let items = try? await client.listOutbox(pendingOnly: false) {
                if case .smart(.scheduled) = selection {
                    outboxItems = OutboxQueuePartition.partition(items).allVisible
                } else {
                    outboxItems = items
                }
                if let sel = selectedOutboxId, !outboxItems.contains(where: { $0.id == sel }) {
                    selectedOutboxId = outboxItems.first?.id
                }
                if let current = items.first(where: { $0.id == outboxId }) {
                    switch current.status {
                    case .sent, .archivedInSent:
                        sentDraftCache.removeValue(forKey: outboxId)
                        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                            activeUndoToast?.phase = .sent
                        }
                        await refreshCounts()
                        scheduleUndoToastAutoDismiss(outboxId: outboxId, delaySeconds: 1.8)
                        return
                    case .failed:
                        let err = current.lastError?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                            activeUndoToast?.phase = .failed(err)
                        }
                        await refreshCounts()
                        return
                    case .canceled:
                        dismissUndoToast()
                        return
                    case .undoWindow, .queued, .sending, .scheduled:
                        break
                    }
                }
            }
            try? await Task.sleep(nanoseconds: 600_000_000)
        }

        // Still queued/sending after polling window: dismiss quietly without falsely claiming "Sent".
        if activeUndoToast?.id == outboxId {
            dismissUndoToast()
        }
    }

    func undoSend(outboxId: String) async {
        guard !cancelingOutboxIds.contains(outboxId) else { return }
        cancelingOutboxIds.insert(outboxId)
        defer { cancelingOutboxIds.remove(outboxId) }

        do {
            _ = try await client.cancelSend(outboxId: outboxId)
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                if activeUndoToast?.id == outboxId {
                    activeUndoToast = nil
                }
            }
            if let items = try? await client.listOutbox(pendingOnly: false) {
                if case .smart(.scheduled) = selection {
                    outboxItems = OutboxQueuePartition.partition(items).allVisible
                } else {
                    outboxItems = items
                }
            } else {
                outboxItems = outboxItems.filter { $0.id != outboxId }
            }
            if let sel = selectedOutboxId, !outboxItems.contains(where: { $0.id == sel }) {
                selectedOutboxId = outboxItems.first?.id
            }
            if var cached = sentDraftCache.removeValue(forKey: outboxId) {
                cached.sessionId = UUID()
                composeState = cached
                lastComposeError = nil
                onRestoreComposeWindow?()
            }
            showActionToast(l("toast.send_canceled"))
            await refreshCounts()
        } catch {
            showError(error.localizedDescription)
        }
    }

    func prepareNewCompose() {
        cancelActiveDraftStream()
        let acctId = preferredAccountId
        let initialBody = ComposeSignatureHelper.applyInitialSignature(
            body: "",
            signature: signatureForAccount(id: acctId, context: .newMessage)
        )
        composeState = ComposeDraftState(
            accountId: acctId,
            bcc: "",
            body: initialBody,
            attachments: []
        )
        lastStreamedDraftBody = ""
        draftStreamError = nil
        lastDraftStreamRequest = nil
        lastComposeError = nil
    }

    func prepareReply(detail: MessageDetail, replyAll: Bool) {
        cancelActiveDraftStream()
        draftStreamError = nil
        lastDraftStreamRequest = nil
        var toList = [detail.summary.from.address]
        if replyAll {
            toList.append(contentsOf: detail.summary.to.map(\.address))
        }
        let subj = detail.summary.subject.lowercased().hasPrefix("re:")
            ? detail.summary.subject
            : "Re: \(detail.summary.subject)"
        let formattedDate = detail.summary.date.formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: effectiveLocale)
        )
        let quoteHeader = lf("compose.reply_quote_header", formattedDate, detail.summary.from.displayLabel)
        let detectedLanguage = detectComposeTargetLanguage(
            from: detail.summary.subject + "\n" + detail.textBody
        )
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: "\n\n\(quoteHeader)\n\(detail.textBody)",
            signature: signatureForAccount(id: detail.summary.accountId, context: .reply)
        )
        composeState = ComposeDraftState(
            accountId: detail.summary.accountId,
            to: Array(Set(toList)).joined(separator: ", "),
            cc: replyAll ? detail.cc.map(\.address).joined(separator: ", ") : "",
            bcc: "",
            subject: subj,
            body: bodyWithSignature,
            inReplyTo: detail.summary.messageIdHeader,
            attachments: [],
            suggestedTranslateLanguage: detectedLanguage
        )
        lastComposeError = nil
    }

    func prepareForward(detail: MessageDetail) {
        cancelActiveDraftStream()
        draftStreamError = nil
        lastDraftStreamRequest = nil
        let lowerSubj = detail.summary.subject.lowercased()
        let subj = (lowerSubj.hasPrefix("fwd:") || lowerSubj.hasPrefix("fw:"))
            ? detail.summary.subject
            : "Fwd: \(detail.summary.subject)"
        let formattedDate = detail.summary.date.formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: effectiveLocale)
        )
        let forwardHeader = lf(
            "compose.forward_header",
            detail.summary.from.displayLabel,
            formattedDate,
            detail.summary.subject
        )
        let detectedLanguage = detectComposeTargetLanguage(
            from: detail.summary.subject + "\n" + detail.textBody
        )
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: "\n\n\(forwardHeader)\n\(detail.textBody)",
            signature: signatureForAccount(id: detail.summary.accountId, context: .forward)
        )
        composeState = ComposeDraftState(
            accountId: detail.summary.accountId,
            to: "",
            cc: "",
            bcc: "",
            subject: subj,
            body: bodyWithSignature,
            inReplyTo: nil,
            draftUid: nil,
            attachments: [],
            suggestedTranslateLanguage: detectedLanguage
        )
        lastComposeError = nil
    }

    func prepareEditDraft(detail: MessageDetail) {
        cancelActiveDraftStream()
        draftStreamError = nil
        lastDraftStreamRequest = nil
        let detectedLanguage = detectComposeTargetLanguage(
            from: detail.summary.subject + "\n" + detail.textBody
        )
        composeState = ComposeDraftState(
            accountId: detail.summary.accountId,
            to: detail.summary.to.map(\.address).joined(separator: ", "),
            cc: detail.cc.map(\.address).joined(separator: ", "),
            bcc: "",
            subject: detail.summary.subject,
            body: detail.textBody,
            inReplyTo: nil,
            draftUid: detail.summary.uid,
            remoteDraftUpdatedAtTs: detail.summary.dateTs,
            attachments: [],
            suggestedTranslateLanguage: detectedLanguage
        )
        lastComposeError = nil
    }

    private func parseAddressList(_ raw: String) -> [EmailAddress] {
        AccountOnboardingHelper.parseRecipientAddresses(raw)
    }
}
