import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Modal Plume Atelier Studio for Reader Translation Fidelity QA,
/// Blind Back-Translation Auditing, Glossary Compliance, and Surgical Hot-Patching.
package struct TranslationFidelityQaStudioSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var glossaryStore = TranslationGlossaryStore.shared
    @State private var report: TranslationQaReport? = nil
    @State private var severityFilter: TranslationQaSeverityFilter = .all
    @State private var categoryFilter: TranslationQaCategoryFilter = .all
    @State private var isAuditing: Bool = false
    @State private var isTranslatingFirst: Bool = false
    @State private var errorMessage: String? = nil
    @State private var feedbackMessage: String? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil
    @State private var auditTask: Task<Void, Never>? = nil
    @State private var demoBaselineParagraphs: [TranslatedParagraph] = []

    package init(store: AppStore, detail: MessageDetail) {
        self.store = store
        self.detail = detail
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var matchedTranslation: EmailTranslationResult? {
        guard let active = store.activeTranslation, active.messageId == detail.summary.id else {
            return nil
        }
        return active
    }

    private func l(_ key: String) -> String {
        TranslationFidelityQaL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = TranslationFidelityQaL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var filteredFindings: [TranslationQaFinding] {
        guard let report else { return [] }
        return report.findings.filter { item in
            let matchesSeverity: Bool = switch severityFilter {
            case .all: true
            case .critical: item.severity == .critical
            case .warning: item.severity == .warning
            case .info: item.severity == .info
            }
            let matchesCategory: Bool = switch categoryFilter {
            case .all: true
            case .polarityFlip: item.category == .polarityFlip
            case .omission: item.category == .omission
            case .numericDrift: item.category == .numericDrift
            case .modalityShift: item.category == .modalityShift
            case .glossaryDrift: item.category == .glossaryDrift
            }
            return matchesSeverity && matchesCategory
        }
    }

    private var hasPatchableFindings: Bool {
        report?.findings.contains(where: { $0.canApplyFix }) == true
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            if report != nil {
                actionToolbar
                Divider().overlay(palette.borderSubtle)
            }
            if isDemoActive || report?.isDemo == true {
                demoBanner
                Divider().overlay(palette.borderSubtle)
            } else if !isAiEnabled {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }
            if let errorMessage {
                errorBanner(errorMessage)
                Divider().overlay(palette.borderSubtle)
            }
            mainBody
            if let feedbackMessage {
                Divider().overlay(palette.borderSubtle)
                feedbackStrip(feedbackMessage)
            }
        }
        .frame(minWidth: 720, minHeight: 540)
        .frame(width: 820, height: 630)
        .background(palette.canvasDetail)
        .onAppear {
            store.configureTranslationGlossaryForCurrentMode()
            bootstrapAudit()
        }
        .onDisappear {
            auditTask?.cancel()
            auditTask = nil
            feedbackTask?.cancel()
            feedbackTask = nil
        }
    }

    // MARK: - Header & Toolbars

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(0.32), lineWidth: 1)
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("qa.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    if let report {
                        modeBadge(for: report)
                    }
                }
                Text(l("qa.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer()

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("qa.sheet.close"),
                accessibilityLabelText: l("qa.sheet.close")
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private func modeBadge(for report: TranslationQaReport) -> some View {
        let label: String
        let fg: Color
        let bg: Color
        if report.isDemo {
            label = l("qa.sheet.mode.demo")
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if report.usedLiveAi {
            label = l("qa.sheet.mode.live")
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        } else {
            label = l("qa.sheet.mode.local")
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        }
        return Text(label)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
    }

    private var actionToolbar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if isAiEnabled {
                PlumeSubtlePillButton(
                    title: isAuditing
                        ? l("qa.sheet.running_ai")
                        : (report?.usedLiveAi == true ? l("qa.sheet.rerun_ai") : l("qa.sheet.run_ai")),
                    systemImage: "sparkles",
                    prominentTint: palette.accentAi,
                    horizontalPadding: 11,
                    isLoading: isAuditing,
                    isDisabled: matchedTranslation == nil && !isDemoActive
                ) {
                    runLiveAiAudit()
                }
            } else if report?.isDemo != true {
                PlumeSubtlePillButton(
                    title: l("qa.sheet.load_demo"),
                    systemImage: "play.rectangle",
                    prominentTint: palette.accentAi,
                    horizontalPadding: 10
                ) {
                    loadDemoAudit()
                }
            }

            if hasPatchableFindings, let report {
                let hasCritical = report.criticalUnappliedCount > 0
                PlumeSubtlePillButton(
                    title: hasCritical ? l("qa.sheet.apply_all_critical") : l("qa.sheet.apply_all"),
                    systemImage: "checkmark.circle.fill",
                    prominentTint: hasCritical ? palette.accentDanger : palette.accentPrimary,
                    horizontalPadding: 11
                ) {
                    Task { await applyAllFixes(criticalOnly: hasCritical) }
                }
            }

            Spacer()

            if let report {
                PlumeSubtlePillButton(
                    title: l("qa.sheet.copy_markdown"),
                    systemImage: "doc.on.doc",
                    horizontalPadding: 10
                ) {
                    copyMarkdownReport(report)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard.opacity(0.65))
    }

    // MARK: - Banners

    private var demoBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("qa.banner.demo"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 7)
        .background(palette.accentAiSoft.opacity(0.6))
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(l("qa.banner.ai_disabled"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            PlumeSubtlePillButton(
                title: l("qa.banner.open_settings"),
                systemImage: "gearshape",
                horizontalPadding: 9
            ) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 8)
        .background(palette.accentWarningSoft.opacity(0.65))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(palette.accentWarning)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 7)
        .background(palette.accentWarningSoft.opacity(0.7))
    }

    private func feedbackStrip(_ text: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentSuccess)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 7)
        .background(palette.accentSuccessSoft.opacity(0.65))
    }

    // MARK: - Main Body

    @ViewBuilder
    private var mainBody: some View {
        if let report {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    TranslationFidelityQaScoreBannerCard(report: report, localeCode: localeCode)
                    TranslationFidelityQaLocalChecksStrip(checks: report.localChecks, localeCode: localeCode)
                    TranslationFidelityQaFilterStrip(
                        report: report,
                        localeCode: localeCode,
                        severityFilter: $severityFilter,
                        categoryFilter: $categoryFilter
                    )

                    if report.findings.isEmpty {
                        cleanEmptyCard
                    } else if filteredFindings.isEmpty {
                        filteredEmptyCard
                    } else {
                        LazyVStack(spacing: PlumeMetrics.space3) {
                            ForEach(filteredFindings) { finding in
                                TranslationFidelityQaFindingCard(
                                    finding: finding,
                                    localeCode: localeCode,
                                    isTermAlreadyLocked: isGlossaryTermLocked(finding.glossarySourceTerm),
                                    onApplyFix: {
                                        Task { await applySingleFinding(finding) }
                                    },
                                    onLockGlossary: {
                                        lockGlossaryTerm(finding)
                                    }
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, PlumeMetrics.space5)
                .padding(.vertical, PlumeMetrics.space4)
            }
        } else {
            noTranslationStateView
        }
    }

    private var noTranslationStateView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer()
            ZStack {
                Circle()
                    .fill(palette.accentPrimarySoft)
                    .frame(width: 54, height: 54)
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            Text(l("qa.no_translation.title"))
                .plumeFont(PlumeTypography.windowTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(l("qa.no_translation.subtitle"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)

            HStack(spacing: PlumeMetrics.space2) {
                PlumeSubtlePillButton(
                    title: isTranslatingFirst ? l("qa.no_translation.translating") : l("qa.no_translation.action_translate"),
                    systemImage: "sparkles",
                    prominentTint: palette.accentPrimary,
                    horizontalPadding: 14,
                    isLoading: isTranslatingFirst
                ) {
                    Task { await translateThenAudit() }
                }
                PlumeSubtlePillButton(
                    title: l("qa.no_translation.action_demo"),
                    systemImage: "play.rectangle",
                    prominentTint: palette.accentAi,
                    horizontalPadding: 12
                ) {
                    loadDemoAudit()
                }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space5)
    }

    private var cleanEmptyCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 18, leading: 16, bottom: 18, trailing: 16),
            elevation: .flat,
            tint: palette.accentSuccess.opacity(0.45)
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(palette.accentSuccess)
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("qa.empty.clean_title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("qa.empty.clean_subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer()
            }
        }
    }

    private var filteredEmptyCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16),
            elevation: .flat
        ) {
            HStack {
                Text(l("qa.empty.filtered"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
            }
        }
    }

    // MARK: - Orchestration & Hot-Patching

    private func bootstrapAudit() {
        if isDemoActive {
            loadDemoAudit()
            return
        }
        guard let active = matchedTranslation else {
            report = nil
            return
        }
        let source = TranslationFidelityQaEngine.extractFullSourceText(detail: detail, activeTranslation: active)
        let translated = TranslationFidelityQaEngine.extractFullTranslatedText(translation: active)
        let localChecks = TranslationFidelityQaEngine.runLocalPreAudit(
            source: source,
            translated: translated,
            glossaryTerms: glossaryStore.entries
        )
        report = TranslationFidelityQaEngine.buildLocalFallbackReport(localChecks: localChecks, usedLiveAi: false)
        if isAiEnabled {
            runLiveAiAudit()
        }
    }

    private func translateThenAudit() async {
        guard !isTranslatingFirst else { return }
        isTranslatingFirst = true
        errorMessage = nil
        await store.requestTranslation(
            for: detail,
            target: store.activeTranslationTarget,
            engine: isAiEnabled ? .ai : store.activeTranslationEngine
        )
        // Allow streaming AI translation up to a brief window if it started streaming
        for _ in 0..<40 {
            if !store.isStreamingTranslation && !store.translationLoading {
                break
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        isTranslatingFirst = false
        if matchedTranslation != nil {
            bootstrapAudit()
        } else if isDemoActive {
            loadDemoAudit()
        }
    }

    private func loadDemoAudit() {
        errorMessage = nil
        let active = matchedTranslation
        let source = TranslationFidelityQaEngine.extractFullSourceText(detail: detail, activeTranslation: active)
        let translated = TranslationFidelityQaEngine.extractFullTranslatedText(translation: active)
        let localChecks = TranslationFidelityQaEngine.runLocalPreAudit(
            source: source,
            translated: translated,
            glossaryTerms: glossaryStore.entries
        )
        let bundle = TranslationFidelityQaEngine.buildDemoBundle(
            subject: detail.summary.subject,
            sourceText: source,
            translatedText: translated,
            localChecks: localChecks,
            targetLanguage: store.activeTranslationTarget
        )
        demoBaselineParagraphs = bundle.demoParagraphs
        report = bundle.report
    }

    private func runLiveAiAudit() {
        guard let active = matchedTranslation else { return }
        let source = TranslationFidelityQaEngine.extractFullSourceText(detail: detail, activeTranslation: active)
        let translated = TranslationFidelityQaEngine.extractFullTranslatedText(translation: active)
        guard !source.isEmpty, !translated.isEmpty else { return }

        let localChecks = TranslationFidelityQaEngine.runLocalPreAudit(
            source: source,
            translated: translated,
            glossaryTerms: glossaryStore.entries
        )
        if report == nil {
            report = TranslationFidelityQaEngine.buildLocalFallbackReport(localChecks: localChecks, usedLiveAi: false)
        }

        auditTask?.cancel()
        isAuditing = true
        errorMessage = nil

        let promptPair = TranslationFidelityQaEngine.buildAiAuditPrompt(
            subject: detail.summary.subject,
            sourceText: source,
            translatedText: translated,
            targetLanguage: active.targetLanguage,
            localChecks: localChecks,
            glossaryTerms: glossaryStore.entries,
            localeCode: localeCode
        )
        let uiAiLang = localeCode.lowercased().hasPrefix("zh") ? "zh-CN" : "en"
        let glossaryParams = glossaryStore.rpcGlossaryParams
        let client = store.client

        auditTask = Task {
            do {
                let res = try await client.aiCompleteText(
                    system: promptPair.system,
                    prompt: promptPair.prompt,
                    scenario: "translation",
                    outputLanguage: uiAiLang,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }
                report = TranslationFidelityQaEngine.parseAiAuditResponse(res.text, localChecks: localChecks)
                isAuditing = false
            } catch {
                guard !Task.isCancelled else { return }
                isAuditing = false
                errorMessage = lf("qa.error.ai_failed", error.localizedDescription)
            }
        }
    }

    private func applySingleFinding(_ finding: TranslationQaFinding) async {
        guard var currentReport = report,
              let idx = currentReport.findings.firstIndex(where: { $0.id == finding.id }) else {
            return
        }
        let baseResult = ensureActiveTranslationResultForPatching()
        let patched = TranslationFidelityQaEngine.applyFinding(
            finding,
            to: baseResult,
            detail: detail,
            targetLanguage: baseResult.targetLanguage,
            engine: baseResult.engine
        )
        commitPatchedTranslation(patched.updatedResult)

        currentReport.findings[idx].isApplied = true
        currentReport.recalculateScoreAfterPatch()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            report = currentReport
        }
        if !patched.didMatch && currentReport.isDemo == false {
            errorMessage = l("qa.error.patch_not_matched")
        }
        let toast = lf("qa.toast.applied_single", Int64(finding.paragraphIndex))
        showTransientFeedback(toast)
        store.showActionToast(toast)
    }

    private func applyAllFixes(criticalOnly: Bool) async {
        guard var currentReport = report else { return }
        var workingResult = ensureActiveTranslationResultForPatching()
        var appliedNow = 0

        for idx in currentReport.findings.indices {
            let item = currentReport.findings[idx]
            guard item.canApplyFix else { continue }
            if criticalOnly && item.severity != .critical { continue }
            let patched = TranslationFidelityQaEngine.applyFinding(
                item,
                to: workingResult,
                detail: detail,
                targetLanguage: workingResult.targetLanguage,
                engine: workingResult.engine
            )
            workingResult = patched.updatedResult
            currentReport.findings[idx].isApplied = true
            appliedNow += 1
        }

        guard appliedNow > 0 else { return }
        commitPatchedTranslation(workingResult)
        currentReport.recalculateScoreAfterPatch()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            report = currentReport
        }
        let toast = lf("qa.toast.applied_all", Int64(appliedNow))
        showTransientFeedback(toast)
        store.showActionToast(toast)
    }

    private func ensureActiveTranslationResultForPatching() -> EmailTranslationResult {
        if let active = matchedTranslation {
            return active
        }
        let paragraphs: [TranslatedParagraph] = if !demoBaselineParagraphs.isEmpty {
            demoBaselineParagraphs
        } else {
            TranslationFidelityQaEngine.extractSourceParagraphs(detail: detail, activeTranslation: nil)
                .enumerated()
                .map { TranslatedParagraph(id: $0.offset, original: $0.element, translated: $0.element) }
        }
        return EmailTranslationResult(
            messageId: detail.summary.id,
            engine: isAiEnabled ? .ai : store.activeTranslationEngine,
            sourceLanguageCode: EmailTranslationHelper.detectSourceLanguageIdentifier(for: detail.textBody),
            targetLanguage: store.activeTranslationTarget,
            translatedSubject: detail.summary.subject,
            paragraphs: paragraphs
        )
    }

    private func commitPatchedTranslation(_ updated: EmailTranslationResult) {
        let cacheKey = store.translationCacheKey(
            messageId: detail.summary.id,
            engine: updated.engine,
            target: updated.targetLanguage,
            tone: store.activeTranslationTone
        )
        store.activeTranslationEngine = updated.engine
        store.activeTranslationTarget = updated.targetLanguage
        store.activeTranslation = updated
        store.translationCache[cacheKey] = updated
        store.showTranslationBar = true
        store.translationLoading = false
        store.translationError = nil
        if store.translationDisplayMode == .original {
            store.translationDisplayMode = .bilingual
        }
        store.persistTranslationCache(key: cacheKey, result: updated)
    }

    private func isGlossaryTermLocked(_ term: String?) -> Bool {
        guard let term = term?.trimmingCharacters(in: .whitespacesAndNewlines), !term.isEmpty else {
            return false
        }
        return glossaryStore.entries.contains {
            $0.source.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(term) == .orderedSame
        }
    }

    private func lockGlossaryTerm(_ finding: TranslationQaFinding) {
        guard let src = finding.glossarySourceTerm?.trimmingCharacters(in: .whitespacesAndNewlines),
              !src.isEmpty else {
            return
        }
        let tgt = finding.glossaryTargetTerm?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let preserve = tgt.isEmpty || src.caseInsensitiveCompare(tgt) == .orderedSame
        _ = glossaryStore.addEntry(
            source: src,
            target: preserve ? "" : tgt,
            preserveOriginal: preserve,
            note: "Translation QA Studio"
        )
        let msg = lf("qa.toast.glossary_locked", src)
        showTransientFeedback(msg)
        store.showActionToast(msg)
    }

    private func copyMarkdownReport(_ report: TranslationQaReport) {
        let md = TranslationFidelityQaEngine.buildMarkdownAuditReport(
            subject: detail.summary.subject,
            report: report,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        let msg = l("qa.toast.copied_markdown")
        showTransientFeedback(msg)
        store.showActionToast(msg)
    }

    private func showTransientFeedback(_ text: String) {
        feedbackTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            feedbackMessage = text
        }
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(3.0))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                feedbackMessage = nil
            }
        }
    }
}
