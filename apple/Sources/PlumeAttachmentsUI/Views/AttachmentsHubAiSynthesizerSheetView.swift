import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

package enum AttachmentsHubAiStudioTab: String, CaseIterable, Identifiable {
    case matrix, outreach
    package var id: String { rawValue }
    var l10nKey: String { "hub_ai.tab.\(rawValue)" }
}

/// Studio Sheet for selecting 2–8 multi-language attachments, hydrating indexed text,
/// running Responses API cross-document synthesis & comparison matrix, and drafting verified bilingual emails.
package struct AttachmentsHubAiSynthesizerSheetView: View {
    @Bindable package var store: AppStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    @State private var catalogItems: [IndexedAttachmentItem] = []
    @State private var demoTextsById: [String: String] = [:]
    @State private var selectedIds: Set<String> = []
    @State private var indexingIds: Set<String> = []
    @State private var activeTab: AttachmentsHubAiStudioTab = .matrix
    @State private var targetLanguage: TranslationTargetLanguage = .en
    @State private var didInitialize: Bool = false

    @State private var synthesisResult: AttachmentsHubAiSynthesisResult? = nil
    @State private var isCompiling: Bool = false
    @State private var synthesisError: String? = nil
    @State private var compileTask: Task<Void, Never>? = nil

    @State private var outreachMode: AttachmentsHubAiOutreachMode = .vendorDiscrepancyClarification
    @State private var outreachLanguage: TranslationTargetLanguage = .en
    @State private var draftResult: AttachmentsHubAiDraftResult? = nil
    @State private var editableSubject: String = ""
    @State private var editableBody: String = ""
    @State private var isGeneratingDraft: Bool = false
    @State private var draftError: String? = nil
    @State private var draftTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var nativeLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var selectedItems: [IndexedAttachmentItem] { catalogItems.filter { selectedIds.contains($0.id) } }
    private var glossaryCount: Int { TranslationGlossaryStore.shared.enabledCount }

    package init(store: AppStore) { self.store = store }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 0) {
                sidebarColumn.frame(width: 268)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                mainColumn
            }
        }
        .frame(width: 900, height: 650)
        .background(palette.canvasDetail)
        .onAppear { bootstrapIfNeeded() }
        .onDisappear {
            compileTask?.cancel(); compileTask = nil
            draftTask?.cancel(); draftTask = nil
        }
        .onChange(of: targetLanguage) { _, _ in
            guard didInitialize, selectedItems.count >= AttachmentsHubAiEngine.minDocuments else { return }
            runSynthesis(forceRefresh: false)
        }
        .onExitCommand { dismiss() }
    }

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }.frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("hub_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(glossaryCount > 0 ? lf("hub_ai.studio.glossary_pill", Int64(glossaryCount)) : l("hub_ai.studio.glossary_none"))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                        .foregroundStyle(glossaryCount > 0 ? palette.accentAi : palette.inkTertiary)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(glossaryCount > 0 ? palette.accentAiSoft : palette.surfaceSubtle))
                        .fixedSize(horizontal: true, vertical: false)
                }
                Text(l("hub_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 6) {
                Text(l("hub_ai.studio.target_lang")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { Text($0.nativeName).tag($0) }
                }.labelsHidden().frame(width: 112)
            }

            Button { runSynthesis(forceRefresh: true) } label: {
                Label(l("hub_ai.studio.refresh"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(selectedItems.count < AttachmentsHubAiEngine.minDocuments || isCompiling)
            .help(l("hub_ai.studio.refresh_help"))

            PlumeIconButton(
                systemImage: "xmark", size: 24, iconSize: 10.5,
                helpText: l("hub_ai.studio.close"), accessibilityLabelText: l("hub_ai.studio.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
    }

    private var sidebarColumn: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(l("hub_ai.sidebar.heading")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary).textCase(.uppercase)
                    Spacer()
                    Text(lf("hub_ai.studio.selected_count", Int64(selectedItems.count)))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                        .foregroundStyle(selectedItems.count >= 2 ? palette.accentAi : palette.inkSecondary)
                }
                AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    quickGroupChip(l("hub_ai.sidebar.group_thread")) { selectSameThread() }
                    quickGroupChip(l("hub_ai.sidebar.group_top5")) { selectTopFive() }
                    quickGroupChip(l("hub_ai.sidebar.group_docs")) { selectDocsPriority() }
                    if isDemoActive || catalogItems.count < AttachmentsHubAiEngine.minDocuments {
                        quickGroupChip(l("hub_ai.sidebar.group_demo"), highlighted: true) { loadAndSelectDemoBundle() }
                    }
                    quickGroupChip(l("hub_ai.sidebar.group_clear")) { selectedIds.removeAll() }
                }
            }.padding(PlumeMetrics.space3)

            Divider().overlay(palette.borderSubtle)

            if catalogItems.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "doc.on.doc").font(.system(size: 22)).foregroundStyle(palette.inkTertiary)
                    Text(l("hub_ai.sidebar.empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space4)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) { ForEach(catalogItems) { documentRow($0) } }
                        .padding(PlumeMetrics.space2 + 2)
                }
            }

            Divider().overlay(palette.borderSubtle)

            VStack(alignment: .leading, spacing: 6) {
                Text(selectedItems.count < AttachmentsHubAiEngine.minDocuments ? l("hub_ai.sidebar.select_min_hint") : l("hub_ai.sidebar.limit_hint"))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                Button { runSynthesis(forceRefresh: false) } label: {
                    HStack(spacing: 6) {
                        if isCompiling { ProgressView().controlSize(.small) } else {
                            Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold))
                        }
                        Text(synthesisResult == nil ? l("hub_ai.sidebar.compile_btn") : l("hub_ai.sidebar.recompile_btn"))
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent).frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAi))
                }
                .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                .disabled(selectedItems.count < AttachmentsHubAiEngine.minDocuments || isCompiling)
                .opacity(selectedItems.count < AttachmentsHubAiEngine.minDocuments ? 0.55 : 1)
            }.padding(PlumeMetrics.space3)
        }.background(palette.canvasList)
    }

    private func quickGroupChip(_ title: String, highlighted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
                .foregroundStyle(highlighted ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Capsule().fill(highlighted ? palette.accentAiSoft : palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(highlighted ? palette.accentAi.opacity(0.30) : palette.borderSubtle, lineWidth: 1))
        }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
    }

    private func documentRow(_ item: IndexedAttachmentItem) -> some View {
        let isSelected = selectedIds.contains(item.id)
        let atCapacity = !isSelected && selectedIds.count >= AttachmentsHubAiEngine.maxDocuments
        let extracted = resolvedText(for: item)
        let isIndexed = !(extracted?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let langCode = AttachmentsHubAiEngine.detectLanguageCode(for: isIndexed ? "\(item.filename)\n\(extracted ?? "")" : "\(item.filename) \(item.subject)")
        let langLabel = AttachmentsHubAiEngine.languageDisplayName(langCode, localeCode: localeCode)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        return HStack(alignment: .top, spacing: 8) {
            Button { toggleSelection(item.id) } label: {
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkTertiary).padding(.top, 1)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.filename).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.middle)
                        HStack(spacing: 4) {
                            Text(langLabel).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                                .foregroundStyle(palette.accentPrimary).padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(palette.accentPrimarySoft))
                            Text(isIndexed ? l("hub_ai.badge.indexed") : l("hub_ai.badge.metadata_only"))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(isIndexed ? palette.accentSuccess : palette.inkTertiary)
                        }
                    }
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).focusEffectDisabled().disabled(atCapacity).opacity(atCapacity ? 0.5 : 1)

            if !isIndexed && demoTextsById[item.id] == nil {
                Button { Task { await indexItem(item) } } label: {
                    if indexingIds.contains(item.id) { ProgressView().controlSize(.mini) } else {
                        Text(l("hub_ai.sidebar.index_btn")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                    }
                }.buttonStyle(.plain).disabled(indexingIds.contains(item.id))
            }
        }
        .padding(8).background(shape.fill(isSelected ? palette.surfaceSelection : palette.surfaceCard))
        .overlay(shape.strokeBorder(isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1))
    }

    private var mainColumn: some View {
        VStack(spacing: 0) {
            tabBar
            Divider().overlay(palette.borderSubtle)
            switch activeTab {
            case .matrix: matrixTabContent
            case .outreach: outreachTabContent
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(AttachmentsHubAiStudioTab.allCases) { tab in
                let active = activeTab == tab
                Button {
                    activeTab = tab
                    if tab == .outreach, synthesisResult != nil, draftResult == nil { generateOutreachDraft(forceRefresh: false) }
                } label: {
                    Text(l(tab.l10nKey)).plumeFont(PlumeTypography.caption).fontWeight(active ? .semibold : .medium)
                        .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(active ? palette.surfaceSelection : palette.surfaceSubtle))
                        .overlay(Capsule().strokeBorder(active ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1))
                }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
            }
            Spacer()
        }.padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2).background(palette.canvasList.opacity(0.65))
    }

    @ViewBuilder
    private var matrixTabContent: some View {
        if isCompiling {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("hub_ai.sidebar.compiling")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let synthesisResult {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if let synthesisError { errorBanner(synthesisError) { runSynthesis(forceRefresh: true) } }
                    AttachmentsHubAiMatrixDrawerView(
                        result: synthesisResult, docs: buildDocInputs(), localeCode: localeCode,
                        isAiLive: isAiLive, isDemoActive: isDemoActive,
                        onOpenAiSettings: openAiSettings, onCopyMarkdown: copySynthesisMarkdown
                    )
                }.padding(PlumeMetrics.space4)
            }
        } else {
            VStack(spacing: PlumeMetrics.space3) {
                if let synthesisError { errorBanner(synthesisError) { runSynthesis(forceRefresh: true) }.padding(.horizontal, PlumeMetrics.space4) }
                Image(systemName: "square.stack.3d.up.badge.a.fill").font(.system(size: 28, weight: .medium)).foregroundStyle(palette.accentAi)
                Text(l("hub_ai.matrix.empty_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("hub_ai.matrix.empty_subtitle")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 360)
            }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space5)
        }
    }

    @ViewBuilder
    private var outreachTabContent: some View {
        if let synthesis = synthesisResult {
            AttachmentsHubAiOutreachPanelView(
                synthesis: synthesis, docs: buildDocInputs(), localeCode: localeCode, nativeLanguage: nativeLanguage,
                outreachMode: $outreachMode, outreachLanguage: $outreachLanguage,
                editableSubject: $editableSubject, editableBody: $editableBody,
                draftResult: draftResult, isGeneratingDraft: isGeneratingDraft, draftError: draftError,
                onGenerate: { generateOutreachDraft(forceRefresh: $0) },
                onCopyBilingual: copyBilingualDraft, onOpenInCompose: openInCompose, onClose: { dismiss() }
            )
        } else {
            VStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "envelope.badge.shield.half.filled").font(.system(size: 28, weight: .medium)).foregroundStyle(palette.accentAi)
                Text(l("hub_ai.outreach.need_synthesis")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 360)
                if selectedItems.count >= AttachmentsHubAiEngine.minDocuments {
                    Button(l("hub_ai.sidebar.compile_btn")) { runSynthesis(forceRefresh: false) }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space5)
        }
    }

    private func errorBanner(_ message: String, retry: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(2)
            Spacer(minLength: 4)
            Button(l("hub_ai.studio.refresh"), action: retry).buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }.padding(.horizontal, 10).padding(.vertical, 7).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    // MARK: - Actions & Live AI Execution

    private func bootstrapIfNeeded() {
        guard !didInitialize else { return }
        didInitialize = true
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)

        let defaultParallel: TranslationTargetLanguage = localeCode.lowercased().hasPrefix("zh") ? .en : .zhHans
        targetLanguage = defaultParallel
        outreachLanguage = defaultParallel

        let visible = store.combinedVisibleAttachments()
        let demo = AttachmentsHubAiEngine.demoBundle(localeCode: localeCode)
        var textMap: [String: String] = [:]
        for input in demo.inputs { textMap[input.id] = input.extractedText }
        demoTextsById = textMap

        if isDemoActive || visible.count < AttachmentsHubAiEngine.minDocuments {
            var seen = Set<String>()
            catalogItems = (demo.items + visible).filter { seen.insert($0.id).inserted }
            selectedIds = Set(demo.items.map(\.id))
        } else {
            catalogItems = visible
            if let anchorId = store.selectedAttachmentId, let anchor = visible.first(where: { $0.id == anchorId }) {
                let sameMsg = visible.filter { $0.messageId == anchor.messageId || $0.subject == anchor.subject }
                selectedIds = Set((sameMsg.count >= 2 ? sameMsg : Array(visible.prefix(3))).prefix(AttachmentsHubAiEngine.maxDocuments).map(\.id))
            } else {
                selectedIds = Set(visible.prefix(3).map(\.id))
            }
        }
        if selectedItems.count >= AttachmentsHubAiEngine.minDocuments { runSynthesis(forceRefresh: false) }
    }

    private func toggleSelection(_ id: String) {
        if selectedIds.contains(id) { selectedIds.remove(id) }
        else if selectedIds.count < AttachmentsHubAiEngine.maxDocuments { selectedIds.insert(id) }
    }

    private func selectSameThread() {
        let anchor = selectedItems.first ?? store.selectedAttachmentId.flatMap { id in catalogItems.first(where: { $0.id == id }) } ?? catalogItems.first
        guard let anchor else { return }
        let matched = catalogItems.filter { $0.messageId == anchor.messageId || (!anchor.subject.isEmpty && $0.subject == anchor.subject) }
        selectedIds = Set(matched.prefix(AttachmentsHubAiEngine.maxDocuments).map(\.id))
    }

    private func selectTopFive() { selectedIds = Set(catalogItems.prefix(5).map(\.id)) }

    private func selectDocsPriority() {
        let prioritized = catalogItems.sorted {
            (($0.category == .pdfInvoice || $0.category == .documents) ? 0 : 1) < (($1.category == .pdfInvoice || $1.category == .documents) ? 0 : 1)
        }
        selectedIds = Set(prioritized.prefix(5).map(\.id))
    }

    private func loadAndSelectDemoBundle() {
        let demo = AttachmentsHubAiEngine.demoBundle(localeCode: localeCode)
        for input in demo.inputs { demoTextsById[input.id] = input.extractedText }
        var seen = Set<String>()
        catalogItems = (demo.items + catalogItems).filter { seen.insert($0.id).inserted }
        selectedIds = Set(demo.items.map(\.id))
        runSynthesis(forceRefresh: false)
    }

    private func resolvedText(for item: IndexedAttachmentItem) -> String? {
        if let txt = store.attachmentContentRecord(for: item.id)?.extractedText,
           !txt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return txt }
        return demoTextsById[item.id]
    }

    private func buildDocInputs() -> [AttachmentsHubAiDocInput] {
        selectedItems.prefix(AttachmentsHubAiEngine.maxDocuments).map { item in
            let threadId = store.messages.first(where: { $0.id == item.messageId })?.threadId
            return AttachmentsHubAiEngine.makeDocInput(item: item, extractedText: resolvedText(for: item), threadId: threadId)
        }
    }

    private func indexItem(_ item: IndexedAttachmentItem) async {
        indexingIds.insert(item.id); defer { indexingIds.remove(item.id) }
        await store.indexAttachmentContent(for: item, force: false)
    }

    private func runSynthesis(forceRefresh: Bool) {
        let docs = buildDocInputs()
        guard docs.count >= AttachmentsHubAiEngine.minDocuments else { return }
        compileTask?.cancel(); synthesisError = nil; draftResult = nil

        let targetLang = targetLanguage, uiLocale = localeCode
        let glossaryStore = TranslationGlossaryStore.shared
        let glossaryParams = glossaryStore.rpcGlossaryParams, glossaryFp = glossaryStore.glossaryFingerprint
        let cacheKey = AttachmentsHubAiEngine.synthesisCacheKey(docs: docs, targetLanguage: targetLang, uiLocaleCode: uiLocale, glossaryFingerprint: glossaryFp)

        if !isAiLive {
            synthesisResult = AttachmentsHubAiEngine.demoSynthesisResult(docs: docs, targetLanguage: targetLang, uiLocaleCode: uiLocale, glossaryTermCount: glossaryParams.count)
            return
        }

        isCompiling = true
        compileTask = Task { @MainActor in
            defer { if !Task.isCancelled { isCompiling = false } }
            if !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let decoded = AttachmentsHubAiEngine.decodeCacheEnvelope(cachedJson, as: AttachmentsHubAiSynthesisResult.self) {
                guard !Task.isCancelled else { return }
                var cachedResult = decoded; cachedResult.cached = true; synthesisResult = cachedResult
                return
            }
            do {
                let prompt = AttachmentsHubAiEngine.buildSynthesisPrompt(docs: docs, uiLocaleCode: uiLocale, targetLanguage: targetLang, glossary: glossaryParams)
                let response = try await store.client.aiCompleteText(
                    system: prompt.subject,
                    prompt: prompt.body,
                    scenario: "analysis",
                    outputLanguage: targetLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }
                let parsed = AttachmentsHubAiEngine.parseSynthesisResponse(
                    response.text, fallbackSubject: "", docs: docs,
                    targetLanguage: targetLang, uiLocaleCode: uiLocale, glossaryTermCount: glossaryParams.count, usedLiveAi: true
                )
                synthesisResult = parsed
                if parsed.usedLiveAi, let encoded = AttachmentsHubAiEngine.encodeCacheEnvelope(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch is CancellationError { return } catch {
                guard !Task.isCancelled else { return }
                synthesisError = lf("hub_ai.error.prefix", error.localizedDescription)
                if synthesisResult == nil {
                    synthesisResult = AttachmentsHubAiEngine.demoSynthesisResult(docs: docs, targetLanguage: targetLang, uiLocaleCode: uiLocale, glossaryTermCount: glossaryParams.count)
                }
            }
        }
    }

    private func generateOutreachDraft(forceRefresh: Bool) {
        guard let synthesis = synthesisResult else { return }
        let docs = buildDocInputs(); guard !docs.isEmpty else { return }
        draftTask?.cancel(); draftError = nil

        let mode = outreachMode, targetLang = outreachLanguage, nativeLang = nativeLanguage
        let glossaryStore = TranslationGlossaryStore.shared
        let glossaryParams = glossaryStore.rpcGlossaryParams, glossaryFp = glossaryStore.glossaryFingerprint
        let cacheKey = AttachmentsHubAiEngine.draftCacheKey(docs: docs, mode: mode, targetLanguage: targetLang, uiLocaleCode: localeCode, glossaryFingerprint: glossaryFp)

        if !isAiLive {
            let demoDraft = AttachmentsHubAiEngine.demoOutreachDraft(
                docs: docs, synthesis: synthesis, mode: mode, targetLanguage: targetLang, nativeLanguage: nativeLang, glossaryTermCount: glossaryParams.count
            )
            draftResult = demoDraft; editableSubject = demoDraft.subject; editableBody = demoDraft.body
            return
        }

        isGeneratingDraft = true
        draftTask = Task { @MainActor in
            defer { if !Task.isCancelled { isGeneratingDraft = false } }
            if !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let decoded = AttachmentsHubAiEngine.decodeCacheEnvelope(cachedJson, as: AttachmentsHubAiDraftResult.self) {
                guard !Task.isCancelled else { return }
                var cachedDraft = decoded; cachedDraft.cached = true; draftResult = cachedDraft
                editableSubject = cachedDraft.subject; editableBody = cachedDraft.body
                return
            }
            do {
                let prompt = AttachmentsHubAiEngine.buildOutreachDraftPrompt(
                    docs: docs, synthesis: synthesis, mode: mode, targetLanguage: targetLang, nativeLanguage: nativeLang, glossary: glossaryParams
                )
                let response = try await store.client.aiCompleteText(
                    system: prompt.subject,
                    prompt: prompt.body,
                    scenario: "compose",
                    outputLanguage: targetLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }
                let parsed = AttachmentsHubAiEngine.parseOutreachDraftResponse(
                    response.text, fallbackSubject: "", docs: docs, synthesis: synthesis,
                    mode: mode, targetLanguage: targetLang, nativeLanguage: nativeLang, glossaryTermCount: glossaryParams.count, usedLiveAi: true
                )
                draftResult = parsed; editableSubject = parsed.subject; editableBody = parsed.body
                if parsed.usedLiveAi, let encoded = AttachmentsHubAiEngine.encodeCacheEnvelope(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch is CancellationError { return } catch {
                guard !Task.isCancelled else { return }
                draftError = lf("hub_ai.error.prefix", error.localizedDescription)
            }
        }
    }

    private func openAiSettings() { store.selectedSettingsTab = .ai; openSettings() }

    private func copySynthesisMarkdown() {
        guard let synthesisResult else { return }
        let md = AttachmentsHubAiEngine.exportBilingualMarkdown(docs: buildDocInputs(), result: synthesisResult, localeCode: localeCode)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(md, forType: .string)
        store.showActionToast(l("hub_ai.toast.md_copied"))
    }

    private func copyBilingualDraft() {
        guard let draftResult else { return }
        let combined = "[\(draftResult.targetLanguage)]\n\(editableSubject)\n\n\(editableBody)\n\n---\n[\(nativeLanguage.nativeName)]\n\(draftResult.backTranslationSubject)\n\n\(draftResult.backTranslation)"
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(combined, forType: .string)
        store.showActionToast(l("hub_ai.toast.draft_copied"))
    }

    private func openInCompose() {
        guard let draft = draftResult else { return }
        store.prepareNewCompose()
        let acctId = store.composeState.accountId.isEmpty ? (store.accounts.first?.id ?? "") : store.composeState.accountId
        if draft.mode == .vendorDiscrepancyClarification,
           let recipient = selectedItems.first?.senderAddr,
           !recipient.isEmpty,
           !recipient.contains("@acmecloud.jp") || isDemoActive {
            store.composeState.to = recipient
        }
        store.composeState.subject = editableSubject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: editableBody, signature: store.signatureForAccount(id: acctId, context: .newMessage)
        )
        store.composeState.suggestedTranslateLanguage = TranslationTargetLanguage.from(code: draft.targetLanguage)
        openWindow(id: "compose"); dismiss(); store.showActionToast(l("hub_ai.toast.compose_ready"))
    }

    private func l(_ key: String) -> String { AttachmentsHubAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}
