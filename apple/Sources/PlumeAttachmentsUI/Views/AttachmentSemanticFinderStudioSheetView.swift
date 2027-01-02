import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

/// Modal 860×620 Atelier Studio for Cross-Language Attachment Semantic Search
/// and Grounded Multi-File Q&A (`ai.complete_text` + instant local cross-language recall).
package struct AttachmentSemanticFinderStudioSheetView: View {
    @Bindable package var store: AppStore
    package let onSelectAttachment: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.openSettings) private var openSettings

    @State private var queryText: String = ""
    @State private var selectedCategory: AttachmentCategory = .all
    @State private var catalogEntries: [AttachmentCatalogDigestEntry] = []
    @State private var hubAttachmentIds: Set<String> = []
    @State private var report: AttachmentSemanticSearchReport? = nil
    @State private var recentQueries: [String] = []
    @State private var isSearchingAi: Bool = false
    @State private var searchError: String? = nil
    @State private var searchTask: Task<Void, Never>? = nil
    @State private var didBootstrap: Bool = false

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var glossaryCount: Int { TranslationGlossaryStore.shared.enabledCount }

    private var indexedCatalogCount: Int {
        catalogEntries.filter(\.isIndexedContent).count
    }

    package init(
        store: AppStore,
        onSelectAttachment: @escaping (String) -> Void
    ) {
        self.store = store
        self.onSelectAttachment = onSelectAttachment
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            if !isAiLive {
                statusNoticeBanner
                Divider().overlay(palette.borderSubtle)
            }
            searchControlsSection
            Divider().overlay(palette.borderSubtle)
            mainContentArea
        }
        .frame(width: 860, height: 620)
        .background(palette.canvasDetail)
        .onAppear { bootstrapCatalogIfNeeded() }
        .onDisappear {
            searchTask?.cancel()
            searchTask = nil
        }
        .onChange(of: selectedCategory) { _, _ in
            let trimmed = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard didBootstrap, !trimmed.isEmpty else { return }
            runSemanticSearch()
        }
        .onExitCommand { dismiss() }
    }

    // MARK: - Header & Mode Banner

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkle.magnifyingglass")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("semfinder.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    headerPill(
                        lf("semfinder.studio.coverage_pill", Int64(indexedCatalogCount), Int64(catalogEntries.count)),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )

                    headerPill(
                        glossaryCount > 0
                            ? lf("semfinder.studio.glossary_pill", Int64(glossaryCount))
                            : l("semfinder.studio.glossary_none"),
                        fg: glossaryCount > 0 ? palette.accentAi : palette.inkTertiary,
                        bg: glossaryCount > 0 ? palette.accentAiSoft : palette.surfaceSubtle
                    )
                }

                Text(l("semfinder.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            headerPill(
                isAiLive
                    ? l("semfinder.studio.live_badge")
                    : (isDemoActive ? l("semfinder.studio.demo_badge") : l("semfinder.studio.local_badge")),
                fg: isAiLive || isDemoActive ? palette.accentAi : palette.inkSecondary,
                bg: isAiLive || isDemoActive ? palette.accentAiSoft : palette.surfaceSubtle
            )

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("semfinder.studio.close"),
                accessibilityLabelText: l("semfinder.studio.close")
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private var statusNoticeBanner: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: isDemoActive ? "sparkles" : "bolt.slash")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isDemoActive ? palette.accentAi : palette.accentWarning)

            Text(isDemoActive ? l("semfinder.studio.demo_notice") : l("semfinder.studio.ai_off_notice"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !isDemoActive {
                Button(l("semfinder.studio.open_settings")) {
                    store.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(isDemoActive ? palette.accentAiSoft.opacity(0.65) : palette.accentWarningSoft.opacity(0.75))
    }

    // MARK: - Search Controls & Filters

    private var searchControlsSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "sparkle.magnifyingglass")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(queryText.isEmpty ? palette.inkTertiary : palette.accentAi)

                    TextField(
                        l("semfinder.search.placeholder"),
                        text: $queryText
                    )
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .onSubmit {
                        runSemanticSearch()
                    }

                    if !queryText.isEmpty {
                        Button {
                            queryText = ""
                            report = nil
                            searchError = nil
                            searchTask?.cancel()
                            isSearchingAi = false
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .help(l("semfinder.search.clear"))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )

                Button {
                    runSemanticSearch()
                } label: {
                    HStack(spacing: 6) {
                        if isSearchingAi {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "sparkles")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        Text(isSearchingAi ? l("semfinder.search.searching") : l("semfinder.search.submit"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
                .disabled(queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || catalogEntries.isEmpty)
                .fixedSize(horizontal: true, vertical: false)
            }

            AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(AttachmentCategory.filterCases) { category in
                    categoryChip(category)
                }
            }

            if !recentQueries.isEmpty {
                HStack(spacing: 6) {
                    Text(l("semfinder.search.recent_heading"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkTertiary)

                    AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                        ForEach(recentQueries, id: \.self) { recent in
                            Button {
                                queryText = recent
                                runSemanticSearch()
                            } label: {
                                Text(recent)
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(1)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(palette.surfaceSubtle))
                                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                            }
                            .buttonStyle(PlumePressButtonStyle())
                            .focusEffectDisabled()
                        }
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList.opacity(0.65))
    }

    private func categoryChip(_ category: AttachmentCategory) -> some View {
        let isActive = selectedCategory == category
        let label = category == .all
            ? l("semfinder.search.category_all")
            : category.localizedTitle(localeCode: localeCode)
        return Button {
            selectedCategory = category
        } label: {
            HStack(spacing: 4) {
                if category != .all {
                    Image(systemName: category.systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(isActive ? palette.accentAi : palette.inkTertiary)
                }
                Text(label)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(isActive ? .semibold : .medium)
            }
            .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(isActive ? palette.surfaceSelection : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    isActive ? palette.surfaceSelectionBorder : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    // MARK: - Main Content Area

    @ViewBuilder
    private var mainContentArea: some View {
        if catalogEntries.isEmpty {
            emptyCatalogState
        } else if let report {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if let searchError {
                        errorBanner(searchError)
                    }

                    AttachmentSemanticAnswerCardView(
                        report: report,
                        localeCode: localeCode,
                        isAiLoading: isSearchingAi,
                        isDemoActive: isDemoActive,
                        onCopyBrief: copyBilingualBrief
                    )

                    if report.matches.isEmpty {
                        noMatchesCard
                    } else {
                        ForEach(report.matches) { match in
                            AttachmentSemanticMatchCardView(
                                match: match,
                                localeCode: localeCode,
                                canSelectInHub: hubAttachmentIds.contains(match.attachmentId),
                                onSelectInHub: {
                                    onSelectAttachment(match.attachmentId)
                                    dismiss()
                                },
                                onCopyExcerpt: { copyMatchEvidence(match) }
                            )
                        }
                    }
                }
                .padding(PlumeMetrics.space4)
            }
        } else {
            starterLandingView
        }
    }

    private var starterLandingView: some View {
        let starters = AttachmentSemanticFinderEngine.starterPrompts(localeCode: localeCode)
        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("semfinder.empty.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("semfinder.empty.subtitle"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                }

                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    Text(l("semfinder.starters.heading"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                        .textCase(.uppercase)

                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: PlumeMetrics.space3),
                            GridItem(.flexible(), spacing: PlumeMetrics.space3),
                        ],
                        spacing: PlumeMetrics.space3
                    ) {
                        ForEach(starters) { starter in
                            starterCard(starter)
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func starterCard(_ starter: AttachmentSemanticStarterPrompt) -> some View {
        Button {
            queryText = starter.query
            runSemanticSearch()
        } label: {
            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(
                    top: PlumeMetrics.space3,
                    leading: PlumeMetrics.space3,
                    bottom: PlumeMetrics.space3,
                    trailing: PlumeMetrics.space3
                ),
                elevation: .flat
            ) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: starter.icon)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(starter.label)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    Text(starter.query)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }
            }
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    private var emptyCatalogState: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(palette.accentAi)
            Text(l("semfinder.catalog_empty.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(l("semfinder.catalog_empty.subtitle"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)
            Button(l("semfinder.catalog_empty.load_demo")) {
                catalogEntries = AttachmentSemanticFinderEngine.demoFallbackCatalog(localeCode: localeCode)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space5)
    }

    private var noMatchesCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space5,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space5,
                trailing: PlumeMetrics.space4
            ),
            elevation: .flat
        ) {
            VStack(spacing: PlumeMetrics.space2 + 2) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                Text(l("semfinder.no_results.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("semfinder.no_results.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                Button(l("semfinder.no_results.reset")) {
                    selectedCategory = .all
                    queryText = ""
                    report = nil
                    searchError = nil
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer(minLength: 4)
            Button(l("semfinder.search.submit")) {
                runSemanticSearch()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func headerPill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Actions & AI Execution

    private func bootstrapCatalogIfNeeded() {
        guard !didBootstrap else { return }
        didBootstrap = true
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)

        let visible = store.combinedVisibleAttachments()
        if isDemoActive, !visible.isEmpty {
            store.seedDemoAttachmentContentIfNeeded(items: visible)
        }
        hubAttachmentIds = Set(visible.map(\.id))

        let digest = AttachmentSemanticFinderEngine.buildCatalogDigest(
            items: visible,
            snippetProvider: { store.attachmentContentRecord(for: $0)?.extractedText }
        )
        if isDemoActive {
            let existingNames = Set(digest.map { $0.filename.lowercased() })
            let extraDemo = AttachmentSemanticFinderEngine.demoFallbackCatalog(localeCode: localeCode)
                .filter { !existingNames.contains($0.filename.lowercased()) }
            catalogEntries = digest + extraDemo
        } else {
            catalogEntries = digest
        }
    }

    private func runSemanticSearch() {
        let trimmed = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !catalogEntries.isEmpty else { return }

        searchTask?.cancel()
        searchError = nil
        recordRecentQuery(trimmed)

        let categoryFilter: AttachmentCategory? = selectedCategory == .all ? nil : selectedCategory
        let scopedCatalog = catalogEntries.filter { entry in
            guard let categoryFilter else { return true }
            return entry.category == categoryFilter
        }
        let localReport = AttachmentSemanticFinderEngine.localHybridSearch(
            query: trimmed,
            catalog: catalogEntries,
            categoryFilter: categoryFilter,
            localeCode: localeCode
        )

        if !isAiLive {
            if isDemoActive {
                report = AttachmentSemanticFinderEngine.buildDemoReport(
                    query: trimmed,
                    catalog: scopedCatalog,
                    localeCode: localeCode
                )
            } else {
                report = localReport
            }
            return
        }

        report = localReport
        isSearchingAi = true
        let uiLocale = localeCode
        let targetLang = TranslationTargetLanguage.from(code: uiLocale)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        searchTask = Task { @MainActor in
            defer {
                if !Task.isCancelled {
                    isSearchingAi = false
                }
            }
            do {
                let prompt = AttachmentSemanticFinderEngine.buildAiPrompt(
                    query: trimmed,
                    catalog: scopedCatalog,
                    localReport: localReport,
                    outputLocaleCode: uiLocale,
                    glossaryEntries: glossaryEntries
                )
                let response = try await store.client.aiCompleteText(
                    system: prompt.system,
                    prompt: prompt.user,
                    scenario: "search",
                    outputLanguage: targetLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }
                if let parsed = AttachmentSemanticFinderEngine.parseAiResponse(
                    response.text,
                    query: trimmed,
                    catalog: scopedCatalog,
                    fallback: localReport,
                    localeCode: uiLocale
                ) {
                    report = parsed
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                searchError = lf("semfinder.error.prefix", error.localizedDescription)
            }
        }
    }

    private func recordRecentQuery(_ query: String) {
        var updated = recentQueries.filter { $0.caseInsensitiveCompare(query) != .orderedSame }
        updated.insert(query, at: 0)
        recentQueries = Array(updated.prefix(4))
    }

    private func copyBilingualBrief() {
        guard let report else { return }
        let markdown = AttachmentSemanticFinderEngine.exportMarkdownBrief(
            report: report,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        store.showActionToast(l("semfinder.toast.brief_copied"))
    }

    private func copyMatchEvidence(_ match: AttachmentSemanticMatch) {
        let block = """
        [#\(match.citationIndex)] \(match.filename) (\(match.senderDisplay))
        \(l("semfinder.match.original_excerpt")): \(match.originalExcerpt)
        \(l("semfinder.match.translated_evidence")): \(match.translatedEvidenceExcerpt)
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(block, forType: .string)
        store.showActionToast(l("semfinder.toast.excerpt_copied"))
    }

    private func l(_ key: String) -> String {
        AttachmentSemanticFinderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}
