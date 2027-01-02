import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact ~428px Atelier popover for cross-language AI semantic find inside the email Reader strip.
/// Supports querying in any language, 5 quick-topic presets, instant local pre-scan + live AI decoding,
/// Fact-Guard status, in-email WebView jump & highlight, bilingual copy, and handoff to the Full Studio.
package struct ReaderSemanticFindPopoverView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let effectiveHtml: String?
    package let showingHtmlBody: Bool
    @Binding package var query: String
    @Binding package var targetLanguage: TranslationTargetLanguage
    @Binding package var report: ReaderSemanticFindReport?
    @Binding package var history: [ReaderSemanticSearchHistoryItem]
    package let onJumpToQuote: (String) -> Void
    package let onOpenStudio: (ReaderSemanticFindHit?) -> Void
    package let onClose: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @FocusState private var isSearchFieldFocused: Bool
    @State private var isSearching: Bool = false
    @State private var errorNotice: String? = nil
    @State private var copiedHitId: String? = nil
    @State private var searchTask: Task<Void, Never>? = nil
    @State private var copiedResetTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        detail: MessageDetail,
        effectiveHtml: String?,
        showingHtmlBody: Bool,
        query: Binding<String>,
        targetLanguage: Binding<TranslationTargetLanguage>,
        report: Binding<ReaderSemanticFindReport?>,
        history: Binding<[ReaderSemanticSearchHistoryItem]>,
        onJumpToQuote: @escaping (String) -> Void,
        onOpenStudio: @escaping (ReaderSemanticFindHit?) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.store = store
        self.detail = detail
        self.effectiveHtml = effectiveHtml
        self.showingHtmlBody = showingHtmlBody
        self._query = query
        self._targetLanguage = targetLanguage
        self._report = report
        self._history = history
        self.onJumpToQuote = onJumpToQuote
        self.onOpenStudio = onOpenStudio
        self.onClose = onClose
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func l(_ key: String) -> String { ReaderSemanticFindL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headerSection
            searchBarSection
            presetChipsSection
            if !isAiEnabled && !isDemoActive { aiDisabledNotice }
            if let errorNotice { errorBanner(errorNotice) }
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            resultsSection
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 428)
        .background(palette.surfaceCard)
        .presentationBackground(palette.surfaceCard)
        .onAppear {
            store.configureTranslationGlossaryForCurrentMode()
            isSearchFieldFocused = true
        }
        .onDisappear {
            searchTask?.cancel(); searchTask = nil
            copiedResetTask?.cancel(); copiedResetTask = nil
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft)
                Image(systemName: "text.magnifyingglass")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 6) {
                    Text(l("popover.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if let activeReport = report {
                        sourceBadge(activeReport.source)
                    }
                }
                Text(l("popover.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)
            targetLanguageMenu

            Button { onOpenStudio(report?.hits.first) } label: {
                HStack(spacing: 4) {
                    Image(systemName: "rectangle.split.2x1").font(.system(size: 10.5, weight: .semibold))
                    Text(l("popover.open_studio")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8).padding(.vertical, 4.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .help(l("popover.open_studio.help"))
        }
    }

    private func sourceBadge(_ source: ReaderSemanticFindSource) -> some View {
        let isAi = source == .ai
        return Text(source.localizedTitle(localeCode: localeCode))
            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
            .foregroundStyle(isAi ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 6).padding(.vertical, 1.5)
            .background(Capsule().fill(isAi ? palette.accentAiSoft : palette.surfaceSubtle))
    }

    private var targetLanguageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    targetLanguage = lang
                    if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { runSearch(with: query) }
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == targetLanguage { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "globe").font(.system(size: 10, weight: .medium))
                Text(targetLanguage.nativeName).plumeFont(PlumeTypography.timestamp).fontWeight(.medium).lineLimit(1)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 7).padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(l("studio.target_language"))
    }

    // MARK: - Search Input & Presets

    private var searchBarSection: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        return HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(isSearchFieldFocused ? palette.accentAi : palette.inkTertiary)

            TextField(l("popover.search.placeholder"), text: $query)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .focused($isSearchFieldFocused)
                .onSubmit { runSearch(with: query) }

            if !query.isEmpty {
                Button { query = ""; errorNotice = nil } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help(l("popover.search.clear"))
            }

            Button { runSearch(with: query) } label: {
                HStack(spacing: 4) {
                    if isSearching {
                        ProgressView().controlSize(.mini).scaleEffect(0.72).frame(width: 11, height: 11)
                    } else {
                        Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold))
                    }
                    Text(l("popover.search.submit")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 9).padding(.vertical, 4.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .disabled(trimmed.isEmpty || isSearching)
            .opacity(trimmed.isEmpty ? 0.5 : 1)
        }
        .padding(.horizontal, 9).padding(.vertical, 6)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(isSearchFieldFocused ? palette.accentAi.opacity(0.55) : palette.borderSubtle, lineWidth: 1))
    }

    private var presetChipsSection: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(ReaderSemanticQueryPreset.allCases) { preset in
                let presetQuery = preset.queryText(localeCode: localeCode)
                let isSelected = report?.query == presetQuery
                Button {
                    query = presetQuery
                    runSearch(with: presetQuery)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: preset.systemImage).font(.system(size: 10, weight: .semibold))
                        Text(preset.localizedChipTitle(localeCode: localeCode)).plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
                    }
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(isSelected ? palette.accentAi.opacity(0.36) : palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
            }
        }
    }

    // MARK: - Notices

    private var aiDisabledNotice: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "bolt.slash").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentWarning)
            Text(l("popover.ai_disabled.banner")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(l("popover.ai_disabled.open_settings")) { openSettings() }
                .buttonStyle(.plain).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
        }
        .padding(.horizontal, 9).padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(palette.accentWarning)
            Text(message).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 9).padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
    }

    // MARK: - Results Section

    @ViewBuilder
    private var resultsSection: some View {
        if isSearching && report == nil {
            loadingStrip.padding(.vertical, PlumeMetrics.space4)
        } else if let activeReport = report {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                if isSearching { loadingStrip }
                directAnswerBanner(activeReport)

                if activeReport.hits.isEmpty {
                    emptyNoHitsState
                } else {
                    HStack {
                        Text(activeReport.hits.count == 1 ? l("popover.hits.header_single") : lf("popover.hits.header", Int64(activeReport.hits.count)))
                            .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                        Spacer()
                        factGuardChip(activeReport.factGuardSummary)
                    }
                    .padding(.top, 2)

                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                            ForEach(activeReport.hits) { hit in hitCard(hit) }
                        }
                        .padding(.trailing, 2)
                    }
                    .frame(maxHeight: 330)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text(l("popover.empty.title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(l("popover.empty.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, PlumeMetrics.space3).padding(.horizontal, 4)
        }
    }

    private var loadingStrip: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small).scaleEffect(0.75)
            Text(l("popover.loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentAi)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
    }

    private func directAnswerBanner(_ activeReport: ReaderSemanticFindReport) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text(l("popover.direct_answer.title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                Spacer()
                if let latency = activeReport.latencyMs {
                    Text(lf("studio.meta.latency", Int64(latency))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
            }
            Text(activeReport.directAnswerBilingual)
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentAiSoft.opacity(palette.isDark ? 0.85 : 0.72)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private func factGuardChip(_ guardSummary: ReaderSemanticFactGuardSummary) -> some View {
        Group {
            if guardSummary.totalFacts == 0 {
                Text(l("fact_guard.no_facts")).foregroundStyle(palette.inkTertiary)
            } else if guardSummary.allPreserved {
                HStack(spacing: 3) {
                    Image(systemName: "checkmark.shield.fill").font(.system(size: 9.5))
                    Text(lf("fact_guard.all_preserved", Int64(guardSummary.preservedCount), Int64(guardSummary.totalFacts)))
                }.foregroundStyle(palette.accentSuccess)
            } else {
                HStack(spacing: 3) {
                    Image(systemName: "exclamationmark.shield.fill").font(.system(size: 9.5))
                    Text(lf("fact_guard.check_needed", Int64(guardSummary.preservedCount), Int64(guardSummary.totalFacts), guardSummary.missingValues.prefix(2).joined(separator: ", ")))
                }.foregroundStyle(palette.accentWarning)
            }
        }
        .plumeFont(PlumeTypography.timestamp).lineLimit(1)
    }

    private func hitCard(_ hit: ReaderSemanticFindHit) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let isCopied = copiedHitId == hit.id

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(lf("hit.paragraph_badge", Int64(hit.paragraphIndex)))
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(palette.accentPrimarySoft))

                Text(lf("hit.relevance_badge", Int64(hit.relevanceScore)))
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)

                HStack(spacing: 3) {
                    Image(systemName: hit.matchKind.systemImage).font(.system(size: 9, weight: .semibold))
                    Text(hit.matchKind.localizedLabel(localeCode: localeCode)).plumeFont(PlumeTypography.timestamp)
                }
                .foregroundStyle(matchKindColor(hit.matchKind))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(matchKindSoftColor(hit.matchKind)))

                Spacer(minLength: 4)

                if !hit.facts.isEmpty {
                    Image(systemName: hit.allFactsPreserved ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(hit.allFactsPreserved ? palette.accentSuccess : palette.accentWarning)
                        .help(hit.allFactsPreserved ? l("fact_guard.badge.verified") : l("fact_guard.badge.check"))
                }
            }

            HStack(alignment: .top, spacing: 7) {
                RoundedRectangle(cornerRadius: 1.5).fill(palette.accentWarning.opacity(0.65)).frame(width: 2.5)
                Text(hit.sourceQuote)
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .lineLimit(3).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }

            Text(hit.translatedExcerpt)
                .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                .lineLimit(4).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)

            Text(hit.whyItMatches)
                .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(2)

            HStack(spacing: 6) {
                Button { onJumpToQuote(hit.sourceQuote) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.turn.down.right").font(.system(size: 10, weight: .semibold))
                        Text(l("hit.action.jump")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                    }
                    .foregroundStyle(showingHtmlBody ? palette.accentPrimary : palette.inkTertiary)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(showingHtmlBody ? palette.accentPrimarySoft : palette.surfaceSubtle))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .disabled(!showingHtmlBody)
                .help(showingHtmlBody ? l("hit.action.jump") : l("hit.action.jump_plaintext_help"))

                Button { copyBilingualHit(hit) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc").font(.system(size: 10, weight: .medium))
                        Text(isCopied ? l("hit.action.copied") : l("hit.action.copy_bilingual")).plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
                    }
                    .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                    .padding(.horizontal, 7.5).padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(isCopied ? palette.accentSuccessSoft : palette.surfaceSubtle))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()

                Spacer(minLength: 4)

                Button { onOpenStudio(hit) } label: {
                    HStack(spacing: 3) {
                        Text(l("hit.action.decode_studio")).plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
                        Image(systemName: "arrow.up.right.square").font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(palette.accentAi).padding(.horizontal, 7).padding(.vertical, 4)
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
            }
        }
        .padding(10)
        .background(shape.fill(palette.surfaceCardElevated))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var emptyNoHitsState: some View {
        VStack(alignment: .center, spacing: 5) {
            Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(l("popover.empty.no_hits_title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            Text(l("popover.empty.no_hits_subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, PlumeMetrics.space5)
    }

    // MARK: - Actions & Live AI Execution

    private func runSearch(with rawQuery: String) {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        searchTask?.cancel()
        errorNotice = nil

        let passages = ReaderSemanticFindEngine.extractPassages(html: effectiveHtml ?? detail.sanitizedHtml, plainText: detail.textBody)
        let currentTarget = targetLanguage
        let currentLocale = localeCode

        if isDemoActive {
            let demoResult = ReaderSemanticFindEngine.demoReport(
                for: detail, passages: passages, query: trimmed, targetLanguage: currentTarget, localeCode: currentLocale
            )
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                report = demoResult
                recordHistory(demoResult)
            }
            return
        }

        let preScan = ReaderSemanticFindEngine.makeLocalFallbackReport(
            query: trimmed, passages: passages, targetLanguage: currentTarget, localeCode: currentLocale
        )
        if !preScan.hits.isEmpty || !isAiEnabled { report = preScan }
        guard isAiEnabled else { recordHistory(preScan); return }

        let prompt = ReaderSemanticFindEngine.buildPrompt(
            query: trimmed, detail: detail, passages: passages, targetLanguage: currentTarget,
            glossary: TranslationGlossaryStore.shared.enabledEntries
        )
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let client = store.client
        let startTime = Date()
        isSearching = true

        searchTask = Task {
            do {
                let res = try await client.aiCompleteText(
                    system: prompt.system, prompt: prompt.user, scenario: "translation",
                    outputLanguage: currentTarget.rawValue, responseFormat: "json", glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }
                let parsed = ReaderSemanticFindEngine.parseResponse(
                    res.text, query: trimmed, passages: passages, targetLanguage: currentTarget,
                    localeCode: currentLocale, latencyMs: Int(Date().timeIntervalSince(startTime) * 1000)
                )
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    report = parsed
                    isSearching = false
                    recordHistory(parsed)
                }
            } catch {
                guard !Task.isCancelled else { return }
                isSearching = false
                errorNotice = lf("popover.error.fallback", error.localizedDescription)
                if report == nil { report = preScan }
                recordHistory(preScan)
            }
        }
    }

    private func recordHistory(_ itemReport: ReaderSemanticFindReport) {
        history.removeAll {
            $0.query.caseInsensitiveCompare(itemReport.query) == .orderedSame && $0.targetLanguage == itemReport.targetLanguage
        }
        history.insert(ReaderSemanticSearchHistoryItem(report: itemReport), at: 0)
        if history.count > 12 { history = Array(history.prefix(12)) }
    }

    private func copyBilingualHit(_ hit: ReaderSemanticFindHit) {
        let formatted = ReaderSemanticFindEngine.formatBilingualCitation(hit: hit, detail: detail, localeCode: localeCode)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(formatted, forType: .string)
        copiedHitId = hit.id
        copiedResetTask?.cancel()
        copiedResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled, copiedHitId == hit.id else { return }
            copiedHitId = nil
        }
    }

    private func matchKindColor(_ kind: ReaderSemanticMatchKind) -> Color {
        switch kind {
        case .exact: palette.accentSuccess
        case .crossLanguage: palette.accentAi
        case .semantic: palette.accentPrimary
        case .implied: palette.accentWarning
        }
    }

    private func matchKindSoftColor(_ kind: ReaderSemanticMatchKind) -> Color {
        switch kind {
        case .exact: palette.accentSuccessSoft
        case .crossLanguage: palette.accentAiSoft
        case .semantic: palette.accentPrimarySoft
        case .implied: palette.accentWarningSoft
        }
    }
}
