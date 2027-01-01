import AppKit
import PlumeModels
import PlumeAppCore
import PlumeAttachmentsKit
import SwiftUI
import UniformTypeIdentifiers

private struct DiffComparisonTaskKey: Equatable {
    let olderId: String?
    let newerId: String?
    let retryNonce: Int
}

package struct AttachmentVersionDiffSheetView: View {
    @Bindable package var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var sourceAttachments: [IndexedAttachmentItem]
    @State private var selectedPairId: String? = nil
    @State private var manualOlderId: String? = nil
    @State private var manualNewerId: String? = nil
    @State private var diffMode: AttachmentDiffMode = .sideBySide
    @State private var onlyChanges: Bool = false
    @State private var activeHunkCursor: Int = 0

    @State private var textCache: [String: String] = [:]
    @State private var currentReport: AttachmentDiffReport? = nil
    @State private var isLoadingAttachments: Bool = false
    @State private var isLoadingDiff: Bool = false
    @State private var loadErrorMessage: String? = nil
    @State private var retryNonce: Int = 0

    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError: Bool = false

    package init(store: AppStore) {
        self.store = store
        _sourceAttachments = State(initialValue: store.indexedAttachments)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    private var demoItems: [IndexedAttachmentItem] {
        guard isDemoActive else { return [] }
        return AttachmentVersionDiffEngine.demoPairs().flatMap { [$0.older, $0.newer] }
    }

    private var comparableItems: [IndexedAttachmentItem] {
        var seen = Set<String>()
        var combined: [IndexedAttachmentItem] = []
        for item in demoItems + sourceAttachments {
            guard AttachmentVersionDiffEngine.isComparable(item), seen.insert(item.id).inserted else { continue }
            combined.append(item)
        }
        return combined.sorted { lhs, rhs in
            lhs.messageDateTs != rhs.messageDateTs
                ? lhs.messageDateTs > rhs.messageDateTs
                : lhs.filename.localizedStandardCompare(rhs.filename) == .orderedAscending
        }
    }

    private var detectedPairs: [AttachmentVersionPair] {
        let basePairs = AttachmentVersionDiffEngine.detectVersionPairs(from: sourceAttachments)
        guard isDemoActive else { return basePairs }
        var seen = Set<String>()
        return (AttachmentVersionDiffEngine.demoPairs() + basePairs).filter { seen.insert($0.id).inserted }
    }

    private var activeOlder: IndexedAttachmentItem? {
        manualOlderId.flatMap { id in comparableItems.first(where: { $0.id == id }) }
    }

    private var activeNewer: IndexedAttachmentItem? {
        manualNewerId.flatMap { id in comparableItems.first(where: { $0.id == id }) }
    }

    private var isCsvAvailable: Bool {
        guard let older = activeOlder, let newer = activeNewer else { return false }
        return AttachmentVersionDiffEngine.isTabularItem(older) && AttachmentVersionDiffEngine.isTabularItem(newer)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 0) {
                sidebarColumn.frame(width: 230)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                comparisonColumn
            }
        }
        .frame(width: 940, height: 640)
        .background(palette.canvasDetail)
        .task(id: store.isConnected) {
            await loadAllAttachments()
            selectInitialPairIfNeeded()
        }
        .onAppear { selectInitialPairIfNeeded() }
        .task(id: DiffComparisonTaskKey(olderId: activeOlder?.id, newerId: activeNewer?.id, retryNonce: retryNonce)) {
            await computeSelectedDiff()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "arrow.left.arrow.right.square")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("diff.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if isDemoActive {
                        Text(l("diff.sheet.demo_badge"))
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
                            .foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentWarningSoft))
                    }
                }
                Text(l("diff.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)
            if isLoadingAttachments { ProgressView().controlSize(.small) }

            Button(l("diff.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Left Sidebar (230pt)

    private var sidebarColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                Text(l("diff.sidebar.detected_section"))
                    .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary).textCase(.uppercase)

                if detectedPairs.isEmpty {
                    Text(l("diff.sidebar.detected_empty"))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(spacing: 6) {
                        ForEach(detectedPairs) { pair in detectedPairCard(pair) }
                    }
                }

                Divider().overlay(palette.borderSubtle)

                Text(l("diff.sidebar.manual_section"))
                    .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary).textCase(.uppercase)

                if comparableItems.isEmpty {
                    Text(l("diff.sidebar.no_comparable"))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    manualSelectionControls
                }
            }
            .padding(PlumeMetrics.space3)
        }
        .background(palette.canvasList)
    }

    private func detectedPairCard(_ pair: AttachmentVersionPair) -> some View {
        let isSelected = selectedPairId == pair.id
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let pct = Int64((pair.confidence * 100).rounded())

        return Button { selectPair(pair) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(pair.baseStem).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(".\(pair.fileExtension)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 5).padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                }
                Text(pair.older.filename).plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary).lineLimit(1).truncationMode(.middle)
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.accentSuccess)
                    Text(pair.newer.filename).plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.middle)
                }
                HStack(spacing: 6) {
                    Text(lf("diff.sidebar.confidence_pct", pct)).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.inkTertiary)
                    if pair.isSameSender {
                        Text("·").foregroundStyle(palette.inkTertiary)
                        Text(l("diff.sidebar.same_sender")).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.inkTertiary).lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(shape.fill(isSelected ? palette.surfaceSelection : palette.surfaceCard))
            .overlay(shape.strokeBorder(isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    private var manualSelectionControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            manualItemPicker(labelKey: "diff.sidebar.older_label", selection: $manualOlderId)
            HStack {
                Spacer()
                Button { swapOlderAndNewer() } label: {
                    Label(l("diff.sidebar.swap_button"), systemImage: "arrow.up.arrow.down")
                        .plumeFont(PlumeTypography.timestamp).lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(activeOlder == nil || activeNewer == nil)
                Spacer()
            }
            manualItemPicker(labelKey: "diff.sidebar.newer_label", selection: $manualNewerId)
        }
    }

    private func manualItemPicker(labelKey: String, selection: Binding<String?>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(l(labelKey)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            Picker("", selection: Binding(
                get: { selection.wrappedValue ?? "" },
                set: { newId in
                    selection.wrappedValue = newId.isEmpty ? nil : newId
                    syncDetectedPairHighlight()
                }
            )) {
                ForEach(comparableItems) { item in Text(item.filename).tag(item.id) }
            }
            .labelsHidden().controlSize(.small).frame(maxWidth: .infinity)
        }
    }

    // MARK: - Right Comparison Column

    private var comparisonColumn: some View {
        VStack(spacing: 0) {
            kpiAndModeToolbar
            Divider().overlay(palette.borderSubtle)
            sourceEmailsAndExportBar
            Divider().overlay(palette.borderSubtle)
            if let feedbackMessage {
                feedbackBanner(feedbackMessage, isError: feedbackIsError)
                Divider().overlay(palette.borderSubtle)
            }
            comparisonBody
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var kpiAndModeToolbar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let report = currentReport {
                let pct = Int64((report.stats.similarityRatio * 100).rounded())
                Text(lf("diff.kpi.similarity", pct))
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8).padding(.vertical, 3.5)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                    .monospacedDigit().fixedSize(horizontal: true, vertical: false)

                statBadge(lf("diff.kpi.added", Int64(report.stats.addedLines)), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                statBadge(lf("diff.kpi.removed", Int64(report.stats.removedLines)), fg: palette.accentDanger, bg: palette.accentDangerSoft)
                statBadge(lf("diff.kpi.modified", Int64(report.stats.modifiedLines)), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                if report.stats.usedFallback { statBadge(l("diff.kpi.fallback_badge"), fg: palette.inkSecondary, bg: palette.surfaceSubtle) }
                if report.truncated { statBadge(l("diff.kpi.truncated_badge"), fg: palette.accentWarning, bg: palette.accentWarningSoft) }
            }
            Spacer(minLength: PlumeMetrics.space1)
            if diffMode != .table {
                Toggle(isOn: $onlyChanges) { Text(l("diff.toolbar.only_changes")).plumeFont(PlumeTypography.caption).lineLimit(1) }
                    .toggleStyle(.checkbox).controlSize(.small).fixedSize(horizontal: true, vertical: false)
            }
            modeSwitcher
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard)
    }

    private var modeSwitcher: some View {
        HStack(spacing: 3) {
            modeButton(.unified, labelKey: "diff.mode.unified")
            modeButton(.sideBySide, labelKey: "diff.mode.side_by_side")
            modeButton(.table, labelKey: "diff.mode.table")
                .disabled(!isCsvAvailable)
                .help(isCsvAvailable ? "" : l("diff.mode.table_unavailable_help"))
        }
        .padding(2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func modeButton(_ mode: AttachmentDiffMode, labelKey: String) -> some View {
        let isActive = diffMode == mode
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { diffMode = mode }
        } label: {
            Text(l(labelKey)).plumeFont(PlumeTypography.caption).fontWeight(isActive ? .semibold : .medium)
                .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary).lineLimit(1)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(isActive ? palette.surfaceCardElevated : Color.clear))
        }
        .buttonStyle(.plain).focusEffectDisabled().fixedSize(horizontal: true, vertical: false)
    }

    private var sourceEmailsAndExportBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let older = activeOlder { openSourceEmailButton(item: older, labelKey: "diff.toolbar.open_older_email", color: palette.inkSecondary) }
            if activeOlder != nil && activeNewer != nil {
                Image(systemName: "arrow.right").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }
            if let newer = activeNewer { openSourceEmailButton(item: newer, labelKey: "diff.toolbar.open_newer_email", color: palette.inkPrimary) }
            Spacer(minLength: PlumeMetrics.space1)
            if let report = currentReport {
                Button { copyMarkdown(report: report) } label: { Label(l("diff.toolbar.copy_markdown"), systemImage: "doc.on.doc").lineLimit(1) }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).fixedSize(horizontal: true, vertical: false)
                Button { exportMarkdown(report: report) } label: { Label(l("diff.toolbar.export_markdown"), systemImage: "square.and.arrow.up").lineLimit(1) }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 6).background(palette.canvasDetail)
    }

    private func openSourceEmailButton(item: IndexedAttachmentItem, labelKey: String, color: Color) -> some View {
        Button {
            dismiss()
            store.openMessageInInbox(id: item.messageId)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "envelope.open").font(.system(size: 10))
                Text("\(l(labelKey)): \(item.filename)").lineLimit(1).truncationMode(.middle)
            }
            .plumeFont(PlumeTypography.timestamp).foregroundStyle(color)
        }
        .buttonStyle(.plain).help(l("diff.toolbar.open_email_help")).frame(maxWidth: 190, alignment: .leading)
    }

    @ViewBuilder
    private var comparisonBody: some View {
        if activeOlder == nil || activeNewer == nil {
            AttachmentsHubEmptyState(icon: "arrow.left.arrow.right.square", title: l("diff.body.no_pair_title"), subtitle: l("diff.body.no_pair_subtitle"))
        } else if isLoadingDiff {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("diff.body.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let loadErrorMessage {
            VStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "exclamationmark.triangle").font(.system(size: 26, weight: .medium)).foregroundStyle(palette.accentWarning)
                Text(lf("diff.body.load_failed", loadErrorMessage)).plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 360)
                Button(l("diff.body.retry")) { retryNonce += 1 }.buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report = currentReport {
            ScrollViewReader { proxy in
                VStack(spacing: 0) {
                    if diffMode != .table {
                        hunkNavigationStrip(report: report, proxy: proxy)
                        Divider().overlay(palette.borderSubtle)
                    }
                    switch diffMode {
                    case .unified: lineDiffScrollView(report: report, sideBySide: false)
                    case .sideBySide: lineDiffScrollView(report: report, sideBySide: true)
                    case .table: csvTableDiffView(report: report)
                    }
                }
            }
        }
    }

    private func hunkNavigationStrip(report: AttachmentDiffReport, proxy: ScrollViewProxy) -> some View {
        let hunks = report.stats.hunkIndices
        let total = hunks.count
        let clampedCursor = total == 0 ? 0 : min(max(0, activeHunkCursor), total - 1)
        return HStack(spacing: PlumeMetrics.space2) {
            Text(total == 0 ? l("diff.kpi.no_hunks") : lf("diff.kpi.hunk_counter", Int64(clampedCursor + 1), Int64(total)))
                .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).monospacedDigit()
            Button { jumpHunk(delta: -1, hunks: hunks, proxy: proxy) } label: {
                Image(systemName: "chevron.up").font(.system(size: 10.5, weight: .semibold))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(total == 0).help(l("diff.toolbar.prev_change"))
            Button { jumpHunk(delta: 1, hunks: hunks, proxy: proxy) } label: {
                Image(systemName: "chevron.down").font(.system(size: 10.5, weight: .semibold))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(total == 0).help(l("diff.toolbar.next_change"))
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 5).background(palette.surfaceSubtle.opacity(0.6))
    }

    // MARK: - Unified & Side-by-Side Line Diff

    @ViewBuilder
    private func lineDiffScrollView(report: AttachmentDiffReport, sideBySide: Bool) -> some View {
        let displayRows = buildDisplayRows(from: report.lines)
        if report.lines.isEmpty || (onlyChanges && report.stats.totalChangedLines == 0) {
            AttachmentsHubEmptyState(icon: "checkmark.circle", title: l("diff.body.identical_title"), subtitle: l("diff.body.identical_subtitle"))
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(displayRows) { entry in
                        switch entry {
                        case .collapsed(let id, let count):
                            Text(lf("diff.body.unchanged_collapsed", Int64(count)))
                                .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                                .frame(maxWidth: .infinity).padding(.vertical, 4).background(palette.surfaceSubtle.opacity(0.7)).id(id)
                        case .line(let line):
                            let active = isActiveHunkLine(line.id, in: report)
                            if sideBySide {
                                sideBySideRow(line, isHighlightedHunk: active).id("diff-line-\(line.id)")
                            } else {
                                unifiedLineRow(line, isHighlightedHunk: active).id("diff-line-\(line.id)")
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func unifiedLineRow(_ line: AttachmentDiffLine, isHighlightedHunk: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Text(line.oldLineNumber.map(String.init) ?? "").font(.system(size: 11, design: .monospaced))
                .foregroundStyle(palette.inkTertiary).frame(width: 38, alignment: .trailing).padding(.trailing, 4)
            Text(line.newLineNumber.map(String.init) ?? "").font(.system(size: 11, design: .monospaced))
                .foregroundStyle(palette.inkTertiary).frame(width: 38, alignment: .trailing).padding(.trailing, 6)
            Text(gutterSymbol(for: line.kind)).font(.system(size: 11.5, weight: .bold, design: .monospaced))
                .foregroundStyle(gutterColor(for: line.kind)).frame(width: 16, alignment: .center)
            VStack(alignment: .leading, spacing: 2) {
                if line.kind == .modified, let segments = line.inlineSegments {
                    Text(attributedInlineText(segments: segments, side: .oldOnly))
                        .font(.system(size: 12, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    Text(attributedInlineText(segments: segments, side: .newOnly))
                        .font(.system(size: 12, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(line.kind == .removed ? line.oldText : line.newText)
                        .font(.system(size: 12, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 6).padding(.vertical, 3)
        }
        .background(rowBackground(for: line.kind))
        .overlay(alignment: .leading) {
            if isHighlightedHunk { Rectangle().fill(palette.accentPrimary).frame(width: 3) }
        }
    }

    private func sideBySideRow(_ line: AttachmentDiffLine, isHighlightedHunk: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            sideBySideCell(lineNumber: line.oldLineNumber, line: line, side: .oldOnly, bg: leftCellBackground(for: line.kind))
            Rectangle().fill(palette.borderSubtle).frame(width: 1)
            sideBySideCell(lineNumber: line.newLineNumber, line: line, side: .newOnly, bg: rightCellBackground(for: line.kind))
        }
        .overlay(alignment: .leading) {
            if isHighlightedHunk { Rectangle().fill(palette.accentPrimary).frame(width: 3) }
        }
    }

    private func sideBySideCell(lineNumber: Int?, line: AttachmentDiffLine, side: InlineSide, bg: Color) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(lineNumber.map(String.init) ?? "").font(.system(size: 11, design: .monospaced))
                .foregroundStyle(palette.inkTertiary).frame(width: 34, alignment: .trailing)
            Group {
                if line.kind == .modified, let segments = line.inlineSegments {
                    Text(attributedInlineText(segments: segments, side: side))
                } else if (side == .oldOnly && line.kind == .added) || (side == .newOnly && line.kind == .removed) {
                    Text("")
                } else {
                    Text(side == .oldOnly ? line.oldText : line.newText).foregroundStyle(palette.inkPrimary)
                }
            }
            .font(.system(size: 12, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 6).padding(.vertical, 3).frame(maxWidth: .infinity, alignment: .leading).background(bg)
    }

    private func csvTableDiffView(report: AttachmentDiffReport) -> some View {
        Group {
            if report.csvChanges.isEmpty {
                AttachmentsHubEmptyState(icon: "tablecells", title: l("diff.csv.empty_title"), subtitle: l("diff.csv.empty_subtitle"))
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Text(l("diff.csv.col_row")).frame(width: 44, alignment: .trailing)
                        Text(l("diff.csv.col_header")).frame(width: 120, alignment: .leading)
                        Text(l("diff.csv.col_status")).frame(width: 72, alignment: .leading)
                        Text(l("diff.csv.col_old")).frame(maxWidth: .infinity, alignment: .leading)
                        Text(l("diff.csv.col_new")).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 7).background(palette.surfaceSubtle)
                    Divider().overlay(palette.borderSubtle)
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(report.csvChanges) { cell in
                                HStack(alignment: .top, spacing: 8) {
                                    Text("\(cell.rowIndex)").font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(palette.inkTertiary).frame(width: 44, alignment: .trailing)
                                    Text(cell.columnHeader).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                                        .foregroundStyle(palette.inkPrimary).frame(width: 120, alignment: .leading).lineLimit(2)
                                    csvStatusBadge(cell.status).frame(width: 72, alignment: .leading)
                                    csvValueCell(cell.oldValue, highlight: cell.status == .added ? .clear : palette.accentDanger.opacity(palette.isDark ? 0.14 : 0.09))
                                    csvValueCell(cell.newValue, highlight: cell.status == .removed ? .clear : palette.accentSuccess.opacity(palette.isDark ? 0.14 : 0.09))
                                }
                                .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 6)
                                Divider().overlay(palette.borderSubtle)
                            }
                        }
                    }
                }
            }
        }
    }

    private func csvValueCell(_ value: String, highlight: Color) -> some View {
        Text(value.isEmpty ? "—" : value)
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(value.isEmpty ? palette.inkTertiary : palette.inkPrimary)
            .textSelection(.enabled)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(highlight)
    }

    // MARK: - Helpers & Loading

    private enum DisplayRow: Identifiable {
        case line(AttachmentDiffLine)
        case collapsed(id: String, count: Int)
        var id: String {
            switch self {
            case .line(let line): "line-\(line.id)"
            case .collapsed(let id, _): id
            }
        }
    }

    private func buildDisplayRows(from lines: [AttachmentDiffLine]) -> [DisplayRow] {
        guard onlyChanges else { return lines.map { .line($0) } }
        var rows: [DisplayRow] = []
        var skipped = 0
        for (idx, line) in lines.enumerated() {
            if line.isChanged {
                if skipped > 0 { rows.append(.collapsed(id: "collapsed-\(idx)", count: skipped)); skipped = 0 }
                rows.append(.line(line))
            } else { skipped += 1 }
        }
        if skipped > 0 && !rows.isEmpty { rows.append(.collapsed(id: "collapsed-end", count: skipped)) }
        return rows
    }

    private enum InlineSide { case oldOnly, newOnly }

    private func attributedInlineText(segments: [AttachmentInlineDiffSpan], side: InlineSide) -> AttributedString {
        var result = AttributedString()
        for span in segments {
            switch (side, span.kind) {
            case (.oldOnly, .added), (.newOnly, .removed): continue
            default:
                var part = AttributedString(span.text)
                part.foregroundColor = palette.inkPrimary
                if side == .oldOnly && span.kind == .removed {
                    part.backgroundColor = palette.accentDanger.opacity(palette.isDark ? 0.34 : 0.24)
                    part.strikethroughStyle = .single
                } else if side == .newOnly && span.kind == .added {
                    part.backgroundColor = palette.accentSuccess.opacity(palette.isDark ? 0.34 : 0.24)
                }
                result.append(part)
            }
        }
        return result
    }

    private func selectInitialPairIfNeeded() {
        guard manualOlderId == nil, manualNewerId == nil else { return }
        if let first = detectedPairs.first { selectPair(first) }
        else if comparableItems.count >= 2 { manualOlderId = comparableItems[1].id; manualNewerId = comparableItems[0].id }
    }

    private func selectPair(_ pair: AttachmentVersionPair) {
        selectedPairId = pair.id
        manualOlderId = pair.older.id
        manualNewerId = pair.newer.id
        if (!AttachmentVersionDiffEngine.isTabularItem(pair.older) || !AttachmentVersionDiffEngine.isTabularItem(pair.newer)) && diffMode == .table {
            diffMode = .sideBySide
        }
    }

    private func swapOlderAndNewer() {
        (manualOlderId, manualNewerId) = (manualNewerId, manualOlderId)
        syncDetectedPairHighlight()
    }

    private func syncDetectedPairHighlight() {
        selectedPairId = detectedPairs.first(where: { $0.older.id == manualOlderId && $0.newer.id == manualNewerId })?.id
        if !isCsvAvailable && diffMode == .table { diffMode = .sideBySide }
    }

    private func jumpHunk(delta: Int, hunks: [Int], proxy: ScrollViewProxy) {
        guard !hunks.isEmpty else { return }
        activeHunkCursor = (activeHunkCursor + delta + hunks.count) % hunks.count
        let targetLineId = hunks[activeHunkCursor]
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            proxy.scrollTo("diff-line-\(targetLineId)", anchor: .center)
        }
    }

    private func isActiveHunkLine(_ lineId: Int, in report: AttachmentDiffReport) -> Bool {
        let hunks = report.stats.hunkIndices
        guard !hunks.isEmpty else { return false }
        return hunks[min(max(0, activeHunkCursor), hunks.count - 1)] == lineId
    }

    private func loadAllAttachments() async {
        guard store.isConnected else { sourceAttachments = store.indexedAttachments; return }
        isLoadingAttachments = true
        defer { isLoadingAttachments = false }
        let client = store.client, accountFilter = store.attachmentAccountFilter
        do {
            var all: [IndexedAttachmentItem] = []
            var offset = 0
            for _ in 0..<25 {
                let page = try await client.listAttachments(category: .all, accountId: accountFilter, query: "", limit: 200, offset: offset)
                all.append(contentsOf: page)
                if page.count < 200 { break }
                offset += 200
            }
            if !Task.isCancelled { sourceAttachments = all }
        } catch {
            if !Task.isCancelled { sourceAttachments = store.indexedAttachments }
        }
    }

    private func computeSelectedDiff() async {
        guard let older = activeOlder, let newer = activeNewer else {
            currentReport = nil; loadErrorMessage = nil; isLoadingDiff = false; return
        }
        isLoadingDiff = true; loadErrorMessage = nil; activeHunkCursor = 0
        do {
            async let olderTextTask = resolveText(for: older)
            async let newerTextTask = resolveText(for: newer)
            let (oldText, newText) = try await (olderTextTask, newerTextTask)
            guard !Task.isCancelled else { return }
            let oldName = older.filename, newName = newer.filename
            let computed = await Task.detached(priority: .userInitiated) {
                AttachmentVersionDiffEngine.computeDiff(oldText: oldText, newText: newText, oldName: oldName, newName: newName)
            }.value
            guard !Task.isCancelled else { return }
            currentReport = computed
            if !computed.isCsvModeAvailable && diffMode == .table { diffMode = .sideBySide }
            isLoadingDiff = false
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            currentReport = nil; loadErrorMessage = error.localizedDescription; isLoadingDiff = false
        }
    }

    private func resolveText(for item: IndexedAttachmentItem) async throws -> String {
        if let cached = textCache[item.id] { return cached }
        if isDemoActive, let demo = AttachmentVersionDiffEngine.demoText(for: item) {
            textCache[item.id] = demo; return demo
        }
        if let record = store.attachmentContentRecord(for: item.id), record.status == .indexed, !record.extractedText.isEmpty {
            textCache[item.id] = record.extractedText; return record.extractedText
        }
        let download = try await store.client.downloadAttachment(messageId: item.messageId, partId: item.partId)
        try Task.checkCancellation()
        guard let data = Data(base64Encoded: download.dataBase64, options: .ignoreUnknownCharacters) else {
            throw NSError(domain: "AttachmentVersionDiff", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid attachment base64 payload."])
        }
        let filename = item.filename, contentType = item.contentType
        let extraction = await Task.detached(priority: .userInitiated) {
            AttachmentContentExtractor.extract(data: data, filename: filename, contentType: contentType)
        }.value
        try Task.checkCancellation()
        textCache[item.id] = extraction.text
        return extraction.text
    }

    private func copyMarkdown(report: AttachmentDiffReport) {
        guard let older = activeOlder, let newer = activeNewer else { return }
        let markdown = AttachmentVersionDiffEngine.exportMarkdownReport(older: older, newer: newer, report: report, localeCode: localeCode)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(markdown, forType: .string)
        feedbackMessage = l("diff.feedback.copied_markdown"); feedbackIsError = false
    }

    private func exportMarkdown(report: AttachmentDiffReport) {
        guard let older = activeOlder, let newer = activeNewer else { return }
        let panel = NSSavePanel()
        panel.title = l("diff.export.panel_title"); panel.canCreateDirectories = true
        panel.allowedContentTypes = [.plainText]; panel.nameFieldStringValue = l("diff.export.default_filename")
        guard panel.runModal() == .OK, let destURL = panel.url else { return }
        let markdown = AttachmentVersionDiffEngine.exportMarkdownReport(older: older, newer: newer, report: report, localeCode: localeCode)
        do {
            try Data(markdown.utf8).write(to: destURL, options: .atomic)
            feedbackMessage = lf("diff.feedback.exported_markdown", destURL.lastPathComponent); feedbackIsError = false
        } catch {
            feedbackMessage = lf("diff.feedback.export_failed", error.localizedDescription); feedbackIsError = true
        }
    }

    // MARK: - Styling Helpers

    private func statBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 6).padding(.vertical, 3).background(Capsule().fill(bg))
            .monospacedDigit().fixedSize(horizontal: true, vertical: false)
    }

    private func csvStatusBadge(_ status: AttachmentCsvCellStatus) -> some View {
        let (fg, bg): (Color, Color) = switch status {
        case .added: (palette.accentSuccess, palette.accentSuccessSoft)
        case .removed: (palette.accentDanger, palette.accentDangerSoft)
        case .modified: (palette.accentWarning, palette.accentWarningSoft)
        }
        return Text(l("diff.csv.status.\(status.rawValue)")).font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(fg).padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(bg))
    }

    private func feedbackBanner(_ message: String, isError: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 11.5)).foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(1)
            Spacer()
            Button { feedbackMessage = nil } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 6)
        .background(isError ? palette.accentDangerSoft : palette.accentSuccessSoft)
    }

    private func gutterSymbol(for kind: AttachmentDiffLineKind) -> String {
        switch kind { case .unchanged: " "; case .added: "+"; case .removed: "-"; case .modified: "~" }
    }
    private func gutterColor(for kind: AttachmentDiffLineKind) -> Color {
        switch kind { case .unchanged: palette.inkTertiary; case .added: palette.accentSuccess; case .removed: palette.accentDanger; case .modified: palette.accentWarning }
    }
    private func rowBackground(for kind: AttachmentDiffLineKind) -> Color {
        switch kind {
        case .unchanged: .clear
        case .added: palette.accentSuccess.opacity(palette.isDark ? 0.14 : 0.09)
        case .removed: palette.accentDanger.opacity(palette.isDark ? 0.14 : 0.09)
        case .modified: palette.accentWarning.opacity(palette.isDark ? 0.11 : 0.07)
        }
    }
    private func leftCellBackground(for kind: AttachmentDiffLineKind) -> Color {
        switch kind {
        case .removed: palette.accentDanger.opacity(palette.isDark ? 0.14 : 0.09)
        case .modified: palette.accentWarning.opacity(palette.isDark ? 0.10 : 0.06)
        case .added: palette.surfaceSubtle.opacity(0.45); case .unchanged: .clear
        }
    }
    private func rightCellBackground(for kind: AttachmentDiffLineKind) -> Color {
        switch kind {
        case .added: palette.accentSuccess.opacity(palette.isDark ? 0.14 : 0.09)
        case .modified: palette.accentWarning.opacity(palette.isDark ? 0.10 : 0.06)
        case .removed: palette.surfaceSubtle.opacity(0.45); case .unchanged: .clear
        }
    }
    private func l(_ key: String) -> String { AttachmentVersionDiffL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: AttachmentVersionDiffL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
