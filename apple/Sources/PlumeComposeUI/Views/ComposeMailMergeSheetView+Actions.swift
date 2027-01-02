import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI
import UniformTypeIdentifiers

extension ComposeMailMergeSheetView {
    // MARK: - Shared Status Badges & Banners

    func statusBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
    }

    func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentDanger)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.accentDangerSoft)
    }

    @ViewBuilder
    func statusIndicator(for status: DispatchRowStatus) -> some View {
        switch status {
        case .pending:
            Image(systemName: "clock")
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkTertiary)
        case .queued, .scheduled:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentSuccess)
        case .failed:
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentDanger)
        }
    }

    @ViewBuilder
    func statusLabel(for status: DispatchRowStatus) -> some View {
        switch status {
        case .pending:
            Text(l("merge.results.status.pending"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
        case .queued:
            Text(l("merge.results.status.queued"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentSuccess)
        case .scheduled:
            Text(l("merge.results.status.scheduled"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentPrimary)
        case .failed(let msg):
            Text("\(l("merge.results.status.failed")): \(msg)")
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    // MARK: - Contacts & Dispatch Popovers

    var contactsPickerPopover: some View {
        let contacts = filteredContacts
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(l("merge.contacts.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            TextField(l("merge.contacts.search_placeholder"), text: $contactSearchQuery)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)

            if contacts.isEmpty {
                Text(l("merge.contacts.empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(contacts) { contact in
                            let selected = selectedContactEmails.contains(contact.email)
                            Button {
                                if selected { selectedContactEmails.remove(contact.email) } else { selectedContactEmails.insert(contact.email) }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selected ? palette.accentPrimary : palette.inkTertiary)
                                    VStack(alignment: .leading, spacing: 1) {
                                        if !contact.displayName.isEmpty,
                                           contact.displayName.caseInsensitiveCompare(contact.email) != .orderedSame {
                                            Text(contact.displayName).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
                                        }
                                        Text(contact.email).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 6).padding(.vertical, 4)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(selected ? palette.accentPrimarySoft : Color.clear))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(height: 170)
            }

            HStack {
                Spacer()
                Button(lf("merge.contacts.add_selected_fmt", Int64(selectedContactEmails.count))) {
                    let chosen = contactStore.allContacts().filter { selectedContactEmails.contains($0.email) }
                    applyNewRawCsv(MailMergeEngine.mergeContacts(chosen, intoRawCsv: rawCsvText))
                    showContactsPopover = false
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(selectedContactEmails.isEmpty)
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(width: 290)
        .background(palette.surfaceCard)
    }

    var filteredContacts: [ContactSuggestion] {
        let all = contactStore.allContacts().sorted {
            if $0.isPinned != $1.isPinned { return $0.isPinned && !$1.isPinned }
            if $0.lastUsedTs != $1.lastUsedTs { return $0.lastUsedTs > $1.lastUsedTs }
            return $0.email < $1.email
        }
        let q = contactSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return q.isEmpty ? all : all.filter { $0.email.lowercased().contains(q) || $0.displayName.lowercased().contains(q) }
    }

    var dispatchProgressSection: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(l("merge.results.title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                Spacer()
                Text(isEnqueuing ? lf("merge.action.enqueuing_fmt", Int64(enqueueCompleted), Int64(enqueueTotal)) : lf("merge.results.summary_fmt", Int64(queuedCount), Int64(failedCount)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(isEnqueuing ? palette.accentPrimary : (failedCount > 0 ? palette.accentWarning : palette.accentSuccess))
            }

            if isEnqueuing && enqueueTotal > 0 {
                ProgressView(value: Double(enqueueCompleted), total: Double(enqueueTotal)).progressViewStyle(.linear)
            }

            ScrollView(.vertical) {
                LazyVStack(spacing: 4) {
                    ForEach(renderedMessages) { msg in
                        let status = dispatchStatuses[msg.id] ?? .pending
                        HStack(spacing: 8) {
                            statusIndicator(for: status)
                            Text(msg.recipient.email).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary).lineLimit(1)
                            Spacer()
                            statusLabel(for: status)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 3)
                    }
                }
            }
            .frame(maxHeight: 92)
            .background(shape.fill(palette.surfaceSubtle.opacity(0.65)))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    // MARK: - CSV, Demo & Placeholder Actions

    func applyNewRawCsv(_ next: String) {
        rawCsvText = next
        batchId = UUID().uuidString
        baseNowTs = Int64(Date().timeIntervalSince1970)
        previewIndex = 0
        importError = nil
        dispatchStatuses = [:]
        recipientLanguageOverrides = [:]
    }

    func importCsvFromDisk() {
        let panel = NSOpenPanel()
        var allowed: [UTType] = [.commaSeparatedText, .tabSeparatedText, .plainText]
        if let tsvType = UTType(filenameExtension: "tsv") { allowed.append(tsvType) }
        panel.allowedContentTypes = allowed
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let decoded = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .unicode)
                ?? String(decoding: data, as: UTF8.self)
            applyNewRawCsv(decoded)
        } catch {
            importError = lf("merge.results.error_import_fmt", error.localizedDescription)
        }
    }

    func loadDemoSample() {
        applyNewRawCsv(MailMergeEngine.demoSampleCsv(localeCode: localeCode))
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        let subjectEmpty = store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let bodyEmpty = split.editableBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if subjectEmpty && bodyEmpty { applyDemoTemplate() }
    }

    func applyDemoTemplate() {
        let tpl = MailMergeEngine.demoSampleTemplate(localeCode: localeCode)
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        store.composeState.subject = tpl.subject
        store.composeState.body = ComposeSignatureHelper.rejoin(
            editableBody: tpl.body,
            trailingSignatureBlock: split.trailingSignatureBlock
        )
        onDraftMutated()
    }

    func insertPlaceholder(_ column: String) {
        let token = "{{\(column)}}"
        switch insertTarget {
        case .subject:
            let cur = store.composeState.subject
            store.composeState.subject = cur.isEmpty ? token : (cur.hasSuffix(" ") ? cur + token : cur + " " + token)
        case .body:
            let split = ComposeSignatureHelper.splitBodyAndSignature(
                store.composeState.body,
                signature: store.activeComposeSignature
            )
            let editable = split.editableBody
            let updated = editable.isEmpty
                ? token
                : ((editable.hasSuffix(" ") || editable.hasSuffix("\n")) ? editable + token : editable + " " + token)
            store.composeState.body = ComposeSignatureHelper.rejoin(
                editableBody: updated,
                trailingSignatureBlock: split.trailingSignatureBlock
            )
        }
        onDraftMutated()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { insertedChipFeedback = column }
        feedbackTask?.cancel()
        feedbackTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { insertedChipFeedback = nil }
        }
    }

    // MARK: - Outbox Enqueue

    func enqueueBatch(onlyFailed: Bool) async {
        guard !isEnqueuing else { return }
        if !onlyFailed { baseNowTs = Int64(Date().timeIntervalSince1970) }
        let targets: [MailMergeRenderedMessage] = onlyFailed
            ? renderedMessages.filter { if case .failed = dispatchStatuses[$0.id] { return true }; return false }
            : renderedMessages
        guard !targets.isEmpty else { return }

        let accountId = store.composeState.accountId.isEmpty ? (store.accounts.first?.id ?? "work") : store.composeState.accountId
        let attachmentRefs = store.composeState.attachments.compactMap(\.outboxRef)
        let followUpSecs = followUpDays.map { UInt64($0 * 86400) }

        isEnqueuing = true
        enqueueTotal = targets.count
        enqueueCompleted = 0
        for msg in targets { dispatchStatuses[msg.id] = .pending }

        var queuedEmails: [String] = []
        for msg in targets {
            let trimmedBody = msg.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
            let htmlBody: String? = (isMarkdown && !trimmedBody.isEmpty)
                ? MarkdownEmailRenderer.renderEmailHTML(markdown: msg.textBody)
                : nil
            let params = RichSendParams(
                accountId: accountId,
                idempotencyKey: msg.idempotencyKey,
                to: [msg.recipient.emailAddress],
                cc: [],
                bcc: [],
                subject: msg.subject,
                textBody: msg.textBody,
                htmlBody: htmlBody,
                inReplyTo: nil,
                references: [],
                attachments: attachmentRefs,
                undoWindowSecs: msg.scheduledSendAtTs == nil ? store.settings.defaultUndoWindowSecs : nil,
                sendAtTs: msg.scheduledSendAtTs,
                followUpAfterSecs: followUpSecs
            )
            do {
                let item: OutboxItem = try await store.client.call(method: "send.enqueue", params: params)
                dispatchStatuses[msg.id] = item.status == .scheduled ? .scheduled : .queued
                queuedEmails.append(msg.recipient.email)
            } catch {
                dispatchStatuses[msg.id] = .failed(error.localizedDescription)
            }
            enqueueCompleted += 1
        }

        if !queuedEmails.isEmpty {
            contactStore.recordSentRecipients(queuedEmails)
            await store.refreshCounts()
            onBatchEnqueued()
        }
        isEnqueuing = false
    }
}
