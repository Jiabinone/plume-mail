import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI
import UniformTypeIdentifiers

package struct ReceiptExpenseLedgerSheetView: View {
    @Bindable package var store: AppStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var sourceAttachments: [IndexedAttachmentItem]
    @State var overrides: [String: ReceiptLedgerOverride]
    @State var selectedPeriod: ExpenseLedgerPeriod = .all
    @State var selectedCategory: ExpenseCategory? = nil
    @State private var isLoadingAllReceipts: Bool = false

    @State private var exportTask: Task<Void, Never>? = nil
    @State private var exportProgress: (completed: Int, total: Int)? = nil
    @State var feedbackMessage: String? = nil
    @State var feedbackIsError: Bool = false
    @State var lastExportURL: URL? = nil
    @State private var showRenewalRadar: Bool = false

    @State var showAiAuditDrawer: Bool = false
    @State var aiTargetLanguage: TranslationTargetLanguage
    @State var aiAuditReport: ReceiptLedgerAiAuditReport? = nil
    @State var isRunningAiAudit: Bool = false
    @State var aiAuditError: String? = nil
    @State var aiAuditTask: Task<Void, Never>? = nil
    @State var showAiReimbursementSheet: Bool = false

    package init(store: AppStore) {
        self.store = store
        let demo = store.isDemoMode || store.launchDemoMode
        _sourceAttachments = State(initialValue: store.indexedAttachments)
        _overrides = State(initialValue: ReceiptLedgerOverrideStore(isDemoMode: demo).load())
        _aiTargetLanguage = State(initialValue: TranslationTargetLanguage.from(code: store.effectiveLocaleCode))
    }

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    var overrideStore: ReceiptLedgerOverrideStore { ReceiptLedgerOverrideStore(isDemoMode: isDemoActive) }

    private var allEntries: [ReceiptLedgerEntry] {
        ReceiptExpenseLedgerEngine.buildEntries(from: sourceAttachments, overrides: overrides)
    }

    var filteredEntries: [ReceiptLedgerEntry] {
        ReceiptExpenseLedgerEngine.filterEntries(allEntries, period: selectedPeriod, category: selectedCategory)
    }

    var summary: ReceiptLedgerSummary { ReceiptExpenseLedgerEngine.summarize(filteredEntries) }
    var includedFilteredEntries: [ReceiptLedgerEntry] { filteredEntries.filter(\.isIncluded) }
    private var allFilteredIncluded: Bool { !filteredEntries.isEmpty && filteredEntries.allSatisfy(\.isIncluded) }
    var isExportingBundle: Bool { exportTask != nil }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsAndSummaryBar
            Divider().overlay(palette.borderSubtle)
            if showAiAuditDrawer {
                aiAuditDrawerSlot
                Divider().overlay(palette.borderSubtle)
            }
            ledgerContent
            Divider().overlay(palette.borderSubtle)
            footerActionBar
        }
        .frame(width: 900, height: 620)
        .background(palette.canvasDetail)
        .task(id: store.isConnected) { await loadAllAttachmentsForLedger() }
        .onChange(of: isDemoActive) { _, demo in
            overrides = ReceiptLedgerOverrideStore(isDemoMode: demo).load()
        }
        .onDisappear {
            exportTask?.cancel()
            exportTask = nil
            aiAuditTask?.cancel()
            aiAuditTask = nil
        }
        .sheet(isPresented: $showRenewalRadar) {
            RenewalRadarSheetView(store: store, attachments: sourceAttachments)
        }
        .sheet(isPresented: $showAiReimbursementSheet) {
            aiReimbursementSheetSlot
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("ledger.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    if isDemoActive {
                        Text(l("ledger.sheet.demo_badge"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentWarningSoft))
                    }
                }
                Text(l("ledger.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if isLoadingAllReceipts { ProgressView().controlSize(.small) }

            aiAuditHeaderButton

            Button { showRenewalRadar = true } label: {
                Label(RenewalRadarL10n.string("radar.entry_button", localeCode: localeCode), systemImage: "calendar.badge.clock")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isExportingBundle)
            .help(RenewalRadarL10n.string("radar.entry_help", localeCode: localeCode))

            Button(l("ledger.reset_overrides")) { resetOverrides() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(overrides.isEmpty || isExportingBundle)
                .help(l("ledger.reset_overrides.help"))

            Button(l("ledger.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Controls & KPI Summary

    private var controlsAndSummaryBar: some View {
        VStack(spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    ForEach(ExpenseLedgerPeriod.allCases) { periodPill($0) }
                }
                Spacer(minLength: PlumeMetrics.space2)
                categoryFilterMenu
            }

            HStack(spacing: PlumeMetrics.space3) {
                Button { toggleSelectAllFiltered() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: allFilteredIncluded ? "checkmark.square.fill" : "square")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(allFilteredIncluded ? palette.accentPrimary : palette.inkTertiary)
                        Text(allFilteredIncluded ? l("ledger.deselect_all") : l("ledger.select_all"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                    }
                }
                .buttonStyle(.plain)
                .disabled(filteredEntries.isEmpty || isExportingBundle)

                Text(lf("ledger.summary.included", Int64(summary.includedCount), Int64(summary.totalCount)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .monospacedDigit()

                Text("·").foregroundStyle(palette.inkTertiary)

                Text(lf("ledger.summary.parsed", Int64(summary.parsedCount), Int64(summary.totalCount)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .monospacedDigit()

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 6) {
                    Text(l("ledger.summary.totals_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)

                    if summary.currencyTotals.isEmpty {
                        Text(l("ledger.summary.no_amounts"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                    } else {
                        ForEach(summary.currencyTotals) { total in
                            Text(total.formatted)
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.semibold)
                                .monospacedDigit()
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(palette.accentPrimarySoft))
                        }
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, 7)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.70))
    }

    private var categoryFilterMenu: some View {
        Menu {
            Button { selectedCategory = nil } label: {
                if selectedCategory == nil { Label(l("ledger.category.all"), systemImage: "checkmark") }
                else { Text(l("ledger.category.all")) }
            }
            Divider()
            ForEach(ExpenseCategory.allCases) { cat in
                Button { selectedCategory = cat } label: {
                    if selectedCategory == cat { Label(cat.localizedTitle(localeCode: localeCode), systemImage: "checkmark") }
                    else { Text(cat.localizedTitle(localeCode: localeCode)) }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: selectedCategory?.systemImage ?? "line.3.horizontal.decrease.circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(selectedCategory == nil ? palette.inkSecondary : palette.accentPrimary)
                Text(selectedCategory?.localizedTitle(localeCode: localeCode) ?? l("ledger.category.all"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(selectedCategory == nil ? palette.surfaceSubtle : palette.surfaceSelection))
            .overlay(Capsule().strokeBorder(selectedCategory == nil ? palette.borderSubtle : palette.surfaceSelectionBorder, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func periodPill(_ period: ExpenseLedgerPeriod) -> some View {
        let active = selectedPeriod == period
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedPeriod = period }
        } label: {
            Text(period.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(active ? .semibold : .medium)
                .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(Capsule().fill(active ? palette.surfaceSelection : palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(active ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    // MARK: - Ledger Table

    private var ledgerContent: some View {
        Group {
            if filteredEntries.isEmpty {
                VStack(spacing: PlumeMetrics.space2 + 2) {
                    Spacer()
                    Image(systemName: allEntries.isEmpty ? "tray" : "line.3.horizontal.decrease.circle")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(l(allEntries.isEmpty ? "ledger.empty.all.title" : "ledger.empty.filtered.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l(allEntries.isEmpty ? "ledger.empty.all.subtitle" : "ledger.empty.filtered.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 400)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(PlumeMetrics.space5)
            } else {
                VStack(spacing: 0) {
                    tableHeaderRow
                    Divider().overlay(palette.borderSubtle)
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(filteredEntries) { entry in
                                ReceiptLedgerRowView(
                                    entry: entry,
                                    localeCode: localeCode,
                                    disabled: isExportingBundle,
                                    onToggleInclude: { included in updateOverride(for: entry) { $0.isIncluded = included } },
                                    onSelectCategory: { category in updateOverride(for: entry) { $0.category = category } },
                                    onSelectCurrency: { currency in updateOverride(for: entry) { $0.currency = currency } },
                                    onCommitAmount: { newAmount in
                                        updateOverride(for: entry) { ov in
                                            ov.amount = newAmount
                                            if newAmount != nil && ov.currency == nil { ov.currency = entry.effectiveCurrency }
                                        }
                                    }
                                )
                                Divider().overlay(palette.borderSubtle.opacity(0.6))
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var tableHeaderRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(l("ledger.col.include")).frame(width: 44, alignment: .center)
            Text(l("ledger.col.date")).frame(width: 86, alignment: .leading)
            Text(l("ledger.col.vendor")).frame(minWidth: 130, maxWidth: .infinity, alignment: .leading)
            Text(l("ledger.col.category")).frame(width: 146, alignment: .leading)
            Text(l("ledger.col.currency")).frame(width: 66, alignment: .leading)
            Text(l("ledger.col.amount")).frame(width: 96, alignment: .trailing)
            Text(l("ledger.col.file")).frame(width: 170, alignment: .leading)
        }
        .plumeFont(PlumeTypography.timestamp)
        .fontWeight(.semibold)
        .foregroundStyle(palette.inkTertiary)
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.surfaceSubtle.opacity(0.75))
    }

    // MARK: - Footer Action Bar

    private var footerActionBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            if let exportProgress {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(lf("ledger.export.progress", Int64(exportProgress.completed), Int64(exportProgress.total)))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .monospacedDigit()
                    Button(l("ledger.action.cancel_export")) { exportTask?.cancel() }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            } else if let feedbackMessage {
                HStack(spacing: 8) {
                    Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 12.5))
                        .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.accentSuccess)
                    Text(feedbackMessage)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let lastExportURL, !feedbackIsError {
                        Button { NSWorkspace.shared.activateFileViewerSelecting([lastExportURL]) } label: {
                            Label(l("ledger.action.reveal_finder"), systemImage: "folder")
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    }
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { copyMarkdown() } label: { Label(l("ledger.action.copy_markdown"), systemImage: "doc.on.clipboard") }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(includedFilteredEntries.isEmpty || isExportingBundle)

            Button { exportCSV() } label: { Label(l("ledger.action.export_csv"), systemImage: "tablecells") }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(includedFilteredEntries.isEmpty || isExportingBundle)

            Button { exportBundle() } label: { Label(l("ledger.action.export_bundle"), systemImage: "folder.badge.plus") }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(includedFilteredEntries.isEmpty || isExportingBundle)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Actions & Persistence

    private func loadAllAttachmentsForLedger() async {
        guard store.isConnected else {
            sourceAttachments = store.indexedAttachments
            return
        }
        isLoadingAllReceipts = true
        defer { isLoadingAllReceipts = false }
        let client = store.client
        let accountFilter = store.attachmentAccountFilter
        do {
            let fetched = try await ReceiptExpenseLedgerPagination.loadAllPages { limit, offset in
                try await client.listAttachments(
                    category: .all,
                    accountId: accountFilter,
                    query: "",
                    limit: limit,
                    offset: offset
                )
            }
            if !Task.isCancelled { sourceAttachments = fetched }
        } catch {
            if !Task.isCancelled { sourceAttachments = store.indexedAttachments }
        }
    }

    private func updateOverride(for entry: ReceiptLedgerEntry, mutate: (inout ReceiptLedgerOverride) -> Void) {
        var next = overrides[entry.id] ?? ReceiptLedgerOverride(amount: entry.amount, currency: entry.currency, category: entry.category, isIncluded: entry.isIncluded)
        mutate(&next)
        overrides[entry.id] = next
        overrideStore.save(overrides)
    }

    private func toggleSelectAllFiltered() {
        let targetIncluded = !allFilteredIncluded
        var updated = overrides
        for entry in filteredEntries {
            var ov = updated[entry.id] ?? ReceiptLedgerOverride(amount: entry.amount, currency: entry.currency, category: entry.category, isIncluded: entry.isIncluded)
            ov.isIncluded = targetIncluded
            updated[entry.id] = ov
        }
        overrides = updated
        overrideStore.save(updated)
    }

    private func resetOverrides() {
        overrides = [:]
        overrideStore.reset()
        feedbackMessage = nil
        feedbackIsError = false
    }

    private func copyMarkdown() {
        let selected = includedFilteredEntries
        guard !selected.isEmpty else {
            setFeedback(l("ledger.export.empty"), isError: true)
            return
        }
        let markdown = ReceiptExpenseLedgerEngine.renderMarkdown(selected, localeCode: localeCode)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        lastExportURL = nil
        setFeedback(lf("ledger.feedback.copied_markdown", Int64(selected.count)), isError: false)
    }

    private func exportCSV() {
        let selected = includedFilteredEntries
        guard !selected.isEmpty else {
            setFeedback(l("ledger.export.empty"), isError: true)
            return
        }
        let panel = NSSavePanel()
        panel.title = l("ledger.export.csv_panel_title")
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = l("ledger.export.csv_default_name")
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        do {
            try Data(ReceiptExpenseLedgerEngine.renderCSV(selected, includeUTF8BOM: true).utf8).write(to: destURL, options: .atomic)
            lastExportURL = destURL
            setFeedback(lf("ledger.feedback.exported_csv", Int64(selected.count), destURL.lastPathComponent), isError: false)
        } catch {
            lastExportURL = nil
            setFeedback(lf("ledger.feedback.export_failed", error.localizedDescription), isError: true)
        }
    }

    private func exportBundle() {
        let selected = includedFilteredEntries
        guard !selected.isEmpty else {
            setFeedback(l("ledger.export.empty"), isError: true)
            return
        }

        let panel = NSOpenPanel()
        panel.title = l("ledger.export.bundle_panel_title")
        panel.prompt = l("ledger.export.bundle_prompt")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let folderURL = panel.url else { return }

        exportProgress = (completed: 0, total: selected.count)
        feedbackMessage = nil
        feedbackIsError = false
        lastExportURL = nil

        exportTask = Task {
            defer {
                exportProgress = nil
                exportTask = nil
            }
            do {
                let csvURL = folderURL.appendingPathComponent("expense-ledger.csv")
                try Data(ReceiptExpenseLedgerEngine.renderCSV(selected, includeUTF8BOM: true).utf8).write(to: csvURL, options: .atomic)

                var usedNames = Set<String>()
                var successCount = 0
                var failedCount = 0

                for (index, entry) in selected.enumerated() {
                    if Task.isCancelled {
                        setFeedback(l("ledger.export.cancelled"), isError: false)
                        return
                    }
                    let exportName = ReceiptExpenseLedgerEngine.standardizedExportFilename(for: entry, existingLowercased: &usedNames)
                    do {
                        let res = try await store.client.downloadAttachment(messageId: entry.messageId, partId: entry.partId)
                        if Task.isCancelled {
                            setFeedback(l("ledger.export.cancelled"), isError: false)
                            return
                        }
                        if let fileData = Data(base64Encoded: res.dataBase64, options: .ignoreUnknownCharacters) {
                            try fileData.write(to: folderURL.appendingPathComponent(exportName), options: .atomic)
                            successCount += 1
                        } else {
                            failedCount += 1
                        }
                    } catch {
                        if error is CancellationError || Task.isCancelled {
                            setFeedback(l("ledger.export.cancelled"), isError: false)
                            return
                        }
                        failedCount += 1
                    }
                    exportProgress = (completed: index + 1, total: selected.count)
                }

                lastExportURL = csvURL
                if failedCount == 0 {
                    setFeedback(lf("ledger.feedback.exported_bundle", Int64(successCount), folderURL.lastPathComponent), isError: false)
                } else {
                    setFeedback(lf("ledger.feedback.exported_bundle_partial", Int64(successCount), Int64(failedCount), folderURL.lastPathComponent), isError: successCount == 0)
                }
            } catch {
                setFeedback(lf("ledger.feedback.export_failed", error.localizedDescription), isError: true)
            }
        }
    }

    func setFeedback(_ message: String, isError: Bool) {
        feedbackMessage = message
        feedbackIsError = isError
    }

    private func l(_ key: String) -> String { ReceiptExpenseLedgerL10n.string(key, localeCode: localeCode) }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ReceiptExpenseLedgerL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}

private struct ReceiptLedgerRowView: View {
    let entry: ReceiptLedgerEntry
    let localeCode: String
    let disabled: Bool
    let onToggleInclude: (Bool) -> Void
    let onSelectCategory: (ExpenseCategory) -> Void
    let onSelectCurrency: (String) -> Void
    let onCommitAmount: (Double?) -> Void

    @Environment(\.plumePalette) private var palette
    @State private var amountText: String
    @State private var isHovered: Bool = false
    @FocusState private var amountFieldFocused: Bool

    init(
        entry: ReceiptLedgerEntry, localeCode: String, disabled: Bool,
        onToggleInclude: @escaping (Bool) -> Void, onSelectCategory: @escaping (ExpenseCategory) -> Void,
        onSelectCurrency: @escaping (String) -> Void, onCommitAmount: @escaping (Double?) -> Void
    ) {
        self.entry = entry
        self.localeCode = localeCode
        self.disabled = disabled
        self.onToggleInclude = onToggleInclude
        self.onSelectCategory = onSelectCategory
        self.onSelectCurrency = onSelectCurrency
        self.onCommitAmount = onCommitAmount
        _amountText = State(initialValue: entry.amount.map { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? "")
    }

    private var currencyOptions: [String] {
        var list = ReceiptExpenseLedgerEngine.supportedCurrencies
        let current = entry.effectiveCurrency
        if !list.contains(current) { list.insert(current, at: 0) }
        return list
    }

    var body: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Toggle("", isOn: Binding(get: { entry.isIncluded }, set: { onToggleInclude($0) }))
                .labelsHidden()
                .toggleStyle(.checkbox)
                .frame(width: 44, alignment: .center)
                .disabled(disabled)

            Text(entry.dateString)
                .plumeFont(PlumeTypography.caption)
                .monospacedDigit()
                .foregroundStyle(palette.inkSecondary)
                .frame(width: 86, alignment: .leading)

            VStack(alignment: .leading, spacing: 1) {
                Text(entry.vendor)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(entry.isIncluded ? palette.inkPrimary : palette.inkTertiary)
                    .lineLimit(1)
                if !entry.subject.isEmpty {
                    Text(entry.subject)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
            }
            .frame(minWidth: 130, maxWidth: .infinity, alignment: .leading)

            Menu {
                ForEach(ExpenseCategory.allCases) { category in
                    Button { onSelectCategory(category) } label: {
                        if entry.category == category { Label(category.localizedTitle(localeCode: localeCode), systemImage: "checkmark") }
                        else { Label(category.localizedTitle(localeCode: localeCode), systemImage: category.systemImage) }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: entry.category.systemImage).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                    Text(entry.category.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption).lineLimit(1)
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 146, alignment: .leading)
            .disabled(disabled)

            Menu {
                ForEach(currencyOptions, id: \.self) { code in
                    Button { onSelectCurrency(code) } label: {
                        if entry.effectiveCurrency == code { Label(code, systemImage: "checkmark") } else { Text(code) }
                    }
                }
            } label: {
                HStack(spacing: 3) {
                    Text(entry.effectiveCurrency).plumeFont(PlumeTypography.caption).fontWeight(.medium).monospacedDigit()
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                }
                .foregroundStyle(entry.amount == nil ? palette.inkTertiary : palette.inkPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 66, alignment: .leading)
            .disabled(disabled)

            TextField(ReceiptExpenseLedgerL10n.string("ledger.amount.placeholder", localeCode: localeCode), text: $amountText)
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .plumeFont(PlumeTypography.callout)
                .monospacedDigit()
                .foregroundStyle(entry.amount == nil ? palette.inkTertiary : palette.inkPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(entry.amount == nil ? palette.accentWarningSoft.opacity(0.45) : palette.surfaceSubtle))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(
                        amountFieldFocused ? palette.accentPrimary : (entry.amount == nil ? palette.accentWarning.opacity(0.45) : palette.borderSubtle),
                        lineWidth: 1
                    )
                )
                .frame(width: 96)
                .focused($amountFieldFocused)
                .disabled(disabled)
                .onSubmit { commitAmountText() }
                .onChange(of: amountFieldFocused) { _, focused in if !focused { commitAmountText() } }

            Text(AttachmentCachePathSanitizer.safeFilename(entry.filename, fallbackPartId: entry.partId))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 170, alignment: .leading)
                .help(entry.filename)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(isHovered ? palette.surfaceHover.opacity(0.6) : Color.clear)
        .opacity(entry.isIncluded ? 1.0 : 0.62)
        .onHover { isHovered = $0 }
        .onChange(of: entry.amount) { _, newAmount in
            if !amountFieldFocused {
                amountText = newAmount.map { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? ""
            }
        }
    }

    private func commitAmountText() {
        let trimmed = amountText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            onCommitAmount(nil)
            return
        }
        if let parsed = ReceiptExpenseLedgerEngine.parseFlexibleAmount(trimmed) {
            amountText = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), parsed)
            onCommitAmount(parsed)
        } else if let existing = entry.amount {
            amountText = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), existing)
        } else {
            amountText = ""
        }
    }
}
