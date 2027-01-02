import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

/// Full 840×620 native macOS Atelier studio for Attachment AI Brief, Key Facts,
/// Paragraph-Aligned Bilingual Translation, and Multi-Turn Document Q&A.
package struct AttachmentAiStudioSheetView: View {
    package let target: AttachmentAiStudioLaunchTarget
    @Bindable package var store: AppStore

    @Environment(\.dismiss) var dismiss
    @Environment(\.plumePalette) var palette
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) var openWindow
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var activeTab: AttachmentAiStudioTab
    @State private var briefLanguage: AttachmentAiLanguageOption = .zhCN
    @State var translationLanguage: AttachmentAiLanguageOption = .zhCN
    @State private var displayMode: AttachmentTranslationDisplayMode = .bilingual

    @State private var brief: AttachmentAiBrief?
    @State private var briefFromCache = false
    @State private var isLoadingBrief = false
    @State private var briefError: String?

    @State var bilingualDoc: AttachmentBilingualDocument?
    @State var translationFromCache = false
    @State var isTranslating = false
    @State var translatingParagraphCount = 0
    @State var translationError: String?
    @State var activeChunkIndex = 0
    @State var totalChunks = 0
    @State var translatedParagraphCount = 0
    @State var chunkTranslationWasTruncated = false
    @State var chunkTranslationStopped = false
    @State var translationTask: Task<Void, Never>?

    @State var streamingQaTurns: [AttachmentStreamingQaTurn] = []
    @State var qaAnswerMode: AttachmentQaAnswerMode = .bilingualCited
    @State var qaLanguage: AttachmentAiLanguageOption = .zhCN
    @State var questionInput = ""
    @State var activeQuestion = ""
    @State var askError: String?
    @State var ownedQaStreamId: String?
    @State var isStartingQaStream = false
    @State var isDemoQaStreaming = false
    @State var isDemoQaReasoningActive = false
    @State var demoQaTask: Task<Void, Never>?
    @State var demoQaStreamedText = ""
    @State var demoQaReasoningText = ""
    @State var demoQaTtftMs: Int?
    @State var demoQaCps: Double = 0
    @State var isQaReasoningExpanded = false
    @State var minedGlossaryTerms: [AttachmentMinedGlossaryCandidate] = []
    @State var isMiningTerms = false
    @State var termMiningTask: Task<Void, Never>?
    @State var lockingTermIds: Set<String> = []

    @State private var isExtractingText = false
    @State var localFeedback: String?

    var item: IndexedAttachmentItem { target.item }
    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    var isAiLive: Bool { store.settings.ai.enabled }
    private var canRunAi: Bool { isAiLive || isDemoActive }

    private var safetyReport: AttachmentSafetyReport {
        AttachmentSafetyAnalyzer.assess(filename: item.filename, contentType: item.contentType, sizeBytes: item.sizeBytes)
    }

    var extractedText: String {
        store.attachmentContentRecord(for: item.id)?.extractedText.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    var hasExtractedText: Bool { !extractedText.isEmpty }

    package init(target: AttachmentAiStudioLaunchTarget, store: AppStore) {
        self.target = target
        self.store = store
        self._activeTab = State(initialValue: target.initialTab)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            tabBar
            Divider().overlay(palette.borderSubtle)

            Group {
                if safetyReport.isHighRisk {
                    statusStateView(icon: "exclamationmark.shield.fill", tint: palette.accentDanger, title: l("att_ai.badge.high_risk"), bodyText: l("att_ai.sheet.high_risk_body"))
                } else if !canRunAi {
                    aiDisabledState
                } else if isExtractingText {
                    centeredProgress(l("att_ai.card.extracting"))
                } else if !hasExtractedText {
                    emptyTabPlaceholder(icon: "doc.text.magnifyingglass", title: l("att_ai.sheet.no_text_title"), subtitle: l("att_ai.sheet.no_text_body"), buttonTitle: l("att_ai.sheet.extract_now")) {
                        Task { await extractTextIfNeeded(force: true) }
                    }
                } else {
                    switch activeTab {
                    case .brief: briefTabView
                    case .bilingual: bilingualTabView
                    case .ask: askTabView
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 840, height: 620)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .onDisappear {
            cancelChunkedTranslation(markStopped: false)
            cleanupStreamingQa()
        }
        .onChange(of: AiCompleteStreamHub.shared.isStreaming) { _, nowStreaming in
            handleQaStreamStateChange(nowStreaming: nowStreaming)
        }
        .onChange(of: AiCompleteStreamHub.shared.activeStreamId) { oldId, newId in
            handleQaStreamIdChange(oldId: oldId, newId: newId)
        }
        .onChange(of: AiCompleteStreamHub.shared.isReasoningActive) { wasActive, nowActive in
            handleQaReasoningActiveChange(wasActive: wasActive, nowActive: nowActive)
        }
        .task(id: target.id) { await bootstrapStudio() }
    }

    // MARK: - Header & Tabs

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("att_ai.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if isAiLive {
                        AttachmentAiStudioThemeHelpers.statusPill(l("att_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    } else if isDemoActive {
                        AttachmentAiStudioThemeHelpers.statusPill(l("att_ai.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    } else {
                        AttachmentAiStudioThemeHelpers.statusPill(l("att_ai.badge.ai_off"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    }
                    if (activeTab == .brief && briefFromCache) || (activeTab == .bilingual && translationFromCache) {
                        AttachmentAiStudioThemeHelpers.statusPill(l("att_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    }
                }
                Text("\(safetyReport.sanitizedDisplayName) · \(item.formattedSize(locale: store.effectiveLocale)) · \(item.displaySender)")
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeIconButton(systemImage: "xmark", size: 26, iconSize: 11, helpText: l("att_ai.action.close"), accessibilityLabelText: l("att_ai.action.close")) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(AttachmentAiStudioTab.allCases) { tab in
                let isSelected = activeTab == tab
                Button { activeTab = tab } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.systemImage).font(.system(size: 11.5, weight: .semibold))
                        Text(l(tab.l10nKey)).plumeFont(PlumeTypography.callout).fontWeight(isSelected ? .semibold : .medium)
                    }
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(isSelected ? palette.accentAiSoft : Color.clear))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(isSelected ? palette.accentAi.opacity(palette.isDark ? 0.35 : 0.24) : Color.clear, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
            }

            Spacer()

            if hasExtractedText {
                Text(AttachmentContentIndexL10n.format("attachment_index.detail.chars_count", localeCode: localeCode, Int64(extractedText.count)))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).monospacedDigit()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8)
        .background(palette.canvasList)
    }

    // MARK: - Tab 1: Brief & Facts

    private var briefTabView: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("att_ai.brief.language")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $briefLanguage) {
                    ForEach(AttachmentAiLanguageOption.allCases) { Text($0.nativeTitle).tag($0) }
                }
                .labelsHidden().frame(width: 132)
                .onChange(of: briefLanguage) { _, _ in
                    Task { await loadOrGenerateBrief(forceRefresh: false, autoGenerateIfMissing: true) }
                }

                Spacer()

                if let brief {
                    AttachmentAiStudioThemeHelpers.secondaryActionButton(icon: "doc.on.doc", title: l("att_ai.brief.copy_markdown"), palette: palette) {
                        copyText(AttachmentAiStudioEngine.exportBriefMarkdown(item: item, brief: brief, localeCode: localeCode), toastKey: "att_ai.toast.brief_copied")
                    }
                }
                AttachmentAiStudioThemeHelpers.primaryActionButton(
                    icon: brief == nil ? "sparkles" : "arrow.clockwise",
                    title: brief == nil ? l("att_ai.card.generate_brief") : l("att_ai.card.regenerate"),
                    palette: palette,
                    disabled: isLoadingBrief
                ) {
                    Task { await loadOrGenerateBrief(forceRefresh: true, autoGenerateIfMissing: true) }
                }
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 10).background(palette.canvasDetail)

            Divider().overlay(palette.borderSubtle)

            if isLoadingBrief {
                centeredProgress(l("att_ai.brief.loading"))
            } else if let briefError {
                centeredError(briefError) { Task { await loadOrGenerateBrief(forceRefresh: true, autoGenerateIfMissing: true) } }
            } else if let brief {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                        briefTldrSection(brief)
                        if !brief.keyFacts.isEmpty { briefKeyFactsSection(brief.keyFacts) }
                        if !brief.riskHighlights.isEmpty { briefRisksSection(brief.riskHighlights) }
                        if !brief.suggestedActions.isEmpty { briefActionsSection(brief.suggestedActions) }
                    }
                    .padding(PlumeMetrics.space4)
                }
            } else {
                emptyTabPlaceholder(icon: "sparkles.rectangle.stack", title: l("att_ai.brief.empty_title"), subtitle: l("att_ai.brief.empty_subtitle"), buttonTitle: l("att_ai.card.generate_brief")) {
                    Task { await loadOrGenerateBrief(forceRefresh: false, autoGenerateIfMissing: true) }
                }
            }
        }
    }

    private func briefTldrSection(_ brief: AttachmentAiBrief) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(l("att_ai.brief.tldr")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                if !brief.documentType.isEmpty {
                    AttachmentAiStudioThemeHelpers.statusPill(brief.documentType, fg: palette.accentAi, bg: palette.accentAiSoft)
                }
                Spacer()
            }
            Text(brief.tldr)
                .plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3 + 2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private func briefKeyFactsSection(_ facts: [AttachmentAiFact]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(l("att_ai.brief.key_facts")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            LazyVGrid(columns: [GridItem(.flexible(minimum: 200), spacing: PlumeMetrics.space3), GridItem(.flexible(minimum: 200), spacing: PlumeMetrics.space3)], spacing: PlumeMetrics.space3) {
                ForEach(facts) { fact in
                    HStack(alignment: .top, spacing: 10) {
                        ZStack {
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(AttachmentAiStudioThemeHelpers.factSoftBg(fact.kind, palette: palette))
                            Image(systemName: fact.kind.systemImage).font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AttachmentAiStudioThemeHelpers.factTint(fact.kind, palette: palette))
                        }
                        .frame(width: 28, height: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(fact.label).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            Text(fact.value).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(PlumeMetrics.space3)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
    }

    private func briefRisksSection(_ risks: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(l("att_ai.brief.risks")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentWarning)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(risks.enumerated()), id: \.offset) { _, risk in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentWarning).padding(.top, 2)
                        Text(risk).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(PlumeMetrics.space3 + 2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentWarningSoft))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.accentWarning.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1))
        }
    }

    private func briefActionsSection(_ actions: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(l("att_ai.brief.actions")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(actions.enumerated()), id: \.offset) { idx, action in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(idx + 1)").plumeFont(PlumeTypography.timestamp).fontWeight(.bold).foregroundStyle(palette.accentPrimary)
                            .frame(width: 18, height: 18).background(Circle().fill(palette.accentPrimarySoft))
                        Text(action).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(PlumeMetrics.space3 + 2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    // MARK: - Tab 2: Bilingual Translation

    private var bilingualTabView: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("att_ai.bilingual.target_lang")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $translationLanguage) {
                    ForEach(AttachmentAiLanguageOption.allCases) { Text($0.nativeTitle).tag($0) }
                }
                .labelsHidden().frame(width: 126)
                .onChange(of: translationLanguage) { _, _ in
                    Task { await loadOrTranslateDocument(forceRefresh: false, autoRunIfMissing: true) }
                }

                Picker("", selection: $displayMode) {
                    ForEach(AttachmentTranslationDisplayMode.allCases) { Text(l($0.l10nKey)).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 224)

                Spacer()

                if let doc = bilingualDoc {
                    AttachmentAiStudioThemeHelpers.secondaryActionButton(icon: "doc.on.doc", title: l("att_ai.bilingual.copy_all"), palette: palette) {
                        copyText(AttachmentAiStudioEngine.exportTranslationText(item: item, document: doc, mode: displayMode), toastKey: "att_ai.toast.translation_copied")
                    }
                }
                AttachmentAiStudioThemeHelpers.primaryActionButton(
                    icon: bilingualDoc == nil ? "character.book.closed" : "arrow.clockwise",
                    title: bilingualDoc == nil ? l("att_ai.bilingual.translate_now") : l("att_ai.bilingual.retranslate"),
                    palette: palette,
                    disabled: isTranslating
                ) {
                    Task { await loadOrTranslateDocument(forceRefresh: true, autoRunIfMissing: true) }
                }
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 10).background(palette.canvasDetail)

            Divider().overlay(palette.borderSubtle)

            if isTranslating && totalChunks > 0 {
                chunkProgressBanner
                Divider().overlay(palette.borderSubtle)
            } else if !isTranslating && chunkTranslationStopped {
                chunkStoppedBanner
                Divider().overlay(palette.borderSubtle)
            }

            if isTranslating && bilingualDoc == nil {
                centeredProgress(lf("att_ai.bilingual.loading", Int64(max(1, translatingParagraphCount))))
            } else if let translationError, bilingualDoc == nil {
                centeredError(translationError) { Task { await loadOrTranslateDocument(forceRefresh: true, autoRunIfMissing: true) } }
            } else if let doc = bilingualDoc {
                VStack(spacing: 0) {
                    if let translationError {
                        chunkInlineErrorBanner(translationError)
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                            HStack(spacing: 8) {
                                if !doc.translatedTitle.isEmpty {
                                    Text(doc.translatedTitle).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                                }
                                Spacer()
                                AttachmentAiStudioThemeHelpers.statusPill(lf("att_ai.bilingual.paragraphs_count", Int64(doc.paragraphs.count)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                            }

                            if displayMode == .bilingual {
                                HStack(spacing: PlumeMetrics.space3) {
                                    Text(l("att_ai.bilingual.original_col")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary).frame(maxWidth: .infinity, alignment: .leading)
                                    Text(l("att_ai.bilingual.translated_col")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi).frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.horizontal, 4)
                            }

                            ForEach(doc.paragraphs) { bilingualParagraphCard($0) }

                            if chunkTranslationWasTruncated {
                                chunkTruncatedFootnoteBanner
                            }
                        }
                        .padding(PlumeMetrics.space4)
                    }
                }
            } else {
                emptyTabPlaceholder(icon: "character.book.closed", title: l("att_ai.bilingual.empty_title"), subtitle: l("att_ai.bilingual.empty_subtitle"), buttonTitle: l("att_ai.bilingual.translate_now")) {
                    Task { await loadOrTranslateDocument(forceRefresh: false, autoRunIfMissing: true) }
                }
            }
        }
    }

    private func bilingualParagraphCard(_ paragraph: AttachmentBilingualParagraph) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("#\(paragraph.index + 1)").plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary).monospacedDigit()
                Spacer()
                Button {
                    let resolvedTranslation = paragraph.translatedText.isEmpty ? paragraph.originalText : paragraph.translatedText
                    let payload = switch displayMode {
                    case .bilingual: "\(paragraph.originalText)\n\n\(resolvedTranslation)"
                    case .translatedOnly: resolvedTranslation
                    case .originalOnly: paragraph.originalText
                    }
                    copyParagraph(payload, index: paragraph.index + 1)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "doc.on.doc").font(.system(size: 10, weight: .medium))
                        Text(l("att_ai.bilingual.copy_paragraph")).plumeFont(PlumeTypography.timestamp)
                    }
                    .foregroundStyle(palette.inkSecondary)
                }
                .buttonStyle(.plain)
            }

            let isPending = paragraph.translatedText.isEmpty
            switch displayMode {
            case .bilingual:
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    Text(paragraph.originalText)
                        .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                    Text(isPending ? (isTranslating ? "…" : paragraph.originalText) : paragraph.translatedText)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(isPending ? palette.inkTertiary : palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            case .translatedOnly:
                Text(isPending ? (isTranslating ? "…" : paragraph.originalText) : paragraph.translatedText)
                    .plumeFont(PlumeTypography.body)
                    .foregroundStyle(isPending ? palette.inkTertiary : palette.inkPrimary)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            case .originalOnly:
                Text(paragraph.originalText).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard.opacity(0.65)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Guard & Footer States

    private var aiDisabledState: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles").font(.system(size: 30)).foregroundStyle(palette.accentAi)
            Text(l("att_ai.sheet.ai_disabled_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(l("att_ai.sheet.ai_disabled_body")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 480)
            AttachmentAiStudioThemeHelpers.primaryActionButton(icon: "gearshape", title: l("att_ai.sheet.open_settings"), palette: palette) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    func statusStateView(icon: String, tint: Color, title: String, bodyText: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 28, weight: .light)).foregroundStyle(tint)
            Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(bodyText).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 480)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func centeredProgress(_ message: String) -> some View {
        VStack(spacing: 10) {
            ProgressView().controlSize(.regular)
            Text(message).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func centeredError(_ message: String, retry: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 26)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).multilineTextAlignment(.center).frame(maxWidth: 480)
            AttachmentAiStudioThemeHelpers.primaryActionButton(icon: "arrow.clockwise", title: l("att_ai.action.retry"), palette: palette, action: retry)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func emptyTabPlaceholder(icon: String, title: String, subtitle: String, buttonTitle: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 28, weight: .light)).foregroundStyle(palette.accentAi)
            Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 460)
            AttachmentAiStudioThemeHelpers.primaryActionButton(icon: "sparkles", title: buttonTitle, palette: palette, action: action).padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "lock.shield").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            Text(localFeedback ?? l("att_ai.sheet.safety_note"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(localFeedback != nil ? palette.accentSuccess : palette.inkTertiary)
                .lineLimit(1)
            Spacer()
            AttachmentAiStudioThemeHelpers.secondaryActionButton(icon: "xmark", title: l("att_ai.action.close"), palette: palette) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 10).background(palette.canvasDetail)
    }

    // MARK: - Studio Data Flows

    private func bootstrapStudio() async {
        let defaultLang = AttachmentAiLanguageOption.defaultFor(settingsTarget: store.settings.ai.targetLanguage, localeCode: localeCode)
        briefLanguage = defaultLang
        translationLanguage = defaultLang
        qaLanguage = defaultLang
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        guard !safetyReport.isHighRisk, canRunAi else { return }

        if !hasExtractedText { await extractTextIfNeeded(force: false) }
        guard hasExtractedText else { return }

        await loadOrGenerateBrief(forceRefresh: false, autoGenerateIfMissing: target.initialTab == .brief && target.autoTriggerOnOpen)
        await loadOrTranslateDocument(forceRefresh: false, autoRunIfMissing: target.initialTab == .bilingual && target.autoTriggerOnOpen)
    }

    private func extractTextIfNeeded(force: Bool) async {
        isExtractingText = true
        defer { isExtractingText = false }
        await store.indexAttachmentContent(for: item, force: force)
    }

    private func loadOrGenerateBrief(forceRefresh: Bool, autoGenerateIfMissing: Bool) async {
        briefError = nil
        let lang = briefLanguage.rawValue
        let cacheKey = AttachmentAiStudioEngine.briefCacheKey(itemId: item.id, language: lang)

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = AttachmentAiStudioEngine.decodeBriefCache(cachedJson),
           !(cached.isDemoFallback && isAiLive) {
            brief = cached; briefFromCache = true; return
        }
        guard autoGenerateIfMissing else { brief = nil; briefFromCache = false; return }
        guard hasExtractedText else { briefError = l("att_ai.error.no_text"); return }

        isLoadingBrief = true
        defer { isLoadingBrief = false }

        if isAiLive {
            do {
                let instruction = AttachmentAiStudioEngine.buildBriefInstruction(item: item, extractedText: extractedText, outputLanguage: lang)
                let result = try await store.client.aiDraftReply(messageId: item.messageId, instruction: instruction, outputLanguage: lang)
                let parsed = AttachmentAiStudioEngine.parseBriefResponse(result.body, outputLanguage: lang, fallbackFilename: item.filename)
                brief = parsed; briefFromCache = false
                if let encoded = AttachmentAiStudioEngine.encodeBriefCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                AttachmentAiStudioCacheBus.shared.publishBrief(parsed, itemId: item.id, language: lang)
            } catch { briefError = lf("att_ai.error.generic", error.localizedDescription) }
        } else if isDemoActive {
            let demo = AttachmentAiStudioEngine.demoBrief(for: item, extractedText: extractedText, outputLanguage: lang)
            brief = demo; briefFromCache = false
            if let encoded = AttachmentAiStudioEngine.encodeBriefCache(demo) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            AttachmentAiStudioCacheBus.shared.publishBrief(demo, itemId: item.id, language: lang)
        }
    }

    // MARK: - Helpers

    private func copyText(_ text: String, toastKey: String) {
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(text, forType: .string)
        let msg = l(toastKey); localFeedback = msg; store.showActionToast(msg)
    }

    private func copyParagraph(_ text: String, index: Int) {
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(text, forType: .string)
        let msg = lf("att_ai.toast.paragraph_copied", Int64(index)); localFeedback = msg; store.showActionToast(msg)
    }

    func l(_ key: String) -> String { AttachmentAiStudioL10n.string(key, localeCode: localeCode) }
    func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}
