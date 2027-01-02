import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI

private struct RevisionHydrationKey: Equatable {
    let baseId: String?
    let targetId: String?
    let viewingDemo: Bool
}

struct EmailRevisionDiffSheetView: View {
    @Bindable var store: AppStore
    let currentMessageId: String

    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var baseMessageId: String? = nil
    @State var targetMessageId: String? = nil
    @State var isViewingDemoPair: Bool = false

    @State private var viewMode: EmailDiffViewMode = .unified
    @State var stripQuotes: Bool = true
    @State var expandAllContext: Bool = false
    @State var activeHunkCursor: Int = 0

    @State var detailCache: [String: MessageDetail] = [:]
    @State private var isHydratingBodies: Bool = false
    @State private var didCopyReport: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    @State var isAiRedlineExpanded: Bool = false
    @State var aiRedlineReport: EmailRevisionAiReport? = nil
    @State var aiRedlineLoading: Bool = false
    @State var aiRedlineError: String? = nil
    @State var aiRedlineTargetLang: TranslationTargetLanguage = .zhHans
    @State var aiRedlineFilterSeverity: EmailRevisionRiskSeverity? = nil
    @State var didCopyAiMemo: Bool = false
    @State var showCounterDraftSheet: Bool = false
    @State var aiRedlineTask: Task<Void, Never>? = nil
    @State var aiMemoCopyTask: Task<Void, Never>? = nil
    @State var pendingScrollToHunkLineId: Int? = nil

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    private var candidates: [MessageSummary] {
        EmailRevisionDiffEngine.candidateMessages(
            currentId: currentMessageId,
            threadMessages: store.threadMessages,
            mailboxMessages: store.messages
        )
    }

    private var demoPair: (base: EmailDiffInput, target: EmailDiffInput) {
        EmailRevisionDiffEngine.buildDemoPair(localeCode: localeCode)
    }

    var resolvedBaseInput: EmailDiffInput? {
        if isViewingDemoPair { return demoPair.base }
        guard let id = baseMessageId, let summary = candidates.first(where: { $0.id == id }) else { return nil }
        return EmailDiffInput(summary: summary, detail: resolvedDetail(for: id))
    }

    var resolvedTargetInput: EmailDiffInput? {
        if isViewingDemoPair { return demoPair.target }
        guard let id = targetMessageId, let summary = candidates.first(where: { $0.id == id }) else { return nil }
        return EmailDiffInput(summary: summary, detail: resolvedDetail(for: id))
    }

