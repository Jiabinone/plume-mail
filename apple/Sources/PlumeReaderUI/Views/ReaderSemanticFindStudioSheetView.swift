import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Full-width 860×600 Plume Atelier split studio for cross-language semantic find,
/// side-by-side bilingual passage decoding, deterministic Fact-Guard inspection,
/// one-click Glossary term locking, in-email WebView jump, and sender-language quote reply.
package struct ReaderSemanticFindStudioSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let effectiveHtml: String?
    package let showingHtmlBody: Bool
    @Binding package var query: String
    @Binding package var targetLanguage: TranslationTargetLanguage
    @Binding package var report: ReaderSemanticFindReport?
    @Binding package var history: [ReaderSemanticSearchHistoryItem]
    package let initialHitId: String?
    package let onJumpToQuote: (String) -> Void
    package let onQuoteReply: (ReaderSemanticFindHit, String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedHitId: String? = nil
    @State private var isSearching: Bool = false
    @State private var errorNotice: String? = nil
    @State private var feedbackBanner: String? = nil
    @State private var lockedTermKeys: Set<String> = []
    @State private var searchTask: Task<Void, Never>? = nil
    @State private var feedbackResetTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        detail: MessageDetail,
        effectiveHtml: String?,
        showingHtmlBody: Bool,
        query: Binding<String>,
        targetLanguage: Binding<TranslationTargetLanguage>,
        report: Binding<ReaderSemanticFindReport?>,
        history: Binding<[ReaderSemanticSearchHistoryItem]>,
        initialHitId: String? = nil,
        onJumpToQuote: @escaping (String) -> Void,
        onQuoteReply: @escaping (ReaderSemanticFindHit, String?) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.effectiveHtml = effectiveHtml
        self.showingHtmlBody = showingHtmlBody
        self._query = query
        self._targetLanguage = targetLanguage
        self._report = report
        self._history = history
        self.initialHitId = initialHitId
        self.onJumpToQuote = onJumpToQuote
        self.onQuoteReply = onQuoteReply
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var selectedHit: ReaderSemanticFindHit? {
        guard let hits = report?.hits, !hits.isEmpty else { return nil }
        if let selectedHitId, let match = hits.first(where: { $0.id == selectedHitId }) { return match }
        return hits.first
    }

    private func l(_ key: String) -> String { ReaderSemanticFindL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            if !isAiEnabled && !isDemoActive {
                aiDisabledStrip
                Divider().overlay(palette.borderSubtle)
            }
            if let errorNotice {
                errorStrip(errorNotice)
                Divider().overlay(palette.borderSubtle)
            }
            HStack(spacing: 0) {
                leftSidebar.frame(width: 288)
                Divider().overlay(palette.borderSubtle)
                rightDetailPane.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let feedbackBanner {
                Divider().overlay(palette.borderSubtle)
                feedbackStrip(feedbackBanner)
            }
        }
        .frame(width: 860, height: 600)
        .background(palette.canvasDetail)
        .onAppear {
            store.configureTranslationGlossaryForCurrentMode()
            syncLockedTermsFromGlossary()
            selectedHitId = initialHitId ?? report?.hits.first?.id
            if report == nil && isDemoActive {
                let defaultQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? ReaderSemanticQueryPreset.deadlinesAndDates.queryText(localeCode: localeCode)
                    : query
                query = defaultQuery
                runSearch(with: defaultQuery)
            }
        }
        .onDisappear {
            searchTask?.cancel(); searchTask = nil
            feedbackResetTask?.cancel(); feedbackResetTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(0.30), lineWidth: 1)
                Image(systemName: "text.magnifyingglass").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(l("studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if let activeReport = report {
                        Text(activeReport.source.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                            .foregroundStyle(activeReport.source == .ai ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Capsule().fill(activeReport.source == .ai ? palette.accentAiSoft : palette.surfaceSubtle))

                        Text(lf("studio.meta.detected_lang", ReaderSemanticFindEngine.localizedLanguageName(for: activeReport.detectedEmailLanguage, localeCode: localeCode)))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Capsule().fill(palette.surfaceSubtle))
                    }
                }
                Text(l("studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer()
            targetLanguagePicker

            PlumeIconButton(
                systemImage: "xmark", size: 26, iconSize: 11,
                helpText: l("studio.close"), accessibilityLabelText: l("studio.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var targetLanguagePicker: some View {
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
            HStack(spacing: 5) {
                Image(systemName: "globe").font(.system(size: 11, weight: .medium))
                Text(targetLanguage.nativeName).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    // MARK: - Left Sidebar

    private var leftSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                sidebarSearchInput
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(ReaderSemanticQueryPreset.allCases) { preset in
                        let presetQuery = preset.queryText(localeCode: localeCode)
                        let isActive = report?.query == presetQuery
                        Button {
                            query = presetQuery
                            runSearch(with: presetQuery)
                        } label: {
                            HStack(spacing: 3.5) {
                                Image(systemName: preset.systemImage).font(.system(size: 9.5, weight: .semibold))
                                Text(preset.localizedChipTitle(localeCode: localeCode)).plumeFont(PlumeTypography.timestamp)
                            }
                            .foregroundStyle(isActive ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 7).padding(.vertical, 3.5)
                            .background(Capsule().fill(isActive ? palette.accentAiSoft : palette.surfaceSubtle))
                            .overlay(Capsule().strokeBorder(isActive ? palette.accentAi.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                        .focusEffectDisabled()
                    }
                }
            }
            .padding(PlumeMetrics.space3)

            if !history.isEmpty {
                Divider().overlay(palette.borderSubtle)
                VStack(alignment: .leading, spacing: 5) {
                    Text(l("studio.sidebar.history")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            ForEach(history) { item in
                                let isCurrent = report?.query == item.query && report?.targetLanguage == item.targetLanguage
                                Button {
                                    query = item.query; targetLanguage = item.targetLanguage
                                    report = item.report; selectedHitId = item.report.hits.first?.id
                                } label: {
                                    Text("\(item.query) (\(item.hitCount))")
                                        .plumeFont(PlumeTypography.timestamp).lineLimit(1)
                                        .foregroundStyle(isCurrent ? palette.accentPrimary : palette.inkSecondary)
                                        .padding(.horizontal, 7).padding(.vertical, 3)
                                        .background(Capsule().fill(isCurrent ? palette.accentPrimarySoft : palette.surfaceSubtle))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 8)
            }

            Divider().overlay(palette.borderSubtle)

            HStack {
                Text(lf("studio.sidebar.hits", Int64(report?.hits.count ?? 0))).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                Spacer()
                if let count = report?.passageCount {
                    Text(lf("studio.sidebar.passages_count", Int64(count))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
            }
            .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 8)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 6) {
                    if let hits = report?.hits, !hits.isEmpty {
                        ForEach(hits) { hit in sidebarHitRow(hit) }
                    } else if isSearching {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small).scaleEffect(0.75)
                            Text(l("popover.loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        }.padding(PlumeMetrics.space3)
                    } else {
                        Text(l("popover.empty.no_hits_title")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).padding(PlumeMetrics.space3)
                    }
                }
                .padding(.horizontal, PlumeMetrics.space3).padding(.bottom, PlumeMetrics.space3)
            }
            .frame(maxHeight: .infinity)
        }
        .background(palette.canvasList)
    }

    private var sidebarSearchInput: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            TextField(l("popover.search.placeholder"), text: $query)
                .textFieldStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                .onSubmit { runSearch(with: query) }
            Button { runSearch(with: query) } label: {
                if isSearching {
                    ProgressView().controlSize(.mini).scaleEffect(0.7).frame(width: 14, height: 14)
                } else {
                    Image(systemName: "arrow.right.circle.fill").font(.system(size: 14))
                        .foregroundStyle(trimmed.isEmpty ? palette.inkTertiary : palette.accentAi)
                }
            }
            .buttonStyle(.plain)
            .disabled(trimmed.isEmpty || isSearching)
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func sidebarHitRow(_ hit: ReaderSemanticFindHit) -> some View {
        let isSelected = selectedHit?.id == hit.id
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedHitId = hit.id }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Text(lf("hit.paragraph_badge", Int64(hit.paragraphIndex)))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                    Text(lf("hit.relevance_badge", Int64(hit.relevanceScore)))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    Spacer()
                    Text(hit.matchKind.localizedLabel(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentAi)
                }
                Text(hit.translatedExcerpt).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(2).multilineTextAlignment(.leading)
                Text(hit.sourceQuote).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
            }
            .padding(9).frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(isSelected ? palette.surfaceSelection : palette.surfaceCard))
            .overlay(shape.strokeBorder(isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
        .focusEffectDisabled()
    }

    // MARK: - Right Detail Pane

    private var rightDetailPane: some View {
        VStack(spacing: 0) {
            if let activeReport = report {
                directAnswerStrip(activeReport)
                Divider().overlay(palette.borderSubtle)
            }
            if let hit = selectedHit {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                            passageCard(title: lf("studio.detail.original_card", Int64(hit.paragraphIndex)), icon: "doc.plaintext", tint: palette.accentWarning, text: hit.sourceQuote)
                            passageCard(title: lf("studio.detail.translated_card", targetLanguage.nativeName), icon: "character.book.closed", tint: palette.accentAi, text: hit.translatedExcerpt)
                        }
                        whyMatchesCard(hit)
                        factGuardCard(hit)
                        if !hit.suggestedTerms.isEmpty { suggestedTermsCard(hit) }
                    }
                    .padding(PlumeMetrics.space4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider().overlay(palette.borderSubtle)
                detailFooterBar(hit)
            } else {
                VStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "text.magnifyingglass").font(.system(size: 24, weight: .medium)).foregroundStyle(palette.inkTertiary)
                    Text(l("studio.detail.empty_selection")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 340)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func directAnswerStrip(_ activeReport: ReaderSemanticFindReport) -> some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            Image(systemName: "sparkles").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi).padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(l("popover.direct_answer.title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                    Spacer()
                    factGuardPill(activeReport.factGuardSummary)
                }
                Text(activeReport.directAnswerBilingual).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.accentAiSoft.opacity(palette.isDark ? 0.55 : 0.45))
    }

    private func passageCard(title: String, icon: String, tint: Color, text: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(tint)
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
            }
            Text(text).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func whyMatchesCard(_ hit: ReaderSemanticFindHit) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: hit.matchKind.systemImage).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                Text(l("studio.detail.why_card")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                Spacer()
                Text("\(hit.matchKind.localizedLabel(localeCode: localeCode)) · \(lf("hit.relevance_badge", Int64(hit.relevanceScore)))")
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
            }
            Text(hit.whyItMatches).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func factGuardCard(_ hit: ReaderSemanticFindHit) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: hit.allFactsPreserved ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(hit.allFactsPreserved ? palette.accentSuccess : palette.accentWarning)
                Text(l("studio.detail.facts_card")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
            }
            if hit.facts.isEmpty {
                Text(l("studio.detail.facts_empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Text(l("fact_guard.column.kind")).frame(width: 68, alignment: .leading)
                        Text(l("fact_guard.column.original")).frame(width: 130, alignment: .leading)
                        Text(l("fact_guard.column.meaning")).frame(maxWidth: .infinity, alignment: .leading)
                        Text(l("fact_guard.column.status")).frame(width: 78, alignment: .trailing)
                    }
                    .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 8).padding(.vertical, 5).background(palette.surfaceSubtle)

                    ForEach(hit.facts) { fact in
                        Divider().overlay(palette.borderSubtle)
                        HStack(spacing: 8) {
                            HStack(spacing: 4) {
                                Image(systemName: fact.kind.systemImage).font(.system(size: 9.5))
                                Text(fact.kind.localizedLabel(localeCode: localeCode))
                            }
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).frame(width: 68, alignment: .leading)

                            Text(fact.originalValue).plumeFont(PlumeTypography.keycap).foregroundStyle(palette.inkPrimary).lineLimit(1).frame(width: 130, alignment: .leading)
                            Text(fact.localizedMeaning).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                            Text(fact.preservedInTranslation ? l("fact_guard.badge.verified") : l("fact_guard.badge.check"))
                                .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                                .foregroundStyle(fact.preservedInTranslation ? palette.accentSuccess : palette.accentWarning)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Capsule().fill(fact.preservedInTranslation ? palette.accentSuccessSoft : palette.accentWarningSoft))
                                .frame(width: 78, alignment: .trailing)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 6)
                    }
                }
                .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func suggestedTermsCard(_ hit: ReaderSemanticFindHit) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: "book.closed.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentAi)
                    Text(l("studio.detail.terms_card")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                }
                Text(l("studio.detail.terms_hint")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            }

            ForEach(hit.suggestedTerms) { term in
                let isLocked = lockedTermKeys.contains(term.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(term.source).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                            Image(systemName: "arrow.right").font(.system(size: 9)).foregroundStyle(palette.inkTertiary)
                            Text(term.target).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentPrimary)
                        }
                        if !term.note.isEmpty { Text(term.note).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary) }
                    }
                    Spacer()
                    Button { lockTerm(term) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isLocked ? "checkmark" : "lock.fill").font(.system(size: 10, weight: .semibold))
                            Text(isLocked ? l("studio.detail.term_locked") : l("studio.detail.lock_term")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                        }
                        .foregroundStyle(isLocked ? palette.accentSuccess : palette.accentAi)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(isLocked ? palette.accentSuccessSoft : palette.accentAiSoft))
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    .focusEffectDisabled()
                }
                .padding(.horizontal, 9).padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            }
        }
        .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func detailFooterBar(_ hit: ReaderSemanticFindHit) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            PlumeSubtlePillButton(title: l("studio.footer.jump"), systemImage: "arrow.turn.down.right", isDisabled: !showingHtmlBody) {
                onJumpToQuote(hit.sourceQuote)
                showFeedback(lf("studio.feedback.jumped", Int64(hit.paragraphIndex)))
                dismiss()
            }
            PlumeSubtlePillButton(title: l("studio.footer.copy_citation"), systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(
                    ReaderSemanticFindEngine.formatBilingualCitation(hit: hit, detail: detail, localeCode: localeCode),
                    forType: .string
                )
                showFeedback(l("studio.feedback.copied"))
            }
            Spacer()
            PlumeSubtlePillButton(title: l("studio.footer.quote_reply"), systemImage: "arrowshape.turn.up.left.fill", prominentTint: palette.accentPrimary) {
                onQuoteReply(hit, report?.detectedEmailLanguage)
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Banners & Helpers

    private func factGuardPill(_ summary: ReaderSemanticFactGuardSummary) -> some View {
        let isOk = summary.totalFacts == 0 || summary.allPreserved
        let label = summary.totalFacts == 0
            ? l("fact_guard.no_facts")
            : (summary.allPreserved
                ? lf("fact_guard.all_preserved", Int64(summary.preservedCount), Int64(summary.totalFacts))
                : lf("fact_guard.check_needed", Int64(summary.preservedCount), Int64(summary.totalFacts), summary.missingValues.prefix(2).joined(separator: ", ")))
        return Text(label)
            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
            .foregroundStyle(isOk ? palette.accentSuccess : palette.accentWarning)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(isOk ? palette.accentSuccessSoft : palette.accentWarningSoft))
    }

    private var aiDisabledStrip: some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.slash").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentWarning)
            Text(l("popover.ai_disabled.banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            Spacer()
            Button(l("popover.ai_disabled.open_settings")) { openSettings() }
                .buttonStyle(.plain).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 7).background(palette.accentWarningSoft)
    }

    private func errorStrip(_ msg: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(palette.accentWarning)
            Text(msg).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 6).background(palette.accentWarningSoft)
    }

    private func feedbackStrip(_ msg: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 11)).foregroundStyle(palette.accentSuccess)
            Text(msg).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 7).background(palette.accentSuccessSoft)
    }

    // MARK: - Search & Glossary Persistence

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
            report = demoResult
            selectedHitId = demoResult.hits.first?.id
            recordHistory(demoResult)
            return
        }

        let preScan = ReaderSemanticFindEngine.makeLocalFallbackReport(
            query: trimmed, passages: passages, targetLanguage: currentTarget, localeCode: currentLocale
        )
        if !preScan.hits.isEmpty || !isAiEnabled {
            report = preScan
            selectedHitId = preScan.hits.first?.id
        }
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
                report = parsed
                selectedHitId = parsed.hits.first?.id
                isSearching = false
                recordHistory(parsed)
            } catch {
                guard !Task.isCancelled else { return }
                isSearching = false
                errorNotice = lf("popover.error.fallback", error.localizedDescription)
                if report == nil {
                    report = preScan
                    selectedHitId = preScan.hits.first?.id
                }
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

    private func syncLockedTermsFromGlossary() {
        lockedTermKeys = Set(
            TranslationGlossaryStore.shared.enabledEntries.map {
                $0.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            }
        )
    }

    private func lockTerm(_ term: ReaderSemanticTermSuggestion) {
        let trimmedTarget = term.target.trimmingCharacters(in: .whitespacesAndNewlines)
        let preserve = trimmedTarget.isEmpty || trimmedTarget.caseInsensitiveCompare(term.source) == .orderedSame
        if TranslationGlossaryStore.shared.addEntry(source: term.source, target: preserve ? "" : trimmedTarget, preserveOriginal: preserve, note: term.note) {
            lockedTermKeys.insert(term.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            showFeedback(lf("studio.feedback.term_locked", term.source))
        }
    }

    private func showFeedback(_ message: String) {
        feedbackBanner = message
        feedbackResetTask?.cancel()
        feedbackResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(2400))
            guard !Task.isCancelled, feedbackBanner == message else { return }
            feedbackBanner = nil
        }
    }
}
