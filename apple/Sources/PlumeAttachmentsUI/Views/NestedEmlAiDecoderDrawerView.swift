import PlumeAppCore
import PlumeAttachmentsKit
import PlumeModels
import SwiftUI

/// Collapsible right-hand Atelier drawer inside `NestedEmlViewerSheetView` hosting the
/// AI Forensic Brief (authenticity verdict, summary, selectable evidence facts, actions)
/// and the Paragraph-Level Bilingual Reader with glossary awareness.
package struct NestedEmlAiDecoderDrawerView: View {
    @Bindable package var store: AppStore
    package let inspection: NestedEmlInspection
    @Binding package var activeTab: NestedEmlAiDrawerTab
    @Binding package var bilingualMode: NestedEmlBilingualDisplayMode
    @Binding package var targetLanguage: TranslationTargetLanguage
    package let brief: NestedEmlAiForensicBrief?
    package let briefFromCache: Bool
    package let translation: NestedEmlBilingualTranslation?
    package let translationFromCache: Bool
    package let isRunningBrief: Bool
    package let isRunningTranslation: Bool
    package let errorMessage: String?
    @Binding package var selectedFactIds: Set<String>
    package let onRefresh: () -> Void
    package let onRunBrief: () -> Void
    package let onRunTranslation: () -> Void
    package let onCopyMarkdown: () -> Void
    package let onOpenEscalation: () -> Void
    package let onClose: () -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isBusy: Bool { activeTab == .brief ? isRunningBrief : isRunningTranslation }

    package var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(palette.borderSubtle)
            modeSwitcherBar
            Divider().overlay(palette.borderSubtle)

            if !isDemoActive && !isAiLive {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }

            Group {
                switch activeTab {
                case .brief:
                    forensicBriefContent
                case .bilingual:
                    bilingualReaderContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().overlay(palette.borderSubtle)
            drawerFooterBar
        }
        .background(palette.canvasList)
    }

    // MARK: - Top Header & Tab Switcher

    private var topHeaderBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("nested_eml_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Picker("", selection: $targetLanguage) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(lang)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 92)
            .help(l("nested_eml_ai.drawer.language_label"))

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                size: 22,
                iconSize: 10,
                helpText: l("nested_eml_ai.drawer.refresh_help"),
                accessibilityLabelText: l("nested_eml_ai.drawer.refresh_help"),
                action: onRefresh
            )
            .disabled(isBusy)

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: l("nested_eml_ai.drawer.close_help"),
                accessibilityLabelText: l("nested_eml_ai.drawer.close_help"),
                action: onClose
            )
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 8)
        .background(palette.surfaceCard)
    }

    private var modeSwitcherBar: some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(NestedEmlAiDrawerTab.allCases) { tab in
                    let isSelected = activeTab == tab
                    Button { activeTab = tab } label: {
                        HStack(spacing: 4) {
                            Image(systemName: tab.sfSymbolName)
                                .font(.system(size: 10, weight: .semibold))
                            Text(l(tab.l10nKey))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(isSelected ? .semibold : .medium)
                                .lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                .fill(isSelected ? palette.surfaceCardElevated : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            Spacer(minLength: 4)
            activeStatusPill
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
    }

    @ViewBuilder
    private var activeStatusPill: some View {
        if activeTab == .brief, let brief {
            if briefFromCache {
                statusPill(l("nested_eml_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            } else if isDemoActive {
                statusPill(l("nested_eml_ai.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            } else if brief.isHeuristicFallback {
                statusPill(l("nested_eml_ai.badge.local"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
            } else {
                statusPill(l("nested_eml_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
        } else if activeTab == .bilingual, translation != nil {
            if translationFromCache {
                statusPill(l("nested_eml_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            } else if isDemoActive {
                statusPill(l("nested_eml_ai.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            } else {
                statusPill(l("nested_eml_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
        }
    }

    private var aiDisabledBanner: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "cpu")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
                    .padding(.top, 1)
                Text(l("nested_eml_ai.ai_disabled.banner"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(l("nested_eml_ai.ai_disabled.open_settings"), action: onOpenAiSettings)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(palette.accentWarningSoft)
    }

    // MARK: - Forensic Brief Tab

    @ViewBuilder
    private var forensicBriefContent: some View {
        if isRunningBrief {
            loadingPane(l("nested_eml_ai.brief.loading"))
        } else if let errorMessage {
            errorPane(errorMessage, retryAction: onRunBrief)
        } else if let brief {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    verdictAndSecurityCard(brief)
                    executiveSummaryCard(brief)
                    extractedFactsSection(brief.facts)
                    if !brief.recommendedActions.isEmpty {
                        recommendedActionsSection(brief.recommendedActions)
                    }
                }
                .padding(PlumeMetrics.space3)
            }
        } else {
            emptyActionPane(
                icon: "shield.lefthalf.filled",
                message: l("nested_eml_ai.brief.empty"),
                buttonTitle: l("nested_eml_ai.brief.run_now"),
                action: onRunBrief
            )
        }
    }

    private func verdictAndSecurityCard(_ brief: NestedEmlAiForensicBrief) -> some View {
        let (fg, bg) = riskColors(brief.riskLevel)
        let sourceLang = TranslationTargetLanguage.from(code: brief.detectedSourceLanguage)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: brief.riskLevel.sfSymbolName)
                        .font(.system(size: 10, weight: .semibold))
                    Text(l(brief.riskLevel.l10nKey))
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(fg)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(bg))

                Spacer(minLength: 4)

                Text(lf("nested_eml_ai.badge.source_lang", sourceLang.nativeName))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
            }

            Text(brief.headline)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            Divider().overlay(palette.borderSubtle)

            Text(l("nested_eml_ai.brief.security_heading"))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            Text(brief.securityPlainExplanation)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCard))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                .strokeBorder(fg.opacity(0.32), lineWidth: 1)
        )
    }

    private func executiveSummaryCard(_ brief: NestedEmlAiForensicBrief) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("nested_eml_ai.brief.summary_heading"))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)
            Text(brief.executiveSummary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.canvasDetail))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private func extractedFactsSection(_ facts: [NestedEmlAiExtractedFact]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(lf("nested_eml_ai.brief.facts_heading", Int64(selectedFactIds.count), Int64(facts.count)))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                    .textCase(.uppercase)
                Text(l("nested_eml_ai.brief.facts_hint"))
                    .font(.system(size: 10))
                    .foregroundStyle(palette.inkTertiary)
            }

            if facts.isEmpty {
                Text(l("nested_eml_ai.brief.no_facts"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            } else {
                ForEach(facts) { fact in
                    factSelectableCard(fact)
                }
            }
        }
    }

    private func factSelectableCard(_ fact: NestedEmlAiExtractedFact) -> some View {
        let isSelected = selectedFactIds.contains(fact.id)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            if isSelected { selectedFactIds.remove(fact.id) }
            else { selectedFactIds.insert(fact.id) }
        } label: {
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkTertiary)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Image(systemName: fact.category.sfSymbolName)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(factCategoryTint(fact.category))
                        Text(fact.label)
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        Text(l(fact.category.l10nKey))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(factCategoryTint(fact.category))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(factCategoryTint(fact.category).opacity(0.14)))
                    }

                    Text(fact.verbatimValue)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)
                        .textSelection(.enabled)

                    if !fact.bilingualExplanation.isEmpty {
                        Text(fact.bilingualExplanation)
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(8)
            .background(shape.fill(isSelected ? palette.accentAiSoft.opacity(0.55) : palette.surfaceCard))
            .overlay(shape.strokeBorder(isSelected ? palette.accentAi.opacity(0.4) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func recommendedActionsSection(_ actions: [String]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("nested_eml_ai.brief.actions_heading"))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            ForEach(Array(actions.enumerated()), id: \.offset) { idx, action in
                HStack(alignment: .top, spacing: 6) {
                    Text("\(idx + 1).")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.accentAi)
                    Text(action)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Bilingual Reader Tab

    @ViewBuilder
    private var bilingualReaderContent: some View {
        if isRunningTranslation {
            loadingPane(l("nested_eml_ai.bilingual.loading"))
        } else if let errorMessage {
            errorPane(errorMessage, retryAction: onRunTranslation)
        } else if !isDemoActive && !isAiLive {
            emptyActionPane(
                icon: "character.book.closed",
                message: l("nested_eml_ai.bilingual.ai_disabled_empty"),
                buttonTitle: l("nested_eml_ai.ai_disabled.open_settings"),
                action: onOpenAiSettings
            )
        } else if let translation {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    HStack(spacing: 2) {
                        ForEach(NestedEmlBilingualDisplayMode.allCases) { mode in
                            let selected = bilingualMode == mode
                            Button { bilingualMode = mode } label: {
                                Text(l(mode.l10nKey))
                                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? palette.accentPrimary : palette.inkSecondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3.5)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                            .fill(selected ? palette.accentPrimarySoft : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Spacer(minLength: 4)
                    if translation.glossaryTermCount > 0 {
                        statusPill(
                            lf("nested_eml_ai.bilingual.glossary_badge", Int64(translation.glossaryTermCount)),
                            fg: palette.accentAi,
                            bg: palette.accentAiSoft
                        )
                    }
                }
                .padding(.horizontal, PlumeMetrics.space3)
                .padding(.vertical, 6)
                .background(palette.surfaceCard)
                Divider().overlay(palette.borderSubtle)

                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if !translation.translatedSubject.isEmpty {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(l("nested_eml_ai.bilingual.subject_label"))
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(palette.inkTertiary)
                                    .textCase(.uppercase)
                                Text(translation.translatedSubject)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkPrimary)
                                    .textSelection(.enabled)
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }

                        ForEach(translation.paragraphs) { pair in
                            bilingualParagraphCard(pair)
                        }

                        if translation.wasTruncated {
                            HStack(alignment: .top, spacing: 5) {
                                Image(systemName: "info.circle")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(palette.inkTertiary)
                                Text(l("nested_eml_ai.bilingual.truncated_notice"))
                                    .font(.system(size: 10))
                                    .foregroundStyle(palette.inkTertiary)
                            }
                            .padding(.top, 2)
                        }
                    }
                    .padding(PlumeMetrics.space3)
                }
            }
        } else {
            emptyActionPane(
                icon: "character.book.closed",
                message: l("nested_eml_ai.bilingual.empty"),
                buttonTitle: l("nested_eml_ai.bilingual.run_now"),
                action: onRunTranslation
            )
        }
    }

    private func bilingualParagraphCard(_ pair: NestedEmlBilingualParagraph) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if bilingualMode == .interleaved {
                Text(l("nested_eml_ai.bilingual.original_label"))
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                    .textCase(.uppercase)
                Text(pair.original)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Divider().overlay(palette.borderSubtle)
            }
            Text(l("nested_eml_ai.bilingual.translated_label"))
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .textCase(.uppercase)
            Text(pair.translated)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer & Shared Helpers

    private var drawerFooterBar: some View {
        VStack(spacing: 6) {
            Button(action: onOpenEscalation) {
                HStack(spacing: 5) {
                    Image(systemName: "envelope.badge.shield.half.filled")
                        .font(.system(size: 11, weight: .semibold))
                    Text(l("nested_eml_ai.brief.draft_cta"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkOnAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()

            Button(action: onCopyMarkdown) {
                HStack(spacing: 5) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l(activeTab == .bilingual ? "nested_eml_ai.bilingual.copy_md" : "nested_eml_ai.brief.copy_md"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.inkPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(brief == nil && translation == nil)
        }
        .padding(PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private func loadingPane(_ message: String) -> some View {
        VStack(spacing: 10) {
            Spacer()
            ProgressView().controlSize(.small)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorPane(_ message: String, retryAction: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 20))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentDanger)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
            Button(l("nested_eml_ai.drawer.retry"), action: retryAction)
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func emptyActionPane(icon: String, message: String, buttonTitle: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundStyle(palette.inkTertiary)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
            Button(buttonTitle, action: action)
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func statusPill(_ title: String, fg: Color, bg: Color) -> some View {
        Text(title)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func riskColors(_ level: NestedEmlAiRiskLevel) -> (Color, Color) {
        switch level {
        case .safe: (palette.accentSuccess, palette.accentSuccessSoft)
        case .caution: (palette.accentWarning, palette.accentWarningSoft)
        case .highRisk, .critical: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func factCategoryTint(_ cat: NestedEmlAiFactCategory) -> Color {
        switch cat {
        case .security: palette.accentDanger
        case .amount: palette.accentWarning
        case .deadline: palette.accentPrimary
        case .commitment: palette.accentSuccess
        case .identity, .attachment: palette.accentAi
        }
    }

    private func l(_ key: String) -> String { NestedEmlAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: NestedEmlAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