    var diffResult: EmailDiffResult? {
        guard let base = resolvedBaseInput, let target = resolvedTargetInput else { return nil }
        return EmailRevisionDiffEngine.diffLines(
            base: base,
            target: target,
            stripQuotes: stripQuotes,
            contextLines: expandAllContext ? 10_000 : 2
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            sourceSelectionBar
            Divider().overlay(palette.borderSubtle)
            toolbarBar
            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 0) {
                diffBodyContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if isAiRedlineExpanded {
                    Rectangle().fill(palette.borderSubtle).frame(width: 1)
                    aiRedlineDrawerSlot
                        .frame(width: 356)
                        .transition(PlumeMotion.revealTransition(edge: .trailing, reduceMotion: reduceMotion))
                }
            }
        }
        .frame(width: 840, height: 590)
        .background(palette.canvasDetail)
        .onAppear {
            aiRedlineTargetLang = TranslationTargetLanguage.from(code: store.effectiveLocaleCode)
            initializePairSelectionIfNeeded()
        }
        .onDisappear {
            copyResetTask?.cancel(); copyResetTask = nil
            aiRedlineTask?.cancel(); aiRedlineTask = nil
            aiMemoCopyTask?.cancel(); aiMemoCopyTask = nil
        }
        .task(id: RevisionHydrationKey(baseId: baseMessageId, targetId: targetMessageId, viewingDemo: isViewingDemoPair)) {
            await hydrateSelectedBodies()
        }
        .task(id: aiRedlineReloadSignature) {
            await handleAiRedlineContextChange()
        }
        .sheet(isPresented: $showCounterDraftSheet) {
            aiCounterDraftSheetContent
        }
        .onChange(of: stripQuotes) { _, _ in resetCursorAndContext() }
        .onChange(of: baseMessageId) { _, _ in resetCursorAndContext() }
        .onChange(of: targetMessageId) { _, _ in resetCursorAndContext() }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("email_diff.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if isViewingDemoPair {
                        Text(l("email_diff.sheet.demo_badge"))
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentWarningSoft))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                Text(l("email_diff.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)
            if let stats = diffResult?.stats { statsPillsRow(stats) }

            Button { dismiss() } label: {
                Text(l("email_diff.sheet.close"))
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false).keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasDetail)
    }

    @ViewBuilder
    private func statsPillsRow(_ stats: EmailDiffStats) -> some View {
        let similarityPct = Int64((stats.similarityRatio * 100).rounded())
        HStack(spacing: 5) {
            statCapsule(lf("email_diff.stats.added", Int64(stats.addedLines)), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            statCapsule(lf("email_diff.stats.removed", Int64(stats.removedLines)), fg: palette.accentDanger, bg: palette.accentDangerSoft)
            statCapsule(lf("email_diff.stats.modified", Int64(stats.modifiedLines)), fg: palette.accentWarning, bg: palette.accentWarningSoft)
            statCapsule(lf("email_diff.stats.similarity", similarityPct), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            if stats.truncated {
                statCapsule(lf("email_diff.stats.truncated", Int64(EmailRevisionDiffEngine.maxDiffLines)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }
        }
    }

    private func statCapsule(_ title: String, fg: Color, bg: Color) -> some View {
        Text(title)
            .font(.system(size: 10.5, weight: .semibold, design: .rounded)).monospacedDigit()
            .foregroundStyle(fg).padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Source Selection Bar

    private var sourceSelectionBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if isViewingDemoPair {
                demoSourceSummaryChip(labelKey: "email_diff.source.base_label", input: demoPair.base, tint: palette.accentDanger)
                swapButton
                demoSourceSummaryChip(labelKey: "email_diff.source.compare_label", input: demoPair.target, tint: palette.accentSuccess)
            } else {
                messagePicker(labelKey: "email_diff.source.base_label", selection: $baseMessageId, tint: palette.accentDanger)
                swapButton
                messagePicker(labelKey: "email_diff.source.compare_label", selection: $targetMessageId, tint: palette.accentSuccess)
            }

            if isDemoActive || candidates.count < 2 {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        if isViewingDemoPair && candidates.count >= 2 {
                            isViewingDemoPair = false
                            initializePairSelectionIfNeeded(force: true)
                        } else {
                            isViewingDemoPair.toggle()
                        }
                        resetCursorAndContext()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isViewingDemoPair && candidates.count >= 2 ? "arrow.uturn.backward" : "sparkles")
                            .font(.system(size: 10, weight: .semibold))
                        Text(l("email_diff.source.demo_sample")).plumeFont(PlumeTypography.caption).fontWeight(.medium).lineLimit(1)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: isViewingDemoPair ? .primary : .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false).help(l("email_diff.source.demo_sample_help"))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2).background(palette.surfaceCard)
    }

    private var swapButton: some View {
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if !isViewingDemoPair { (baseMessageId, targetMessageId) = (targetMessageId, baseMessageId) }
                activeHunkCursor = 0
            }
        } label: {
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isViewingDemoPair ? palette.inkTertiary.opacity(0.45) : palette.inkPrimary)
                .frame(width: 26, height: 24)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
        .disabled(isViewingDemoPair || baseMessageId == nil || targetMessageId == nil)
        .help(l("email_diff.source.swap_help")).accessibilityLabel(l("email_diff.source.swap_help"))
    }

    private func messagePicker(labelKey: String, selection: Binding<String?>, tint: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text(l(labelKey)).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary).fixedSize()
            Picker(l(labelKey), selection: selection) {
                ForEach(candidates) { msg in Text(pickerRowLabel(for: msg)).tag(Optional(msg.id)) }
            }
            .labelsHidden().controlSize(.small).frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.75)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func demoSourceSummaryChip(labelKey: String, input: EmailDiffInput, tint: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text(l(labelKey)).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
            Text("\(input.senderDisplay) · \(input.subject)")
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.75)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Toolbar

    private var toolbarBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            modeSegmentedControl

            Toggle(isOn: $stripQuotes) {
                Text(l("email_diff.toolbar.strip_quotes")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(1)
            }
            .toggleStyle(.checkbox).controlSize(.small).fixedSize(horizontal: true, vertical: false)
            .help(l("email_diff.toolbar.strip_quotes_help"))

            if (resolvedBaseInput?.usedSnippetFallback == true) || (resolvedTargetInput?.usedSnippetFallback == true) {
                Text(l("email_diff.source.fallback_snippet")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space1)
            if isHydratingBodies { ProgressView().controlSize(.small) }
            aiRedlineToolbarButton
            copyReportButton
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 7).background(palette.canvasDetail)
    }

    private var modeSegmentedControl: some View {
        HStack(spacing: 3) {
            ForEach(EmailDiffViewMode.allCases) { mode in
                let isActive = viewMode == mode
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { viewMode = mode }
                } label: {
                    Text(mode.label(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption).fontWeight(isActive ? .semibold : .medium)
                        .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary).lineLimit(1)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(isActive ? palette.surfaceCardElevated : Color.clear))
                }
                .buttonStyle(.plain).focusEffectDisabled().fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private var copyReportButton: some View {
        let title = l(didCopyReport ? "email_diff.toolbar.copied_report" : "email_diff.toolbar.copy_report")
        return Button { copyMarkdownReport() } label: {
            Label(title, systemImage: didCopyReport ? "checkmark" : "doc.on.doc")
                .plumeFont(PlumeTypography.caption).fontWeight(.medium).lineLimit(1)
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        .disabled(diffResult == nil).fixedSize(horizontal: true, vertical: false)
        .help(l("email_diff.toolbar.copy_report_help"))
    }

    // MARK: - Diff Body Content

    @ViewBuilder
    private var diffBodyContent: some View {
        if resolvedBaseInput == nil || resolvedTargetInput == nil {
            emptyState(icon: "arrow.left.arrow.right.square", title: l("email_diff.body.no_pair_title"), subtitle: l("email_diff.body.no_pair_subtitle"))
        } else if isHydratingBodies && diffResult == nil {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("email_diff.body.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let result = diffResult {
            ScrollViewReader { proxy in
                VStack(spacing: 0) {
                    hunkJumpStrip(result: result, proxy: proxy)
                    Divider().overlay(palette.borderSubtle)
                    if viewMode == .sideBySide {
                        sideBySideColumnHeaders
                        Divider().overlay(palette.borderSubtle)
                    }
                    diffLinesView(result: result)
                }
                .onChange(of: pendingScrollToHunkLineId) { _, targetLineId in
                    guard let targetLineId else { return }
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        proxy.scrollTo("email-diff-line-\(targetLineId)", anchor: .center)
                    }
                    pendingScrollToHunkLineId = nil
                }
            }
        }
    }

    private func hunkJumpStrip(result: EmailDiffResult, proxy: ScrollViewProxy) -> some View {
        let hunks = result.stats.hunkLineIds
        let total = hunks.count
        let clamped = total == 0 ? 0 : min(max(0, activeHunkCursor), total - 1)
        return HStack(spacing: PlumeMetrics.space2) {
            Text(total == 0 ? l("email_diff.toolbar.no_changes_badge") : lf("email_diff.toolbar.hunk_counter", Int64(clamped + 1), Int64(total)))
                .plumeFont(PlumeTypography.timestamp).monospacedDigit().foregroundStyle(palette.inkSecondary)
            Button { jumpHunk(delta: -1, hunks: hunks, proxy: proxy) } label: {
                Image(systemName: "chevron.up").font(.system(size: 10.5, weight: .semibold))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(total == 0)
            .help(l("email_diff.toolbar.prev_change")).accessibilityLabel(l("email_diff.toolbar.prev_change"))

            Button { jumpHunk(delta: 1, hunks: hunks, proxy: proxy) } label: {
                Image(systemName: "chevron.down").font(.system(size: 10.5, weight: .semibold))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(total == 0)
            .help(l("email_diff.toolbar.next_change")).accessibilityLabel(l("email_diff.toolbar.next_change"))
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 5).background(palette.surfaceSubtle.opacity(0.60))
    }

    private var sideBySideColumnHeaders: some View {
        HStack(spacing: 0) {
            Text(l("email_diff.body.col_base")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 5)
            Rectangle().fill(palette.borderSubtle).frame(width: 1)
            Text(l("email_diff.body.col_compare")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 5)
        }
        .background(palette.surfaceSubtle.opacity(0.45))
    }

    @ViewBuilder
    private func diffLinesView(result: EmailDiffResult) -> some View {
        let rows = EmailRevisionDiffEngine.displayRows(for: result, mode: viewMode)
        if rows.isEmpty || (viewMode == .changesOnly && result.stats.totalChangedLines == 0) {
            emptyState(
                icon: "checkmark.circle",
                title: l("email_diff.body.identical_title"),
                subtitle: l(result.stripQuotesAndSignatures ? "email_diff.body.identical_subtitle_stripped" : "email_diff.body.identical_subtitle_raw")
            )
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        switch row {
                        case .collapsed(let id, let hiddenCount):
                            Button {
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { expandAllContext = true }
                            } label: {
                                Text(lf("email_diff.body.collapsed_lines", Int64(hiddenCount)))
                                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                                    .frame(maxWidth: .infinity).padding(.vertical, 5).background(palette.surfaceSubtle.opacity(0.65))
                            }
                            .buttonStyle(.plain).id(id)

                        case .line(let line):
                            let isHunkHead = isActiveHunkLine(line.id, in: result)
                            if viewMode == .sideBySide {
                                sideBySideRow(line, isActiveHunk: isHunkHead).id("email-diff-line-\(line.id)")
                            } else {
                                unifiedRow(line, isActiveHunk: isHunkHead).id("email-diff-line-\(line.id)")
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func unifiedRow(_ line: EmailDiffLine, isActiveHunk: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Text(line.baseLineNumber.map(String.init) ?? "").font(.system(size: 11, design: .monospaced))
                .foregroundStyle(palette.inkTertiary).frame(width: 34, alignment: .trailing).padding(.trailing, 4)
            Text(line.targetLineNumber.map(String.init) ?? "").font(.system(size: 11, design: .monospaced))
                .foregroundStyle(palette.inkTertiary).frame(width: 34, alignment: .trailing).padding(.trailing, 6)
            Text(gutterSymbol(for: line.kind)).font(.system(size: 11.5, weight: .bold, design: .monospaced))
                .foregroundStyle(gutterColor(for: line.kind)).frame(width: 16, alignment: .center)

            VStack(alignment: .leading, spacing: 2) {
                if line.kind == .modified, !line.inlineSpans.isEmpty {
                    Text(attributedInlineText(spans: line.inlineSpans, side: .baseOnly))
                        .font(.system(size: 12, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    Text(attributedInlineText(spans: line.inlineSpans, side: .targetOnly))
                        .font(.system(size: 12, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(line.kind == .removed ? line.baseText : line.targetText)
                        .font(.system(size: 12, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 6).padding(.vertical, 3)
        }
        .background(rowBackground(for: line.kind))
        .overlay(alignment: .leading) { if isActiveHunk { Rectangle().fill(palette.accentPrimary).frame(width: 3) } }
    }

    private func sideBySideRow(_ line: EmailDiffLine, isActiveHunk: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            sideBySideCell(lineNumber: line.baseLineNumber, line: line, side: .baseOnly, background: leftCellBackground(for: line.kind))
            Rectangle().fill(palette.borderSubtle).frame(width: 1)
            sideBySideCell(lineNumber: line.targetLineNumber, line: line, side: .targetOnly, background: rightCellBackground(for: line.kind))
        }
        .overlay(alignment: .leading) { if isActiveHunk { Rectangle().fill(palette.accentPrimary).frame(width: 3) } }
    }

    private func sideBySideCell(lineNumber: Int?, line: EmailDiffLine, side: SpanSide, background: Color) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(lineNumber.map(String.init) ?? "").font(.system(size: 11, design: .monospaced))
                .foregroundStyle(palette.inkTertiary).frame(width: 32, alignment: .trailing)
            Group {
                if line.kind == .modified, !line.inlineSpans.isEmpty {
                    Text(attributedInlineText(spans: line.inlineSpans, side: side))
                } else if (side == .baseOnly && line.kind == .added) || (side == .targetOnly && line.kind == .removed) {
                    Text("")
                } else {
                    Text(side == .baseOnly ? line.baseText : line.targetText).foregroundStyle(palette.inkPrimary)
                }
            }
            .font(.system(size: 12, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 6).padding(.vertical, 3).frame(maxWidth: .infinity, alignment: .leading).background(background)
    }

    private func emptyState(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon).font(.system(size: 24, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space6)
    }

    // MARK: - Inline Spans & Styling

    private enum SpanSide { case baseOnly, targetOnly }

    private func attributedInlineText(spans: [EmailDiffTokenSpan], side: SpanSide) -> AttributedString {
        var result = AttributedString()
        for span in spans {
            switch (side, span.kind) {
            case (.baseOnly, .added), (.targetOnly, .removed): continue
            default:
                var part = AttributedString(span.text)
                part.foregroundColor = palette.inkPrimary
                if side == .baseOnly && span.kind == .removed {
                    part.backgroundColor = palette.accentDanger.opacity(palette.isDark ? 0.34 : 0.24)
                    part.strikethroughStyle = .single
                } else if side == .targetOnly && span.kind == .added {
                    part.backgroundColor = palette.accentSuccess.opacity(palette.isDark ? 0.34 : 0.24)
                }
                result.append(part)
            }
        }
        return result
    }

    private func gutterSymbol(for kind: EmailDiffLineKind) -> String {
        switch kind { case .unchanged: " "; case .added: "+"; case .removed: "−"; case .modified: "~" }
    }
    private func gutterColor(for kind: EmailDiffLineKind) -> Color {
        switch kind {
        case .unchanged: palette.inkTertiary; case .added: palette.accentSuccess
        case .removed: palette.accentDanger; case .modified: palette.accentWarning
        }
    }
    private func rowBackground(for kind: EmailDiffLineKind) -> Color {
        switch kind {
        case .unchanged: .clear
        case .added: palette.accentSuccess.opacity(palette.isDark ? 0.14 : 0.09)
        case .removed: palette.accentDanger.opacity(palette.isDark ? 0.14 : 0.09)
        case .modified: palette.accentWarning.opacity(palette.isDark ? 0.11 : 0.07)
        }
    }
    private func leftCellBackground(for kind: EmailDiffLineKind) -> Color {
        switch kind {
        case .removed: palette.accentDanger.opacity(palette.isDark ? 0.14 : 0.09)
        case .modified: palette.accentWarning.opacity(palette.isDark ? 0.10 : 0.06)
        case .added: palette.surfaceSubtle.opacity(0.45); case .unchanged: .clear
        }
    }
    private func rightCellBackground(for kind: EmailDiffLineKind) -> Color {
        switch kind {
        case .added: palette.accentSuccess.opacity(palette.isDark ? 0.14 : 0.09)
        case .modified: palette.accentWarning.opacity(palette.isDark ? 0.10 : 0.06)
        case .removed: palette.surfaceSubtle.opacity(0.45); case .unchanged: .clear
        }
    }

    // MARK: - Selection, Hydration & Actions

    private func resetCursorAndContext() { activeHunkCursor = 0; expandAllContext = false }

    private func initializePairSelectionIfNeeded(force: Bool = false) {
        if !force && (baseMessageId != nil || targetMessageId != nil || isViewingDemoPair) { return }
        if let suggestion = EmailRevisionDiffEngine.suggestedPair(currentId: currentMessageId, threadMessages: candidates) {
            baseMessageId = suggestion.baseId; targetMessageId = suggestion.targetId; isViewingDemoPair = false
        } else if isDemoActive {
            isViewingDemoPair = true
        }
    }

    func resolvedDetail(for id: String) -> MessageDetail? {
        if let selected = store.selectedDetail, selected.id == id { return selected }
        return detailCache[id]
    }

    private func hydrateSelectedBodies() async {
        guard !isViewingDemoPair else { return }
        let idsToLoad = [baseMessageId, targetMessageId].compactMap { $0 }.filter { resolvedDetail(for: $0) == nil }
        guard !idsToLoad.isEmpty else { return }
        isHydratingBodies = true
        defer { isHydratingBodies = false }
        for id in idsToLoad {
            guard !Task.isCancelled else { return }
            if let fetched = try? await store.client.readMessage(id: id, allowRemote: false), !Task.isCancelled {
                detailCache[id] = fetched
            }
        }
    }

    private func jumpHunk(delta: Int, hunks: [Int], proxy: ScrollViewProxy) {
        guard !hunks.isEmpty else { return }
        activeHunkCursor = (activeHunkCursor + delta + hunks.count) % hunks.count
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            proxy.scrollTo("email-diff-line-\(hunks[activeHunkCursor])", anchor: .center)
        }
    }

    private func isActiveHunkLine(_ lineId: Int, in result: EmailDiffResult) -> Bool {
        let hunks = result.stats.hunkLineIds
        guard !hunks.isEmpty else { return false }
        return hunks[min(max(0, activeHunkCursor), hunks.count - 1)] == lineId
    }

    private func copyMarkdownReport() {
        guard let result = diffResult, let base = resolvedBaseInput, let target = resolvedTargetInput else { return }
        let markdown = EmailRevisionDiffEngine.renderMarkdownReport(result, base: base, target: target, localeCode: localeCode)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyReport = true }
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyReport = false }
        }
    }

    private func pickerRowLabel(for msg: MessageSummary) -> String {
        let timeLabel = relativeTimeString(for: msg.date, localeCode: localeCode)
        let subjectText = msg.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(msg.from.displayLabel) · \(timeLabel) — \(subjectText.isEmpty ? l("email_diff.body.untitled") : subjectText)"
    }

    private func l(_ key: String) -> String { EmailRevisionDiffL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: EmailRevisionDiffL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
