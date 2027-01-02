import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 780×560 modal Plume Atelier studio for side-by-side live verification of active glossary rules:
/// runs **With Active Glossary** vs **Baseline (No Glossary)** and computes deterministic
/// **Term Preservation Guard** badges for every matched rule.
package struct GlossaryAiSandboxSheetView: View {
    package let store: AppStore?
    package let activeMessageContext: GlossaryMessageContext?
    package let entries: [TranslationGlossaryEntry]
    package let defaultTargetLanguage: TranslationTargetLanguage
    package let localeCode: String
    package let isDemoMode: Bool
    package let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var sampleText: String = ""
    @State private var targetLanguage: TranslationTargetLanguage = .zhHans
    @State private var comparison: GlossarySandboxComparison? = nil
    @State private var isRunning: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copiedFeedback: Bool = false
    @State private var activeTask: Task<Void, Never>? = nil

    package init(
        store: AppStore?,
        activeMessageContext: GlossaryMessageContext?,
        entries: [TranslationGlossaryEntry],
        defaultTargetLanguage: TranslationTargetLanguage,
        localeCode: String,
        isDemoMode: Bool,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.store = store
        self.activeMessageContext = activeMessageContext
        self.entries = entries
        self.defaultTargetLanguage = defaultTargetLanguage
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self.onOpenAiSettings = onOpenAiSettings
    }

    private func s(_ key: String) -> String {
        GlossaryAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        let template = GlossaryAiL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var enabledEntries: [TranslationGlossaryEntry] {
        entries.filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private var isAiEnabled: Bool {
        store?.settings.ai.enabled ?? false
    }

    private var effectiveDemo: Bool {
        isDemoMode || (store?.isDemoMode ?? false) || (store?.launchDemoMode ?? false) || CommandLine.arguments.contains("--demo")
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsAndEditorSection
            Divider().overlay(palette.borderSubtle)
            comparisonArea
            Divider().overlay(palette.borderSubtle)
            preservationGuardStrip
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 780, height: 560)
        .background(palette.canvasDetail)
        .onAppear {
            targetLanguage = defaultTargetLanguage
            if sampleText.isEmpty {
                loadEmailExcerpt()
            }
            if effectiveDemo && comparison == nil {
                runComparison()
            }
        }
        .onDisappear {
            activeTask?.cancel()
            activeTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1)
                Image(systemName: "arrow.left.arrow.right.square.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(s("glossary_ai.sandbox.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    Text(sf("glossary_ai.sandbox.active_rules", Int64(enabledEntries.count)))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentPrimarySoft))

                    if let mode = comparison?.sourceMode {
                        Text(mode.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(mode == .ai ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(mode == .ai ? palette.accentAiSoft : palette.surfaceSubtle))
                    }
                }

                Text(s("glossary_ai.sandbox.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer()

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: s("glossary_ai.sandbox.close"),
                accessibilityLabelText: s("glossary_ai.sandbox.close")
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Sample Text Editor & Controls

    private var controlsAndEditorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(s("glossary_ai.sandbox.sample_label"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                if activeMessageContext != nil || !(store?.messages.isEmpty ?? true) || effectiveDemo {
                    PlumeSubtlePillButton(
                        title: s("glossary_ai.sandbox.load_email"),
                        systemImage: "envelope.open",
                        horizontalPadding: 9
                    ) {
                        loadEmailExcerpt()
                    }
                }

                Spacer()

                HStack(spacing: 6) {
                    Text(s("glossary_ai.target_lang"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 112)
                }

                PlumeSubtlePillButton(
                    title: isRunning ? s("glossary_ai.sandbox.running") : s("glossary_ai.sandbox.run"),
                    systemImage: "play.fill",
                    prominentTint: palette.accentAi,
                    isLoading: isRunning,
                    isDisabled: sampleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ) {
                    runComparison()
                }
            }

            TextEditor(text: $sampleText)
                .font(.system(size: 12))
                .foregroundStyle(palette.inkPrimary)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 76)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            if !isAiEnabled && !effectiveDemo {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.accentWarning)
                    Text(s("glossary_ai.sandbox.ai_off_hint"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    PlumeSubtlePillButton(
                        title: s("glossary_ai.disabled.open_settings"),
                        prominentTint: palette.accentPrimary,
                        horizontalPadding: 9
                    ) {
                        dismiss()
                        onOpenAiSettings()
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft.opacity(0.6)))
            }

            if let errorMessage, !errorMessage.isEmpty {
                Text(errorMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.accentDanger)
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Side-by-Side Comparison

    @ViewBuilder
    private var comparisonArea: some View {
        if let comparison {
            HStack(spacing: PlumeMetrics.space3) {
                comparisonCard(
                    title: s("glossary_ai.sandbox.with_glossary"),
                    text: comparison.withGlossaryText,
                    accent: palette.accentAi,
                    badgeText: comparison.expectedCount > 0
                        ? sf("glossary_ai.sandbox.guard_ratio", Int64(comparison.preservedCount), Int64(comparison.expectedCount))
                        : nil,
                    badgeSuccess: comparison.preservedCount == comparison.expectedCount
                )

                comparisonCard(
                    title: s("glossary_ai.sandbox.baseline"),
                    text: comparison.baselineText,
                    accent: nil,
                    badgeText: nil,
                    badgeSuccess: true
                )
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.vertical, PlumeMetrics.space3)
            .frame(maxHeight: .infinity)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "arrow.left.arrow.right.square")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(palette.inkTertiary)
                Text(s("glossary_ai.sandbox.empty_prompt"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(PlumeMetrics.space5)
        }
    }

    private func comparisonCard(
        title: String,
        text: String,
        accent: Color?,
        badgeText: String?,
        badgeSuccess: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if let accent {
                    Circle().fill(accent).frame(width: 7, height: 7)
                }
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                Spacer()

                if let badgeText {
                    let badgeColor = badgeSuccess ? palette.accentSuccess : palette.accentWarning
                    Text(badgeText)
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(badgeColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(badgeColor.opacity(0.14)))
                }
            }

            ScrollView {
                Text(text)
                    .font(.system(size: 12.5))
                    .foregroundStyle(palette.inkPrimary)
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(accent?.opacity(0.38) ?? palette.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Term Preservation Guard

    private var preservationGuardStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.accentSuccess)
                Text(s("glossary_ai.sandbox.guard_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                Spacer()

                if copiedFeedback {
                    Text(s("glossary_ai.sandbox.copied"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.accentSuccess)
                }
            }

            if let comparison, !comparison.termChecks.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(comparison.termChecks) { check in
                        let color = check.matchedInOutput ? palette.accentSuccess : palette.accentWarning
                        HStack(spacing: 4) {
                            Image(systemName: check.matchedInOutput ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 10))
                            Text(check.preserveOriginal ? check.sourceTerm : "\(check.sourceTerm) → \(check.expectedSurface)")
                                .font(.system(size: 10.5, weight: .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(color.opacity(0.12)))
                    }
                }
            } else {
                Text(s("glossary_ai.sandbox.guard_none"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 9)
        .background(palette.surfaceCard.opacity(0.65))
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            if let comparison {
                PlumeSubtlePillButton(
                    title: s("glossary_ai.sandbox.copy_glossary"),
                    systemImage: "doc.on.doc"
                ) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(comparison.withGlossaryText, forType: .string)
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        copiedFeedback = true
                    }
                }
            }

            Spacer()

            PlumeSubtlePillButton(
                title: s("glossary_ai.sandbox.close"),
                prominentTint: palette.accentPrimary,
                horizontalPadding: 14
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Actions

    private func loadEmailExcerpt() {
        if let ctx = activeMessageContext {
            let excerpt = ctx.bodyExcerpt.trimmingCharacters(in: .whitespacesAndNewlines)
            if !excerpt.isEmpty {
                sampleText = String(excerpt.prefix(650))
                return
            }
        }
        if let first = store?.messages.first {
            let combined = [first.subject, first.snippet].filter { !$0.isEmpty }.joined(separator: "\n")
            if !combined.isEmpty {
                sampleText = String(combined.prefix(650))
                return
            }
        }
        sampleText = GlossaryAiEngine.demoSandboxSampleText(activeContext: activeMessageContext, localeCode: localeCode)
    }

    private func runComparison() {
        let trimmed = sampleText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = s("glossary_ai.error.no_sample")
            return
        }
        errorMessage = nil
        copiedFeedback = false
        activeTask?.cancel()

        let currentEntries = enabledEntries
        let lang = targetLanguage

        if effectiveDemo && (!isAiEnabled || !(store?.isConnected ?? false)) {
            comparison = GlossaryAiEngine.demoSandboxComparison(
                sampleText: trimmed,
                targetLanguage: lang,
                entries: currentEntries,
                localeCode: localeCode
            )
            return
        }

        guard isAiEnabled, let client = store?.client else {
            if effectiveDemo {
                comparison = GlossaryAiEngine.demoSandboxComparison(
                    sampleText: trimmed,
                    targetLanguage: lang,
                    entries: currentEntries,
                    localeCode: localeCode
                )
            }
            return
        }

        activeTask = Task { @MainActor in
            isRunning = true
            defer { isRunning = false }
            let rpcGlossary = currentEntries.compactMap { $0.toRpcParam() }

            do {
                async let withGlossaryCall = client.aiTranslateText(
                    subject: "Glossary Sandbox",
                    body: trimmed,
                    targetLanguage: lang.aiLanguageCode,
                    glossary: rpcGlossary
                )
                async let baselineCall = client.aiTranslateText(
                    subject: "Baseline Sandbox",
                    body: trimmed,
                    targetLanguage: lang.aiLanguageCode,
                    glossary: nil
                )
                let (withRes, baseRes) = try await (withGlossaryCall, baselineCall)
                try Task.checkCancellation()

                let checks = GlossaryAiEngine.evaluateTermPreservation(
                    sampleText: trimmed,
                    translatedText: withRes.translatedBody,
                    entries: currentEntries
                )
                let preserved = checks.filter(\.matchedInOutput).count
                comparison = GlossarySandboxComparison(
                    sampleText: trimmed,
                    targetLanguage: lang,
                    withGlossaryText: withRes.translatedBody,
                    baselineText: baseRes.translatedBody,
                    termChecks: checks,
                    preservedCount: preserved,
                    expectedCount: checks.count,
                    sourceMode: .ai
                )
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        }
    }
}
