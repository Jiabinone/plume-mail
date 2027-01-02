import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI
import UniformTypeIdentifiers

/// 820×600 Plume Atelier studio for side-by-side multi-register translation comparison,
/// AI cultural subtext & nuance decoding, one-click glossary term locking, and parallel bilingual export.
package struct TranslationCompareStudioSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var targetLanguage: TranslationTargetLanguage
    @State private var primaryTone: TranslationTone
    @State private var alternateTone: TranslationTone
    @State private var selectedTab: TranslationCompareTab = .registerDiff
    @State private var showDifferencesOnly: Bool = false
    @State private var includeNuanceInExport: Bool = true
    @State private var report: TranslationCompareReport? = nil
    @State private var isRunningAi: Bool = false
    @State private var errorMessage: String? = nil
    @State private var feedbackMessage: String? = nil
    @State private var feedbackResetTask: Task<Void, Never>? = nil
    @State private var liveCompareTask: Task<Void, Never>? = nil
    @State private var lockedTermKeys: Set<String> = []

    package init(store: AppStore, detail: MessageDetail) {
        self.store = store
        self.detail = detail
        let initialTone = store.activeTranslationTone
        _targetLanguage = State(initialValue: store.activeTranslationTarget)
        _primaryTone = State(initialValue: initialTone)
        _alternateTone = State(initialValue: TranslationCompareEngine.defaultAlternateTone(for: initialTone))
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func l(_ key: String) -> String {
        TranslationCompareL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = TranslationCompareL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)
            if !isAiEnabled && !isDemoActive { aiDisabledBanner }
            if let errorMessage { errorBanner(errorMessage) }
            tabBar
            Divider().overlay(palette.borderSubtle)
            mainTabContent.frame(maxWidth: .infinity, maxHeight: .infinity)
            if let feedbackMessage {
                Divider().overlay(palette.borderSubtle)
                feedbackStrip(feedbackMessage)
            }
        }
        .frame(width: 820, height: 600)
        .background(palette.canvasDetail)
        .onAppear {
            store.configureTranslationGlossaryForCurrentMode()
            rebuildDeterministicBaseline()
            if isAiEnabled && !isDemoActive { triggerLiveAiCompare() }
        }
        .onDisappear {
            liveCompareTask?.cancel(); liveCompareTask = nil
            feedbackResetTask?.cancel(); feedbackResetTask = nil
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1)
                Image(systemName: "rectangle.split.2x1")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(l("compare.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if let source = report?.source {
                        Text(source.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                            .foregroundStyle(source == .ai ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 7.5).padding(.vertical, 2)
                            .background(Capsule().fill(source == .ai ? palette.accentAiSoft : palette.surfaceSubtle))
                    }
                }
                Text(l("compare.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer()
            targetLanguageMenu
            PlumeIconButton(
                systemImage: "xmark", size: 26, iconSize: 11,
                helpText: l("compare.close"), accessibilityLabelText: l("compare.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var targetLanguageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    targetLanguage = lang
                    rebuildDeterministicBaseline()
                    if isAiEnabled && !isDemoActive { triggerLiveAiCompare() }
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == targetLanguage { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe").font(.system(size: 11, weight: .semibold))
                Text("\(l("compare.target_lang")): \(targetLanguage.nativeName)")
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium)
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

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            registerMenu(label: l("compare.register_a"), tint: palette.accentPrimary, selection: primaryTone) {
                primaryTone = $0
                rebuildDeterministicBaseline()
            }

            PlumeIconButton(
                systemImage: "arrow.left.arrow.right", size: 26, iconSize: 11,
                helpText: l("compare.swap_registers"), accessibilityLabelText: l("compare.swap_registers")
            ) {
                swap(&primaryTone, &alternateTone)
                rebuildDeterministicBaseline()
                if isAiEnabled && !isDemoActive { triggerLiveAiCompare() }
            }

            registerMenu(label: l("compare.register_b"), tint: palette.accentAi, selection: alternateTone) {
                alternateTone = $0
                rebuildDeterministicBaseline()
            }

            Spacer()

            if isAiEnabled {
                PlumeSubtlePillButton(
                    title: isRunningAi ? l("compare.running_ai") : l("compare.run_ai"),
                    systemImage: "sparkles", prominentTint: palette.accentAi, horizontalPadding: 11, isLoading: isRunningAi
                ) { triggerLiveAiCompare() }
            } else {
                PlumeSubtlePillButton(
                    title: l("compare.refresh_baseline"), systemImage: "arrow.clockwise", horizontalPadding: 10
                ) { rebuildDeterministicBaseline() }
            }

            exportMenuButton
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard.opacity(0.65))
    }

    private func registerMenu(
        label: String, tint: Color, selection: TranslationTone, onSelect: @escaping (TranslationTone) -> Void
    ) -> some View {
        Menu {
            ForEach(TranslationTone.allCases) { tone in
                Button { onSelect(tone) } label: {
                    HStack {
                        Label(tone.localizedTitle(localeCode: localeCode), systemImage: tone.systemImage)
                        if tone == selection { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Circle().fill(tint).frame(width: 6.5, height: 6.5)
                Text("\(label):").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Text(selection.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var exportMenuButton: some View {
        Menu {
            Toggle(l("compare.export.include_nuance"), isOn: $includeNuanceInExport)
            Divider()
            Button { copyExport(style: .parallelMarkdownTable) } label: {
                Label(l("compare.export.copy_table"), systemImage: "tablecells")
            }.disabled(report == nil)
            Button { copyExport(style: .interleavedBlocks) } label: {
                Label(l("compare.export.copy_interleaved"), systemImage: "text.alignleft")
            }.disabled(report == nil)
            Button { copyExport(style: .plainTextDual) } label: {
                Label(l("compare.export.copy_plain"), systemImage: "doc.plaintext")
            }.disabled(report == nil)
            Divider()
            Button { Task { await saveMarkdownExport() } } label: {
                Label(l("compare.export.save_md"), systemImage: "square.and.arrow.down")
            }.disabled(report == nil)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 11, weight: .semibold))
                Text(l("compare.export_btn")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    // MARK: - Banners & Tabs

    private var aiDisabledBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text(l("compare.ai_disabled.banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
            Spacer()
            PlumeSubtlePillButton(
                title: l("compare.ai_disabled.open_settings"), prominentTint: palette.accentPrimary, horizontalPadding: 9
            ) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 8)
        .background(palette.accentAiSoft.opacity(0.65))
    }

    private func errorBanner(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12)).foregroundStyle(palette.accentWarning)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 7)
        .background(palette.accentWarningSoft)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(TranslationCompareTab.allCases) { tab in
                let isSelected = selectedTab == tab
                let badgeValue: Int? = report.map { tab == .registerDiff ? $0.significantDiffCount : $0.nuanceNotes.count }
                Button {
                    PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { selectedTab = tab }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.systemImage).font(.system(size: 11.5, weight: .semibold))
                        Text(tab.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                        if let badgeValue {
                            Text("\(badgeValue)")
                                .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).monospacedDigit()
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
                        }
                    }
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                    .padding(.horizontal, 11).padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentPrimarySoft.opacity(0.65) : Color.clear))
                }
                .buttonStyle(PlumePressButtonStyle())
            }
            Spacer()
            if selectedTab == .registerDiff, let report {
                Text(lf("compare.diff.stats", Int64(report.significantDiffCount), Int64(report.paragraphs.count)))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard.opacity(0.45))
    }

    @ViewBuilder
    private var mainTabContent: some View {
        if let report {
            switch selectedTab {
            case .registerDiff:
                registerDiffContent(report)
            case .culturalNuance:
                TranslationCompareNuanceSectionView(
                    report: report, localeCode: localeCode, lockedTermKeys: lockedTermKeys,
                    onLockTerm: { lockCandidateTerm($0) }, onApplyAndRetranslate: { applyGlossaryAndRetranslate() }
                )
            }
        } else {
            VStack(spacing: 10) {
                Image(systemName: "doc.text.magnifyingglass").font(.system(size: 24)).foregroundStyle(palette.inkTertiary)
                Text(l("compare.diff.empty")).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Parallel Register Diff View

    private func registerDiffContent(_ report: TranslationCompareReport) -> some View {
        let visibleParagraphs = showDifferencesOnly ? report.paragraphs.filter(\.differsSignificantly) : report.paragraphs
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Toggle(l("compare.diff.only_changes"), isOn: $showDifferencesOnly)
                    .toggleStyle(.switch).controlSize(.small)
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Spacer()
                PlumeSubtlePillButton(
                    title: lf("compare.diff.apply_b", alternateTone.localizedTitle(localeCode: localeCode)),
                    systemImage: "checkmark.circle", prominentTint: palette.accentPrimary, horizontalPadding: 10
                ) { applyAlternateRegisterToReader() }
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
            .background(palette.surfaceCard.opacity(0.35))

            Divider().overlay(palette.borderSubtle)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    subjectCompareCard(report)
                    if visibleParagraphs.isEmpty {
                        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
                            HStack(spacing: 10) {
                                Image(systemName: "equal.circle.fill").foregroundStyle(palette.accentPrimary)
                                Text(l("compare.diff.no_diffs")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                                Spacer()
                                if showDifferencesOnly {
                                    PlumeSubtlePillButton(title: l("compare.diff.show_all"), horizontalPadding: 9) {
                                        showDifferencesOnly = false
                                    }
                                }
                            }
                        }
                    } else {
                        ForEach(visibleParagraphs) { paragraphCompareCard($0, report: report) }
                    }
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    private func subjectCompareCard(_ report: TranslationCompareReport) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(l("compare.diff.subject_label"))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                    Text(detail.summary.subject)
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled).lineLimit(2)
                    Spacer()
                }
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    registerColumnBlock(title: report.primaryTone.localizedTitle(localeCode: localeCode), text: report.primarySubject, accent: palette.accentPrimary)
                    registerColumnBlock(title: report.alternateTone.localizedTitle(localeCode: localeCode), text: report.alternateSubject, accent: palette.accentAi)
                }
            }
        }
    }

    private func paragraphCompareCard(_ paragraph: TranslationCompareParagraph, report: TranslationCompareReport) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Text(lf("compare.diff.segment_badge", Int64(paragraph.id + 1)))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(palette.surfaceSubtle))
                    if paragraph.differsSignificantly {
                        Text(l("compare.diff.changed_badge"))
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentAiSoft))
                    }
                    Spacer()
                }
                Text(paragraph.original)
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    registerColumnBlock(title: report.primaryTone.localizedTitle(localeCode: localeCode), text: paragraph.primaryTranslated, accent: palette.accentPrimary)
                    registerColumnBlock(title: report.alternateTone.localizedTitle(localeCode: localeCode), text: paragraph.alternateTranslated, accent: palette.accentAi)
                }
            }
        }
    }

    private func registerColumnBlock(title: String, text: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(accent)
            Text(text).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 10).padding(.vertical, 2)
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(accent.opacity(0.75)).frame(width: 2.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func feedbackStrip(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.accentSuccess)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 8).background(palette.surfaceCard)
    }

    // MARK: - Orchestration & Actions

    private func rebuildDeterministicBaseline() {
        errorMessage = nil
        store.configureTranslationGlossaryForCurrentMode()
        report = TranslationCompareEngine.buildDeterministicReport(
            detail: detail, activeTranslation: store.activeTranslation, targetLanguage: targetLanguage,
            primaryTone: primaryTone, alternateTone: alternateTone,
            existingGlossary: TranslationGlossaryStore.shared.entries, localeCode: localeCode
        )
    }

    private func triggerLiveAiCompare() {
        guard primaryTone != alternateTone else { errorMessage = l("compare.error.same_register"); return }
        let sourceParagraphs = TranslationCompareEngine.extractSourceParagraphs(detail: detail, activeTranslation: store.activeTranslation)
        let segmentedBody = TranslationCompareEngine.buildSegmentedPayload(paragraphs: sourceParagraphs)
        guard !segmentedBody.isEmpty else { errorMessage = l("compare.error.empty_email"); return }

        liveCompareTask?.cancel()
        errorMessage = nil
        isRunningAi = true
        store.configureTranslationGlossaryForCurrentMode()
        let glossaryEntries = TranslationGlossaryStore.shared.entries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let baseline = TranslationCompareEngine.buildDeterministicReport(
            detail: detail, activeTranslation: store.activeTranslation, targetLanguage: targetLanguage,
            primaryTone: primaryTone, alternateTone: alternateTone,
            existingGlossary: glossaryEntries, localeCode: localeCode
        )
        report = baseline

        let canReusePrimary: Bool = {
            guard let active = store.activeTranslation,
                  active.messageId == detail.summary.id,
                  active.targetLanguage == targetLanguage,
                  active.engine == .ai,
                  primaryTone == store.activeTranslationTone,
                  active.paragraphs.count >= sourceParagraphs.count else { return false }
            return true
        }()
        let reusedSubject = store.activeTranslation?.translatedSubject ?? detail.summary.subject
        let reusedParagraphs = store.activeTranslation?.paragraphs.map(\.translated) ?? []
        let targetAiLang = targetLanguage.aiLanguageCode
        let uiAiLang = localeCode.lowercased().hasPrefix("zh") ? "zh-CN" : "en"
        let nuancePrompt = TranslationCompareEngine.buildNuancePrompt(
            detail: detail, paragraphs: sourceParagraphs, targetLanguage: targetLanguage,
            primaryTone: primaryTone, alternateTone: alternateTone,
            localeCode: localeCode, existingGlossary: glossaryEntries
        )
        let client = store.client
        let subject = detail.summary.subject
        let toneA = primaryTone
        let toneB = alternateTone

        liveCompareTask = Task {
            do {
                async let altCall = client.aiTranslateText(
                    subject: subject, body: segmentedBody, targetLanguage: targetAiLang,
                    tone: toneB.rawValue, glossary: glossaryParams
                )
                async let priCall = fetchOptionalPrimaryTranslation(
                    client: client, canReuse: canReusePrimary, subject: subject,
                    body: segmentedBody, targetLanguage: targetAiLang, tone: toneA, glossary: glossaryParams
                )
                async let nuanceCall = client.aiCompleteText(
                    system: "You are Plume Mail's cross-cultural translation nuance and terminology analyst. Output strictly valid JSON.",
                    prompt: nuancePrompt, scenario: "analysis", outputLanguage: uiAiLang,
                    responseFormat: "json", glossary: glossaryParams
                )

                let (altRes, priRes, nuanceRes) = try await (altCall, priCall, nuanceCall)
                guard !Task.isCancelled else { return }

                let altSegments = TranslationCompareEngine.parseSegmentedOutput(altRes.translatedBody, count: sourceParagraphs.count)
                let priSubject = priRes?.translatedSubject ?? reusedSubject
                let priSegments = priRes.map { TranslationCompareEngine.parseSegmentedOutput($0.translatedBody, count: sourceParagraphs.count) }
                    ?? Array(reusedParagraphs.prefix(sourceParagraphs.count))

                let mergedDiff = TranslationCompareEngine.mergeLiveTranslations(
                    baseReport: baseline, sourceParagraphs: sourceParagraphs,
                    primarySubject: priSubject, primaryParagraphs: priSegments,
                    alternateSubject: altRes.translatedSubject, alternateParagraphs: altSegments
                )
                report = TranslationCompareEngine.parseNuanceResponse(
                    rawText: nuanceRes.text, fallback: mergedDiff, existingGlossary: glossaryEntries
                )
                isRunningAi = false
            } catch {
                guard !Task.isCancelled else { return }
                isRunningAi = false
                errorMessage = lf("compare.error.live_failed", error.localizedDescription)
            }
        }
    }

    private nonisolated func fetchOptionalPrimaryTranslation(
        client: PlumeAPIClient,
        canReuse: Bool,
        subject: String,
        body: String,
        targetLanguage: String,
        tone: TranslationTone,
        glossary: [TranslationGlossaryParam]
    ) async throws -> AiTranslateResult? {
        guard !canReuse else { return nil }
        return try await client.aiTranslateText(
            subject: subject, body: body, targetLanguage: targetLanguage, tone: tone.rawValue, glossary: glossary
        )
    }

    private func lockCandidateTerm(_ term: TranslationCandidateTerm) {
        let added = TranslationGlossaryStore.shared.addEntry(
            source: term.sourceTerm,
            target: term.preserveOriginal ? "" : term.suggestedTarget,
            preserveOriginal: term.preserveOriginal,
            note: term.reason
        )
        if added {
            lockedTermKeys.insert(term.sourceTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            let msg = lf("compare.terms.locked_toast", term.sourceTerm)
            showTransientFeedback(msg)
            store.showActionToast(msg)
        }
    }

    private func applyGlossaryAndRetranslate() {
        Task { await store.applyGlossaryAndRetranslate(for: detail) }
        dismiss()
    }

    private func applyAlternateRegisterToReader() {
        let msg = lf("compare.diff.applied_toast", alternateTone.localizedTitle(localeCode: localeCode))
        store.showActionToast(msg)
        Task { await store.setTranslationTone(alternateTone, for: detail) }
        dismiss()
    }

    private func copyExport(style: BilingualExportStyle) {
        guard let report else { return }
        let rendered = TranslationCompareEngine.renderExport(
            report: report, detail: detail, style: style,
            includeNuanceNotes: includeNuanceInExport, localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(rendered, forType: .string)
        let toastKey: String = switch style {
        case .parallelMarkdownTable: "compare.toast.copied_table"
        case .interleavedBlocks: "compare.toast.copied_interleaved"
        case .plainTextDual: "compare.toast.copied_plain"
        }
        let msg = l(toastKey)
        showTransientFeedback(msg)
        store.showActionToast(msg)
    }

    private func saveMarkdownExport() async {
        guard let report else { return }
        let rendered = TranslationCompareEngine.renderExport(
            report: report, detail: detail, style: .parallelMarkdownTable,
            includeNuanceNotes: includeNuanceInExport, localeCode: localeCode
        )
        let baseName = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "bilingual-compare" : "\(detail.summary.subject)-bilingual"
        let panel = NSSavePanel()
        panel.nameFieldStringValue = MessageExportHelper.sanitizeFilename(subject: baseName, extension: "md")
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false

        let response: NSApplication.ModalResponse
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            response = await panel.beginSheetModal(for: window)
        } else {
            response = await panel.begin()
        }
        guard response == .OK, let url = panel.url else { return }

        do {
            try Data(rendered.utf8).write(to: url, options: .atomic)
            let msg = lf("compare.toast.saved_file", url.lastPathComponent)
            showTransientFeedback(msg)
            store.showActionToast(msg)
        } catch {
            let errMsg = lf("compare.toast.save_failed", error.localizedDescription)
            showTransientFeedback(errMsg)
            store.showActionToast(errMsg)
        }
    }

    private func showTransientFeedback(_ text: String) {
        feedbackResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { feedbackMessage = text }
        feedbackResetTask = Task {
            try? await Task.sleep(for: .seconds(3.2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { feedbackMessage = nil }
        }
    }
}
