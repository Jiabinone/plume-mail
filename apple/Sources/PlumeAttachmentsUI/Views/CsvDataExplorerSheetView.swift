import AppKit
import PlumeModels
import PlumeAppCore
import PlumeAttachmentsKit
import SwiftUI

package struct CsvDataExplorerSheetView: View {
    package let item: IndexedAttachmentItem
    @Bindable package var store: AppStore

    @Environment(\.dismiss) var dismiss
    @Environment(\.plumePalette) var palette
    @Environment(\.openSettings) var openSettings

    @State private var rawData: Data?; @State var report: CsvExplorationReport?
    @State var activeTab: CsvExplorerTab = .dataGrid; @State private var delimiterMode: CsvDelimiterMode = .auto
    @State var searchQuery = ""; @State var hiddenColumns: Set<Int> = []
    @State private var sortOrder: CsvSortOrder?; @State var highlightedRowIndex: Int?
    @State var scrollTargetRowIndex: Int?; @State private var isLoading = true
    @State private var errorMessage: String?; @State var feedbackMessage: String?; @State var feedbackIsError = false

        @State var aiLanguage: CsvAiLanguageOption = .zhCN
    @State var aiBrief: CsvAiBriefReport?; @State var aiBriefFromCache = false
    @State var isLoadingAiBrief = false; @State var aiBriefError: String?
    @State var headerTranslations: [CsvAiHeaderTranslation] = []; @State var headersFromCache = false
    @State var isTranslatingHeaders = false; @State var headersError: String?; @State var showBilingualHeaders = true
    @State var aiQaTurns: [CsvAiQaTurn] = []; @State var aiQuestionInput = ""
    @State var isAskingAi = false; @State var aiAskError: String?

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    var isAiLive: Bool { store.settings.ai.enabled }
    var canRunAi: Bool { isAiLive || isDemoActive }

    private var visibleColumnIndices: [Int] {
        guard let report else { return [] }
        return (0..<report.columnCount).filter { !hiddenColumns.contains($0) }
    }

    private var findingLookup: [String: CsvFormulaFinding] {
        guard let report else { return [:] }
        return Dictionary(uniqueKeysWithValues: report.findings.map { ($0.id, $0) })
    }

    var filteredAndSortedRows: [(originalIndex: Int, cells: [String])] {
        guard let report else { return [] }
        let visibleCols = visibleColumnIndices
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        var indexed: [(originalIndex: Int, cells: [String])] = report.rows.enumerated().compactMap { idx, row in
            if query.isEmpty { return (idx, row) }
            let cols = visibleCols.isEmpty ? Array(0..<report.columnCount) : visibleCols
            return cols.contains { $0 < row.count && row[$0].lowercased().contains(query) } ? (idx, row) : nil
        }

        if let sortOrder, sortOrder.columnIndex < report.columnCount {
            let colIdx = sortOrder.columnIndex
            let colType = report.columnProfiles[safe: colIdx]?.inferredType ?? .text
            let numericColumn = colType == .number || colType == .currency
            indexed.sort { lhs, rhs in
                let a = colIdx < lhs.cells.count ? lhs.cells[colIdx] : ""
                let b = colIdx < rhs.cells.count ? rhs.cells[colIdx] : ""
                let ordered = compareCellValues(a, b, numeric: numericColumn)
                if ordered == .orderedSame { return lhs.originalIndex < rhs.originalIndex }
                return sortOrder.ascending ? (ordered == .orderedAscending) : (ordered == .orderedDescending)
            }
        }
        return indexed
    }

    private var columnWidths: [Int: CGFloat] {
        guard let report else { return [:] }
        var widths: [Int: CGFloat] = [:]
        for colIdx in 0..<report.columnCount {
            var maxChars = max((report.headers[safe: colIdx] ?? "").count + 4, 10)
            for row in report.rows.prefix(40) {
                if let val = row[safe: colIdx] { maxChars = max(maxChars, min(val.count, 32)) }
            }
            widths[colIdx] = min(230, max(118, CGFloat(maxChars) * 7.6 + 28))
        }
        return widths
    }


    package init(
        item: IndexedAttachmentItem,
        store: AppStore
    ) {
        self.item = item
        self.store = store
    }
    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            if isLoading {
                loadingState
            } else if let errorMessage {
                errorState(errorMessage)
            } else if let report {
                verdictAndKpiStrip(report)
                Divider().overlay(palette.borderSubtle)
                if report.isDemoSample {
                    demoBanner
                    Divider().overlay(palette.borderSubtle)
                }
                tabAndControlsBar(report)
                Divider().overlay(palette.borderSubtle)

                Group {
                    switch activeTab {
                    case .dataGrid: dataGridTab(report)
                    case .columnProfile: columnProfileTab(report)
                    case .formulaAudit: formulaAuditTab(report)
                    case .aiAnalyst: aiAnalystTab(report)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if let feedbackMessage {
                Divider().overlay(palette.borderSubtle)
                feedbackBar(feedbackMessage, isError: feedbackIsError)
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 840, height: 580)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .onChange(of: delimiterMode) { _, newMode in reparseWithDelimiter(newMode.overrideDelimiter) }
        .task(id: item.id) { await loadAndInspect() }
    }

    // MARK: - Header & Verdict Strip

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1)
                Image(systemName: "tablecells").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("csv_explorer.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if report?.isDemoSample == true {
                        tagBadge(l("csv_explorer.demo.badge"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                }
                Text(l("csv_explorer.sheet.subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            PlumeIconButton(
                systemImage: "xmark", size: 26, iconSize: 11,
                helpText: l("csv_explorer.action.close"), accessibilityLabelText: l("csv_explorer.action.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasDetail)
    }

    private func verdictAndKpiStrip(_ report: CsvExplorationReport) -> some View {
        let (fg, bg) = severityColors(report.overallSeverity)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 5) {
                    Image(systemName: severityIcon(report.overallSeverity)).font(.system(size: 11.5, weight: .semibold))
                    Text(l("csv_explorer.severity.\(report.overallSeverity.rawValue)")).font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(fg).padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)

                Text(report.filename).plumeFont(PlumeTypography.callout).fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.middle)
                if report.hadUtf8Bom { tagBadge(l("csv_explorer.badge.bom"), fg: palette.inkSecondary, bg: palette.surfaceSubtle) }
                if report.usedFallbackEncoding { tagBadge(l("csv_explorer.badge.fallback_encoding"), fg: palette.accentWarning, bg: palette.accentWarningSoft) }
                if report.isTruncated { tagBadge(l("csv_explorer.badge.truncated"), fg: palette.accentWarning, bg: palette.accentWarningSoft) }
                Spacer(minLength: PlumeMetrics.space2)
            }

            Text(l("csv_explorer.verdict.\(report.overallSeverity.rawValue)"))
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)

            HStack(spacing: PlumeMetrics.space2) {
                kpiPill(label: l("csv_explorer.kpi.rows"),
                        value: report.isTruncated ? lf("csv_explorer.kpi.rows_truncated", Int64(report.rowCount)) : "\(report.rowCount)")
                kpiPill(label: l("csv_explorer.kpi.columns"), value: "\(report.columnCount)")
                kpiPill(label: l("csv_explorer.kpi.delimiter"), value: l("csv_explorer.delimiter.\(report.delimiter.rawValue)"))
                kpiPill(label: l("csv_explorer.kpi.encoding"), value: report.encodingName)
                kpiPill(label: l("csv_explorer.kpi.findings"),
                        value: lf("csv_explorer.kpi.findings_value", Int64(report.findings.count)),
                        valueColor: report.findings.isEmpty ? palette.accentSuccess : fg)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2).background(palette.canvasList)
    }

    private var demoBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            Text(l("csv_explorer.demo.banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6).background(palette.accentPrimarySoft.opacity(0.65))
    }

    private func tabAndControlsBar(_ report: CsvExplorationReport) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 4) {
                ForEach(CsvExplorerTab.allCases) { tab in
                    let isSelected = activeTab == tab
                    let activeFg = tab == .aiAnalyst ? palette.accentAi : palette.accentPrimary
                    let activeBg = tab == .aiAnalyst ? palette.accentAiSoft : palette.accentPrimarySoft
                    Button { activeTab = tab } label: {
                        HStack(spacing: 5) {
                            if tab == .aiAnalyst {
                                Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold))
                            }
                            Text(l("csv_explorer.tab.\(tab.rawValue)")).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                            if tab == .formulaAudit && !report.findings.isEmpty {
                                Text("\(report.findings.count)")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(severityColors(report.overallSeverity).0)
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(Capsule().fill(severityColors(report.overallSeverity).1))
                            }
                        }
                        .foregroundStyle(isSelected ? activeFg : palette.inkSecondary)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? activeBg : Color.clear))
                    }.buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))

            Spacer(minLength: PlumeMetrics.space2)

            if activeTab == .dataGrid {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .medium)).foregroundStyle(palette.inkTertiary)
                    TextField(l("csv_explorer.search.placeholder"), text: $searchQuery)
                        .textFieldStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    if !searchQuery.isEmpty {
                        Button { searchQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(palette.inkTertiary)
                        }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9).padding(.vertical, 5).frame(width: 210)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))

                delimiterMenu
                columnVisibilityMenu(report)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2).background(palette.canvasDetail)
    }

    private var delimiterMenu: some View {
        Menu {
            ForEach(CsvDelimiterMode.allCases) { mode in
                Button { delimiterMode = mode } label: {
                    HStack {
                        Text(l("csv_explorer.delimiter.\(mode.rawValue)"))
                        if delimiterMode == mode { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "text.alignleft").font(.system(size: 10.5))
                Text(l("csv_explorer.delimiter.\(delimiterMode.rawValue)")).plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
            }
            .foregroundStyle(palette.inkPrimary).padding(.horizontal, 9).padding(.vertical, 5.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton).fixedSize()
    }

    private func columnVisibilityMenu(_ report: CsvExplorationReport) -> some View {
        Menu {
            Button(l("csv_explorer.columns.show_all")) { hiddenColumns.removeAll() }
            Divider()
            ForEach(0..<report.columnCount, id: \.self) { colIdx in
                let isVisible = !hiddenColumns.contains(colIdx)
                Button {
                    if isVisible { hiddenColumns.insert(colIdx) } else { hiddenColumns.remove(colIdx) }
                } label: {
                    HStack {
                        Text(displayHeader(colIdx, in: report))
                        if isVisible { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "line.3.horizontal.decrease.circle").font(.system(size: 10.5))
                Text(lf("csv_explorer.columns.menu", Int64(visibleColumnIndices.count), Int64(report.columnCount)))
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
            }
            .foregroundStyle(palette.inkPrimary).padding(.horizontal, 9).padding(.vertical, 5.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton).fixedSize()
    }

    // MARK: - Tab 1: Data Grid

    private func dataGridTab(_ report: CsvExplorationReport) -> some View {
        let rows = filteredAndSortedRows
        let visibleCols = visibleColumnIndices
        let widths = columnWidths

        return VStack(spacing: 0) {
            HStack {
                Text(lf("csv_explorer.grid.match_count", Int64(rows.count), Int64(report.rowCount)))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                Spacer()
                if !headerTranslations.isEmpty {
                    Toggle(isOn: $showBilingualHeaders) {
                        Text(CsvAiAnalystL10n.string("csv_ai.controls.bilingual_headers", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentAi)
                    }
                    .toggleStyle(.checkbox)
                }
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 5).background(palette.canvasList.opacity(0.6))
            Divider().overlay(palette.borderSubtle)

            if visibleCols.isEmpty {
                emptyPlaceholder(icon: "eye.slash", text: l("csv_explorer.grid.no_columns"))
            } else if rows.isEmpty {
                emptyPlaceholder(icon: "magnifyingglass", text: l("csv_explorer.grid.empty"))
            } else {
                ScrollView(.horizontal) {
                    VStack(alignment: .leading, spacing: 0) {
                        gridHeaderRow(report: report, visibleCols: visibleCols, widths: widths)
                        Divider().overlay(palette.borderSubtle)
                        ScrollViewReader { proxy in
                            ScrollView(.vertical) {
                                LazyVStack(alignment: .leading, spacing: 0) {
                                    ForEach(rows, id: \.originalIndex) { rowEntry in
                                        gridDataRow(originalIndex: rowEntry.originalIndex, cells: rowEntry.cells,
                                                    visibleCols: visibleCols, widths: widths)
                                            .id(rowEntry.originalIndex)
                                        Divider().overlay(palette.borderSubtle.opacity(0.55))
                                    }
                                }
                            }
                            .onChange(of: scrollTargetRowIndex) { _, target in
                                guard let target else { return }
                                withAnimation(.easeInOut(duration: 0.2)) { proxy.scrollTo(target, anchor: .center) }
                                scrollTargetRowIndex = nil
                            }
                        }
                    }
                }
                .background(palette.canvasDetail)
            }
        }
    }

    private func gridHeaderRow(report: CsvExplorationReport, visibleCols: [Int], widths: [Int: CGFloat]) -> some View {
        let hasBilingualSubtitles = showBilingualHeaders && visibleCols.contains {
            translatedHeaderSubtitle($0, original: displayHeader($0, in: report)) != nil
        }
        let headerHeight: CGFloat = hasBilingualSubtitles ? 42 : 30
        return HStack(spacing: 0) {
            Text("#").font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.inkTertiary).frame(width: 48, alignment: .trailing).padding(.trailing, 8)
            Rectangle().fill(palette.borderSubtle).frame(width: 1, height: headerHeight)

            ForEach(visibleCols, id: \.self) { colIdx in
                let profile = report.columnProfiles[safe: colIdx]
                let isSorted = sortOrder?.columnIndex == colIdx
                let headerFinding = findingLookup["-1:\(colIdx)"]
                let originalTitle = displayHeader(colIdx, in: report)
                let subtitle = translatedHeaderSubtitle(colIdx, original: originalTitle)
                Button { toggleSort(columnIndex: colIdx) } label: {
                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 5) {
                            if let icon = profile?.inferredType.systemImage {
                                Image(systemName: icon).font(.system(size: 10)).foregroundStyle(palette.inkTertiary)
                            }
                            Text(originalTitle).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                                .foregroundStyle(headerFinding != nil ? severityColors(headerFinding!.severity).0 : palette.inkPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            if isSorted, let asc = sortOrder?.ascending {
                                Image(systemName: asc ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 9.5, weight: .bold)).foregroundStyle(palette.accentPrimary)
                            }
                        }
                        if let subtitle {
                            Text(subtitle)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.accentAi)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                    .padding(.horizontal, 10).frame(width: widths[colIdx] ?? 150, height: headerHeight, alignment: .leading)
                    .background(isSorted ? palette.accentPrimarySoft.opacity(0.45) : Color.clear)
                }.buttonStyle(.plain)
                Rectangle().fill(palette.borderSubtle).frame(width: 1, height: headerHeight)
            }
        }
        .background(palette.surfaceSubtle)
    }

    private func translatedHeaderSubtitle(_ colIdx: Int, original: String) -> String? {
        guard showBilingualHeaders,
              let translation = headerTranslations.first(where: { $0.columnIndex == colIdx }) else {
            return nil
        }
        let translated = translation.translatedHeader.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !translated.isEmpty,
              translated.caseInsensitiveCompare(original.trimmingCharacters(in: .whitespacesAndNewlines)) != .orderedSame else {
            return nil
        }
        return translated
    }

    private func gridDataRow(originalIndex: Int, cells: [String], visibleCols: [Int], widths: [Int: CGFloat]) -> some View {
        let isHighlighted = highlightedRowIndex == originalIndex
        let rowBg: Color = isHighlighted ? palette.surfaceSelection
            : (originalIndex.isMultiple(of: 2) ? palette.canvasDetail : palette.surfaceSubtle.opacity(0.45))

        return HStack(spacing: 0) {
            Text("\(originalIndex + 1)").font(.system(size: 10.5, weight: .medium, design: .monospaced)).monospacedDigit()
                .foregroundStyle(isHighlighted ? palette.accentPrimary : palette.inkTertiary)
                .frame(width: 48, alignment: .trailing).padding(.trailing, 8)
            Rectangle().fill(palette.borderSubtle.opacity(0.6)).frame(width: 1, height: 28)

            ForEach(visibleCols, id: \.self) { colIdx in
                let rawValue = cells[safe: colIdx] ?? ""
                let displayValue = rawValue.replacingOccurrences(of: "\n", with: " ")
                let finding = findingLookup["\(originalIndex):\(colIdx)"]

                HStack(spacing: 4) {
                    if let finding {
                        Image(systemName: "exclamationmark.shield.fill")
                            .font(.system(size: 10.5)).foregroundStyle(severityColors(finding.severity).0)
                    }
                    Text(displayValue.isEmpty ? "—" : displayValue)
                        .font(.system(size: 11.5, weight: finding != nil ? .semibold : .regular, design: finding != nil ? .monospaced : .default))
                        .foregroundStyle(finding != nil ? severityColors(finding!.severity).0
                                         : (displayValue.isEmpty ? palette.inkTertiary : palette.inkPrimary))
                        .lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10).frame(width: widths[colIdx] ?? 150, height: 28, alignment: .leading)
                .background(finding != nil ? severityColors(finding!.severity).1.opacity(0.45) : Color.clear)
                .help(finding.map { lf("csv_explorer.grid.cell_flag_help", $0.cellRef, l("csv_explorer.reason.\($0.reason.rawValue)")) } ?? rawValue)

                Rectangle().fill(palette.borderSubtle.opacity(0.6)).frame(width: 1, height: 28)
            }
        }
        .background(rowBg).contentShape(Rectangle()).onTapGesture { highlightedRowIndex = originalIndex }
    }

    // MARK: - Tab 2: Column Profile

    private func columnProfileTab(_ report: CsvExplorationReport) -> some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(report.columnProfiles) { columnProfileCard($0) }
            }.padding(PlumeMetrics.space4)
        }.background(palette.canvasDetail)
    }

    private func columnProfileCard(_ profile: CsvColumnProfile) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(profile.header).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    Image(systemName: profile.inferredType.systemImage).font(.system(size: 10, weight: .semibold))
                    Text(l("csv_explorer.type.\(profile.inferredType.rawValue)")).font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(palette.accentPrimary).padding(.horizontal, 7).padding(.vertical, 2.5)
                .background(Capsule().fill(palette.accentPrimarySoft))
            }

            HStack(spacing: PlumeMetrics.space2) {
                miniStat(l("csv_explorer.profile.non_empty"), value: "\(profile.nonEmptyCount)")
                miniStat(l("csv_explorer.profile.empty"), value: "\(profile.emptyCount)")
                miniStat(l("csv_explorer.profile.unique"), value: "\(profile.uniqueCount)")
                if profile.flaggedCount > 0 {
                    miniStat(l("csv_explorer.profile.flagged"), value: "\(profile.flaggedCount)", color: palette.accentDanger)
                }
            }

            if let minV = profile.minNumeric, let maxV = profile.maxNumeric, let sumV = profile.sumNumeric, let avgV = profile.avgNumeric {
                HStack(spacing: PlumeMetrics.space2) {
                    miniStat(l("csv_explorer.profile.min"), value: formatNumber(minV, currency: profile.currencySymbol))
                    miniStat(l("csv_explorer.profile.max"), value: formatNumber(maxV, currency: profile.currencySymbol))
                    miniStat(l("csv_explorer.profile.sum"), value: formatNumber(sumV, currency: profile.currencySymbol))
                    miniStat(l("csv_explorer.profile.avg"), value: formatNumber(avgV, currency: profile.currencySymbol))
                }
            }

            if !profile.sampleValues.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("csv_explorer.profile.samples")).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.inkTertiary)
                    HStack(spacing: 5) {
                        ForEach(profile.sampleValues.prefix(3), id: \.self) { sample in
                            Text(sample).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(palette.inkSecondary)
                                .lineLimit(1).padding(.horizontal, 6).padding(.vertical, 2)
                                .background(PlumeMetrics.roundedShape(4).fill(palette.canvasDetail))
                                .overlay(PlumeMetrics.roundedShape(4).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 3: Formula Audit

    private func formulaAuditTab(_ report: CsvExplorationReport) -> some View {
        Group {
            if report.findings.isEmpty {
                VStack(spacing: PlumeMetrics.space2 + 2) {
                    Spacer()
                    Image(systemName: "checkmark.shield.fill").font(.system(size: 30)).foregroundStyle(palette.accentSuccess)
                    Text(l("csv_explorer.audit.clean_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(l("csv_explorer.audit.clean_subtitle"))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 420)
                    Spacer()
                }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space4)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(report.findings) { formulaFindingCard($0) }
                    }.padding(PlumeMetrics.space4)
                }
            }
        }.background(palette.canvasDetail)
    }

    private func formulaFindingCard(_ finding: CsvFormulaFinding) -> some View {
        let (fg, bg) = severityColors(finding.severity)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 8) {
                Text(finding.cellRef).font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(fg).padding(.horizontal, 7).padding(.vertical, 2.5).background(PlumeMetrics.roundedShape(5).fill(bg))
                tagBadge(l("csv_explorer.severity.\(finding.severity.rawValue)"), fg: fg, bg: bg)
                Text(finding.columnHeader).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                if finding.rowIndex < 0 { tagBadge(l("csv_explorer.audit.header_row"), fg: palette.inkSecondary, bg: palette.surfaceSubtle) }
                Spacer()
                Button {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(finding.previewSnippet, forType: .string)
                    feedbackMessage = lf("csv_explorer.feedback.copied_cell", finding.cellRef); feedbackIsError = false
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.on.doc").font(.system(size: 10))
                        Text(l("csv_explorer.audit.copy_cell")).font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(palette.inkPrimary).padding(.horizontal, 8).padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }.buttonStyle(.plain)

                if finding.rowIndex >= 0 {
                    Button {
                        searchQuery = ""; hiddenColumns.remove(finding.columnIndex)
                        highlightedRowIndex = finding.rowIndex; scrollTargetRowIndex = finding.rowIndex; activeTab = .dataGrid
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.turn.down.right").font(.system(size: 10, weight: .semibold))
                            Text(l("csv_explorer.audit.jump_to_row")).font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(palette.accentPrimary).padding(.horizontal, 9).padding(.vertical, 4)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                    }.buttonStyle(.plain)
                }
            }
            Text(l("csv_explorer.reason.\(finding.reason.rawValue)")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            HStack(spacing: PlumeMetrics.space2) {
                codeSnippetBox(title: l("csv_explorer.audit.raw_payload"), value: finding.previewSnippet, tint: fg)
                codeSnippetBox(title: l("csv_explorer.audit.neutralized"), value: finding.neutralizedPreview, tint: palette.accentSuccess)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(fg.opacity(0.28), lineWidth: 1))
    }

    // MARK: - Helpers

    private func kpiPill(label: String, value: String, valueColor: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.inkTertiary).lineLimit(1)
            Text(value).font(.system(size: 11.5, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(valueColor ?? palette.inkPrimary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 9).padding(.vertical, 5.5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func miniStat(_ label: String, value: String, color: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 9.5, weight: .medium)).foregroundStyle(palette.inkTertiary).lineLimit(1)
            Text(value).font(.system(size: 11, weight: .semibold, design: .monospaced)).monospacedDigit()
                .foregroundStyle(color ?? palette.inkPrimary).lineLimit(1)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 7).padding(.vertical, 4)
        .background(PlumeMetrics.roundedShape(5).fill(palette.canvasDetail))
    }

    private func codeSnippetBox(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(tint)
            Text(value).font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.inkPrimary).textSelection(.enabled).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    func tagBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    private func severityIcon(_ severity: CsvRiskSeverity) -> String {
        switch severity { case .safe: "checkmark.shield.fill"; case .caution: "exclamationmark.triangle.fill"; case .highRisk: "exclamationmark.shield.fill" }
    }

    private func severityColors(_ severity: CsvRiskSeverity) -> (Color, Color) {
        switch severity {
        case .safe: (palette.accentSuccess, palette.accentSuccessSoft)
        case .caution: (palette.accentWarning, palette.accentWarningSoft)
        case .highRisk: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func displayHeader(_ colIdx: Int, in report: CsvExplorationReport) -> String {
        let raw = report.headers[safe: colIdx] ?? ""
        return raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Column \(colIdx + 1)" : raw
    }

    private func formatNumber(_ value: Double, currency: String?) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = value.rounded() == value ? 0 : 2
        formatter.locale = Locale(identifier: localeCode)
        let numStr = formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
        if let currency { return value < 0 ? "-\(currency)\(numStr.replacingOccurrences(of: "-", with: ""))" : "\(currency)\(numStr)" }
        return numStr
    }

    private func toggleSort(columnIndex: Int) {
        if let current = sortOrder, current.columnIndex == columnIndex {
            sortOrder = current.ascending ? CsvSortOrder(columnIndex: columnIndex, ascending: false) : nil
        } else {
            sortOrder = CsvSortOrder(columnIndex: columnIndex, ascending: true)
        }
    }

    private func compareCellValues(_ lhs: String, _ rhs: String, numeric: Bool) -> ComparisonResult {
        if numeric {
            switch (CsvDataExplorerEngine.parseNumericValue(lhs)?.value, CsvDataExplorerEngine.parseNumericValue(rhs)?.value) {
            case let (a?, b?): return a < b ? .orderedAscending : (a > b ? .orderedDescending : .orderedSame)
            case (_?, nil): return .orderedAscending
            case (nil, _?): return .orderedDescending
            case (nil, nil): break
            }
        }
        return lhs.localizedStandardCompare(rhs)
    }

    private func loadAndInspect() async {
        isLoading = true; errorMessage = nil; feedbackMessage = nil
        var resolvedData: Data?; var resolvedDemo = false
        do {
            let download = try await store.client.downloadAttachment(messageId: item.messageId, partId: item.partId)
            if let decoded = Data(base64Encoded: download.dataBase64, options: .ignoreUnknownCharacters) {
                if decoded.count > CsvDataExplorerEngine.maxInputBytes {
                    errorMessage = l("csv_explorer.error.too_large"); isLoading = false; return
                }
                if CsvDataExplorerEngine.inspect(data: decoded, filename: item.filename) != nil { resolvedData = decoded }
            }
        } catch {
            if !isDemoActive { errorMessage = lf("csv_explorer.error.load_failed", error.localizedDescription); isLoading = false; return }
        }
        if resolvedData == nil && isDemoActive {
            resolvedData = CsvDataExplorerEngine.makeDemoCsv(); resolvedDemo = true
        }
        guard let data = resolvedData,
              let parsed = CsvDataExplorerEngine.inspect(
                  data: data, filename: item.filename,
                  delimiterOverride: delimiterMode.overrideDelimiter, isDemoSample: resolvedDemo
              ) else {
            errorMessage = l("csv_explorer.error.invalid_csv"); isLoading = false; return
        }
        rawData = data; report = parsed
        aiLanguage = CsvAiLanguageOption.defaultFor(settingsTarget: store.settings.ai.targetLanguage, localeCode: localeCode)
        resetAiAnalystState()
        isLoading = false
    }

    private func reparseWithDelimiter(_ delimiter: CsvDelimiter?) {
        guard let data = rawData else { return }
        if let parsed = CsvDataExplorerEngine.inspect(
            data: data, filename: item.filename, delimiterOverride: delimiter, isDemoSample: report?.isDemoSample ?? false
        ) {
            report = parsed; sortOrder = nil; hiddenColumns.removeAll()
            resetAiAnalystState()
        }
    }

    private func resetAiAnalystState() {
        aiBrief = nil; aiBriefFromCache = false; aiBriefError = nil
        headerTranslations = []; headersFromCache = false; headersError = nil
        aiQaTurns = []; aiAskError = nil
    }

    func l(_ key: String) -> String { CsvDataExplorerL10n.string(key, localeCode: localeCode) }
    func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: CsvDataExplorerL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
