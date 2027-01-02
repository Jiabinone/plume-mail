import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI
import UniformTypeIdentifiers

/// Native 820×560 Atelier sheet for inspecting, formatting, searching, and exporting
/// code snippets, JSON payloads, unified git diffs, and stack traces extracted from an email.
package struct CodeInspectorSheetView: View {
    package let blocks: [ExtractedCodeBlock]
    package let subject: String
    package let localeCode: String
    package let store: AppStore?
    package let messageDetail: MessageDetail?

    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var selectedBlockIndex: Int = 0
    @State private var searchQuery: String = ""
    @State var showMatchesOnly: Bool = false
    @State var isPrettyJson: Bool = true
    @State private var errorCursor: Int = 0
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError: Bool = false
    @State private var feedbackResetTask: Task<Void, Never>? = nil
    @State var aiState: CodeInspectorAiUiState

    var activeBlock: ExtractedCodeBlock? {
        guard !blocks.isEmpty else { return nil }
        let safeIdx = min(max(selectedBlockIndex, 0), blocks.count - 1)
        return blocks[safeIdx]
    }


    package init(
        blocks: [ExtractedCodeBlock],
        subject: String,
        localeCode: String,
        store: AppStore? = nil,
        messageDetail: MessageDetail? = nil
    ) {
        self.blocks = blocks
        self.subject = subject
        self.localeCode = localeCode
        self.store = store
        self.messageDetail = messageDetail
        self._aiState = State(initialValue: CodeInspectorAiUiState(
            targetLanguage: TranslationTargetLanguage.from(code: localeCode)
        ))
    }
    func displayedContent(for block: ExtractedCodeBlock) -> String {
        guard block.kind == .json, block.isValidJson else {
            return block.rawContent
        }
        if isPrettyJson {
            return CodeInspectorEngine.prettyPrintJson(block.rawContent) ?? block.rawContent
        }
        return CodeInspectorEngine.minifyJson(block.rawContent) ?? block.rawContent
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            if let block = activeBlock {
                let content = displayedContent(for: block)
                let allLines = CodeInspectorEngine.splitLines(content)
                let matchingIndices = Set(CodeInspectorEngine.matchesSearch(content, query: searchQuery))

                HStack(spacing: 0) {
                    if blocks.count > 1 {
                        blockSidebar
                        Divider().overlay(palette.borderSubtle)
                    }

                    VStack(spacing: 0) {
                        toolbarBar(
                            block: block,
                            matchCount: matchingIndices.count
                        )
                        Divider().overlay(palette.borderSubtle)

                        codeViewerArea(
                            block: block,
                            allLines: allLines,
                            matchingIndices: matchingIndices
                        )
                    }

                    if aiState.showDrawer {
                        Divider().overlay(palette.borderSubtle)
                        aiDebuggerDrawerSlot(block: block)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider().overlay(palette.borderSubtle)
                footerBar(block: block, content: content, lineCount: allLines.count)
            } else {
                emptyState
            }
        }
        .frame(width: aiState.showDrawer ? 1040 : 820, height: 560)
        .background(palette.canvasDetail)
        .onChange(of: selectedBlockIndex) { _, _ in onActiveBlockChanged() }
        .onChange(of: isPrettyJson) { _, _ in onPrettyJsonModeToggled() }
        .sheet(isPresented: $aiState.showReplySheet) { aiReplySheetContent }
        .onDisappear {
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
            aiState.diagnosisTask?.cancel()
            aiState.diagnosisTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            let hasErrors = activeBlock?.hasErrorSignal ?? false
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(hasErrors ? palette.accentDangerSoft : palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(
                        (hasErrors ? palette.accentDanger : palette.accentPrimary)
                            .opacity(palette.isDark ? 0.36 : 0.24),
                        lineWidth: 1
                    )
                Image(systemName: activeBlock?.kind.sfSymbolName ?? "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(hasErrors ? palette.accentDanger : palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("code_inspector.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    if let block = activeBlock {
                        Text(block.languageLabel)
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(badgeForeground(for: block))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(badgeBackground(for: block)))

                        Text(block.title)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                if let block = activeBlock {
                    HStack(spacing: 6) {
                        Text(lf("code_inspector.sheet.meta_lines", Int64(block.lineCount)))
                            .plumeFont(PlumeTypography.caption)
                            .monospacedDigit()
                            .foregroundStyle(palette.inkSecondary)

                        Text("·")
                            .foregroundStyle(palette.inkTertiary)

                        Text(CodeInspectorL10n.formatByteSize(block.byteSize, localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .monospacedDigit()
                            .foregroundStyle(palette.inkSecondary)

                        if block.hasErrorSignal && !block.errorLineIndices.isEmpty {
                            Text("·")
                                .foregroundStyle(palette.inkTertiary)

                            let errLabel = block.errorLineIndices.count == 1
                                ? l("code_inspector.sheet.error_badge_singular")
                                : lf("code_inspector.sheet.error_badge", Int64(block.errorLineIndices.count))
                            Text(errLabel)
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.accentDanger)
                        }

                        if block.kind == .json && !block.isValidJson {
                            Text("·")
                                .foregroundStyle(palette.inkTertiary)
                            Text(l("code_inspector.sheet.invalid_json_badge"))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.accentWarning)
                        }
                    }
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiHeaderControls

            Button(l("code_inspector.sheet.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Block Selector Sidebar

    private var blockSidebar: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(blocks.enumerated()), id: \.element.id) { idx, block in
                    let isSelected = idx == selectedBlockIndex
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            selectedBlockIndex = idx
                            errorCursor = 0
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: block.kind.sfSymbolName)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(
                                    block.hasErrorSignal
                                        ? palette.accentDanger
                                        : (isSelected ? palette.accentPrimary : palette.inkSecondary)
                                )
                                .frame(width: 16)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(block.title)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(isSelected ? .semibold : .medium)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)

                                HStack(spacing: 5) {
                                    Text(block.languageLabel)
                                        .plumeFont(PlumeTypography.timestamp)
                                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)

                                    Text("·")
                                        .foregroundStyle(palette.inkTertiary)

                                    Text(lf("code_inspector.sheet.meta_lines", Int64(block.lineCount)))
                                        .plumeFont(PlumeTypography.timestamp)
                                        .monospacedDigit()
                                        .foregroundStyle(palette.inkTertiary)
                                }
                            }

                            Spacer(minLength: 0)

                            if block.hasErrorSignal {
                                Circle()
                                    .fill(palette.accentDanger)
                                    .frame(width: 6, height: 6)
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(isSelected ? palette.surfaceSelection : Color.clear)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(
                                    isSelected ? palette.surfaceSelectionBorder : Color.clear,
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
                    .focusEffectDisabled()
                }
            }
            .padding(PlumeMetrics.space2)
        }
        .frame(width: 214)
        .background(palette.canvasList.opacity(0.65))
    }

    // MARK: - Search, Filter & JSON Format Toolbar

    private func toolbarBar(block: ExtractedCodeBlock, matchCount: Int) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)

                TextField(l("code_inspector.search.placeholder"), text: $searchQuery)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)

                if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let matchText = matchCount == 1
                        ? l("code_inspector.search.match_singular")
                        : lf("code_inspector.search.matches", Int64(matchCount))
                    Text(matchText)
                        .plumeFont(PlumeTypography.timestamp)
                        .monospacedDigit()
                        .foregroundStyle(matchCount > 0 ? palette.accentPrimary : palette.inkTertiary)

                    Button {
                        searchQuery = ""
                        showMatchesOnly = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help(l("code_inspector.search.clear"))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: 260)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Toggle(isOn: $showMatchesOnly) {
                    Text(l("code_inspector.search.filter_only"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                }
                .toggleStyle(.checkbox)
                .help(l("code_inspector.search.filter_only_help"))
            }

            Spacer(minLength: PlumeMetrics.space2)

            if block.kind == .json && block.isValidJson {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isPrettyJson.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isPrettyJson ? "arrow.down.right.and.arrow.up.left" : "text.alignleft")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l(isPrettyJson ? "code_inspector.json.minify" : "code_inspector.json.pretty"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .help(l("code_inspector.json.toggle_help"))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasList.opacity(0.42))
    }

    // MARK: - Monospace Viewer with Line Numbers & Syntax Tones

    private func codeViewerArea(
        block: ExtractedCodeBlock,
        allLines: [String],
        matchingIndices: Set<Int>
    ) -> some View {
        let queryActive = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let visiblePairs: [(index: Int, text: String)] = {
            let indexed = allLines.enumerated().map { (index: $0.offset, text: $0.element) }
            if queryActive && showMatchesOnly {
                return indexed.filter { matchingIndices.contains($0.index) }
            }
            return indexed
        }()
        let gutterDigits = max(2, String(allLines.count).count)
        let gutterWidth = CGFloat(gutterDigits) * 8.5 + 22

        return ScrollViewReader { scrollProxy in
            VStack(spacing: 0) {
                if !block.errorLineIndices.isEmpty && !(queryActive && showMatchesOnly) {
                    errorJumpRibbon(block: block, scrollProxy: scrollProxy)
                    Divider().overlay(palette.borderSubtle)
                }

                if visiblePairs.isEmpty {
                    noMatchingLinesView
                } else {
                    ScrollView([.horizontal, .vertical]) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(visiblePairs, id: \.index) { pair in
                                codeLineRow(
                                    block: block,
                                    lineIndex: pair.index,
                                    lineText: pair.text,
                                    gutterWidth: gutterWidth,
                                    isSearchMatch: queryActive && matchingIndices.contains(pair.index)
                                )
                                .id(pair.index)
                            }
                        }
                        .padding(.vertical, PlumeMetrics.space2)
                        .frame(minWidth: blocks.count > 1 ? 604 : 820, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .onChange(of: aiState.jumpNonce) { _, _ in
                scrollToHighlightedLine(proxy: scrollProxy)
            }
        }
    }

    private func errorJumpRibbon(block: ExtractedCodeBlock, scrollProxy: ScrollViewProxy) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentDanger)

            let firstErrLine = (block.errorLineIndices.first ?? 0) + 1
            Text("L\(firstErrLine)")
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentDanger)

            Text(CodeInspectorEngine.splitLines(block.rawContent)[safe: block.errorLineIndices.first ?? 0] ?? "")
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                let errors = block.errorLineIndices
                guard !errors.isEmpty else { return }
                let target = errors[errorCursor % errors.count]
                errorCursor = (errorCursor + 1) % errors.count
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    scrollProxy.scrollTo(target, anchor: .center)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l("code_inspector.action.jump_error"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.accentDanger)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.accentDangerSoft))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 6)
        .background(palette.accentDangerSoft.opacity(palette.isDark ? 0.55 : 0.45))
    }

    private func codeLineRow(
        block: ExtractedCodeBlock,
        lineIndex: Int,
        lineText: String,
        gutterWidth: CGFloat,
        isSearchMatch: Bool
    ) -> some View {
        let tone = CodeInspectorEngine.lineTone(line: lineText, lineIndex: lineIndex, block: block)

        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("\(lineIndex + 1)")
                .font(.system(size: 11, weight: tone == .errorHighlight ? .bold : .regular, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(gutterColor(for: tone, isSearchMatch: isSearchMatch))
                .frame(width: gutterWidth, alignment: .trailing)
                .padding(.trailing, 10)

            Rectangle()
                .fill(palette.borderSubtle.opacity(0.7))
                .frame(width: 1)
                .padding(.vertical, -2)

            styledLineText(block: block, lineText: lineText, tone: tone)
                .font(.system(size: 12, weight: tone == .errorHighlight || tone == .diffMeta ? .semibold : .regular, design: .monospaced))
                .textSelection(.enabled)
                .padding(.leading, 12)
                .padding(.trailing, 16)
                .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 0)
        }
        .padding(.vertical, 2.5)
        .background(rowBackground(
            for: tone,
            isSearchMatch: isSearchMatch,
            isAiHighlighted: aiState.highlightedLineNumber == lineIndex + 1
        ))
    }

    private func styledLineText(
        block: ExtractedCodeBlock,
        lineText: String,
        tone: CodeLineSemanticTone
    ) -> Text {
        if block.kind == .json && block.isValidJson && tone == .plain {
            let tokens = CodeInspectorEngine.tokenizeJsonLine(lineText)
            if tokens.isEmpty {
                return Text(" ")
            }
            return tokens.reduce(Text("")) { partial, token in
                partial + Text(token.text).foregroundColor(jsonTokenColor(token.kind))
            }
        }
        let display = lineText.isEmpty ? " " : lineText
        return Text(display).foregroundColor(lineForegroundColor(for: tone))
    }

    // MARK: - Footer

    private func footerBar(block: ExtractedCodeBlock, content: String, lineCount: Int) -> some View {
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
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(content, forType: .string)
                showFeedback(lf("code_inspector.feedback.copied", Int64(lineCount)), isError: false)
            } label: {
                Label(l("code_inspector.action.copy_clean"), systemImage: "doc.on.clipboard")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button {
                saveToFile(block: block, content: content)
            } label: {
                Label(l("code_inspector.action.save_file"), systemImage: "square.and.arrow.down")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: feedbackMessage)
    }

    private var emptyState: some View {
        VStack(spacing: PlumeMetrics.space2) {
            Spacer()
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(l("code_inspector.empty.no_blocks_title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(l("code_inspector.empty.no_blocks_subtitle"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var noMatchingLinesView: some View {
        VStack(spacing: PlumeMetrics.space2) {
            Spacer()
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(l("code_inspector.empty.no_matches_title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(l("code_inspector.empty.no_matches_subtitle"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Save & Theme Color Helpers

    private func saveToFile(block: ExtractedCodeBlock, content: String) {
        let panel = NSSavePanel()
        panel.title = l("code_inspector.save_panel.title")
        panel.canCreateDirectories = true
        panel.allowsOtherFileTypes = true
        panel.allowedContentTypes = allowedContentTypes(for: block.kind)
        panel.nameFieldStringValue = CodeInspectorEngine.suggestedFilename(for: block, subject: subject)
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        do {
            try Data(content.utf8).write(to: destURL, options: .atomic)
            showFeedback(lf("code_inspector.feedback.saved", destURL.lastPathComponent), isError: false)
        } catch {
            showFeedback(lf("code_inspector.feedback.save_failed", error.localizedDescription), isError: true)
        }
    }

    private func allowedContentTypes(for kind: CodeBlockKind) -> [UTType] {
        switch kind {
        case .json: [.json, .plainText]
        case .yaml: [.yaml, .plainText]
        case .shell: [.shellScript, .plainText]
        default: [.plainText]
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

    private func badgeForeground(for block: ExtractedCodeBlock) -> Color {
        if block.hasErrorSignal { return palette.accentDanger }
        switch block.kind {
        case .json: return palette.accentPrimary
        case .diff: return palette.accentAi
        case .stackTrace: return palette.accentDanger
        default: return palette.accentPrimary
        }
    }

    private func badgeBackground(for block: ExtractedCodeBlock) -> Color {
        if block.hasErrorSignal { return palette.accentDangerSoft }
        switch block.kind {
        case .json: return palette.accentPrimarySoft
        case .diff: return palette.accentAiSoft
        case .stackTrace: return palette.accentDangerSoft
        default: return palette.accentPrimarySoft
        }
    }

    private func gutterColor(for tone: CodeLineSemanticTone, isSearchMatch: Bool) -> Color {
        if isSearchMatch { return palette.accentPrimary }
        switch tone {
        case .errorHighlight: return palette.accentDanger
        case .diffAdded: return palette.accentSuccess
        case .diffRemoved: return palette.accentDanger
        case .diffHunk: return palette.accentAi
        default: return palette.inkTertiary
        }
    }

    private func rowBackground(
        for tone: CodeLineSemanticTone,
        isSearchMatch: Bool,
        isAiHighlighted: Bool = false
    ) -> Color {
        if isAiHighlighted { return palette.accentAiSoft }
        if isSearchMatch {
            return palette.accentStarSoft
        }
        switch tone {
        case .diffAdded: return palette.accentSuccessSoft.opacity(palette.isDark ? 0.65 : 0.75)
        case .diffRemoved: return palette.accentDangerSoft.opacity(palette.isDark ? 0.65 : 0.75)
        case .diffHunk: return palette.accentAiSoft.opacity(palette.isDark ? 0.55 : 0.65)
        case .errorHighlight: return palette.accentDangerSoft.opacity(palette.isDark ? 0.80 : 0.85)
        default: return Color.clear
        }
    }

    private func lineForegroundColor(for tone: CodeLineSemanticTone) -> Color {
        switch tone {
        case .diffAdded: return palette.accentSuccess
        case .diffRemoved: return palette.accentDanger
        case .diffHunk: return palette.accentAi
        case .diffMeta: return palette.inkSecondary
        case .errorHighlight: return palette.accentDanger
        case .stackFrame: return palette.inkSecondary
        case .plain: return palette.inkPrimary
        }
    }

    private func jsonTokenColor(_ kind: JsonTokenKind) -> Color {
        switch kind {
        case .key: palette.accentPrimary
        case .string: palette.accentSuccess
        case .number: palette.accentWarning
        case .keyword: palette.accentAi
        case .punctuation: palette.inkTertiary
        case .whitespace: palette.inkPrimary
        }
    }

    private func l(_ key: String) -> String {
        CodeInspectorL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        return String(format: l(key), locale: locale, arguments: args)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
