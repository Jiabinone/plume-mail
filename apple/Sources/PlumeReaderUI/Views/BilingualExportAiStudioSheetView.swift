import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Atelier studio sheet for AI Bilingual Parallel Print, PDF/HTML/Markdown Export,
/// numeric Fact-Guard auditing, and extracted terminology footnotes.
package struct BilingualExportAiStudioSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var options: BilingualExportOptions
    @State private var document: BilingualExportDocument? = nil
    @State private var isGenerating: Bool = false
    @State private var isExporting: Bool = false
    @State private var errorMessage: String? = nil
    @State private var inlineFeedback: String? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil
    @State private var generationTask: Task<Void, Never>? = nil

    package init(store: AppStore, detail: MessageDetail) {
        self.store = store
        self.detail = detail
        let suggested = BilingualExportAiEngine.suggestTargetLanguage(
            for: detail,
            uiLocale: store.effectiveLocaleCode
        )
        _options = State(initialValue: BilingualExportOptions(targetLanguage: suggested))
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func l(_ key: String) -> String {
        BilingualExportAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = BilingualExportAiL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            controlsBar
            hairlineDivider

            if isDemoActive && !isAiEnabled {
                infoBanner(
                    icon: "sparkles",
                    tint: palette.accentAi,
                    bg: palette.accentAiSoft.opacity(0.65),
                    text: l("bilingual_export.demo.banner")
                )
            } else if !isAiEnabled && !isDemoActive {
                aiDisabledBanner
            }

            if let errorMessage {
                infoBanner(
                    icon: "exclamationmark.triangle.fill",
                    tint: palette.accentWarning,
                    bg: palette.accentWarningSoft,
                    text: errorMessage
                )
            }

            if let document {
                BilingualExportAiPreviewView(
                    document: document,
                    detail: detail,
                    options: options,
                    localeCode: localeCode
                ) { paragraphIndex, newText in
                    updateParagraphTranslation(index: paragraphIndex, text: newText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                loadingPlaceholder
            }

            hairlineDivider
            footerBar
        }
        .frame(width: 860, height: 640)
        .background(palette.canvasDetail)
        .onAppear {
            store.configureTranslationGlossaryForCurrentMode()
            bootstrapDocument()
        }
        .onDisappear {
            generationTask?.cancel()
            generationTask = nil
            feedbackTask?.cancel()
            feedbackTask = nil
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(0.32), lineWidth: 1)
                Image(systemName: "rectangle.split.2x1.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(l("bilingual_export.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    if let doc = document {
                        let sourceTint = doc.source == .ai ? palette.accentAi : palette.inkSecondary
                        let sourceSoft = doc.source == .ai ? palette.accentAiSoft : palette.surfaceSubtle
                        Text(doc.source.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(sourceTint)
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(sourceSoft))
                    }
                }
                Text(l("bilingual_export.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            targetLanguageMenu

            PlumeSubtlePillButton(
                title: isGenerating ? l("bilingual_export.action.regenerating") : l("bilingual_export.action.regenerate"),
                systemImage: "sparkles",
                prominentTint: isAiEnabled ? palette.accentAi : nil,
                horizontalPadding: 11,
                isLoading: isGenerating,
                isDisabled: !isAiEnabled && !isDemoActive
            ) {
                if isDemoActive && !isAiEnabled {
                    loadDemoDocument()
                } else {
                    triggerAiGeneration(forceRefresh: true)
                }
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("bilingual_export.sheet.close"),
                accessibilityLabelText: l("bilingual_export.sheet.close")
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var targetLanguageMenu: some View {
        let detected = document?.detectedSourceLanguage ?? BilingualExportAiEngine.detectSourceLanguageCode(for: detail)
        return Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    guard options.targetLanguage != lang else { return }
                    options.targetLanguage = lang
                    bootstrapDocument(forceRefresh: true)
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == options.targetLanguage {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe")
                    .font(.system(size: 11, weight: .semibold))
                Text("\(detected.uppercased()) → \(options.targetLanguage.nativeName)")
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
    }

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Picker("", selection: $options.layout) {
                ForEach(BilingualExportLayout.allCases) { layout in
                    Text(layout.localizedTitle(localeCode: localeCode))
                        .tag(layout)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 380)

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 6) {
                optionChip(
                    title: l("bilingual_export.option.abstract"),
                    systemImage: "text.alignleft",
                    isOn: $options.includeExecutiveAbstract
                )
                optionChip(
                    title: l("bilingual_export.option.glossary"),
                    systemImage: "book.closed",
                    isOn: $options.includeGlossaryFootnotes
                )
                optionChip(
                    title: l("bilingual_export.option.metadata"),
                    systemImage: "info.circle",
                    isOn: $options.includeMetadataHeader
                )
                optionChip(
                    title: l("bilingual_export.option.strip_routing"),
                    systemImage: "shield.lefthalf.filled",
                    isOn: $options.stripPrivateRoutingHeaders
                )
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.45 : 0.65))
    }

    private func optionChip(
        title: String,
        systemImage: String,
        isOn: Binding<Bool>
    ) -> some View {
        let active = isOn.wrappedValue
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isOn.wrappedValue.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(active ? .semibold : .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 4.5)
            .background(Capsule().fill(active ? palette.accentPrimarySoft : palette.surfaceCard))
            .overlay(
                Capsule().strokeBorder(
                    active ? palette.accentPrimary.opacity(0.38) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Banners & Placeholder

    private var aiDisabledBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("bilingual_export.ai_disabled.banner"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer()
            PlumeSubtlePillButton(
                title: l("bilingual_export.ai_disabled.settings"),
                prominentTint: palette.accentPrimary,
                horizontalPadding: 9
            ) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.accentAiSoft.opacity(0.65))
    }

    private func infoBanner(icon: String, tint: Color, bg: Color, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(bg)
    }

    private var loadingPlaceholder: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.regular)
            Text(l("bilingual_export.action.regenerating"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer Delivery Bar

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let inlineFeedback, !inlineFeedback.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentSuccess)
                    Text(inlineFeedback)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
                .transition(.opacity)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(
                title: l("bilingual_export.action.copy_markdown"),
                systemImage: "doc.on.doc",
                isDisabled: document == nil || isExporting
            ) {
                copyMarkdown()
            }

            PlumeSubtlePillButton(
                title: l("bilingual_export.action.export_markdown"),
                systemImage: "doc.text",
                isDisabled: document == nil || isExporting
            ) {
                runDelivery { doc in
                    try await BilingualExportAiDeliveryService.exportMarkdown(
                        doc,
                        options: options,
                        detail: detail,
                        labels: detail.summary.labels.map(\.name),
                        localeCode: localeCode
                    )
                }
            }

            PlumeSubtlePillButton(
                title: l("bilingual_export.action.export_html"),
                systemImage: "chevron.left.forwardslash.chevron.right",
                isDisabled: document == nil || isExporting
            ) {
                runDelivery { doc in
                    try await BilingualExportAiDeliveryService.exportHTML(
                        doc,
                        options: options,
                        detail: detail,
                        labels: detail.summary.labels.map(\.name),
                        localeCode: localeCode
                    )
                }
            }

            PlumeSubtlePillButton(
                title: l("bilingual_export.action.export_pdf"),
                systemImage: "doc.richtext",
                isLoading: isExporting,
                isDisabled: document == nil
            ) {
                runDelivery { doc in
                    try await BilingualExportAiDeliveryService.exportPDF(
                        doc,
                        options: options,
                        detail: detail,
                        labels: detail.summary.labels.map(\.name),
                        localeCode: localeCode
                    )
                }
            }

            PlumeSubtlePillButton(
                title: l("bilingual_export.action.print"),
                systemImage: "printer.fill",
                prominentTint: palette.accentPrimary,
                horizontalPadding: 12,
                isDisabled: document == nil || isExporting
            ) {
                runPrint()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(palette.borderSubtle)
            .frame(height: 1)
    }

    // MARK: - Orchestration & Actions

    private func bootstrapDocument(forceRefresh: Bool = false) {
        errorMessage = nil
        store.configureTranslationGlossaryForCurrentMode()
        if isDemoActive {
            loadDemoDocument()
            return
        }
        buildBaselineDocument()
        if isAiEnabled {
            triggerAiGeneration(forceRefresh: forceRefresh)
        }
    }

    private func loadDemoDocument() {
        errorMessage = nil
        document = BilingualExportAiEngine.makeDemoDocument(
            detail: detail,
            options: options,
            glossaryEntries: TranslationGlossaryStore.shared.entries,
            localeCode: localeCode
        )
    }

    private func buildBaselineDocument() {
        let sourceParagraphs = BilingualExportAiEngine.segmentParagraphs(from: detail)
        if let active = store.activeTranslation,
           active.messageId == detail.summary.id,
           active.targetLanguage == options.targetLanguage {
            let body = active.paragraphs.map(\.translated).joined(separator: "\n\n")
            document = BilingualExportAiEngine.buildDocumentFromFallbackTranslation(
                detail: detail,
                translatedSubject: active.translatedSubject,
                translatedBody: body,
                options: options,
                sourceParagraphs: sourceParagraphs,
                glossaryEntries: TranslationGlossaryStore.shared.entries,
                source: .fallback,
                localeCode: localeCode
            )
        } else {
            document = BilingualExportAiEngine.buildDocumentFromFallbackTranslation(
                detail: detail,
                translatedSubject: detail.summary.subject,
                translatedBody: sourceParagraphs.map(\.text).joined(separator: "\n\n"),
                options: options,
                sourceParagraphs: sourceParagraphs,
                glossaryEntries: TranslationGlossaryStore.shared.entries,
                source: .fallback,
                localeCode: localeCode
            )
        }
    }

    private func triggerAiGeneration(forceRefresh: Bool) {
        generationTask?.cancel()
        errorMessage = nil
        isGenerating = true

        store.configureTranslationGlossaryForCurrentMode()
        let glossaryEntries = TranslationGlossaryStore.shared.entries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let glossaryFingerprint = TranslationGlossaryStore.shared.glossaryFingerprint
        let sourceParagraphs = BilingualExportAiEngine.segmentParagraphs(from: detail)
        let currentOptions = options
        let cacheKey = BilingualExportAiEngine.cacheKey(
            messageId: detail.summary.id,
            targetLanguage: currentOptions.targetLanguage,
            glossaryFingerprint: glossaryFingerprint
        )
        let client = store.client
        let uiLocale = localeCode
        let startTime = Date()

        generationTask = Task { @MainActor in
            if !forceRefresh,
               let cachedJson = try? await client.getTranslationCache(key: cacheKey),
               let cachedDoc = BilingualExportAiEngine.decodeCache(cachedJson) {
                guard !Task.isCancelled else { return }
                document = cachedDoc
                isGenerating = false
                return
            }

            let prompt = BilingualExportAiEngine.buildPrompt(
                detail: detail,
                sourceParagraphs: sourceParagraphs,
                targetLanguage: currentOptions.targetLanguage,
                uiLocaleCode: uiLocale,
                glossary: glossaryParams
            )

            do {
                let result = try await client.aiCompleteText(
                    system: prompt.system,
                    prompt: prompt.prompt,
                    scenario: "translation",
                    outputLanguage: currentOptions.targetLanguage.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }
                let elapsed = Int(Date().timeIntervalSince(startTime) * 1000)

                if let parsed = BilingualExportAiEngine.parseAiResponse(
                    rawText: result.text,
                    detail: detail,
                    options: currentOptions,
                    sourceParagraphs: sourceParagraphs,
                    glossaryEntries: glossaryEntries,
                    localeCode: uiLocale,
                    elapsedMs: elapsed
                ) {
                    document = parsed
                    isGenerating = false
                    if let encoded = BilingualExportAiEngine.encodeCache(parsed) {
                        try? await client.setTranslationCache(key: cacheKey, contentJson: encoded)
                    }
                    return
                }
            } catch {
                guard !Task.isCancelled else { return }
            }

            // Automatic fallback to `aiTranslateText` if structured JSON fails or errors.
            do {
                let segmentedBody = sourceParagraphs.map(\.text).joined(separator: "\n\n")
                let fallbackRes = try await client.aiTranslateText(
                    subject: detail.summary.subject,
                    body: segmentedBody,
                    targetLanguage: currentOptions.targetLanguage.aiLanguageCode,
                    tone: store.activeTranslationTone.rawValue,
                    glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }
                let elapsed = Int(Date().timeIntervalSince(startTime) * 1000)
                document = BilingualExportAiEngine.buildDocumentFromFallbackTranslation(
                    detail: detail,
                    translatedSubject: fallbackRes.translatedSubject,
                    translatedBody: fallbackRes.translatedBody,
                    options: currentOptions,
                    sourceParagraphs: sourceParagraphs,
                    glossaryEntries: glossaryEntries,
                    source: .fallback,
                    localeCode: uiLocale,
                    elapsedMs: elapsed
                )
                isGenerating = false
            } catch {
                guard !Task.isCancelled else { return }
                isGenerating = false
                if isDemoActive {
                    loadDemoDocument()
                } else {
                    errorMessage = lf("bilingual_export.error.prefix", error.localizedDescription)
                }
            }
        }
    }

    private func updateParagraphTranslation(index: Int, text: String?) {
        guard var doc = document,
              let idx = doc.paragraphs.firstIndex(where: { $0.index == index }) else { return }
        if let text {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            doc.paragraphs[idx].editedTranslation = trimmed.isEmpty ? nil : text
        } else {
            doc.paragraphs[idx].editedTranslation = nil
        }
        doc.factIssues = BilingualExportAiEngine.auditFacts(paragraphs: doc.paragraphs)
        document = doc
    }

    private func copyMarkdown() {
        guard let doc = document else { return }
        BilingualExportAiDeliveryService.copyMarkdown(
            doc,
            options: options,
            detail: detail,
            labels: detail.summary.labels.map(\.name),
            localeCode: localeCode
        )
        let msg = l("bilingual_export.toast.copied_markdown")
        showInlineFeedback(msg)
        store.showActionToast(msg)
    }

    private func runDelivery(_ operation: @escaping @MainActor (BilingualExportDocument) async throws -> URL?) {
        guard let doc = document, !isExporting else { return }
        isExporting = true
        Task { @MainActor in
            defer { isExporting = false }
            do {
                if let url = try await operation(doc) {
                    let msg = lf("bilingual_export.toast.saved_file", url.lastPathComponent)
                    showInlineFeedback(msg)
                    store.showActionToast(msg)
                }
            } catch {
                let msg = lf("bilingual_export.toast.failed", error.localizedDescription)
                showInlineFeedback(msg)
                store.showActionToast(msg)
            }
        }
    }

    private func runPrint() {
        guard let doc = document, !isExporting else { return }
        isExporting = true
        Task { @MainActor in
            defer { isExporting = false }
            do {
                try await BilingualExportAiDeliveryService.printDocument(
                    doc,
                    options: options,
                    detail: detail,
                    labels: detail.summary.labels.map(\.name),
                    localeCode: localeCode
                )
                let msg = l("bilingual_export.toast.printed")
                showInlineFeedback(msg)
                store.showActionToast(msg)
            } catch {
                let msg = lf("bilingual_export.toast.failed", error.localizedDescription)
                showInlineFeedback(msg)
                store.showActionToast(msg)
            }
        }
    }

    private func showInlineFeedback(_ text: String) {
        feedbackTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            inlineFeedback = text
        }
        feedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                inlineFeedback = nil
            }
        }
    }
}
