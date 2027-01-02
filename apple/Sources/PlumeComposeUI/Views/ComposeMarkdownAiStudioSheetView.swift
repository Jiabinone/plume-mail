import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// `820 × 600` Atelier studio for structure-preserving Markdown bilingual translation,
/// code-fence/URL/number integrity guarding, structural readability polish, and interleaved output synthesis.
package struct ComposeMarkdownAiStudioSheetView: View {
    private enum StudioTab: String, CaseIterable, Identifiable {
        case parallelBlocks
        case interleavedPreview
        var id: String { rawValue }
    }

    package let store: AppStore?
    package let sourceMarkdown: String
    package let localeCode: String
    package let isDemoMode: Bool
    @Binding package var previewMode: ComposeMarkdownPreviewMode
    @Binding package var targetLanguage: TranslationTargetLanguage
    @Binding package var tone: ComposeMarkdownAiTone
    @Binding package var aiResult: ComposeMarkdownAiResult?
    @Binding package var isTranslating: Bool
    @Binding package var aiErrorMessage: String?

    package let onRunTranslation: (Bool) -> Void
    package let onApplyMarkdown: ((String) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette

    @State private var selectedTab: StudioTab = .parallelBlocks
    @State private var includeTldrInOutput: Bool = false
    @State private var copiedFeedback: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    package init(
        store: AppStore?,
        sourceMarkdown: String,
        localeCode: String,
        isDemoMode: Bool,
        previewMode: Binding<ComposeMarkdownPreviewMode>,
        targetLanguage: Binding<TranslationTargetLanguage>,
        tone: Binding<ComposeMarkdownAiTone>,
        aiResult: Binding<ComposeMarkdownAiResult?>,
        isTranslating: Binding<Bool>,
        aiErrorMessage: Binding<String?>,
        onRunTranslation: @escaping (Bool) -> Void,
        onApplyMarkdown: ((String) -> Void)?
    ) {
        self.store = store
        self.sourceMarkdown = sourceMarkdown
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self._previewMode = previewMode
        self._targetLanguage = targetLanguage
        self._tone = tone
        self._aiResult = aiResult
        self._isTranslating = isTranslating
        self._aiErrorMessage = aiErrorMessage
        self.onRunTranslation = onRunTranslation
        self.onApplyMarkdown = onApplyMarkdown
    }

    private var isBodyEmpty: Bool { sourceMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var isAiEnabled: Bool { store?.settings.ai.enabled ?? false }
    private var isLocalEndpoint: Bool { store?.settings.ai.isLocalEndpoint ?? false }
    private var endpointHost: String { store?.settings.ai.endpointDisplayHost ?? "AI" }
    private var isCloudBlockedByPrivacy: Bool { (store?.composeTranslateLocalOnly ?? false) && isAiEnabled && !isLocalEndpoint }

    private var activeResult: ComposeMarkdownAiResult {
        if let aiResult, aiResult.targetLanguage == targetLanguage, aiResult.tone == tone {
            return aiResult
        }
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoMode, localeCode: localeCode)
        let entries = TranslationGlossaryStore.shared.enabledEntries
        return ComposeMarkdownAiEngine.buildDeterministicFallback(
            sourceMarkdown: sourceMarkdown,
            targetLanguage: targetLanguage,
            tone: tone,
            localeCode: localeCode,
            glossaryEntries: entries,
            glossaryAppliedCount: entries.count
        )
    }

    private var effectiveTranslatedOutput: String {
        let base = activeResult.translatedMarkdown
        guard includeTldrInOutput else { return base }
        return ComposeMarkdownAiEngine.prependTldrCallout(to: base, tldr: activeResult.tldrCallout, targetLanguage: targetLanguage)
    }

    private var effectiveInterleavedOutput: String {
        let base = activeResult.interleavedMarkdown
        guard includeTldrInOutput else { return base }
        return ComposeMarkdownAiEngine.prependTldrCallout(to: base, tldr: activeResult.tldrCallout, targetLanguage: targetLanguage)
    }

    private func l(_ key: String) -> String { ComposeMarkdownAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String { String(format: l(key), locale: Locale(identifier: localeCode), arguments: args) }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsStrip
            Divider().overlay(palette.borderSubtle)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    statusBanners
                    if isBodyEmpty {
                        emptyDraftCard
                    } else {
                        integrityGuardCard
                        studioColumns
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            SettingsFooterBar { footerContent }
        }
        .frame(width: 820, height: 600)
        .background(palette.canvasDetail)
        .onAppear {
            if !isBodyEmpty && (aiResult == nil || (aiResult?.source != .ai && isAiEnabled && !isCloudBlockedByPrivacy)) {
                onRunTranslation(false)
            }
        }
        .onChange(of: sourceMarkdown) { _, newValue in
            if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                aiResult = activeResult
            }
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "rectangle.split.2x1.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("compose_md_ai.sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(l("compose_md_ai.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)
            provenanceBadges

            Button(l("compose_md_ai.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var controlsStrip: some View {
        HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                Text(l("compose_md_ai.sheet.target_language"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .frame(width: 118)
                .onChange(of: targetLanguage) { _, _ in
                    if !isBodyEmpty { onRunTranslation(false) }
                }
            }

            HStack(spacing: 6) {
                Text(l("compose_md_ai.sheet.tone"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $tone) {
                    ForEach(ComposeMarkdownAiTone.allCases) { item in
                        Text(item.localizedTitle(localeCode: localeCode)).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 280)
                .onChange(of: tone) { _, _ in
                    if !isBodyEmpty { onRunTranslation(false) }
                }
            }

            Spacer(minLength: PlumeMetrics.space1)

            if isDemoMode || isBodyEmpty {
                Button {
                    loadDemoSampleAndTranslate()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.richtext").font(.system(size: 10.5, weight: .semibold))
                        Text(l("compose_md_ai.sheet.load_demo"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Button {
                onRunTranslation(true)
            } label: {
                HStack(spacing: 5) {
                    if isTranslating {
                        ProgressView().controlSize(.mini)
                        Text(l("compose_md_ai.sheet.running_ai"))
                    } else {
                        Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold))
                        Text(l("compose_md_ai.sheet.run_ai"))
                    }
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isBodyEmpty || isTranslating)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 1)
        .background(palette.canvasList.opacity(0.65))
    }

    private var provenanceBadges: some View {
        HStack(spacing: 4) {
            if activeResult.glossaryAppliedCount > 0 {
                pillBadge(lf("compose_md_ai.status.glossary_fmt", Int64(activeResult.glossaryAppliedCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
            if activeResult.isFromCache {
                pillBadge(l("compose_md_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }
            if activeResult.source == .ai && isAiEnabled && !isCloudBlockedByPrivacy {
                let text = isLocalEndpoint ? lf("compose_md_ai.badge.live_local_fmt", endpointHost) : lf("compose_md_ai.badge.live_cloud_fmt", endpointHost)
                pillBadge(text, fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary, bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft)
            } else if isDemoMode {
                pillBadge(l("compose_md_ai.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
            } else {
                pillBadge(l("compose_md_ai.badge.fallback"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }
        }
    }

    // MARK: - Banners & Empty State

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            bannerView(icon: "lock.shield", tint: palette.accentWarning, bg: palette.accentWarningSoft, title: l("compose_md_ai.banner.privacy_title"), subtitle: l("compose_md_ai.banner.privacy_subtitle"))
        } else if !isAiEnabled && !isDemoMode {
            bannerView(icon: "sparkles.rectangle.stack", tint: palette.accentWarning, bg: palette.accentWarningSoft, title: l("compose_md_ai.banner.disabled_title"), subtitle: l("compose_md_ai.banner.disabled_subtitle"))
        }
        if let aiErrorMessage, !aiErrorMessage.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentWarning)
                Text(lf("compose_md_ai.status.error_fmt", aiErrorMessage)).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
        }
    }

    private func bannerView(icon: String, tint: Color, bg: Color, title: String, subtitle: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: PlumeMetrics.space2)
            if store != nil {
                Button(l("compose_md_ai.banner.open_settings")) {
                    store?.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(bg.opacity(0.65)))
        .overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    private var emptyDraftCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 8) {
            Text(l("compose_md_ai.sheet.empty_title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            Text(l("compose_md_ai.sheet.empty_subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            Button { loadDemoSampleAndTranslate() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "doc.richtext").font(.system(size: 11, weight: .semibold))
                    Text(l("compose_md_ai.sheet.load_demo"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(PlumeMetrics.space4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Integrity Guard Bar

    private var integrityGuardCard: some View {
        let guardReport = activeResult.integrity
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let statusTint = guardReport.isClean ? palette.accentSuccess : palette.accentWarning
        let statusSoft = guardReport.isClean ? palette.accentSuccessSoft : palette.accentWarningSoft

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 8) {
                Image(systemName: guardReport.isClean ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(statusTint)
                Text(l("compose_md_ai.guard.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 0)
                pillBadge(
                    guardReport.isClean ? l("compose_md_ai.integrity.clean") : lf("compose_md_ai.integrity.issues_fmt", Int64(max(1, guardReport.issueCount))),
                    fg: statusTint,
                    bg: statusSoft
                )
            }

            HStack(spacing: PlumeMetrics.space2) {
                guardMetricPill(icon: "chevron.left.forwardslash.chevron.right", label: l("compose_md_ai.guard.fences"), value: "\(guardReport.translatedCodeFenceCount)/\(guardReport.sourceCodeFenceCount)", ok: guardReport.sourceCodeFenceCount == guardReport.translatedCodeFenceCount)
                guardMetricPill(icon: "link", label: l("compose_md_ai.guard.urls"), value: "\(guardReport.preservedUrlCount)/\(guardReport.totalSourceUrlCount)", ok: guardReport.missingUrls.isEmpty)
                guardMetricPill(icon: "number", label: l("compose_md_ai.guard.numbers"), value: "\(guardReport.preservedNumberCount)/\(guardReport.totalSourceNumberCount)", ok: guardReport.missingNumbers.isEmpty)
                guardMetricPill(icon: "textformat.size", label: l("compose_md_ai.guard.headings"), value: "\(guardReport.translatedHeadingCount)/\(guardReport.sourceHeadingCount)", ok: guardReport.sourceHeadingCount == guardReport.translatedHeadingCount)
            }

            if guardReport.isClean {
                Text(l("compose_md_ai.guard.all_preserved")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    if guardReport.sourceCodeFenceCount != guardReport.translatedCodeFenceCount {
                        Text(lf("compose_md_ai.guard.fence_mismatch_fmt", Int64(guardReport.sourceCodeFenceCount), Int64(guardReport.translatedCodeFenceCount)))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning)
                    }
                    if !guardReport.missingUrls.isEmpty {
                        Text(lf("compose_md_ai.guard.missing_urls_fmt", guardReport.missingUrls.joined(separator: ", ")))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning)
                    }
                    if !guardReport.missingNumbers.isEmpty {
                        Text(lf("compose_md_ai.guard.missing_numbers_fmt", guardReport.missingNumbers.joined(separator: ", ")))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning)
                    }
                    if guardReport.sourceHeadingCount != guardReport.translatedHeadingCount {
                        Text(lf("compose_md_ai.guard.heading_mismatch_fmt", Int64(guardReport.sourceHeadingCount), Int64(guardReport.translatedHeadingCount)))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning)
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func guardMetricPill(icon: String, label: String, value: String, ok: Bool) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let fg = ok ? palette.accentSuccess : palette.accentWarning
        return HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(fg)
            Text(label).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            Spacer(minLength: 4)
            Text(value).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Studio Main Columns

    private var studioColumns: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Picker("", selection: $selectedTab) {
                    Text("\(l("compose_md_ai.sheet.tab_diff")) (\(activeResult.blockPairs.count))").tag(StudioTab.parallelBlocks)
                    Text(l("compose_md_ai.sheet.tab_interleaved")).tag(StudioTab.interleavedPreview)
                }
                .pickerStyle(.segmented)

                if selectedTab == .parallelBlocks {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        ForEach(activeResult.blockPairs) { pair in blockPairCard(pair) }
                    }
                } else {
                    interleavedPreviewPanel
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)

            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                tldrCalloutCard
                structureSuggestionsCard
            }
            .frame(width: 256, alignment: .topLeading)
        }
    }

    private func blockPairCard(_ pair: ComposeMarkdownBlockPair) -> some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: pair.kind.sfSymbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(pair.isFrozenLiteral ? palette.accentOtp : palette.accentPrimary)
                Text("#\(pair.id + 1) · \(pair.kind.localizedTitle(localeCode: localeCode))")
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 0)
                if pair.isFrozenLiteral {
                    Label(l("compose_md_ai.block.frozen_badge"), systemImage: "lock.fill")
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                        .foregroundStyle(palette.accentOtp)
                        .padding(.horizontal, 6.5).padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentOtpSoft))
                }
            }

            if pair.isFrozenLiteral {
                Text(pair.sourceMarkdown)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            } else {
                HStack(alignment: .top, spacing: 8) {
                    blockColumn(title: l("compose_md_ai.block.source_label"), text: pair.sourceMarkdown, titleColor: palette.inkTertiary, textColor: palette.inkSecondary, bg: palette.surfaceSubtle, border: nil)
                    blockColumn(title: l("compose_md_ai.block.translated_label"), text: pair.translatedMarkdown, titleColor: palette.accentPrimary, textColor: palette.inkPrimary, bg: palette.surfaceCardElevated, border: palette.accentPrimary.opacity(0.22))
                }
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func blockColumn(title: String, text: String, titleColor: Color, textColor: Color, bg: Color, border: Color?) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 3) {
            Text(title).plumeFont(PlumeTypography.timestamp).foregroundStyle(titleColor)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(textColor).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(bg))
        .overlay(shape.strokeBorder(border ?? .clear, lineWidth: border == nil ? 0 : 1))
    }

    private var interleavedPreviewPanel: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return Text(effectiveInterleavedOutput)
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(palette.inkPrimary)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PlumeMetrics.space3)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var tldrCalloutCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let tldr = activeResult.tldrCallout?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "text.badge.star").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text(l("compose_md_ai.polish.tldr_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            }

            if tldr.isEmpty {
                Text(l("compose_md_ai.polish.tldr_empty")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            } else {
                Text(tldr).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                Toggle(isOn: $includeTldrInOutput) {
                    Text(l("compose_md_ai.polish.tldr_include")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                }
                .toggleStyle(.checkbox)

                Button {
                    onApplyMarkdown?(ComposeMarkdownAiEngine.prependTldrCallout(to: sourceMarkdown, tldr: tldr, targetLanguage: targetLanguage))
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.doc").font(.system(size: 10, weight: .semibold))
                        Text(l("compose_md_ai.polish.tldr_prepend_now"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(onApplyMarkdown == nil)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var structureSuggestionsCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "wand.and.stars").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                Text(l("compose_md_ai.polish.suggestions_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            }

            if activeResult.structureSuggestions.isEmpty {
                Text(l("compose_md_ai.polish.suggestions_empty")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(activeResult.structureSuggestions.enumerated()), id: \.offset) { _, tip in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "sparkle").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.accentAi).padding(.top, 2)
                            Text(tip).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer & Helpers

    private var footerContent: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if copiedFeedback {
                Label(l("compose_md_ai.footer.copied"), systemImage: "checkmark.circle.fill")
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
            }
            Spacer(minLength: PlumeMetrics.space1)

            Button(l("compose_md_ai.footer.copy_bilingual")) { copyToPasteboard(effectiveInterleavedOutput) }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
                .disabled(isBodyEmpty)

            Button(l("compose_md_ai.footer.insert_interleaved")) {
                onApplyMarkdown?(effectiveInterleavedOutput)
                previewMode = .source
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            .disabled(isBodyEmpty || onApplyMarkdown == nil)

            Button {
                onApplyMarkdown?(effectiveTranslatedOutput)
                previewMode = .source
                dismiss()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5, weight: .semibold))
                    Text(l("compose_md_ai.footer.replace_translation"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
            .disabled(isBodyEmpty || onApplyMarkdown == nil)
        }
    }

    private func loadDemoSampleAndTranslate() {
        onApplyMarkdown?(ComposeMarkdownAiEngine.demoSampleMarkdown(localeCode: localeCode))
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 50_000_000)
            onRunTranslation(false)
        }
    }

    private func copyToPasteboard(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(trimmed, forType: .string)
        copiedFeedback = true
        copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            copiedFeedback = false
        }
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(bg))
            .lineLimit(1).fixedSize()
    }
}
