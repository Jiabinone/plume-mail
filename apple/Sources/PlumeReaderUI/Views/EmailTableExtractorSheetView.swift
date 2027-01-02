import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI
import UniformTypeIdentifiers

/// Native 780×560 Atelier sheet for inspecting, filtering, sorting, summarizing,
/// and exporting structured tables extracted from an email.
package struct EmailTableExtractorSheetView: View {
    package let tables: [ExtractedEmailTable]
    package let subject: String
    package let localeCode: String
    package let store: AppStore?
    package let messageId: String?
    package let senderName: String?
    package let senderEmail: String?

    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var selectedTableIndex: Int = 0
    @State var searchQuery: String = ""
    @State var sortOrder: EmailTableSortOrder = .none
    @State var neutralizeFormulas: Bool = true
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError: Bool = false
    @State private var feedbackResetTask: Task<Void, Never>? = nil

    // AI Bilingual Translator, Executive Analyst, Q&A & Inquiry Studio state
    @State var showAiDrawer: Bool = false
    @State var aiDrawerTab: EmailTableAiDrawerTab = .insights
    @State var aiDisplayMode: EmailTableAiDisplayMode = .original
    @State var aiTargetLanguage: TranslationTargetLanguage = .zhHans
    @State var didInitializeAiLanguage: Bool = false
    @State var aiTranslation: EmailTableTranslationResult? = nil
    @State var aiBrief: EmailTableAiBrief? = nil
    @State var aiQaTurns: [EmailTableAiQaTurn] = []
    @State var aiQaInput: String = ""
    @State var highlightedRowIndex: Int? = nil
    @State var selectedAnomalyIds: Set<String> = []
    @State var selectedInquiryRowIndices: Set<Int> = []
    @State var showAiInquirySheet: Bool = false
    @State var isTranslatingTable: Bool = false
    @State var isAnalyzingBrief: Bool = false
    @State var isAnsweringQa: Bool = false
    @State var aiErrorMessage: String? = nil
    @State var aiTranslateTask: Task<Void, Never>? = nil
    @State var aiBriefTask: Task<Void, Never>? = nil
    @State var aiQaTask: Task<Void, Never>? = nil
    @State var aiQaLoadTask: Task<Void, Never>? = nil

    var activeTable: ExtractedEmailTable? {
        guard !tables.isEmpty else { return nil }
        let safeIndex = min(max(selectedTableIndex, 0), tables.count - 1)
        return tables[safeIndex]
    }

    var displayedIndexedRows: [EmailTableIndexedRow] {
        guard let table = activeTable else { return [] }
        return table.filteredAndSortedIndexedRows(searchQuery: searchQuery, sortOrder: sortOrder)
    }

    var displayedRows: [[String]] {
        displayedIndexedRows.map(\.cells)
    }

    private var numericColumnStats: [(column: EmailTableColumn, stats: EmailTableNumericStats)] {
        guard let table = activeTable else { return [] }
        return EmailTableExtractor.allNumericStats(for: table, rows: displayedRows)
    }

    package init(
        tables: [ExtractedEmailTable],
        subject: String,
        localeCode: String,
        store: AppStore? = nil,
        messageId: String? = nil,
        senderName: String? = nil,
        senderEmail: String? = nil
    ) {
        self.tables = tables
        self.subject = subject
        self.localeCode = localeCode
        self.store = store
        self.messageId = messageId
        self.senderName = senderName
        self.senderEmail = senderEmail
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            if let table = activeTable {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        if tables.count > 1 {
                            tableSelectorBar
                            Divider().overlay(palette.borderSubtle)
                        }

                        toolbarBar(table)
                        Divider().overlay(palette.borderSubtle)

                        dataGridArea(table)

                        Divider().overlay(palette.borderSubtle)
                        numericSummaryStrip
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    aiAnalystDrawerPane(table)
                }

                Divider().overlay(palette.borderSubtle)
                footerExportBar(table)
            } else {
                noTablesEmptyState
            }
        }
        .frame(width: showAiDrawer ? 1060 : 780, height: 560)
        .background(palette.canvasDetail)
        .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion), value: showAiDrawer)
        .sheet(isPresented: $showAiInquirySheet) {
            aiInquirySheetContent
        }
        .onAppear {
            initializeDefaultAiLanguageIfNeeded()
            triggerLoadPersistedQaTurns()
        }
        .onDisappear {
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
            cancelAiTasks()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "tablecells")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("table_extractor.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    if let table = activeTable {
                        Text(sourceBadgeLabel(table.sourceKind))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentPrimarySoft))

                        if let title = table.title, !title.isEmpty {
                            Text(title)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                }

                if let table = activeTable {
                    Text(dimensionsSubtitle(for: table))
                        .plumeFont(PlumeTypography.caption)
                        .monospacedDigit()
                        .foregroundStyle(palette.inkSecondary)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiAnalystHeaderControls

            Button(l("table_extractor.sheet.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Table Selector

    private var tableSelectorBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(tables.enumerated()), id: \.element.id) { idx, table in
                    let isSelected = idx == selectedTableIndex
                    let titleLabel: String = {
                        if let title = table.title, !title.isEmpty {
                            return title
                        }
                        return lf("table_extractor.selector.table_label", Int64(idx + 1))
                    }()
                    let dimLabel = lf("table_extractor.selector.dimensions", Int64(table.rowCount), Int64(table.columnCount))

                    Button {
                        let changed = selectedTableIndex != idx
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            selectedTableIndex = idx
                            sortOrder = .none
                            searchQuery = ""
                        }
                        if changed {
                            resetAiStateForTableSwitch()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(titleLabel)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(isSelected ? .semibold : .medium)
                                .lineLimit(1)

                            Text(dimLabel)
                                .plumeFont(PlumeTypography.timestamp)
                                .monospacedDigit()
                                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                        }
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule().fill(isSelected ? palette.surfaceSelection : palette.surfaceSubtle)
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle,
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space2)
        }
        .background(palette.canvasList.opacity(0.65))
    }

    // MARK: - Search & Safety Toolbar

    private func toolbarBar(_ table: ExtractedEmailTable) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)

                TextField(l("table_extractor.search.placeholder"), text: $searchQuery)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)

                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help(l("table_extractor.search.clear"))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: 280)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            if sortOrder != .none {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        sortOrder = .none
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 10, weight: .semibold))
                        Text(l("table_extractor.sort.reset"))
                            .plumeFont(PlumeTypography.timestamp)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }

            Spacer(minLength: PlumeMetrics.space2)

            Toggle(isOn: $neutralizeFormulas) {
                HStack(spacing: 5) {
                    Image(systemName: neutralizeFormulas ? "lock.shield.fill" : "lock.shield")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(neutralizeFormulas ? palette.accentSuccess : palette.inkTertiary)
                    Text(l("table_extractor.safety.toggle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                }
            }
            .toggleStyle(.checkbox)
            .help(l("table_extractor.safety.help"))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasList.opacity(0.45))
    }

    // MARK: - Scrollable Data Grid

    private func dataGridArea(_ table: ExtractedEmailTable) -> some View {
        let indexedRows = displayedIndexedRows
        let widths = computeColumnWidths(for: table, visibleRows: indexedRows.map(\.cells))

        return Group {
            if indexedRows.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(l("table_extractor.empty.no_matches_title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("table_extractor.empty.no_matches_subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView([.horizontal, .vertical]) {
                        VStack(alignment: .leading, spacing: 0) {
                            headerRow(table: table, widths: widths)
                            Divider().overlay(palette.borderSubtle)

                            LazyVStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(indexedRows.enumerated()), id: \.element.id) { displayIdx, indexedRow in
                                    dataRow(
                                        table: table,
                                        row: indexedRow.cells,
                                        rowIndex: displayIdx,
                                        sourceRowIndex: indexedRow.sourceIndex,
                                        widths: widths
                                    )
                                    .id("table-row-\(indexedRow.sourceIndex)")
                                    Divider().overlay(palette.borderSubtle.opacity(0.55))
                                }
                            }
                        }
                        .frame(minWidth: showAiDrawer ? 740 : 780, alignment: .leading)
                    }
                    .onChange(of: highlightedRowIndex) { _, newRow in
                        guard let newRow else { return }
                        withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                            proxy.scrollTo("table-row-\(newRow)", anchor: .center)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func headerRow(table: ExtractedEmailTable, widths: [CGFloat]) -> some View {
        HStack(spacing: 0) {
            Text("#")
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkTertiary)
                .frame(width: 40, alignment: .center)
                .padding(.vertical, 8)

            ForEach(table.columns) { col in
                let isNumeric = col.inferredType.isNumeric
                let colWidth = col.index < widths.count ? widths[col.index] : 130
                let isSortedAsc = sortOrder == .ascending(column: col.index)
                let isSortedDesc = sortOrder == .descending(column: col.index)
                let isSorted = isSortedAsc || isSortedDesc

                let titlePair = headerDisplayTitle(for: col)
                Button { cycleSort(for: col.index) } label: {
                    HStack(spacing: 4) {
                        if isNumeric { Spacer(minLength: 0) }
                        VStack(alignment: isNumeric ? .trailing : .leading, spacing: 1) {
                            Text(titlePair.primary)
                                .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                                .foregroundStyle(isSorted ? palette.accentPrimary : palette.inkPrimary)
                                .lineLimit(1).truncationMode(.tail)
                            if let secondary = titlePair.secondary {
                                Text(secondary).font(.system(size: 9.5)).foregroundStyle(palette.inkTertiary).lineLimit(1).truncationMode(.tail)
                            }
                        }
                        Image(systemName: isSortedAsc ? "chevron.up" : (isSortedDesc ? "chevron.down" : "arrow.up.arrow.down"))
                            .font(.system(size: isSorted ? 9 : 8.5, weight: .semibold))
                            .foregroundStyle(isSorted ? palette.accentPrimary : palette.inkTertiary.opacity(0.75))
                        if !isNumeric { Spacer(minLength: 0) }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .frame(width: colWidth, alignment: isNumeric ? .trailing : .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help("\(EmailTableExtractorL10n.columnTypeLabel(col.inferredType, localeCode: localeCode)) · \(l("table_extractor.sort.tooltip"))")
            }
        }
        .background(palette.surfaceSubtle.opacity(0.85))
    }

    private func dataRow(
        table: ExtractedEmailTable, row: [String], rowIndex: Int, sourceRowIndex: Int, widths: [CGFloat]
    ) -> some View {
        let isHighlighted = highlightedRowIndex == sourceRowIndex
        let isSelectedForInquiry = selectedInquiryRowIndices.contains(sourceRowIndex)

        return HStack(spacing: 0) {
            Button {
                if showAiDrawer { toggleRowSelectionForInquiry(sourceRowIndex) }
                else { highlightedRowIndex = isHighlighted ? nil : sourceRowIndex }
            } label: {
                HStack(spacing: 2) {
                    if showAiDrawer {
                        Image(systemName: isSelectedForInquiry ? "checkmark.square.fill" : "square")
                            .font(.system(size: 10.5))
                            .foregroundStyle(isSelectedForInquiry ? palette.accentAi : palette.inkTertiary)
                    }
                    Text("\(sourceRowIndex + 1)").plumeFont(PlumeTypography.timestamp).monospacedDigit()
                        .foregroundStyle(isHighlighted ? palette.accentPrimary : palette.inkTertiary)
                }
                .frame(width: 40, alignment: .center).padding(.vertical, 7).contentShape(Rectangle())
            }
            .buttonStyle(.plain).focusEffectDisabled()
            .help(EmailTableAiL10n.format("table_ai.grid.row_select_help", localeCode: localeCode, Int64(sourceRowIndex + 1)))

            ForEach(table.columns) { col in
                let colWidth = col.index < widths.count ? widths[col.index] : 130
                let isNumeric = col.inferredType.isNumeric
                let value = col.index < row.count ? row[col.index] : ""
                dataCellView(col: col, originalValue: value, sourceRowIndex: sourceRowIndex)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .frame(width: colWidth, alignment: isNumeric ? .trailing : .leading)
            }
        }
        .background(isHighlighted ? palette.accentPrimarySoft.opacity(0.62) : (isSelectedForInquiry ? palette.accentAiSoft.opacity(0.45) : (rowIndex.isMultiple(of: 2) ? Color.clear : palette.surfaceSubtle.opacity(0.38))))
        .overlay(alignment: .leading) {
            if isHighlighted { Rectangle().fill(palette.accentPrimary).frame(width: 3) }
        }
    }

    // MARK: - Numeric Summary Strip

    private var numericSummaryStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 5) {
                Image(systemName: "function")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(l("table_extractor.stats.title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
            }

            if numericColumnStats.isEmpty {
                Text(l("table_extractor.stats.none"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                Spacer(minLength: 0)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(numericColumnStats, id: \.column.id) { item in
                            numericStatChip(column: item.column, stats: item.stats)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.canvasList.opacity(0.55))
    }

    private func numericStatChip(column: EmailTableColumn, stats: EmailTableNumericStats) -> some View {
        let sumText = EmailTableExtractorL10n.formatStatValue(stats.sum, stats: stats)
        let avgText = EmailTableExtractorL10n.formatStatValue(stats.average, stats: stats)
        let minText = EmailTableExtractorL10n.formatStatValue(stats.min, stats: stats)
        let maxText = EmailTableExtractorL10n.formatStatValue(stats.max, stats: stats)

        return HStack(spacing: 6) {
            Text(column.header.isEmpty ? "Col \(column.index + 1)" : column.header)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)

            Text("\(l("table_extractor.stats.sum")) \(sumText)")
                .plumeFont(PlumeTypography.timestamp)
                .monospacedDigit()
                .foregroundStyle(palette.accentPrimary)

            Text("·")
                .foregroundStyle(palette.inkTertiary)

            Text("\(l("table_extractor.stats.avg")) \(avgText)")
                .plumeFont(PlumeTypography.timestamp)
                .monospacedDigit()
                .foregroundStyle(palette.inkSecondary)

            Text("·")
                .foregroundStyle(palette.inkTertiary)

            Text("\(l("table_extractor.stats.min"))/\(l("table_extractor.stats.max")) \(minText)–\(maxText)")
                .plumeFont(PlumeTypography.timestamp)
                .monospacedDigit()
                .foregroundStyle(palette.inkTertiary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer Export Bar

    private func footerExportBar(_ table: ExtractedEmailTable) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let feedbackMessage {
                HStack(spacing: 5) {
                    Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.accentSuccess)
                    Text(feedbackMessage)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                let text = EmailTableExporter.toTSV(
                    table: table,
                    rows: displayedRows,
                    options: EmailTableExportOptions(neutralizeFormulas: neutralizeFormulas, includeUTF8BOM: false)
                )
                copyToPasteboard(text, feedback: lf("table_extractor.feedback.copied_tsv", Int64(displayedRows.count)))
            } label: {
                Label(l("table_extractor.action.copy_tsv"), systemImage: "tablecells.badge.ellipsis")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(displayedRows.isEmpty)

            Button {
                let text = EmailTableExporter.toMarkdown(table: table, rows: displayedRows)
                copyToPasteboard(text, feedback: lf("table_extractor.feedback.copied_markdown", Int64(displayedRows.count)))
            } label: {
                Label(l("table_extractor.action.copy_markdown"), systemImage: "number")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(displayedRows.isEmpty)

            Button {
                let text = EmailTableExporter.toJSON(table: table, rows: displayedRows)
                copyToPasteboard(text, feedback: lf("table_extractor.feedback.copied_json", Int64(displayedRows.count)))
            } label: {
                Label(l("table_extractor.action.copy_json"), systemImage: "curlybraces")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(displayedRows.isEmpty)

            Button {
                let text = EmailTableExporter.toCSV(
                    table: table,
                    rows: displayedRows,
                    options: EmailTableExportOptions(neutralizeFormulas: neutralizeFormulas, includeUTF8BOM: false)
                )
                copyToPasteboard(text, feedback: lf("table_extractor.feedback.copied_csv", Int64(displayedRows.count)))
            } label: {
                Label(l("table_extractor.action.copy_csv"), systemImage: "doc.on.clipboard")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(displayedRows.isEmpty)

            Button {
                saveCSV(table: table)
            } label: {
                Label(l("table_extractor.action.save_csv"), systemImage: "square.and.arrow.down")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(displayedRows.isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: feedbackMessage)
    }

    private var noTablesEmptyState: some View {
        VStack(spacing: PlumeMetrics.space2) {
            Spacer()
            Image(systemName: "tablecells")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(l("table_extractor.empty.no_tables_title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(l("table_extractor.empty.no_tables_subtitle"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Helpers

    private func cycleSort(for columnIndex: Int) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            switch sortOrder {
            case .ascending(let col) where col == columnIndex:
                sortOrder = .descending(column: columnIndex)
            case .descending(let col) where col == columnIndex:
                sortOrder = .none
            default:
                sortOrder = .ascending(column: columnIndex)
            }
        }
    }

    private func computeColumnWidths(for table: ExtractedEmailTable, visibleRows: [[String]]) -> [CGFloat] {
        table.columns.map { col in
            var maxChars = max(col.header.count, 4)
            for row in visibleRows.prefix(60) where col.index < row.count {
                maxChars = max(maxChars, min(row[col.index].count, 36))
            }
            let raw = CGFloat(maxChars) * 8.2 + 34
            return min(max(raw, 96), 240)
        }
    }

    func copyToPasteboard(_ content: String, feedback: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
        showFeedback(feedback, isError: false)
    }

    private func saveCSV(table: ExtractedEmailTable) {
        let panel = NSSavePanel()
        panel.title = l("table_extractor.save_panel.title")
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = EmailTableExporter.suggestedFilename(
            for: subject,
            tableIndex: selectedTableIndex,
            totalTables: tables.count
        )
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        let csv = EmailTableExporter.toCSV(
            table: table,
            rows: displayedRows,
            options: EmailTableExportOptions(neutralizeFormulas: neutralizeFormulas, includeUTF8BOM: true)
        )
        do {
            try Data(csv.utf8).write(to: destURL, options: .atomic)
            showFeedback(lf("table_extractor.feedback.saved_csv", destURL.lastPathComponent), isError: false)
        } catch {
            showFeedback(lf("table_extractor.feedback.save_failed", error.localizedDescription), isError: true)
        }
    }

    func showFeedback(_ message: String, isError: Bool) {
        feedbackResetTask?.cancel()
        feedbackMessage = message
        feedbackIsError = isError
        feedbackResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            feedbackMessage = nil
        }
    }

    private func sourceBadgeLabel(_ kind: EmailTableSourceKind) -> String {
        switch kind {
        case .html: l("table_extractor.sheet.source_html")
        case .markdown: l("table_extractor.sheet.source_markdown")
        }
    }

    private func dimensionsSubtitle(for table: ExtractedEmailTable) -> String {
        let filteredCount = displayedRows.count
        if filteredCount != table.rowCount {
            return lf(
                "table_extractor.sheet.subtitle_filtered",
                Int64(filteredCount),
                Int64(table.rowCount),
                Int64(table.columnCount)
            )
        }
        return lf("table_extractor.sheet.subtitle_counts", Int64(table.rowCount), Int64(table.columnCount))
    }

    private func l(_ key: String) -> String {
        EmailTableExtractorL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = l(key)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
