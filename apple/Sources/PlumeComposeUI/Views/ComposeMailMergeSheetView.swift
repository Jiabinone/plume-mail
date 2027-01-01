import AppKit
import PlumeClient
import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI
import UniformTypeIdentifiers

package struct ComposeMailMergeButton: View {
    @Bindable package var store: AppStore
    package let isMarkdown: Bool
    package let followUpDays: Int?
    package let contactStore: ContactAutocompleteStore
    package let onDraftMutated: () -> Void
    package let onBatchEnqueued: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showSheet: Bool = false


    package init(
        store: AppStore,
        isMarkdown: Bool,
        followUpDays: Int?,
        contactStore: ContactAutocompleteStore,
        onDraftMutated: @escaping () -> Void,
        onBatchEnqueued: @escaping () -> Void
    ) {
        self.store = store
        self.isMarkdown = isMarkdown
        self.followUpDays = followUpDays
        self.contactStore = contactStore
        self.onDraftMutated = onDraftMutated
        self.onBatchEnqueued = onBatchEnqueued
    }
    package var body: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let helpText = MailMergeL10n.string("merge.toolbar.help", localeCode: store.effectiveLocaleCode)

        Button { showSheet = true } label: {
            Image(systemName: "person.2")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(showSheet ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(pillShape.fill(showSheet ? palette.accentPrimarySoft : palette.surfaceSubtle))
                .overlay(
                    pillShape.strokeBorder(
                        showSheet ? palette.accentPrimary.opacity(0.32) : palette.borderStrong.opacity(0.72),
                        lineWidth: 1
                    )
                )
                .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize()
        .help(helpText)
        .accessibilityLabel(helpText)
        .sheet(isPresented: $showSheet) {
            ComposeMailMergeSheetView(
                store: store,
                isMarkdown: isMarkdown,
                followUpDays: followUpDays,
                contactStore: contactStore,
                onDraftMutated: onDraftMutated,
                onBatchEnqueued: onBatchEnqueued
            )
            .plumeThemeScope()
        }
    }
}

struct ComposeMailMergeSheetView: View {
    private enum InsertTarget: String, CaseIterable, Identifiable {
        case body, subject
        var id: String { rawValue }
    }

    private enum DispatchRowStatus: Equatable {
        case pending, queued, scheduled, failed(String)
    }

    @Bindable var store: AppStore
    let isMarkdown: Bool
    let followUpDays: Int?
    let contactStore: ContactAutocompleteStore
    let onDraftMutated: () -> Void
    let onBatchEnqueued: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var rawCsvText: String = ""
    @State private var batchId: String = UUID().uuidString
    @State private var baseNowTs: Int64 = Int64(Date().timeIntervalSince1970)
    @State private var showCsvEditor: Bool = false
    @State private var showContactsPopover: Bool = false
    @State private var contactSearchQuery: String = ""
    @State private var selectedContactEmails: Set<String> = []
    @State private var previewIndex: Int = 0
    @State private var pacing: MailMergePacing = .stagger5s
    @State private var insertTarget: InsertTarget = .body
    @State private var insertedChipFeedback: String? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil
    @State private var importError: String? = nil
    @State private var isEnqueuing: Bool = false
    @State private var enqueueCompleted: Int = 0
    @State private var enqueueTotal: Int = 0
    @State private var dispatchStatuses: [String: DispatchRowStatus] = [:]
    @State private var showMissingVariablesAlert: Bool = false
    @State private var previewRenderedHTML: Bool = false

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || CommandLine.arguments.contains("--demo") }

    private func l(_ key: String) -> String { MailMergeL10n.string(key, localeCode: localeCode) }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let locale = Locale(identifier: AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en")
        return String(format: MailMergeL10n.string(key, localeCode: localeCode), locale: locale, arguments: args)
    }

    private var parseResult: MailMergeParseResult {
        MailMergeEngine.parseTable(rawText: rawCsvText)
    }

    private var renderedMessages: [MailMergeRenderedMessage] {
        guard !parseResult.recipients.isEmpty else { return [] }
        return MailMergeEngine.renderBatch(
            batchId: batchId,
            subjectTemplate: store.composeState.subject,
            bodyTemplate: store.composeState.body,
            recipients: parseResult.recipients,
            pacing: pacing,
            now: baseNowTs
        )
    }

    private var clampedPreviewIndex: Int {
        renderedMessages.isEmpty ? 0 : min(max(0, previewIndex), renderedMessages.count - 1)
    }

    private var currentPreview: MailMergeRenderedMessage? {
        renderedMessages.isEmpty ? nil : renderedMessages[clampedPreviewIndex]
    }

    private var recipientsMissingVariablesCount: Int {
        renderedMessages.filter { !$0.missingVariables.isEmpty }.count
    }

    private var hasUploadingAttachments: Bool { store.composeState.attachments.contains(where: \.isUploading) }
    private var hasFailedAttachments: Bool { store.composeState.attachments.contains(where: { $0.error != nil }) }

    private var hasEmptyComposeContent: Bool {
        store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var canEnqueueBatch: Bool {
        !isEnqueuing && !renderedMessages.isEmpty && !hasUploadingAttachments && !hasFailedAttachments && !hasEmptyComposeContent
    }

    private var activeAccountEmail: String {
        (store.accounts.first(where: { $0.id == store.composeState.accountId }) ?? store.accounts.first)?.email.address ?? "sender@example.com"
    }

    private var hasAnyPlaceholderInDraft: Bool {
        !MailMergeEngine.extractPlaceholders(from: store.composeState.subject).isEmpty
            || !MailMergeEngine.extractPlaceholders(from: store.composeState.body).isEmpty
    }

    private var queuedCount: Int {
        dispatchStatuses.values.filter { $0 == .queued || $0 == .scheduled }.count
    }

    private var failedCount: Int {
        dispatchStatuses.values.filter { if case .failed = $0 { return true }; return false }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            sourceBar
            if showCsvEditor {
                Divider().overlay(palette.borderSubtle)
                csvEditorPane
            }
            if let importError {
                Divider().overlay(palette.borderSubtle)
                errorBanner(importError)
            }
            if parseResult.isValid {
                Divider().overlay(palette.borderSubtle)
                summaryAndVariablesBar
            }
            Divider().overlay(palette.borderSubtle)
            mainContentArea
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 760, height: 600)
        .background(palette.canvasDetail)
        .alert(l("merge.alert.missing_vars.title"), isPresented: $showMissingVariablesAlert) {
            Button(l("merge.alert.missing_vars.confirm")) { Task { await enqueueBatch(onlyFailed: false) } }
            Button(l("merge.alert.missing_vars.cancel"), role: .cancel) {}
        } message: {
            Text(lf("merge.alert.missing_vars.message_fmt", Int64(recipientsMissingVariablesCount)))
        }
        .onDisappear { feedbackTask?.cancel() }
    }

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "person.2.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("merge.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("merge.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button(l("merge.sheet.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private var sourceBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button { importCsvFromDisk() } label: {
                Label(l("merge.source.import_csv"), systemImage: "doc.badge.plus")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isEnqueuing)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showCsvEditor.toggle() }
            } label: {
                Label(l("merge.source.paste_toggle"), systemImage: showCsvEditor ? "chevron.up" : "tablecells")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isEnqueuing)

            Button {
                _ = contactStore.seedDemoContactsIfEmpty(isDemoMode: isDemoActive)
                selectedContactEmails.removeAll()
                contactSearchQuery = ""
                showContactsPopover.toggle()
            } label: {
                Label(l("merge.source.from_contacts"), systemImage: "person.crop.circle.badge.plus")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isEnqueuing)
            .popover(isPresented: $showContactsPopover, arrowEdge: .bottom) { contactsPickerPopover }

            Spacer(minLength: PlumeMetrics.space2)

            if !rawCsvText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isEnqueuing {
                Button(l("merge.source.clear")) { applyNewRawCsv("") }
                    .buttonStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }

            Button { loadDemoSample() } label: {
                Label(l("merge.source.load_demo"), systemImage: "sparkles")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: isDemoActive ? .primary : .secondary, compact: true))
            .disabled(isEnqueuing)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.6))
    }

    private var csvEditorPane: some View {
        ZStack(alignment: .topLeading) {
            if rawCsvText.isEmpty {
                Text(l("merge.source.paste_placeholder"))
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
                    .padding(10)
                    .allowsHitTesting(false)
            }
            TextEditor(text: Binding(get: { rawCsvText }, set: { applyNewRawCsv($0) }))
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .scrollContentBackground(.hidden)
                .padding(4)
        }
        .frame(height: 112)
        .background(palette.surfaceCard)
    }

    private var contactsPickerPopover: some View {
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

    private var filteredContacts: [ContactSuggestion] {
        let all = contactStore.allContacts().sorted {
            if $0.isPinned != $1.isPinned { return $0.isPinned && !$1.isPinned }
            if $0.lastUsedTs != $1.lastUsedTs { return $0.lastUsedTs > $1.lastUsedTs }
            return $0.email < $1.email
        }
        let q = contactSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return q.isEmpty ? all : all.filter { $0.email.lowercased().contains(q) || $0.displayName.lowercased().contains(q) }
    }

    private var summaryAndVariablesBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 8) {
                statusBadge(lf("merge.summary.recipients_fmt", Int64(parseResult.recipients.count)), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                if let col = parseResult.emailColumn {
                    statusBadge(lf("merge.summary.email_col_fmt", col), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                }
                if parseResult.duplicateCount > 0 {
                    ComposeMailMergeDuplicatesBadgeButton(
                        duplicateRows: parseResult.duplicateRows,
                        duplicateCount: parseResult.duplicateCount,
                        localeCode: localeCode
                    )
                }
                if !parseResult.invalidRows.isEmpty {
                    ComposeMailMergeInvalidBadgeButton(
                        invalidRows: parseResult.invalidRows,
                        localeCode: localeCode
                    )
                }
                if parseResult.cappedCount > 0 {
                    statusBadge(lf("merge.summary.capped_fmt", Int64(MailMergeEngine.defaultMaxRecipients), Int64(parseResult.cappedCount)), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }
                Spacer()
                if recipientsMissingVariablesCount > 0 {
                    statusBadge(lf("merge.variables.missing_batch_fmt", Int64(recipientsMissingVariablesCount)), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }
            }

            HStack(spacing: 8) {
                Text(l("merge.variables.title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)

                Picker("", selection: $insertTarget) {
                    Text(l("merge.variables.target_body")).tag(InsertTarget.body)
                    Text(l("merge.variables.target_subject")).tag(InsertTarget.subject)
                }
                .pickerStyle(.segmented).controlSize(.mini).frame(width: 112)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(parseResult.headers, id: \.self) { header in
                            Button { insertPlaceholder(header) } label: {
                                Text("{{\(header)}}")
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .foregroundStyle(palette.accentPrimary)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Capsule().fill(palette.accentPrimarySoft))
                                    .overlay(Capsule().strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1))
                            }
                            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                            .help(lf("merge.variables.insert_hint", l(insertTarget == .body ? "merge.variables.target_body" : "merge.variables.target_subject")))
                        }
                    }
                }

                if let insertedChipFeedback {
                    Text(lf("merge.variables.inserted_fmt", insertedChipFeedback))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentSuccess)
                        .transition(.opacity)
                } else if !hasAnyPlaceholderInDraft {
                    Button(l("merge.source.use_demo_template")) { applyDemoTemplate() }
                        .buttonStyle(.plain)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentPrimary)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    @ViewBuilder
    private var mainContentArea: some View {
        if let current = currentPreview {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                previewHeaderBar
                previewCard(current: current)
                if !dispatchStatuses.isEmpty || isEnqueuing { dispatchProgressSection }
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            emptyStateView
        }
    }

    private var previewHeaderBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(l("merge.preview.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            if isMarkdown {
                statusBadge(l("merge.preview.mode_markdown"), fg: palette.accentAi, bg: palette.accentAiSoft)
                ComposeMailMergePreviewModePicker(
                    showRenderedHTML: $previewRenderedHTML,
                    localeCode: localeCode
                )
            }
            if !store.composeState.attachments.isEmpty {
                statusBadge(lf("merge.preview.attachments_fmt", Int64(store.composeState.attachments.count)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }
            Spacer()
            HStack(spacing: 6) {
                Button { if clampedPreviewIndex > 0 { previewIndex = clampedPreviewIndex - 1 } } label: {
                    Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold)).frame(width: 24, height: 22)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(clampedPreviewIndex <= 0)
                .help(l("merge.preview.prev_help"))

                Text(lf("merge.preview.counter_fmt", Int64(clampedPreviewIndex + 1), Int64(renderedMessages.count)))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).frame(minWidth: 50)

                Button { if clampedPreviewIndex + 1 < renderedMessages.count { previewIndex = clampedPreviewIndex + 1 } } label: {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).frame(width: 24, height: 22)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(clampedPreviewIndex + 1 >= renderedMessages.count)
                .help(l("merge.preview.next_help"))
            }
        }
    }

    private func previewCard(current: MailMergeRenderedMessage) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 5) {
                previewHeaderLine(l("merge.preview.from_label"), value: activeAccountEmail)
                previewHeaderLine(l("merge.preview.to_label"), value: current.recipient.displayName.map { "\($0) <\(current.recipient.email)>" } ?? current.recipient.email)
                previewHeaderLine(l("merge.preview.subject_label"), value: current.subject.isEmpty ? l("merge.preview.empty_subject") : current.subject, isPlaceholder: current.subject.isEmpty, bold: true)
            }

            if !current.missingVariables.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(palette.accentWarning)
                    Text(lf("merge.variables.missing_row_fmt", current.missingVariables.map { "{{\($0)}}" }.joined(separator: ", ")))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning)
                }
                .padding(.horizontal, 8).padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
            }

            Divider().overlay(palette.borderSubtle)

            ComposeMailMergePreviewBodyView(
                textBody: current.textBody,
                isMarkdown: isMarkdown,
                showRenderedHTML: previewRenderedHTML,
                dispatchVisible: !dispatchStatuses.isEmpty || isEnqueuing,
                localeCode: localeCode
            )
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func previewHeaderLine(_ label: String, value: String, isPlaceholder: Bool = false, bold: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).frame(width: 54, alignment: .leading)
            Text(value).plumeFont(PlumeTypography.callout).fontWeight(bold ? .semibold : .regular)
                .foregroundStyle(isPlaceholder ? palette.inkTertiary : palette.inkPrimary)
                .lineLimit(1).truncationMode(.tail)
        }
    }

    private var dispatchProgressSection: some View {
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

    private var emptyStateView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                Circle().fill(palette.accentPrimarySoft).frame(width: 48, height: 48)
                Image(systemName: "person.2.wave.2").font(.system(size: 20, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            Text(parseResult.headers.isEmpty ? l("merge.preview.empty_state_title") : l("merge.summary.no_email_col"))
                .plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(l("merge.preview.empty_state_subtitle"))
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: 420)
            HStack(spacing: PlumeMetrics.space2) {
                Button(l("merge.source.load_demo")) { loadDemoSample() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                Button(l("merge.source.paste_toggle")) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showCsvEditor = true }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space5)
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                Text(l("merge.pacing.label")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $pacing) {
                    ForEach(MailMergePacing.allCases) { option in
                        Text(l(option.l10nKey)).tag(option)
                    }
                }
                .labelsHidden().controlSize(.small).frame(width: 126).disabled(isEnqueuing)

                if pacing.intervalSeconds > 0 && renderedMessages.count > 1 {
                    Text(lf("merge.pacing.span_fmt", Int64(renderedMessages.count) * pacing.intervalSeconds))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            if hasUploadingAttachments || hasFailedAttachments {
                Text(l("merge.action.attachments_busy")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning).lineLimit(1)
            } else if !renderedMessages.isEmpty && hasEmptyComposeContent {
                Text(l("merge.action.empty_content")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning).lineLimit(1)
            }

            if failedCount > 0 && !isEnqueuing {
                Button(l("merge.action.retry_failed")) { Task { await enqueueBatch(onlyFailed: true) } }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Button {
                if recipientsMissingVariablesCount > 0 { showMissingVariablesAlert = true } else { Task { await enqueueBatch(onlyFailed: false) } }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "paperplane.fill").font(.system(size: 11, weight: .semibold))
                    Text(isEnqueuing ? lf("merge.action.enqueuing_fmt", Int64(enqueueCompleted), Int64(enqueueTotal)) : lf("merge.action.enqueue_fmt", Int64(renderedMessages.count)))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
            .disabled(!canEnqueueBatch)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList.opacity(0.75))
    }

    private func statusBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule().fill(bg))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2).background(palette.accentDangerSoft)
    }

    @ViewBuilder
    private func statusIndicator(for status: DispatchRowStatus) -> some View {
        switch status {
        case .pending: Image(systemName: "clock").font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary)
        case .queued, .scheduled: Image(systemName: "checkmark.circle.fill").font(.system(size: 11)).foregroundStyle(palette.accentSuccess)
        case .failed: Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(palette.accentDanger)
        }
    }

    @ViewBuilder
    private func statusLabel(for status: DispatchRowStatus) -> some View {
        switch status {
        case .pending: Text(l("merge.results.status.pending")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
        case .queued: Text(l("merge.results.status.queued")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentSuccess)
        case .scheduled: Text(l("merge.results.status.scheduled")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary)
        case .failed(let msg): Text("\(l("merge.results.status.failed")): \(msg)").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentDanger).lineLimit(1).truncationMode(.tail)
        }
    }

    private func applyNewRawCsv(_ next: String) {
        rawCsvText = next
        batchId = UUID().uuidString
        baseNowTs = Int64(Date().timeIntervalSince1970)
        previewIndex = 0
        importError = nil
        dispatchStatuses = [:]
    }

    private func importCsvFromDisk() {
        let panel = NSOpenPanel()
        var allowed: [UTType] = [.commaSeparatedText, .tabSeparatedText, .plainText]
        if let tsvType = UTType(filenameExtension: "tsv") { allowed.append(tsvType) }
        panel.allowedContentTypes = allowed
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let decoded = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .unicode) ?? String(decoding: data, as: UTF8.self)
            applyNewRawCsv(decoded)
        } catch {
            importError = lf("merge.results.error_import_fmt", error.localizedDescription)
        }
    }

    private func loadDemoSample() {
        applyNewRawCsv(MailMergeEngine.demoSampleCsv(localeCode: localeCode))
        let split = ComposeSignatureHelper.splitBodyAndSignature(store.composeState.body, signature: store.activeComposeSignature)
        let subjectEmpty = store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let bodyEmpty = split.editableBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if subjectEmpty && bodyEmpty { applyDemoTemplate() }
    }

    private func applyDemoTemplate() {
        let tpl = MailMergeEngine.demoSampleTemplate(localeCode: localeCode)
        let split = ComposeSignatureHelper.splitBodyAndSignature(store.composeState.body, signature: store.activeComposeSignature)
        store.composeState.subject = tpl.subject
        store.composeState.body = ComposeSignatureHelper.rejoin(editableBody: tpl.body, trailingSignatureBlock: split.trailingSignatureBlock)
        onDraftMutated()
    }

    private func insertPlaceholder(_ column: String) {
        let token = "{{\(column)}}"
        switch insertTarget {
        case .subject:
            let cur = store.composeState.subject
            store.composeState.subject = cur.isEmpty ? token : (cur.hasSuffix(" ") ? cur + token : cur + " " + token)
        case .body:
            let split = ComposeSignatureHelper.splitBodyAndSignature(store.composeState.body, signature: store.activeComposeSignature)
            let editable = split.editableBody
            let updated = editable.isEmpty ? token : ((editable.hasSuffix(" ") || editable.hasSuffix("\n")) ? editable + token : editable + " " + token)
            store.composeState.body = ComposeSignatureHelper.rejoin(editableBody: updated, trailingSignatureBlock: split.trailingSignatureBlock)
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

    private func enqueueBatch(onlyFailed: Bool) async {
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
            let htmlBody: String? = (isMarkdown && !trimmedBody.isEmpty) ? MarkdownEmailRenderer.renderEmailHTML(markdown: msg.textBody) : nil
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
