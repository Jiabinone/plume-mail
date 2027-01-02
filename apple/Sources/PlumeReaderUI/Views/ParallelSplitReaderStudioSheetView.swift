import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 960x660 Plume Atelier studio coordinating synchronized side-by-side bilingual reading,
/// column ratio presets (40/60, 50/50, 60/40), bilingual filter search, inline glossary
/// highlights, streaming sentence-level alignment & register rewrite drawer, and Markdown/TSV export.
@MainActor
package struct ParallelSplitReaderStudioSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let onApplyParagraphRevision: (Int, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var ratio: ParallelSplitRatio = .balanced50
    @State private var fontScale: CGFloat = 1.0
    @State private var searchQuery: String = ""
    @State private var showGlossaryHighlights: Bool = true
    @State private var showDrawer: Bool = true
    @State private var drawerMode: ParallelSplitDrawerMode = .alignment
    @State private var actionRequest: ParallelSplitActionRequest? = nil
    @State private var actionNonce: Int = 0

    @State private var pairs: [ParallelSplitParagraphPair] = []
    @State private var sourceLanguageCode: String? = nil
    @State private var targetLanguage: TranslationTargetLanguage = .zhHans
    @State private var translatedSubject: String = ""
    @State private var hasActiveTranslation: Bool = false
    @State private var selectedParagraphIndex: Int? = nil

    @State private var feedbackMessage: String? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil
    @State private var ignoreNextTranslationChange: Bool = false

    package init(
        store: AppStore,
        detail: MessageDetail,
        onApplyParagraphRevision: @escaping (Int, String) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onApplyParagraphRevision = onApplyParagraphRevision
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var activeTranslationForDetail: EmailTranslationResult? {
        guard store.activeTranslation?.messageId == detail.summary.id else { return nil }
        return store.activeTranslation
    }

    private var filteredPairs: [ParallelSplitParagraphPair] {
        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return pairs }
        return pairs.filter {
            $0.original.localizedCaseInsensitiveContains(needle)
                || $0.translated.localizedCaseInsensitiveContains(needle)
        }
    }

    private var editedCount: Int {
        pairs.filter(\.isEdited).count
    }

    private var selectedPair: ParallelSplitParagraphPair? {
        guard let idx = selectedParagraphIndex else { return nil }
        return pairs.first(where: { $0.index == idx })
    }

    private var glossaryDescriptors: [InlineGlossaryDescriptor] {
        guard showGlossaryHighlights else { return [] }
        return InlineGlossaryHighlightEngine.analyze(
            detail: detail,
            translation: activeTranslationForDetail,
            entries: TranslationGlossaryStore.shared.entries,
            isDemoMode: isDemoActive
        ).descriptors
    }

    private func l(_ key: String) -> String {
        ParallelSplitReaderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = l(key)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            toolbarBar
            if !hasActiveTranslation && !isDemoActive {
                Divider().overlay(palette.borderSubtle)
                untranslatedBanner
            }
            Divider().overlay(palette.borderSubtle)

            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    columnHeaderBar
                    Divider().overlay(palette.borderSubtle)
                    paragraphDeckPane
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if showDrawer {
                    Divider().overlay(palette.borderSubtle)
                    ParallelSplitAlignmentDrawerView(
                        store: store,
                        detail: detail,
                        selectedPair: selectedPair,
                        allPairs: pairs,
                        sourceLanguageCode: sourceLanguageCode,
                        targetLanguage: targetLanguage,
                        isDemoMode: isDemoActive,
                        mode: $drawerMode,
                        actionRequest: actionRequest,
                        onApplyRevision: { idx, revised in
                            applyRewriteLocallyAndPersist(index: idx, revisedText: revised)
                        },
                        onRevertRevision: { idx in
                            revertParagraphLocallyAndPersist(index: idx)
                        }
                    )
                    .frame(width: 348)
                    .frame(maxHeight: .infinity)
                }
            }

            if let feedbackMessage {
                Divider().overlay(palette.borderSubtle)
                feedbackStrip(feedbackMessage)
            }
        }
        .frame(width: 960, height: 660)
        .background(palette.canvasDetail)
        .onAppear {
            loadDeck(preserveSelection: false)
        }
        .onChange(of: store.activeTranslation) { _, _ in
            if ignoreNextTranslationChange {
                ignoreNextTranslationChange = false
                return
            }
            loadDeck(preserveSelection: true)
        }
        .onDisappear {
            feedbackTask?.cancel()
            feedbackTask = nil
        }
    }

    // MARK: - Header & Toolbar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(0.30), lineWidth: 1)
                Image(systemName: "rectangle.split.2x1")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("split.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    if isDemoActive {
                        kpiBadge(l("split.demo_badge"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                    kpiBadge(lf("split.kpi.paragraphs", Int64(pairs.count)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    if editedCount > 0 {
                        kpiBadge(lf("split.kpi.edited", Int64(editedCount)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                    if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        kpiBadge(lf("split.kpi.filtered", Int64(filteredPairs.count), Int64(pairs.count)), fg: palette.accentStar, bg: palette.accentStarSoft)
                    }
                }
                Text(l("split.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer()

            exportMenuButton

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("split.close"),
                accessibilityLabelText: l("split.close")
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var toolbarBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            // Ratio switcher (40/60, 50/50, 60/40)
            HStack(spacing: 2) {
                ForEach(ParallelSplitRatio.allCases) { item in
                    let isSelected = ratio == item
                    Button {
                        PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                            ratio = item
                        }
                    } label: {
                        Text(item.badgeLabel)
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? palette.inkOnAccent : palette.inkSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(isSelected ? palette.accentPrimary : Color.clear)
                            )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .help(item.localizedTitle(localeCode: localeCode))
                }
            }
            .padding(2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))

            // Typography scale controls
            HStack(spacing: 2) {
                PlumeIconButton(
                    systemImage: "minus",
                    isDisabled: fontScale <= 0.85,
                    size: 22,
                    iconSize: 10,
                    helpText: l("split.scale.decrease")
                ) {
                    fontScale = max(0.85, fontScale - 0.1)
                }
                Text(lf("split.scale.label", Int64(round(fontScale * 100))))
                    .plumeFont(PlumeTypography.timestamp)
                    .monospacedDigit()
                    .foregroundStyle(palette.inkSecondary)
                    .frame(minWidth: 36)
                PlumeIconButton(
                    systemImage: "plus",
                    isDisabled: fontScale >= 1.35,
                    size: 22,
                    iconSize: 10,
                    helpText: l("split.scale.increase")
                ) {
                    fontScale = min(1.35, fontScale + 0.1)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

            // Bilingual search bar
            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkTertiary)
                TextField(l("split.search.placeholder"), text: $searchQuery)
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
                    .help(l("split.search.clear"))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .frame(maxWidth: 230)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            Spacer(minLength: 6)

            // Glossary highlight toggle
            PlumeSubtlePillButton(
                title: l("split.glossary.toggle"),
                systemImage: "highlighter",
                prominentTint: showGlossaryHighlights ? palette.accentAi : nil,
                horizontalPadding: 9
            ) {
                PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                    showGlossaryHighlights.toggle()
                }
            }
            .help(l("split.glossary.toggle_help"))

            // Prev / Next paragraph stepping
            HStack(spacing: 2) {
                PlumeIconButton(
                    systemImage: "chevron.up",
                    isDisabled: filteredPairs.isEmpty,
                    size: 24,
                    iconSize: 10,
                    helpText: l("split.nav.prev")
                ) { stepParagraph(delta: -1) }
                PlumeIconButton(
                    systemImage: "chevron.down",
                    isDisabled: filteredPairs.isEmpty,
                    size: 24,
                    iconSize: 10,
                    helpText: l("split.nav.next")
                ) { stepParagraph(delta: 1) }
            }

            // Inspector drawer toggle
            PlumeSubtlePillButton(
                title: l("split.drawer.toggle"),
                systemImage: "sidebar.right",
                prominentTint: showDrawer ? palette.accentPrimary : nil,
                horizontalPadding: 9
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showDrawer.toggle()
                }
            }
            .help(l("split.drawer.toggle_help"))
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard.opacity(0.65))
    }

    private var exportMenuButton: some View {
        Menu {
            ForEach(ParallelSplitExportFormat.allCases) { format in
                Button {
                    copyExportToClipboard(format: format)
                } label: {
                    Label(format.localizedTitle(localeCode: localeCode), systemImage: format.systemImage)
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 11, weight: .semibold))
                Text(l("split.export.menu"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(pairs.isEmpty)
    }

    private var untranslatedBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "globe")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
            Text(l("split.untranslated_banner"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer()
            PlumeSubtlePillButton(
                title: store.translationLoading ? l("split.translating_btn") : l("split.translate_all_btn"),
                systemImage: "sparkles",
                prominentTint: palette.accentPrimary,
                horizontalPadding: 10,
                isLoading: store.translationLoading
            ) {
                Task {
                    await store.requestTranslation(
                        for: detail,
                        target: targetLanguage,
                        engine: .ai
                    )
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 7)
        .background(palette.accentPrimarySoft.opacity(0.55))
    }

    // MARK: - Synchronized Column Header & Paragraph Deck

    private var columnHeaderBar: some View {
        GeometryReader { geo in
            let avail = max(280, geo.size.width - 99 - 24)
            let leftW = floor(avail * CGFloat(ratio.leftFraction))
            let rightW = max(120, avail - leftW)
            HStack(spacing: 10) {
                Text("#")
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkTertiary)
                    .frame(width: 46, alignment: .leading)

                HStack(spacing: 6) {
                    Text(l("split.column.original"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    kpiBadge(
                        (sourceLanguageCode ?? l("split.column.auto_lang")).uppercased(),
                        fg: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                }
                .frame(width: leftW, alignment: .leading)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(width: 1, height: 14)

                HStack(spacing: 6) {
                    Text(l("split.column.translated"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.accentPrimary)
                    kpiBadge(targetLanguage.nativeName, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    kpiBadge(
                        store.activeTranslationTone.localizedTitle(localeCode: localeCode),
                        fg: palette.accentAi,
                        bg: palette.accentAiSoft
                    )
                    Spacer(minLength: 4)
                    if !hasActiveTranslation && !isDemoActive {
                        PlumeSubtlePillButton(
                            title: store.translationLoading ? l("split.translating_btn") : l("split.translate_all_btn"),
                            systemImage: "sparkles",
                            prominentTint: palette.accentPrimary,
                            horizontalPadding: 8,
                            isLoading: store.translationLoading
                        ) {
                            Task {
                                await store.requestTranslation(
                                    for: detail,
                                    target: targetLanguage,
                                    engine: .ai
                                )
                            }
                        }
                    }
                }
                .frame(width: rightW, alignment: .leading)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(height: 32)
        .background(palette.surfaceCard.opacity(0.42))
    }

    private var paragraphDeckPane: some View {
        Group {
            if pairs.isEmpty {
                AttachmentsHubEmptyState(
                    icon: "rectangle.split.2x1",
                    title: l("split.empty.title"),
                    subtitle: l("split.empty.subtitle")
                )
            } else if filteredPairs.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 24))
                        .foregroundStyle(palette.inkTertiary)
                    Text(l("split.empty_search.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("split.empty_search.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    PlumeSubtlePillButton(title: l("split.empty_search.clear_btn"), horizontalPadding: 10) {
                        searchQuery = ""
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { geo in
                    let innerWidth = max(320, geo.size.width - PlumeMetrics.space4 * 2)
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                                ForEach(filteredPairs) { pair in
                                    ParallelSplitReaderRowView(
                                        pair: pair,
                                        ratio: ratio,
                                        contentWidth: innerWidth,
                                        fontScale: fontScale,
                                        isSelected: selectedParagraphIndex == pair.index,
                                        searchQuery: searchQuery,
                                        showGlossaryHighlights: showGlossaryHighlights,
                                        glossaryDescriptors: glossaryDescriptors,
                                        localeCode: localeCode,
                                        onSelect: {
                                            selectedParagraphIndex = pair.index
                                        },
                                        onAnalyzeSentences: {
                                            triggerRowAction(paragraphIndex: pair.index, mode: .alignment)
                                        },
                                        onRetranslateRegister: {
                                            triggerRowAction(paragraphIndex: pair.index, mode: .rewrite)
                                        }
                                    )
                                    .id(pair.index)
                                }
                            }
                            .padding(PlumeMetrics.space4)
                        }
                        .onChange(of: selectedParagraphIndex) { _, newIdx in
                            guard let newIdx else { return }
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                proxy.scrollTo(newIdx, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Actions & Helpers

    private func loadDeck(preserveSelection: Bool) {
        store.configureTranslationGlossaryForCurrentMode()
        let snapshot = ParallelSplitReaderEngine.buildDeck(
            detail: detail,
            translation: activeTranslationForDetail,
            targetLanguage: store.activeTranslationTarget,
            glossaryEntries: TranslationGlossaryStore.shared.entries,
            isDemoMode: isDemoActive,
            localeCode: localeCode
        )
        sourceLanguageCode = snapshot.sourceLanguageCode
        targetLanguage = snapshot.targetLanguage
        translatedSubject = snapshot.translatedSubject
        hasActiveTranslation = snapshot.hasActiveTranslation
        pairs = snapshot.pairs

        if preserveSelection,
           let current = selectedParagraphIndex,
           snapshot.pairs.contains(where: { $0.index == current }) {
            return
        }
        selectedParagraphIndex = snapshot.pairs.first?.index
    }

    private func triggerRowAction(paragraphIndex: Int, mode: ParallelSplitDrawerMode) {
        selectedParagraphIndex = paragraphIndex
        drawerMode = mode
        if !showDrawer {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showDrawer = true
            }
        }
        actionNonce &+= 1
        actionRequest = ParallelSplitActionRequest(
            paragraphIndex: paragraphIndex,
            mode: mode,
            nonce: actionNonce
        )
    }

    private func stepParagraph(delta: Int) {
        guard !filteredPairs.isEmpty else { return }
        if let current = selectedParagraphIndex,
           let pos = filteredPairs.firstIndex(where: { $0.index == current }) {
            let nextPos = (pos + delta + filteredPairs.count) % filteredPairs.count
            selectedParagraphIndex = filteredPairs[nextPos].index
        } else {
            selectedParagraphIndex = filteredPairs.first?.index
        }
    }

    private func applyRewriteLocallyAndPersist(index: Int, revisedText: String) {
        let trimmed = revisedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let rowPos = pairs.firstIndex(where: { $0.index == index }) else { return }
        pairs[rowPos].translated = trimmed
        pairs[rowPos].isEdited = pairs[rowPos].translated != pairs[rowPos].initialTranslated
        pairs[rowPos].matchedGlossaryTerms = ParallelSplitReaderEngine.matchGlossaryTerms(
            original: pairs[rowPos].original,
            translated: trimmed,
            entries: TranslationGlossaryStore.shared.entries
        )
        hasActiveTranslation = true
        ignoreNextTranslationChange = true
        onApplyParagraphRevision(index, trimmed)
        showTransientFeedback(lf("split.toast.applied", Int64(index + 1)))
    }

    private func revertParagraphLocallyAndPersist(index: Int) {
        guard let rowPos = pairs.firstIndex(where: { $0.index == index }) else { return }
        let originalTr = pairs[rowPos].initialTranslated
        pairs[rowPos].translated = originalTr
        pairs[rowPos].isEdited = false
        pairs[rowPos].matchedGlossaryTerms = ParallelSplitReaderEngine.matchGlossaryTerms(
            original: pairs[rowPos].original,
            translated: originalTr,
            entries: TranslationGlossaryStore.shared.entries
        )
        ignoreNextTranslationChange = true
        onApplyParagraphRevision(index, originalTr)
        showTransientFeedback(lf("split.toast.reverted", Int64(index + 1)))
    }

    private func copyExportToClipboard(format: ParallelSplitExportFormat) {
        let text = ParallelSplitReaderEngine.exportText(
            pairs: pairs,
            subject: detail.summary.subject,
            translatedSubject: translatedSubject,
            format: format,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        let msgKey = format == .markdownTable ? "split.export.copied_markdown" : "split.export.copied_tsv"
        showTransientFeedback(lf(msgKey, Int64(pairs.count)))
    }

    private func kpiBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .monospacedDigit()
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
    }

    private func feedbackStrip(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(palette.accentSuccess)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 8)
        .background(palette.surfaceCard)
    }

    private func showTransientFeedback(_ text: String) {
        feedbackTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            feedbackMessage = text
        }
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(3.2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                feedbackMessage = nil
            }
        }
    }
}
