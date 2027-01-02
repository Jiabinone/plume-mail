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
    enum InsertTarget: String, CaseIterable, Identifiable {
        case body, subject
        var id: String { rawValue }
    }

    enum DispatchRowStatus: Equatable {
        case pending, queued, scheduled, failed(String)
    }

    @Bindable var store: AppStore
    let isMarkdown: Bool
    let followUpDays: Int?
    let contactStore: ContactAutocompleteStore
    let onDraftMutated: () -> Void
    let onBatchEnqueued: () -> Void

    @Environment(\.dismiss) var dismiss
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var rawCsvText: String = ""
    @State var batchId: String = UUID().uuidString
    @State var baseNowTs: Int64 = Int64(Date().timeIntervalSince1970)
    @State var showCsvEditor: Bool = false
    @State var showContactsPopover: Bool = false
    @State var contactSearchQuery: String = ""
    @State var selectedContactEmails: Set<String> = []
    @State var previewIndex: Int = 0
    @State var pacing: MailMergePacing = .stagger5s
    @State var insertTarget: InsertTarget = .body
    @State var insertedChipFeedback: String? = nil
    @State var feedbackTask: Task<Void, Never>? = nil
    @State var importError: String? = nil
    @State var isEnqueuing: Bool = false
    @State var enqueueCompleted: Int = 0
    @State var enqueueTotal: Int = 0
    @State var dispatchStatuses: [String: DispatchRowStatus] = [:]
    @State var showMissingVariablesAlert: Bool = false
    @State var previewRenderedHTML: Bool = false

    // AI Multilingual Localization Studio state
    @State var isMultilingualMergeEnabled: Bool = false
    @State var selectedAiTone: MailMergeAiTone = .warm
    @State var localizedVariants: [MailMergeAiLanguage: MailMergeLocalizedVariant] = [:]
    @State var recipientLanguageOverrides: [String: MailMergeAiLanguage] = [:]
    @State var generatingAiLanguages: Set<MailMergeAiLanguage> = []
    @State var aiStudioError: String? = nil
    @State var showAiLocalizationStudio: Bool = false

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    var isAiLive: Bool { store.settings.ai.enabled }

    func l(_ key: String) -> String { MailMergeL10n.string(key, localeCode: localeCode) }

    func lf(_ key: String, _ args: CVarArg...) -> String {
        let locale = Locale(identifier: AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en")
        return String(format: MailMergeL10n.string(key, localeCode: localeCode), locale: locale, arguments: args)
    }

    func ail(_ key: String) -> String { MailMergeAiL10n.string(key, localeCode: localeCode) }

    func ailf(_ key: String, _ args: CVarArg...) -> String {
        let locale = Locale(identifier: MailMergeAiL10n.resolvedLocaleCode(from: localeCode))
        return String(format: MailMergeAiL10n.string(key, localeCode: localeCode), locale: locale, arguments: args)
    }

    var parseResult: MailMergeParseResult {
        MailMergeEngine.parseTable(rawText: rawCsvText)
    }

    var detectedSourceLanguage: MailMergeAiLanguage {
        MailMergeAiEngine.detectSourceLanguage(
            subject: store.composeState.subject,
            body: store.composeState.body,
            uiLocaleCode: localeCode
        )
    }

    var batchPlan: MailMergeAiBatchPlan {
        MailMergeAiEngine.buildBatchPlan(
            recipients: parseResult.recipients,
            overrides: recipientLanguageOverrides,
            sourceLanguage: detectedSourceLanguage
        )
    }

    var activeLocalizedLanguagesCount: Int {
        batchPlan.targetLanguages.filter { localizedVariants[$0] != nil }.count
    }

    var renderedMessages: [MailMergeRenderedMessage] {
        guard !parseResult.recipients.isEmpty else { return [] }
        if isMultilingualMergeEnabled && !localizedVariants.isEmpty {
            return MailMergeAiEngine.renderMultilingualBatch(
                batchId: batchId,
                sourceSubject: store.composeState.subject,
                sourceBody: store.composeState.body,
                recipients: parseResult.recipients,
                recipientLanguages: batchPlan.recipientLanguages,
                sourceLanguage: batchPlan.sourceLanguage,
                variants: localizedVariants,
                isMultilingualEnabled: true,
                pacing: pacing,
                now: baseNowTs
            )
        }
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

    var queuedCount: Int {
        dispatchStatuses.values.filter { $0 == .queued || $0 == .scheduled }.count
    }

    var failedCount: Int {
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
        .sheet(isPresented: $showAiLocalizationStudio) {
            ComposeMailMergeAiStudioSheetView(
                store: store,
                recipients: parseResult.recipients,
                sourceSubject: store.composeState.subject,
                sourceBody: store.composeState.body,
                batchPlan: batchPlan,
                isMultilingualMergeEnabled: $isMultilingualMergeEnabled,
                selectedTone: $selectedAiTone,
                localizedVariants: $localizedVariants,
                recipientLanguageOverrides: $recipientLanguageOverrides,
                generatingLanguages: $generatingAiLanguages,
                errorMessage: $aiStudioError,
                onLocalizeAll: { await localizeAllTargetLanguages() },
                onLocalizeLanguage: { lang, force in await localizeSingleLanguage(lang, forceRefresh: force) },
                onRefreshBackTranslation: { lang in await refreshBackTranslation(for: lang) },
                onLoadMultilingualDemo: { await loadMultilingualDemo() },
                onAuditVariant: { lang in recomputePlaceholderAudit(for: lang) }
            )
            .plumeThemeScope()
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

            if !localizedVariants.isEmpty {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isMultilingualMergeEnabled.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isMultilingualMergeEnabled ? "checkmark.circle.fill" : "pause.circle")
                            .font(.system(size: 10, weight: .semibold))
                        Text(ail(isMultilingualMergeEnabled ? "merge_ai.toggle.active" : "merge_ai.toggle.paused"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(isMultilingualMergeEnabled ? palette.accentSuccess : palette.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(isMultilingualMergeEnabled ? palette.accentSuccessSoft : palette.surfaceSubtle))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .help(ail("merge_ai.toggle.help"))
            }

            Button {
                showAiLocalizationStudio = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold))
                    Text(
                        activeLocalizedLanguagesCount > 0
                            ? ailf("merge_ai.toolbar.button_count_fmt", Int64(activeLocalizedLanguagesCount))
                            : ail("merge_ai.toolbar.button")
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                }
                .foregroundStyle(isMultilingualMergeEnabled ? palette.accentAi : palette.inkPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(isMultilingualMergeEnabled ? palette.accentAiSoft : palette.surfaceSubtle))
                .overlay(
                    Capsule().strokeBorder(
                        isMultilingualMergeEnabled ? palette.accentAi.opacity(0.38) : palette.borderSubtle,
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .help(ail("merge_ai.toolbar.help"))
            .disabled(isEnqueuing)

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

            Button { Task { await loadMultilingualDemo() } } label: {
                Label(ail("merge_ai.source.load_multilingual_demo"), systemImage: "globe")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: isDemoActive ? .primary : .secondary, compact: true))
            .disabled(isEnqueuing)
            .help(ail("merge_ai.source.load_multilingual_demo_help"))

            Button { loadDemoSample() } label: {
                Label(l("merge.source.load_demo"), systemImage: "sparkles")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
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
        let recipientLang = batchPlan.recipientLanguages[current.recipient.id] ?? batchPlan.sourceLanguage
        let isLocalizedActive = isMultilingualMergeEnabled
            && recipientLang != batchPlan.sourceLanguage
            && localizedVariants[recipientLang] != nil

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 5) {
                previewHeaderLine(l("merge.preview.from_label"), value: activeAccountEmail)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    previewHeaderLine(
                        l("merge.preview.to_label"),
                        value: current.recipient.displayName.map { "\($0) <\(current.recipient.email)>" } ?? current.recipient.email
                    )
                    if isMultilingualMergeEnabled || !batchPlan.targetLanguages.isEmpty {
                        statusBadge(
                            ailf("merge_ai.preview.lang_badge_fmt", recipientLang.shortCode, recipientLang.nativeLabel),
                            fg: isLocalizedActive ? palette.accentAi : palette.inkSecondary,
                            bg: isLocalizedActive ? palette.accentAiSoft : palette.surfaceSubtle
                        )
                    }
                }
                previewHeaderLine(
                    l("merge.preview.subject_label"),
                    value: current.subject.isEmpty ? l("merge.preview.empty_subject") : current.subject,
                    isPlaceholder: current.subject.isEmpty,
                    bold: true
                )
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
                Button(ail("merge_ai.source.load_multilingual_demo")) { Task { await loadMultilingualDemo() } }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                Button(l("merge.source.load_demo")) { loadDemoSample() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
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
}
