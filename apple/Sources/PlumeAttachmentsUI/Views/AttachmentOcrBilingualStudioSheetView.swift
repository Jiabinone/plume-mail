import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

/// Interactive Atelier studio (`980×680`) for on-device multilingual Apple Vision OCR,
/// AI OCR artifact repair, glossary-locked bilingual translation, Fact-Guard verification, and Q&A.
package struct AttachmentOcrBilingualStudioSheetView: View {
    @Bindable package var store: AppStore
    package let item: IndexedAttachmentItem
    package let onOpenReplyDraft: (String, String, TranslationTargetLanguage?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.openSettings) private var openSettings

    @State private var ocrPreset: AttachmentOcrLanguagePreset = .autoMultilingual
    @State private var targetLanguage: TranslationTargetLanguage = .zhHans
    @State private var tone: TranslationTone = .natural
    @State private var activeTab: AttachmentOcrStudioTab = .bilingual
    @State private var selectedPageFilter: Int?

    @State private var cachedBytes: Data?
    @State private var ocrResult: AttachmentStructuredOcrResult?
    @State private var report: AttachmentOcrBilingualReport?
    @State private var editableCleanedOcr = ""
    @State private var qaTurns: [AttachmentOcrQaTurn] = []
    @State private var questionInput = ""

    @State private var isLoadingOcr = false
    @State private var isRunningAi = false
    @State private var isAsking = false
    @State private var errorMessage: String?
    @State private var qaErrorMessage: String?
    @State private var feedbackText: String?
    @State private var scanTask: Task<Void, Never>?
    @State private var qaTask: Task<Void, Never>?

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool { store.composeTranslateLocalOnly && isAiLive && !isLocalEndpoint }
    private var canRunAi: Bool { isDemoActive || (isAiLive && !isCloudBlockedByPrivacy) }
    private var isBusy: Bool { isLoadingOcr || isRunningAi }

    private var safetyReport: AttachmentSafetyReport {
        AttachmentSafetyAnalyzer.assess(filename: item.filename, contentType: item.contentType, sizeBytes: item.sizeBytes)
    }

    private var filteredSegments: [AttachmentOcrBilingualSegment] {
        guard let segments = report?.segments else { return [] }
        guard let selectedPageFilter else { return segments }
        return segments.filter { $0.pageNumber == selectedPageFilter }
    }

    private var availablePages: [Int] {
        Array(Set(report?.segments.map(\.pageNumber) ?? [])).sorted()
    }

    package init(
        store: AppStore,
        item: IndexedAttachmentItem,
        onOpenReplyDraft: @escaping (String, String, TranslationTargetLanguage?) -> Void
    ) {
        self.store = store
        self.item = item
        self.onOpenReplyDraft = onOpenReplyDraft
        let defaultTarget = TranslationTargetLanguage.from(
            code: store.settings.ai.targetLanguage.isEmpty ? store.effectiveLocaleCode : store.settings.ai.targetLanguage
        )
        self._targetLanguage = State(initialValue: defaultTarget)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)

            if isCloudBlockedByPrivacy && !isDemoActive {
                privacyBanner(icon: "lock.shield.fill", tint: palette.accentWarning, softBg: palette.accentWarningSoft, message: lf("ocr_studio.banner.local_only_blocked", endpointHost))
                Divider().overlay(palette.borderSubtle)
            } else if !isAiLive && !isDemoActive {
                privacyBanner(icon: "cpu", tint: palette.accentPrimary, softBg: palette.accentPrimarySoft, message: l("ocr_studio.banner.ai_disabled"))
                Divider().overlay(palette.borderSubtle)
            }

            tabBar
            Divider().overlay(palette.borderSubtle)
            workspaceContent.frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 980, height: 680)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task(id: item.id) { TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode); startScanPipeline() }
        .onDisappear { scanTask?.cancel(); qaTask?.cancel(); scanTask = nil; qaTask = nil }
    }

    // MARK: - Header, Controls & Tabs

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1)
                Image(systemName: "doc.text.viewfinder").font(.system(size: 14.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }.frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("ocr_studio.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    statusPill(l("ocr_studio.badge.vision_local"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    aiPrivacyBadge
                    if let detected = report?.detectedSourceLanguage, !detected.isEmpty {
                        statusPill(lf("ocr_studio.badge.source_lang", detected.uppercased()), fg: palette.inkPrimary, bg: palette.surfaceSubtle)
                    }
                }
                Text("\(safetyReport.sanitizedDisplayName) · \(item.formattedSize(locale: store.effectiveLocale)) · \(l("ocr_studio.sheet.subtitle"))")
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            PlumeIconButton(systemImage: "xmark", size: 26, iconSize: 11, helpText: l("ocr_studio.action.close"), accessibilityLabelText: l("ocr_studio.action.close")) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasDetail)
    }

    @ViewBuilder
    private var aiPrivacyBadge: some View {
        if isDemoActive && !isAiLive {
            statusPill(l("ocr_studio.badge.demo_ai"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
        } else if isCloudBlockedByPrivacy {
            statusPill(l("ocr_studio.badge.local_only_blocked"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
        } else if !isAiLive {
            statusPill(l("ocr_studio.badge.ai_disabled"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        } else if isLocalEndpoint {
            statusPill(lf("ocr_studio.badge.local_ai", endpointHost), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        } else {
            statusPill(lf("ocr_studio.badge.cloud_ai", endpointHost), fg: palette.accentAi, bg: palette.accentAiSoft)
        }
    }

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                Text(l("ocr_studio.preset.label")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $ocrPreset) {
                    ForEach(AttachmentOcrLanguagePreset.allCases) { preset in
                        Text(preset.localizedTitle(localeCode: localeCode)).tag(preset)
                    }
                }.labelsHidden().controlSize(.small).frame(width: 195)
            }
            HStack(spacing: 6) {
                Text(l("ocr_studio.control.target_lang")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }.labelsHidden().controlSize(.small).frame(width: 120)
            }
            HStack(spacing: 5) {
                Text(l("ocr_studio.control.tone")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                ForEach([TranslationTone.natural, .formal, .technical]) { option in
                    let active = tone == option
                    Button { tone = option } label: {
                        Text(option.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 11, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(Capsule().fill(active ? palette.accentAiSoft : palette.surfaceSubtle))
                            .overlay(Capsule().strokeBorder(active ? palette.accentAi.opacity(0.4) : palette.borderSubtle, lineWidth: 1))
                    }.buttonStyle(.plain)
                }
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button { startScanPipeline() } label: {
                HStack(spacing: 6) {
                    if isBusy {
                        ProgressView().controlSize(.small).scaleEffect(0.75).frame(width: 12, height: 12)
                        Text(l("ocr_studio.action.scanning"))
                    } else {
                        Image(systemName: report == nil ? "viewfinder" : "arrow.clockwise").font(.system(size: 11, weight: .semibold))
                        Text(report == nil ? l("ocr_studio.action.run_scan") : l("ocr_studio.action.rescan"))
                    }
                }
                .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 6.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAi))
            }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(isBusy || safetyReport.isHighRisk)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 9).background(palette.canvasList)
    }

    private func privacyBanner(icon: String, tint: Color, softBg: Color, message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
            Text(message).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary).lineLimit(2)
            Spacer(minLength: 8)
            Button(l("ocr_studio.action.open_settings")) {
                store.selectedSettingsTab = .ai; dismiss(); openSettings()
            }.plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentPrimary).buttonStyle(.plain)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 7).background(softBg)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(AttachmentOcrStudioTab.allCases) { tab in
                let isSelected = activeTab == tab
                Button { activeTab = tab } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.systemImage).font(.system(size: 11.5, weight: .semibold))
                        Text(l(tab.l10nKey)).plumeFont(PlumeTypography.callout).fontWeight(isSelected ? .semibold : .medium)
                    }
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(isSelected ? palette.accentAiSoft : Color.clear))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(isSelected ? palette.accentAi.opacity(0.35) : Color.clear, lineWidth: 1))
                }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
            }
            Spacer()
            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            if glossaryCount > 0 {
                statusPill(lf("ocr_studio.badge.glossary_active", Int64(glossaryCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
            if let ocr = ocrResult, ocr.status == .indexed {
                let pct = Int64((ocr.averageConfidence * 100).rounded())
                statusPill(lf("ocr_studio.badge.pages_confidence", Int64(ocr.scannedPageCount), Int64(max(1, ocr.totalPageCount)), pct), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8).background(palette.canvasDetail)
    }

    // MARK: - Main Workspace

    @ViewBuilder
    private var workspaceContent: some View {
        if safetyReport.isHighRisk {
            centeredState(icon: "exclamationmark.shield.fill", tint: palette.accentDanger, title: item.filename, body: l("ocr_studio.banner.high_risk"))
        } else if isLoadingOcr {
            centeredProgress(l("ocr_studio.state.loading_ocr"))
        } else if isRunningAi {
            centeredProgress(l("ocr_studio.state.loading_ai"))
        } else if let errorMessage {
            centeredState(icon: "exclamationmark.triangle.fill", tint: palette.accentDanger, title: item.filename, body: errorMessage)
        } else if ocrResult == nil || ocrResult?.status != .indexed {
            centeredState(icon: "doc.text.magnifyingglass", tint: palette.accentPrimary, title: l("ocr_studio.state.no_text_title"), body: l("ocr_studio.state.no_text_body"))
        } else {
            switch activeTab {
            case .bilingual: bilingualTabView
            case .facts: factsTabView
            case .rawAndQa: rawAndQaTabView
            }
        }
    }

    // MARK: - Tab 1: Bilingual Parallel

    private var bilingualTabView: some View {
        Group {
            if let report {
                VStack(spacing: 0) {
                    if availablePages.count > 1 {
                        pageFilterStrip(totalSegments: report.segments.count)
                        Divider().overlay(palette.borderSubtle)
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                            HStack(spacing: PlumeMetrics.space3) {
                                Text(l("ocr_studio.bilingual.original_col")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary).frame(maxWidth: .infinity, alignment: .leading)
                                Text(l("ocr_studio.bilingual.translated_col")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary).frame(maxWidth: .infinity, alignment: .leading)
                            }.padding(.horizontal, 4)
                            ForEach(filteredSegments) { segmentCard($0) }
                        }.padding(PlumeMetrics.space4)
                    }
                }
            } else {
                centeredState(icon: "character.book.closed", tint: palette.accentAi, title: l("ocr_studio.tab.bilingual"), body: l("ocr_studio.state.empty_bilingual"))
            }
        }
    }

    private func pageFilterStrip(totalSegments: Int) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                pagePill(title: lf("ocr_studio.bilingual.all_pages", Int64(totalSegments)), isSelected: selectedPageFilter == nil) { selectedPageFilter = nil }
                ForEach(availablePages, id: \.self) { page in
                    pagePill(title: lf("ocr_studio.bilingual.page_pill", Int64(page)), isSelected: selectedPageFilter == page) { selectedPageFilter = page }
                }
            }.padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8)
        }.background(palette.canvasList)
    }

    private func pagePill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(isSelected ? palette.accentAi.opacity(0.4) : palette.borderSubtle, lineWidth: 1))
        }.buttonStyle(.plain)
    }

    private func segmentCard(_ segment: AttachmentOcrBilingualSegment) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                statusPill(lf("ocr_studio.bilingual.page_tag", Int64(segment.pageNumber)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                ForEach(segment.matchedGlossaryTerms, id: \.self) { term in
                    HStack(spacing: 3) {
                        Image(systemName: "lock.fill").font(.system(size: 8.5, weight: .semibold))
                        Text(lf("ocr_studio.bilingual.glossary_hit", term)).font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(palette.accentAi).padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentAiSoft))
                }
                Spacer()
                Button { copyToClipboard("\(segment.cleanedOriginal)\n\n\(segment.translatedText)", toastKey: "ocr_studio.toast.segment_copied") } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.on.doc").font(.system(size: 10))
                        Text(l("ocr_studio.action.copy_segment")).plumeFont(PlumeTypography.timestamp)
                    }.foregroundStyle(palette.inkSecondary)
                }.buttonStyle(.plain)
            }
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                Text(segment.cleanedOriginal).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                Text(segment.translatedText).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard.opacity(0.7)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 2: Key Facts & Fact-Guard

    private var factsTabView: some View {
        Group {
            if let report {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        summaryAndConfidenceCard(report)
                        factGuardBanner(report.factGuard)
                        if !report.facts.isEmpty { factsGridCard(report.facts) }
                        if !report.actionItems.isEmpty { actionItemsCard(report.actionItems) }
                    }.padding(PlumeMetrics.space4)
                }
            } else {
                centeredState(icon: "checklist", tint: palette.accentPrimary, title: l("ocr_studio.tab.facts"), body: l("ocr_studio.facts.empty"))
            }
        }
    }

    private func summaryAndConfidenceCard(_ report: AttachmentOcrBilingualReport) -> some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14), elevation: .card) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(l("ocr_studio.facts.summary_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                    if !report.documentType.isEmpty { statusPill(report.documentType, fg: palette.accentAi, bg: palette.accentAiSoft) }
                    Spacer()
                }
                Text(report.summary).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                if !report.confidenceNote.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "waveform.path.ecg").font(.system(size: 11)).foregroundStyle(palette.accentPrimary)
                        Text("\(l("ocr_studio.facts.confidence_note")): \(report.confidenceNote)").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    }
                }
            }
        }
    }

    private func factGuardBanner(_ guardReport: AttachmentOcrFactGuardReport) -> some View {
        let passed = guardReport.isAllPreserved
        let fg = passed ? palette.accentSuccess : palette.accentWarning
        let bg = passed ? palette.accentSuccessSoft : palette.accentWarningSoft
        let headline = guardReport.checkedTokens.isEmpty ? l("ocr_studio.facts.guard_none")
            : (passed ? lf("ocr_studio.facts.guard_pass", Int64(guardReport.checkedTokens.count)) : lf("ocr_studio.facts.guard_warn", Int64(guardReport.missingTokens.count)))
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: passed ? "checkmark.shield.fill" : "exclamationmark.triangle.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(fg)
                Text(l("ocr_studio.facts.guard_title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(headline).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(fg)
            }
            if !guardReport.checkedTokens.isEmpty {
                AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(guardReport.checkedTokens, id: \.self) { token in
                        let isMissing = guardReport.missingTokens.contains(token)
                        Text(token).font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(isMissing ? palette.accentDanger : palette.inkPrimary)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Capsule().fill(isMissing ? palette.accentDangerSoft : palette.surfaceCard))
                            .overlay(Capsule().strokeBorder((isMissing ? palette.accentDanger : palette.borderSubtle).opacity(0.6), lineWidth: 1))
                    }
                }
            }
        }
        .padding(12)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(bg.opacity(palette.isDark ? 0.45 : 0.7)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(fg.opacity(0.3), lineWidth: 1))
    }

    private func factsGridCard(_ facts: [AttachmentOcrStructuredFact]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(l("ocr_studio.facts.grid_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(facts) { fact in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Image(systemName: fact.category.systemImage).font(.system(size: 10.5)).foregroundStyle(palette.accentPrimary)
                            Text(fact.label).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                            Spacer()
                            Text(l(fact.category.l10nKey)).font(.system(size: 9.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
                        }
                        Text(fact.translatedValue.isEmpty ? fact.value : fact.translatedValue)
                            .plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                        if !fact.translatedValue.isEmpty && fact.translatedValue != fact.value {
                            Text("\(l("ocr_studio.facts.original_val")): \(fact.value)").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).textSelection(.enabled)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
    }

    private func actionItemsCard(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(l("ocr_studio.facts.actions_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
            ForEach(Array(items.enumerated()), id: \.offset) { idx, action in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(idx + 1).").font(.system(size: 11.5, weight: .semibold, design: .monospaced)).foregroundStyle(palette.accentAi)
                    Text(action).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 3: Raw OCR & Follow-Up Q&A

    private var rawAndQaTabView: some View {
        HStack(spacing: 0) {
            rawOcrPane.frame(maxWidth: .infinity, maxHeight: .infinity)
            Rectangle().fill(palette.borderSubtle).frame(width: 1)
            qaPane.frame(width: 410).frame(maxHeight: .infinity)
        }
    }

    private var rawOcrPane: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(l("ocr_studio.raw.cleaned_heading")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                Spacer()
                Button { copyToClipboard(editableCleanedOcr, toastKey: "ocr_studio.toast.ocr_copied") } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.on.doc").font(.system(size: 10.5))
                        Text(l("ocr_studio.action.copy_ocr")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    }.foregroundStyle(palette.accentPrimary)
                }.buttonStyle(.plain).disabled(editableCleanedOcr.isEmpty)
            }
            TextEditor(text: $editableCleanedOcr)
                .font(.system(size: 12, design: .monospaced)).scrollContentBackground(.hidden).padding(8)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))

            if let pages = ocrResult?.pages, !pages.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("ocr_studio.raw.pages_heading")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                    AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
                        ForEach(pages) { page in
                            let conf = Int64((page.averageConfidence * 100).rounded())
                            statusPill(lf("ocr_studio.raw.page_metrics", Int64(page.pageNumber), Int64(page.lineCount), conf), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        }
                    }
                }
            }
        }.padding(PlumeMetrics.space4)
    }

    private var qaPane: some View {
        let prompts = AttachmentOcrBilingualEngine.suggestedQuestions(for: item, report: report, localeCode: localeCode)
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(l("ocr_studio.qa.heading")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                    Spacer()
                    if !qaTurns.isEmpty {
                        Button(l("ocr_studio.action.clear_qa")) { qaTurns.removeAll(); qaErrorMessage = nil }
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).buttonStyle(.plain)
                    }
                }
                AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(prompts, id: \.self) { prompt in
                        Button { submitQuestion(prompt) } label: {
                            Text(prompt).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(palette.surfaceSubtle))
                                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }.buttonStyle(.plain).disabled(isAsking || !canRunAi)
                    }
                }
            }.padding(PlumeMetrics.space3)
            Divider().overlay(palette.borderSubtle)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if qaTurns.isEmpty && !isAsking {
                        Text(l("ocr_studio.qa.empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).padding(.top, 18)
                    }
                    ForEach(qaTurns) { turn in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(turn.question).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkOnAccent)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentPrimary))
                                .frame(maxWidth: .infinity, alignment: .trailing)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(turn.answer).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                                if let quote = turn.evidenceQuote, !quote.isEmpty {
                                    Text("\(l("ocr_studio.qa.evidence")): \"\(quote)\"")
                                        .font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).padding(6)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                                }
                            }
                            .padding(9).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }
                    }
                    if isAsking {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small).scaleEffect(0.75)
                            Text(l("ocr_studio.qa.thinking")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        }
                    }
                }.padding(PlumeMetrics.space3)
            }

            if let qaErrorMessage {
                Text(qaErrorMessage).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentDanger).padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 5)
            }
            Divider().overlay(palette.borderSubtle)

            HStack(spacing: 6) {
                TextField(l("ocr_studio.qa.placeholder"), text: $questionInput)
                    .textFieldStyle(.plain).plumeFont(PlumeTypography.caption).padding(.horizontal, 9).padding(.vertical, 6.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    .onSubmit { submitQuestion(questionInput) }.disabled(isAsking || !canRunAi)
                Button { submitQuestion(questionInput) } label: {
                    Text(l("ocr_studio.action.ask")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 11).padding(.vertical, 6.5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAi))
                }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(isAsking || !canRunAi || questionInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.padding(PlumeMetrics.space3)
        }.background(palette.canvasList)
    }

    // MARK: - Footer & Shared Helpers

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "lock.shield").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            Text(feedbackText ?? l("ocr_studio.footer.privacy_note"))
                .plumeFont(PlumeTypography.timestamp).foregroundStyle(feedbackText != nil ? palette.accentSuccess : palette.inkTertiary).lineLimit(1)
            Spacer(minLength: PlumeMetrics.space2)
            Button {
                guard let report else { return }
                copyToClipboard(AttachmentOcrBilingualEngine.exportBilingualMarkdown(report: report, filename: item.filename, localeCode: localeCode), toastKey: "ocr_studio.toast.markdown_copied")
            } label: {
                Label(l("ocr_studio.action.copy_markdown"), systemImage: "doc.on.doc")
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 11).padding(.vertical, 6.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(report == nil)

            Button {
                guard let report else { return }
                let subject = AttachmentOcrBilingualEngine.buildReplyDraftSubject(report: report, item: item, localeCode: localeCode)
                let body = AttachmentOcrBilingualEngine.buildReplyDraftBody(report: report, filename: item.filename, localeCode: localeCode)
                onOpenReplyDraft(subject, body, report.targetLanguage); dismiss()
            } label: {
                Label(l("ocr_studio.action.open_reply_draft"), systemImage: "arrowshape.turn.up.left.fill")
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 12).padding(.vertical, 6.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimary))
            }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(report == nil)
        }.padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 10).background(palette.canvasDetail)
    }

    private func statusPill(_ title: String, fg: Color, bg: Color) -> some View {
        Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    private func centeredProgress(_ message: String) -> some View {
        VStack(spacing: 10) { ProgressView().controlSize(.regular); Text(message).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary) }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func centeredState(icon: String, tint: Color, title: String, body: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 28, weight: .light)).foregroundStyle(tint)
            Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(body).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 480)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space5)
    }

    // MARK: - OCR + AI Execution

    private func startScanPipeline() { scanTask?.cancel(); scanTask = Task { await runScanAndTranslate() } }

    private func runScanAndTranslate() async {
        guard !safetyReport.isHighRisk else { return }
        errorMessage = nil; selectedPageFilter = nil; isLoadingOcr = true

        let resolvedOcr: AttachmentStructuredOcrResult
        if isDemoActive {
            resolvedOcr = AttachmentOcrBilingualEngine.demoStructuredOcrResult(for: item, preset: ocrPreset)
        } else {
            do {
                let bytes = try await loadAttachmentBytes(), preset = ocrPreset
                let isImage = AttachmentVisionOCR.isImageSupported(filename: item.filename, contentType: item.contentType)
                resolvedOcr = await Task.detached(priority: .userInitiated) {
                    isImage ? AttachmentVisionOCR.extractStructuredFromImage(data: bytes, preset: preset)
                            : AttachmentVisionOCR.extractStructuredFromPDF(data: bytes, preset: preset)
                }.value
            } catch {
                guard !Task.isCancelled else { return }
                isLoadingOcr = false; errorMessage = lf("ocr_studio.error.download_failed", error.localizedDescription); return
            }
        }
        guard !Task.isCancelled else { return }
        ocrResult = resolvedOcr; editableCleanedOcr = resolvedOcr.combinedText; isLoadingOcr = false
        guard resolvedOcr.status == .indexed, !resolvedOcr.combinedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { report = nil; return }
        guard canRunAi else { report = nil; if activeTab != .rawAndQa { activeTab = .rawAndQa }; return }

        isRunningAi = true; defer { isRunningAi = false }
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossary = TranslationGlossaryStore.shared.enabledEntries
        if isAiLive {
            do {
                let prompts = AttachmentOcrBilingualEngine.buildScanTranslatePrompts(
                    item: item, ocrResult: resolvedOcr, targetLanguage: targetLanguage, tone: tone, glossaryEntries: glossary, localeCode: localeCode
                )
                let res = try await store.client.aiCompleteText(
                    system: prompts.system, prompt: prompts.user, scenario: "translation",
                    outputLanguage: targetLanguage.aiLanguageCode, responseFormat: "json", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                guard !Task.isCancelled else { return }
                let parsed = AttachmentOcrBilingualEngine.parseScanTranslateResponse(
                    res.text, ocrResult: resolvedOcr, targetLanguage: targetLanguage, tone: tone, glossaryEntries: glossary, isDemoFallback: false
                )
                report = parsed; editableCleanedOcr = parsed.cleanedFullText
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = lf("ocr_studio.error.ai_failed", error.localizedDescription)
            }
        } else if isDemoActive {
            let demo = AttachmentOcrBilingualEngine.demoReport(for: item, ocrResult: resolvedOcr, targetLanguage: targetLanguage, tone: tone, glossaryEntries: glossary, localeCode: localeCode)
            report = demo; editableCleanedOcr = demo.cleanedFullText
        }
    }

    private func loadAttachmentBytes() async throws -> Data {
        if let cachedBytes { return cachedBytes }
        let dl = try await store.client.downloadAttachment(messageId: item.messageId, partId: item.partId)
        guard let decoded = Data(base64Encoded: dl.dataBase64, options: .ignoreUnknownCharacters) else {
            throw PlumeClientError.invalidResponse("Invalid attachment encoding")
        }
        cachedBytes = decoded
        return decoded
    }

    private func submitQuestion(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isAsking, canRunAi else { return }
        let activeReport = report ?? AttachmentOcrBilingualReport(
            detectedSourceLanguage: "auto", targetLanguage: targetLanguage, tone: tone,
            documentType: item.category.localizedTitle(localeCode: localeCode), summary: "", cleanedFullText: editableCleanedOcr,
            segments: [], facts: [], actionItems: [], confidenceNote: "",
            factGuard: AttachmentOcrFactGuardReport(checkedTokens: [], missingTokens: [], isAllPreserved: true), isDemoFallback: isDemoActive
        )

        qaErrorMessage = nil; questionInput = ""; isAsking = true
        qaTask?.cancel()
        qaTask = Task {
            defer { isAsking = false }
            if isAiLive {
                do {
                    let prompts = AttachmentOcrBilingualEngine.buildQaPrompts(item: item, report: activeReport, question: trimmed, history: qaTurns, outputLanguage: targetLanguage)
                    let res = try await store.client.aiCompleteText(
                        system: prompts.system, prompt: prompts.user, scenario: "analysis",
                        outputLanguage: targetLanguage.aiLanguageCode, responseFormat: "json", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                    )
                    guard !Task.isCancelled else { return }
                    qaTurns.append(AttachmentOcrBilingualEngine.parseQaResponse(res.text, question: trimmed))
                } catch {
                    guard !Task.isCancelled else { return }
                    qaErrorMessage = lf("ocr_studio.error.qa_failed", error.localizedDescription)
                }
            } else if isDemoActive {
                qaTurns.append(AttachmentOcrBilingualEngine.demoQaAnswer(for: item, report: activeReport, question: trimmed, localeCode: localeCode))
            }
        }
    }

    private func copyToClipboard(_ text: String, toastKey: String) {
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
        let msg = l(toastKey); feedbackText = msg; store.showActionToast(msg)
    }

    private func l(_ key: String) -> String { AttachmentOcrBilingualL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: AttachmentOcrBilingualL10n.string(key, localeCode: localeCode), locale: Locale(identifier: AttachmentOcrBilingualL10n.resolvedLocaleCode(from: localeCode)), arguments: args)
    }
}
