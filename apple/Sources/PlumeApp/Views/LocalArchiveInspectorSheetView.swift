import AppKit
import PlumeModels
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeAttachmentsUI
import SwiftUI
import UniformTypeIdentifiers

/// Native 920×620 offline `.eml` / `.mbox` archive browser, search studio,
/// tracker-blocking previewer, and safe exporter.
struct LocalArchiveInspectorSheetView: View {
    @Bindable var store: AppStore

    @Environment(\.dismiss) var dismiss
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.openSettings) var openSettings

    @State var archiveResult: LocalArchiveParseResult? = nil
    @State var selectedMessageId: String? = nil
    @State private var searchQuery: String = ""
    @State private var attachmentsOnly: Bool = false
    @State private var sortOrder: LocalArchiveSort = .newest
    @State private var bodyMode: BodyDisplayMode = .safeText
    @State private var isDropTargeted: Bool = false
    @State var feedbackMessage: String? = nil
    @State var feedbackIsError: Bool = false
    @State private var feedbackResetTask: Task<Void, Never>? = nil

    // AI Bilingual Historian & Instant Translation state
    @State var showAiDrawer: Bool = false
    @State var showAiHistorianSheet: Bool = false
    @State var aiTargetLanguage: TranslationTargetLanguage = .zhHans
    @State var aiTranslationLayout: LocalArchiveTranslationLayout = .bilingual
    @State var aiLanguageInitialized: Bool = false
    @State var aiMessageTranslations: [String: LocalArchiveMessageAiTranslation] = [:]
    @State var aiMessageFromCache: [String: Bool] = [:]
    @State var isRunningMessageTranslation: Bool = false
    @State var aiDrawerErrorMessage: String? = nil
    @State var aiHistorianTab: LocalArchiveHistorianTab = .dossier
    @State var aiDossier: LocalArchiveHistorianDossier? = nil
    @State var aiDossierFromCache: Bool = false
    @State var isRunningHistorianDossier: Bool = false
    @State var aiDossierErrorMessage: String? = nil
    @State var aiQaTurns: [LocalArchiveQaTurn] = []
    @State var isRunningQa: Bool = false
    @State var aiTranslationTask: Task<Void, Never>? = nil
    @State var aiHistorianTask: Task<Void, Never>? = nil
    @State var aiQaTask: Task<Void, Never>? = nil

    private enum BodyDisplayMode {
        case safeText
        case rawSource
    }

    var localeCode: String { store.effectiveLocaleCode }

    private func l(_ key: String) -> String {
        LocalArchiveL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    var filteredMessages: [LocalArchiveMessage] {
        guard let result = archiveResult else { return [] }
        return LocalArchiveParser.filterAndSort(
            result.messages,
            query: searchQuery,
            attachmentsOnly: attachmentsOnly,
            sort: sortOrder
        )
    }

    var selectedMessage: LocalArchiveMessage? {
        if let selectedMessageId,
           let exact = filteredMessages.first(where: { $0.id == selectedMessageId })
        {
            return exact
        }
        return filteredMessages.first
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                headerToolbar
                Divider().overlay(palette.borderSubtle)

                if let result = archiveResult {
                    summaryStrip(result)
                    Divider().overlay(palette.borderSubtle)
                    splitInspector
                } else {
                    LocalArchiveEmptyLandingView(
                        localeCode: localeCode,
                        onOpenFile: openArchivePanel,
                        onLoadSample: { loadDemoArchive(showFeedback: true) }
                    )
                }
            }

            if isDropTargeted {
                LocalArchiveDropOverlayView(localeCode: localeCode)
            }
        }
        .frame(width: 920, height: 620)
        .background(palette.canvasDetail)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
        .task {
            if !aiLanguageInitialized {
                aiLanguageInitialized = true
                aiTargetLanguage = TranslationTargetLanguage.from(code: localeCode)
            }
            if store.isDemoMode && archiveResult == nil {
                loadDemoArchive(showFeedback: false)
            }
        }
        .onChange(of: selectedMessage?.id) { _, _ in handleSelectedMessageChangeForAi() }
        .onChange(of: aiTargetLanguage) { _, _ in handleAiTargetLanguageChange() }
        .onChange(of: archiveResult?.sourceName) { _, _ in resetHistorianForArchiveChange() }
        .onDisappear {
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
            cancelAllAiTasks()
        }
        .sheet(isPresented: $showAiHistorianSheet) { aiHistorianSheetContent }
    }

    // MARK: - Header Toolbar

    private var headerToolbar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "archivebox.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("local_archive.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    if let result = archiveResult {
                        Text(result.kind.localizedLabel(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                    }
                }

                Text(l("local_archive.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: PlumeMetrics.space2) {
                toolbarActionButton(icon: "folder", title: l("local_archive.action.open_file"), action: openArchivePanel)
                toolbarActionButton(icon: "sparkles.rectangle.stack", title: l("local_archive.action.load_sample")) {
                    loadDemoArchive(showFeedback: true)
                }
                aiHistorianToolbarButton
                toolbarActionButton(icon: "square.and.arrow.up", title: l("local_archive.action.export_mbox"), action: exportFilteredMbox)
                    .disabled(filteredMessages.isEmpty)

                Button {
                    dismiss()
                } label: {
                    Text(l("local_archive.action.done"))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private func toolbarActionButton(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
    }

    // MARK: - Summary Strip

    private func summaryStrip(_ result: LocalArchiveParseResult) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "doc.text")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.inkSecondary)

            Text(result.sourceName)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.middle)

            Text("·").foregroundStyle(palette.inkTertiary)

            Text(lf("local_archive.summary.messages", Int64(filteredMessages.count), Int64(result.messages.count)))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)

            Text("·").foregroundStyle(palette.inkTertiary)

            Text(ByteCountFormatter.string(fromByteCount: Int64(result.totalBytes), countStyle: .file))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)

            if result.totalBlockedTrackers > 0 {
                summaryPill(
                    icon: "hand.raised.slash.fill",
                    text: lf("local_archive.summary.trackers_blocked", Int64(result.totalBlockedTrackers)),
                    fg: palette.accentWarning,
                    bg: palette.accentWarningSoft
                )
            }

            if result.isTruncated {
                summaryPill(
                    icon: "exclamationmark.triangle.fill",
                    text: l("local_archive.summary.truncated"),
                    fg: palette.accentDanger,
                    bg: palette.accentDangerSoft
                )
                .help(result.warnings.joined(separator: "\n"))
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let feedbackMessage {
                Text(feedbackMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.accentSuccess)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard)
    }

    private func summaryPill(icon: String, text: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
    }

    // MARK: - Split Inspector

    private var splitInspector: some View {
        HStack(spacing: 0) {
            leftMessageListPane
                .frame(width: 312)
                .background(palette.canvasList)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1)

            rightMessageDetailPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvasDetail)
        }
    }

    private var leftMessageListPane: some View {
        VStack(spacing: 0) {
            VStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.inkTertiary)
                    TextField(l("local_archive.filter.search_placeholder"), text: $searchQuery)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.callout)
                    if !searchQuery.isEmpty {
                        Button {
                            searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceCard)
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                )

                HStack(spacing: 6) {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            attachmentsOnly.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "paperclip")
                                .font(.system(size: 10, weight: .semibold))
                            Text(l("local_archive.filter.attachments_only"))
                                .plumeFont(PlumeTypography.caption)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(attachmentsOnly ? palette.accentPrimary : palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(attachmentsOnly ? palette.accentPrimarySoft : palette.surfaceSubtle)
                        )
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 4)

                    Picker("", selection: $sortOrder) {
                        ForEach(LocalArchiveSort.allCases) { option in
                            Text(option.localizedTitle(localeCode: localeCode))
                                .tag(option)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                }
            }
            .padding(PlumeMetrics.space3)

            Divider().overlay(palette.borderSubtle)

            if filteredMessages.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.system(size: 22))
                        .foregroundStyle(palette.inkTertiary)
                    Text(l("local_archive.list.empty_title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("local_archive.list.empty_desc"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                    Button(l("local_archive.filter.clear")) {
                        searchQuery = ""
                        attachmentsOnly = false
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                .padding(PlumeMetrics.space5)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(filteredMessages) { msg in
                            messageRow(msg, isSelected: selectedMessage?.id == msg.id)
                        }
                    }
                    .padding(PlumeMetrics.space2)
                }
            }
        }
    }

    private func messageRow(_ msg: LocalArchiveMessage, isSelected: Bool) -> some View {
        Button {
            selectedMessageId = msg.id
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(msg.displaySender(localeCode: localeCode))
                        .plumeFont(PlumeTypography.rowSenderRead)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(LocalArchiveDisplayFormatters.shortDate(ts: msg.dateTs, fallback: msg.dateRaw, localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }

                Text(msg.displaySubject(localeCode: localeCode))
                    .plumeFont(PlumeTypography.rowSubjectUnread)
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkPrimary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(msg.sanitizedPreviewText.replacingOccurrences(of: "\n", with: " "))
                        .plumeFont(PlumeTypography.rowSnippet)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if !msg.attachments.isEmpty {
                        HStack(spacing: 2) {
                            Image(systemName: "paperclip").font(.system(size: 9.5))
                            Text("\(msg.attachments.count)").plumeFont(PlumeTypography.timestamp)
                        }
                        .foregroundStyle(palette.inkSecondary)
                    }

                    if msg.hasBlockedTrackers {
                        HStack(spacing: 2) {
                            Image(systemName: "shield.slash.fill").font(.system(size: 9.5))
                            Text("\(msg.totalBlockedTrackerCount)").plumeFont(PlumeTypography.timestamp)
                        }
                        .foregroundStyle(palette.accentWarning)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(isSelected ? palette.surfaceSelection : Color.clear)
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(isSelected ? palette.surfaceSelectionBorder : Color.clear, lineWidth: 1)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Right Detail Pane

    @ViewBuilder
    private var rightMessageDetailPane: some View {
        if let msg = selectedMessage {
            VStack(spacing: 0) {
                detailHeaderBlock(msg)
                Divider().overlay(palette.borderSubtle)
                detailActionBar(msg)
                Divider().overlay(palette.borderSubtle)

                if !msg.attachments.isEmpty {
                    LocalArchiveAttachmentsStripView(
                        attachments: msg.attachments,
                        localeCode: localeCode,
                        onSave: saveAttachment
                    )
                    Divider().overlay(palette.borderSubtle)
                }

                if showAiDrawer {
                    aiDrawerCard(for: msg)
                        .frame(minHeight: 205, maxHeight: 270)
                    Divider().overlay(palette.borderSubtle)
                }

                ScrollView {
                    Group {
                        if bodyMode == .safeText {
                            Text(msg.sanitizedPreviewText)
                                .plumeFont(PlumeTypography.body)
                                .foregroundStyle(palette.inkPrimary)
                        } else {
                            Text(msg.rawSource)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(palette.inkSecondary)
                        }
                    }
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(PlumeMetrics.space4)
                }
            }
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "envelope.open")
                    .font(.system(size: 26))
                    .foregroundStyle(palette.inkTertiary)
                Text(l("local_archive.detail.select_prompt"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func detailHeaderBlock(_ msg: LocalArchiveMessage) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                Text(msg.displaySubject(localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)

                Spacer(minLength: PlumeMetrics.space2)

                privacyBadge(for: msg)
            }

            VStack(alignment: .leading, spacing: 3) {
                headerMetaRow(label: l("local_archive.header.from"), value: msg.displaySender(localeCode: localeCode))
                if !msg.to.isEmpty {
                    headerMetaRow(label: l("local_archive.header.to"), value: msg.to)
                }
                if !msg.cc.isEmpty {
                    headerMetaRow(label: l("local_archive.header.cc"), value: msg.cc)
                }
                if !msg.dateRaw.isEmpty {
                    headerMetaRow(label: l("local_archive.header.date"), value: msg.dateRaw)
                }
                if !msg.messageId.isEmpty {
                    headerMetaRow(label: l("local_archive.header.message_id"), value: msg.messageId, monospace: true)
                }
            }
        }
        .padding(PlumeMetrics.space4)
        .background(palette.surfaceCard)
    }

    private func headerMetaRow(label: String, value: String, monospace: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .font(monospace ? PlumeTypography.keycap.font : PlumeTypography.caption.font)
                .foregroundStyle(palette.inkSecondary)
                .textSelection(.enabled)
                .lineLimit(2)
        }
    }

    private func privacyBadge(for msg: LocalArchiveMessage) -> some View {
        let blocked = msg.hasBlockedTrackers
        let text = blocked
            ? lf("local_archive.privacy.blocked_summary", Int64(msg.blockedRemoteImageCount), Int64(msg.blockedScriptCount))
            : l("local_archive.privacy.clean")
        return HStack(spacing: 4) {
            Image(systemName: blocked ? "hand.raised.slash.fill" : "checkmark.shield.fill")
                .font(.system(size: 10, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(blocked ? palette.accentWarning : palette.accentSuccess)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(blocked ? palette.accentWarningSoft : palette.accentSuccessSoft))
    }

    private func detailActionBar(_ msg: LocalArchiveMessage) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 2) {
                modeTabButton(title: l("local_archive.view.safe_text"), mode: .safeText)
                modeTabButton(title: l("local_archive.view.raw_source"), mode: .rawSource)
            }
            .padding(2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

            Spacer(minLength: PlumeMetrics.space2)

            aiTranslateToggleButton(for: msg)
            toolbarActionButton(icon: "doc.on.doc", title: l("local_archive.action.copy_markdown")) {
                copyMarkdown(for: msg)
            }
            toolbarActionButton(icon: "square.and.arrow.down", title: l("local_archive.action.export_eml")) {
                exportSingleEml(msg)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
    }

    private func modeTabButton(title: String, mode: BodyDisplayMode) -> some View {
        let isSelected = bodyMode == mode
        return Button {
            bodyMode = mode
        } label: {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .fill(isSelected ? palette.surfaceCardElevated : Color.clear)
                )
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private func loadDemoArchive(showFeedback: Bool) {
        let demo = LocalArchiveParser.sampleDemoArchive(localeCode: localeCode)
        archiveResult = demo
        selectedMessageId = LocalArchiveParser.filterAndSort(
            demo.messages,
            query: searchQuery,
            attachmentsOnly: attachmentsOnly,
            sort: sortOrder
        ).first?.id
        if showFeedback {
            setFeedback(l("local_archive.feedback.sample_loaded"), isError: false)
        }
    }

    private func loadArchive(from url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let parsed = try LocalArchiveParser.parseURL(url, localeCode: localeCode)
            archiveResult = parsed
            selectedMessageId = LocalArchiveParser.filterAndSort(
                parsed.messages,
                query: searchQuery,
                attachmentsOnly: attachmentsOnly,
                sort: sortOrder
            ).first?.id
            setFeedback(lf("local_archive.feedback.loaded", parsed.sourceName, Int64(parsed.messages.count)), isError: false)
        } catch {
            setFeedback(lf("local_archive.feedback.error_open", error.localizedDescription), isError: true)
        }
    }

    private func openArchivePanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        var types: [UTType] = []
        if let eml = UTType(filenameExtension: "eml") { types.append(eml) }
        if let mbox = UTType(filenameExtension: "mbox") { types.append(mbox) }
        panel.allowedContentTypes = types.isEmpty ? [.data] : types
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in loadArchive(from: url) }
        }
    }

    private func exportFilteredMbox() {
        let messages = filteredMessages
        guard !messages.isEmpty else { return }
        let stem = ((archiveResult?.sourceName ?? "archive") as NSString).deletingPathExtension
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(LocalArchiveParser.sanitizeFilename(stem))-filtered.mbox"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in writeExport(Data(LocalArchiveParser.exportMbox(messages: messages).utf8), to: url) }
        }
    }

    private func exportSingleEml(_ message: LocalArchiveMessage) {
        let stem = LocalArchiveParser.sanitizeFilename(message.displaySubject(localeCode: localeCode))
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(stem).eml"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in writeExport(LocalArchiveParser.exportEml(for: message), to: url) }
        }
    }

    private func saveAttachment(_ attachment: LocalArchiveAttachment) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = attachment.safeFilename
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in writeExport(attachment.data, to: url) }
        }
    }

    private func writeExport(_ data: Data, to url: URL) {
        do {
            try data.write(to: url, options: .atomic)
            setFeedback(lf("local_archive.feedback.saved_file", url.lastPathComponent), isError: false)
        } catch {
            setFeedback(lf("local_archive.feedback.error_save", error.localizedDescription), isError: true)
        }
    }

    private func copyMarkdown(for message: LocalArchiveMessage) {
        let markdown = LocalArchiveParser.exportMarkdown(for: message, localeCode: localeCode)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        setFeedback(l("local_archive.feedback.copied_markdown"), isError: false)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL? = if let data = item as? Data {
                URL(dataRepresentation: data, relativeTo: nil)
            } else if let directURL = item as? URL {
                directURL
            } else {
                nil
            }
            guard let url else { return }
            Task { @MainActor in loadArchive(from: url) }
        }
        return true
    }

    func setFeedback(_ message: String, isError: Bool) {
        feedbackResetTask?.cancel()
        feedbackMessage = message
        feedbackIsError = isError
        feedbackResetTask = Task {
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            feedbackMessage = nil
        }
    }
}
