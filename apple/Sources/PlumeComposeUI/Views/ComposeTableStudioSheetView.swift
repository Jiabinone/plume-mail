import AppKit
import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

package struct ComposeTableStudioSheetView: View {
    package let store: AppStore?
    package let localeCode: String
    package let isDemoMode: Bool
    package let onInsertMarkdown: (String) -> Void

    @Environment(\.dismiss) var dismiss
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var activeTemplate: ComposeTableTemplate = .budgetPricing
    @State var document: ComposeTableDocument
    @State private var showPasteBox: Bool = false
    @State private var pasteText: String = ""
    @State private var inputFormat: ComposeTableInputFormat = .auto
    @State private var previewMode: ComposeTablePreviewMode = .rendered
    @State private var previewDark: Bool = false
    @State private var lastSortedColumn: Int? = nil
    @State private var sortAscending: Bool = true
    @State private var copiedKind: CopyKind? = nil
    @State private var copyFeedbackTask: Task<Void, Never>? = nil

    // AI Table Architect & Multilingual Localizer state
    @State var showAiArchitectDrawer: Bool = false
    @State var showAiLocalizerSheet: Bool = false
    @State var aiArchitectMode: ComposeTableAiMode = .synthesize
    @State var aiPromptText: String = ""
    @State var aiTargetLanguage: TranslationTargetLanguage
    @State var aiIncludeBilingualTakeaway: Bool = true
    @State var aiSelectedPreset: ComposeTableAiPreset? = nil
    @State var aiSynthesisResult: ComposeTableAiSynthesisResult? = nil
    @State var isRunningAiSynthesis: Bool = false
    @State var aiSynthesisError: String? = nil
    @State var aiLocalizerTargetLanguage: TranslationTargetLanguage
    @State var aiLocalizerLayout: ComposeTableLocalizationLayout = .bilingualDualHeader
    @State var aiLocalizationResult: ComposeTableAiLocalizationResult? = nil
    @State var isRunningAiLocalization: Bool = false
    @State var aiLocalizationError: String? = nil
    @State var aiActiveTakeaway: String = ""
    @State var aiActiveBilingualTakeaway: String? = nil
    @State var aiUndoSnapshot: ComposeTableUndoSnapshot? = nil
    @State var aiSynthesisTask: Task<Void, Never>? = nil
    @State var aiLocalizationTask: Task<Void, Never>? = nil

    struct ComposeTableUndoSnapshot {
        let document: ComposeTableDocument
        let takeaway: String
        let bilingualTakeaway: String?
    }

    private enum CopyKind: Equatable { case markdown, html }
    private let rowIndexWidth: CGFloat = 28
    private let columnWidth: CGFloat = 148
    private let deleteActionWidth: CGFloat = 28

    package init(
        store: AppStore? = nil,
        localeCode: String,
        isDemoMode: Bool,
        onInsertMarkdown: @escaping (String) -> Void
    ) {
        self.store = store
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self.onInsertMarkdown = onInsertMarkdown
        _document = State(initialValue: ComposeTableStudioEngine.template(.budgetPricing, localeCode: localeCode))
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let defaultArch: TranslationTargetLanguage = isZh ? .zhHans : .en
        let defaultLoc = store?.composeState.suggestedTranslateLanguage ?? (isZh ? .en : .zhHans)
        _aiTargetLanguage = State(initialValue: defaultArch)
        _aiLocalizerTargetLanguage = State(initialValue: defaultLoc)
    }

    private func l(_ key: String) -> String { ComposeTableStudioL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let localeId = AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en"
        return String(format: l(key), locale: Locale(identifier: localeId), arguments: args)
    }

    private var detectedFormat: ComposeTableInputFormat { ComposeTableStudioEngine.detectFormat(pasteText) }
    var totalsLabel: String { l("table_studio.grid.totals_label") }
    private var totalsSummary: ComposeTableTotalsSummary { ComposeTableStudioEngine.totalsSummary(document) }
    private var renderedMarkdown: String {
        ComposeTableAiEngine.composeMarkdownWithTakeaway(
            document: document,
            totalsLabel: totalsLabel,
            takeaway: aiActiveTakeaway,
            bilingualTakeaway: aiActiveBilingualTakeaway,
            calloutPrefix: ComposeTableAiL10n.string("table_ai.takeaway.callout_prefix", localeCode: localeCode)
        )
    }
    private var renderedHtml: String {
        ComposeTableStudioEngine.renderInlineHtml(document, isDarkPreview: previewDark, totalsLabel: totalsLabel)
    }
    private var totalGridRowsCount: Int { document.includeHeaderRow ? document.rowCount + 1 : document.rowCount }

    package var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                headerBar
                hairlineDivider
                if showPasteBox {
                    pasteInputPanel
                    hairlineDivider
                }
                gridControlBar
                hairlineDivider
                editableGridSection.frame(minHeight: 165, maxHeight: .infinity)
                aiTakeawayActiveBanner
                hairlineDivider
                livePreviewSection.frame(height: 184)
                hairlineDivider
                footerBar
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showAiArchitectDrawer {
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                aiArchitectDrawerPane
                    .frame(width: 332)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(width: showAiArchitectDrawer ? 1112 : 780, height: 560)
        .background(palette.canvasDetail)
        .onAppear { previewDark = palette.isDark }
        .onDisappear {
            copyFeedbackTask?.cancel()
            aiSynthesisTask?.cancel()
            aiLocalizationTask?.cancel()
        }
        .sheet(isPresented: $showAiLocalizerSheet) {
            aiLocalizerSheetContent
                .plumeThemeScope()
        }
    }

    private var hairlineDivider: some View {
        Rectangle().fill(palette.borderSubtle).frame(height: 1)
    }

    // MARK: - Top Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "tablecells").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("table_studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(lf("table_studio.dimensions_fmt", Int64(document.columnCount), Int64(totalGridRowsCount)))
                        .plumeFont(PlumeTypography.caption).monospacedDigit().foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(palette.surfaceSubtle))
                        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                Text(l("table_studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiHeaderControls

            Menu {
                ForEach(ComposeTableTemplate.allCases) { kind in
                    Button { applyTemplate(kind) } label: {
                        HStack {
                            Text(templateTitle(kind))
                            if activeTemplate == kind { Image(systemName: "checkmark") }
                        }
                    }
                }
            } label: { Label(l("table_studio.action.templates"), systemImage: "square.grid.2x2") }
            .menuStyle(.borderlessButton).fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 4.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            if isDemoMode {
                Button { loadDemoSample() } label: {
                    Label(l("table_studio.action.demo_sample"), systemImage: "sparkles")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showPasteBox.toggle() }
            } label: {
                Label(l("table_studio.action.paste_box"), systemImage: showPasteBox ? "chevron.up" : "doc.on.clipboard")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button { resetToBlankGrid() } label: {
                Label(l("table_studio.action.reset"), systemImage: "arrow.counterclockwise")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Collapsible Paste Box

    private var pasteInputPanel: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("table_studio.paste.prompt")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
                Spacer(minLength: 8)

                if !pasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let badgeFormat = inputFormat == .auto ? detectedFormat : inputFormat
                    Text(lf("table_studio.paste.detected_fmt", formatTitle(badgeFormat)))
                        .plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                }

                Picker("", selection: $inputFormat) {
                    ForEach(ComposeTableInputFormat.allCases) { fmt in Text(formatTitle(fmt)).tag(fmt) }
                }
                .labelsHidden().pickerStyle(.menu).frame(width: 96)

                Button { pasteFromClipboardAndApply() } label: {
                    Label(l("table_studio.action.paste_clipboard"), systemImage: "clipboard")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Button { applyPasteText() } label: { Text(l("table_studio.action.apply_paste")) }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(pasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            ZStack(alignment: .topLeading) {
                if pasteText.isEmpty {
                    Text(l("table_studio.paste.placeholder"))
                        .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 8).padding(.vertical, 7).allowsHitTesting(false)
                }
                TextEditor(text: $pasteText)
                    .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                    .scrollContentBackground(.hidden).padding(4)
            }
            .frame(height: 70)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(palette.isDark ? 0.55 : 0.7))
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }

    // MARK: - Grid Control Strip & Editable Table

    private var gridControlBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button { addRow() } label: { Label(l("table_studio.action.add_row"), systemImage: "plus") }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button { addColumn() } label: { Label(l("table_studio.action.add_column"), systemImage: "rectangle.split.3x1") }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    document = ComposeTableStudioEngine.autoAlignNumericColumns(document)
                }
            } label: { Label(l("table_studio.action.auto_align"), systemImage: "text.alignright") }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(document.isEmpty)

            Spacer(minLength: 8)

            Toggle(l("table_studio.toggle.header_row"), isOn: $document.includeHeaderRow)
                .toggleStyle(.checkbox).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)

            Toggle(l("table_studio.toggle.totals_row"), isOn: $document.showTotalsRow)
                .toggleStyle(.checkbox).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasDetail)
    }

    private var editableGridSection: some View {
        ScrollView([.horizontal, .vertical]) {
            VStack(alignment: .leading, spacing: 0) {
                columnControlsHeaderRow
                if document.includeHeaderRow { editableHeaderCellsRow }
                ForEach(Array(document.rows.enumerated()), id: \.offset) { rowIdx, _ in editableDataRow(rowIdx: rowIdx) }
                if document.showTotalsRow && totalsSummary.hasAnyNumericTotal { totalsFooterRow }
            }
            .padding(PlumeMetrics.space3)
        }
        .background(palette.canvasDetail)
    }

    private var columnControlsHeaderRow: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: rowIndexWidth, height: 26)
            ForEach(0..<document.columnCount, id: \.self) { col in
                let alignment = document.alignments[col]
                let isSortedHere = lastSortedColumn == col
                HStack(spacing: 3) {
                    PlumeIconButton(
                        systemImage: alignment.sfSymbol, size: 20, iconSize: 10,
                        helpText: l("table_studio.grid.align_help"), accessibilityLabelText: alignmentLabel(alignment)
                    ) { document.alignments[col] = alignment.next }

                    PlumeIconButton(
                        systemImage: isSortedHere ? (sortAscending ? "arrow.up" : "arrow.down") : "arrow.up.arrow.down",
                        isActive: isSortedHere, size: 20, iconSize: 10,
                        helpText: isSortedHere && sortAscending ? l("table_studio.grid.sort_desc_help") : l("table_studio.grid.sort_asc_help")
                    ) { sortByColumn(col) }

                    Spacer(minLength: 2)
                    Text(lf("table_studio.grid.column_placeholder_fmt", Int64(col + 1)))
                        .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary).lineLimit(1)
                    Spacer(minLength: 2)

                    PlumeIconButton(
                        systemImage: "xmark", isDestructive: true, isDisabled: document.columnCount <= 1,
                        size: 18, iconSize: 9, helpText: l("table_studio.grid.delete_col_help")
                    ) { removeColumn(at: col) }
                }
                .padding(.horizontal, 6).frame(width: columnWidth, height: 26)
                .background(palette.surfaceSubtle).overlay(Rectangle().strokeBorder(palette.borderSubtle, lineWidth: 0.5))
            }
            Color.clear.frame(width: deleteActionWidth, height: 26)
        }
    }

    private var editableHeaderCellsRow: some View {
        HStack(spacing: 0) {
            Text("H").plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentPrimary)
                .frame(width: rowIndexWidth, height: 32)
                .background(palette.accentPrimarySoft.opacity(0.65))
                .overlay(Rectangle().strokeBorder(palette.borderSubtle, lineWidth: 0.5))

            ForEach(0..<document.columnCount, id: \.self) { col in
                TextField(lf("table_studio.grid.column_placeholder_fmt", Int64(col + 1)), text: headerBinding(for: col))
                    .textFieldStyle(.plain).plumeFont(PlumeTypography.callout).fontWeight(.semibold)
                    .multilineTextAlignment(textAlignment(for: document.alignments[col]))
                    .foregroundStyle(palette.inkPrimary).padding(.horizontal, 8)
                    .frame(width: columnWidth, height: 32).background(palette.canvasList)
                    .overlay(Rectangle().strokeBorder(palette.borderSubtle, lineWidth: 0.5))
            }
            Color.clear.frame(width: deleteActionWidth, height: 32)
        }
    }

    private func editableDataRow(rowIdx: Int) -> some View {
        let canDeleteRow = document.rowCount > 1 || document.includeHeaderRow
        return HStack(spacing: 0) {
            Text("\(rowIdx + 1)").plumeFont(PlumeTypography.caption).monospacedDigit().foregroundStyle(palette.inkTertiary)
                .frame(width: rowIndexWidth, height: 30).background(palette.surfaceSubtle.opacity(0.55))
                .overlay(Rectangle().strokeBorder(palette.borderSubtle, lineWidth: 0.5))

            ForEach(0..<document.columnCount, id: \.self) { col in
                TextField(l("table_studio.grid.cell_placeholder"), text: cellBinding(row: rowIdx, col: col))
                    .textFieldStyle(.plain).plumeFont(PlumeTypography.callout)
                    .multilineTextAlignment(textAlignment(for: document.alignments[col]))
                    .foregroundStyle(palette.inkPrimary).padding(.horizontal, 8)
                    .frame(width: columnWidth, height: 30)
                    .background(rowIdx % 2 == 1 ? palette.surfaceSubtle.opacity(0.35) : palette.surfaceCard)
                    .overlay(Rectangle().strokeBorder(palette.borderSubtle, lineWidth: 0.5))
            }

            PlumeIconButton(
                systemImage: "minus.circle", isDestructive: true, isDisabled: !canDeleteRow,
                size: 22, iconSize: 11, helpText: l("table_studio.grid.delete_row_help")
            ) { removeRow(at: rowIdx) }
            .frame(width: deleteActionWidth, height: 30)
        }
    }

    private var totalsFooterRow: some View {
        let totals = totalsSummary.columnTotals
        let firstLabelCol = totals.firstIndex(where: { $0 == nil })
        return HStack(spacing: 0) {
            Text("Σ").plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentSuccess)
                .frame(width: rowIndexWidth, height: 30).background(palette.accentSuccessSoft.opacity(0.55))
                .overlay(Rectangle().strokeBorder(palette.borderSubtle, lineWidth: 0.5))

            ForEach(0..<document.columnCount, id: \.self) { col in
                let label = totals[col] ?? (col == firstLabelCol ? totalsLabel : "")
                Text(label).plumeFont(PlumeTypography.callout).fontWeight(.semibold).monospacedDigit().lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: frameAlignment(for: document.alignments[col]))
                    .foregroundStyle(totals[col] != nil ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, 8).frame(width: columnWidth, height: 30)
                    .background(palette.surfaceSubtle).overlay(Rectangle().strokeBorder(palette.borderSubtle, lineWidth: 0.5))
            }
            Color.clear.frame(width: deleteActionWidth, height: 30)
        }
    }

    // MARK: - Live Preview Panel

    private var livePreviewSection: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("table_studio.preview.title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)

                Picker("", selection: $previewMode) {
                    Text(l("table_studio.preview.rendered")).tag(ComposeTablePreviewMode.rendered)
                    Text(l("table_studio.preview.markdown")).tag(ComposeTablePreviewMode.markdown)
                    Text(l("table_studio.preview.html")).tag(ComposeTablePreviewMode.html)
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 240)

                Spacer(minLength: 8)

                if previewMode != .markdown {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { previewDark.toggle() }
                    } label: {
                        Label(
                            previewDark ? l("table_studio.preview.theme_dark") : l("table_studio.preview.theme_light"),
                            systemImage: previewDark ? "moon.fill" : "sun.max.fill"
                        )
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6)
            .background(palette.canvasList.opacity(0.6))

            hairlineDivider

            if document.isEmpty {
                VStack { Spacer(); Text(l("table_studio.preview.empty")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkTertiary); Spacer() }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                switch previewMode {
                case .rendered: renderedTablePreview
                case .markdown: sourcePreviewScroll(renderedMarkdown)
                case .html: sourcePreviewScroll(renderedHtml)
                }
            }
        }
    }

    private var renderedTablePreview: some View {
        let cardBg = previewDark ? Color(red: 0.082, green: 0.090, blue: 0.110) : Color.white
        let headerBg = previewDark ? Color(red: 0.110, green: 0.129, blue: 0.169) : Color(red: 0.953, green: 0.945, blue: 0.925)
        let stripeBg = previewDark ? Color(red: 0.094, green: 0.110, blue: 0.141) : Color(red: 0.980, green: 0.976, blue: 0.965)
        let border = previewDark ? Color(red: 0.165, green: 0.188, blue: 0.235) : Color(red: 0.839, green: 0.827, blue: 0.796)
        let ink = previewDark ? Color(red: 0.929, green: 0.945, blue: 0.969) : Color(red: 0.114, green: 0.118, blue: 0.133)

        var bodyRows: [[String]] = []
        if !document.includeHeaderRow && document.headers.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            bodyRows.append(document.headers)
        }
        bodyRows.append(contentsOf: document.rows)

        return ScrollView([.horizontal, .vertical]) {
            VStack(alignment: .leading, spacing: 0) {
                if document.includeHeaderRow {
                    previewRowView(cells: document.headers, background: headerBg, border: border, ink: ink, isBold: true)
                }
                ForEach(Array(bodyRows.enumerated()), id: \.offset) { idx, row in
                    previewRowView(cells: row, background: idx % 2 == 1 ? stripeBg : cardBg, border: border, ink: ink, isBold: false)
                }
                if document.showTotalsRow && totalsSummary.hasAnyNumericTotal {
                    let totals = totalsSummary.columnTotals
                    let firstLabel = totals.firstIndex(where: { $0 == nil })
                    let footerCells = (0..<document.columnCount).map { col in totals[col] ?? (col == firstLabel ? totalsLabel : "") }
                    previewRowView(cells: footerCells, background: headerBg, border: border, ink: ink, isBold: true)
                }
            }
            .background(cardBg).overlay(Rectangle().strokeBorder(border, lineWidth: 1)).padding(PlumeMetrics.space3)
        }
        .background(previewDark ? Color(red: 0.06, green: 0.07, blue: 0.09) : Color(red: 0.96, green: 0.955, blue: 0.94))
    }

    private func previewRowView(cells: [String], background: Color, border: Color, ink: Color, isBold: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<document.columnCount, id: \.self) { col in
                let text = col < cells.count ? cells[col] : ""
                Text(text.isEmpty ? " " : text)
                    .font(.system(size: 12, weight: isBold ? .semibold : .regular)).monospacedDigit().lineLimit(1)
                    .foregroundStyle(ink)
                    .frame(width: 132, alignment: frameAlignment(for: document.alignments[col]))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(background).overlay(Rectangle().strokeBorder(border, lineWidth: 0.5))
            }
        }
    }

    private func sourcePreviewScroll(_ text: String) -> some View {
        ScrollView([.horizontal, .vertical]) {
            Text(text).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3)
        }
        .background(palette.surfaceCard)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button { copyToPasteboard(renderedMarkdown, kind: .markdown) } label: {
                Label(
                    copiedKind == .markdown ? l("table_studio.action.copied") : l("table_studio.action.copy_markdown"),
                    systemImage: copiedKind == .markdown ? "checkmark" : "doc.on.doc"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary)).disabled(renderedMarkdown.isEmpty)

            Button { copyToPasteboard(renderedHtml, kind: .html) } label: {
                Label(
                    copiedKind == .html ? l("table_studio.action.copied") : l("table_studio.action.copy_html"),
                    systemImage: copiedKind == .html ? "checkmark" : "chevron.left.forwardslash.chevron.right"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary)).disabled(renderedHtml.isEmpty)

            Spacer(minLength: 8)

            Button(l("table_studio.action.cancel")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary)).keyboardShortcut(.escape, modifiers: [])

            Button(l("table_studio.action.insert")) { onInsertMarkdown(renderedMarkdown); dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary)).disabled(renderedMarkdown.isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasList)
    }

    // MARK: - Actions & Bindings

    private func applyTemplate(_ kind: ComposeTableTemplate) {
        activeTemplate = kind
        lastSortedColumn = nil
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            document = ComposeTableStudioEngine.template(kind, localeCode: localeCode)
        }
    }

    private func loadDemoSample() {
        let sample = ComposeTableStudioEngine.demoPasteSample(localeCode: localeCode)
        pasteText = sample; inputFormat = .auto; showPasteBox = true; lastSortedColumn = nil
        var parsed = ComposeTableStudioEngine.autoAlignNumericColumns(ComposeTableStudioEngine.parse(sample, format: .auto))
        parsed.showTotalsRow = true
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { document = parsed }
    }

    private func resetToBlankGrid() {
        lastSortedColumn = nil
        let blankHeaders = (1...3).map { lf("table_studio.grid.column_placeholder_fmt", Int64($0)) }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            document = ComposeTableDocument(headers: blankHeaders, rows: [["", "", ""], ["", "", ""]], alignments: [.left, .left, .left])
        }
    }

    private func pasteFromClipboardAndApply() {
        guard let str = NSPasteboard.general.string(forType: .string), !str.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        pasteText = str
        applyPasteText()
    }

    private func applyPasteText() {
        let parsed = ComposeTableStudioEngine.parse(pasteText, format: inputFormat)
        guard !parsed.isEmpty else { return }
        lastSortedColumn = nil
        let aligned = inputFormat == .markdown ? parsed : ComposeTableStudioEngine.autoAlignNumericColumns(parsed)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { document = aligned }
    }

    private func addRow() { document.rows.append(Array(repeating: "", count: max(1, document.columnCount))) }

    private func removeRow(at index: Int) {
        guard index >= 0 && index < document.rows.count, document.rows.count > 1 || document.includeHeaderRow else { return }
        document.rows.remove(at: index)
    }

    private func addColumn() {
        let nextIndex = document.columnCount + 1
        document.headers.append(lf("table_studio.grid.column_placeholder_fmt", Int64(nextIndex)))
        document.alignments.append(.left)
        for idx in document.rows.indices { document.rows[idx].append("") }
    }

    private func removeColumn(at col: Int) {
        guard document.columnCount > 1, col >= 0 && col < document.columnCount else { return }
        document.headers.remove(at: col)
        document.alignments.remove(at: col)
        for idx in document.rows.indices where col < document.rows[idx].count { document.rows[idx].remove(at: col) }
        if lastSortedColumn == col { lastSortedColumn = nil } else if let sorted = lastSortedColumn, sorted > col { lastSortedColumn = sorted - 1 }
    }

    private func sortByColumn(_ col: Int) {
        if lastSortedColumn == col { sortAscending.toggle() } else { lastSortedColumn = col; sortAscending = true }
        document = ComposeTableStudioEngine.sortRows(document, byColumn: col, ascending: sortAscending)
    }

    private func copyToPasteboard(_ content: String, kind: CopyKind) {
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(content, forType: .string)
        copiedKind = kind
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            guard !Task.isCancelled else { return }
            copiedKind = nil
        }
    }

    private func headerBinding(for col: Int) -> Binding<String> {
        Binding(
            get: { col < document.headers.count ? document.headers[col] : "" },
            set: { if col < document.headers.count { document.headers[col] = $0 } }
        )
    }

    private func cellBinding(row: Int, col: Int) -> Binding<String> {
        Binding(
            get: { (row < document.rows.count && col < document.rows[row].count) ? document.rows[row][col] : "" },
            set: { if row < document.rows.count && col < document.rows[row].count { document.rows[row][col] = $0 } }
        )
    }

    private func templateTitle(_ kind: ComposeTableTemplate) -> String {
        switch kind {
        case .projectStatus: l("table_studio.template.project_status")
        case .budgetPricing: l("table_studio.template.budget_pricing")
        case .meetingAgenda: l("table_studio.template.meeting_agenda")
        case .schedule: l("table_studio.template.schedule")
        }
    }

    private func formatTitle(_ fmt: ComposeTableInputFormat) -> String {
        switch fmt {
        case .auto: l("table_studio.format.auto")
        case .tsv: l("table_studio.format.tsv")
        case .csv: l("table_studio.format.csv")
        case .markdown: l("table_studio.format.markdown")
        }
    }

    private func alignmentLabel(_ alignment: ComposeTableAlignment) -> String {
        switch alignment {
        case .left: l("table_studio.alignment.left")
        case .center: l("table_studio.alignment.center")
        case .right: l("table_studio.alignment.right")
        }
    }

    private func textAlignment(for alignment: ComposeTableAlignment) -> TextAlignment {
        switch alignment { case .left: .leading; case .center: .center; case .right: .trailing }
    }

    private func frameAlignment(for alignment: ComposeTableAlignment) -> Alignment {
        switch alignment { case .left: .leading; case .center: .center; case .right: .trailing }
    }
}
