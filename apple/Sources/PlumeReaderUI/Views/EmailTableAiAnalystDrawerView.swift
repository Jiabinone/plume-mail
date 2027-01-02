import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 310pt trailing Atelier drawer embedded inside `EmailTableExtractorSheetView`
/// providing Executive Insights & Anomaly Radar, Glossary-Aware Bilingual Translation,
/// and Interactive Natural-Language Table Q&A.
struct EmailTableAiAnalystDrawerView: View {
    let table: ExtractedEmailTable
    let localeCode: String
    let isAiEnabled: Bool
    let isDemoActive: Bool

    @Binding var activeTab: EmailTableAiDrawerTab
    @Binding var displayMode: EmailTableAiDisplayMode
    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var qaInput: String

    let translation: EmailTableTranslationResult?
    let brief: EmailTableAiBrief?
    let qaTurns: [EmailTableAiQaTurn]
    let highlightedRowIndex: Int?
    let selectedAnomalyIds: Set<String>
    let selectedRowIndices: Set<Int>

    let isTranslating: Bool
    let isAnalyzingBrief: Bool
    let isAnsweringQa: Bool
    let errorMessage: String?

    let onSelectLanguage: (_ lang: TranslationTargetLanguage) -> Void
    let onRunBrief: (_ forceRefresh: Bool) -> Void
    let onRunTranslation: (_ forceRefresh: Bool) -> Void
    let onAskQuestion: (_ question: String) -> Void
    let onClearQa: () -> Void
    let onHighlightRow: (_ rowIndex: Int) -> Void
    let onToggleAnomaly: (_ anomalyId: String) -> Void
    let onClearSelection: () -> Void
    let onCopyBilingualMarkdown: () -> Void
    let onExportTranslatedCSV: () -> Void
    let onOpenInquiryStudio: () -> Void
    let onOpenAiSettings: () -> Void
    let onClose: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selectedInquiryCount: Int { selectedAnomalyIds.count + selectedRowIndices.count }
    private func s(_ key: String) -> String { EmailTableAiL10n.string(key, localeCode: localeCode) }
    private func fmt1(_ key: String, _ value: Int64) -> String { EmailTableAiL10n.format(key, localeCode: localeCode, value) }

    var body: some View {
        VStack(spacing: 0) {
            drawerHeader
            Divider().overlay(palette.borderSubtle)
            tabBar
            Divider().overlay(palette.borderSubtle)

            if let errorMessage, !errorMessage.isEmpty {
                errorBanner(errorMessage)
                Divider().overlay(palette.borderSubtle)
            }

            Group {
                switch activeTab {
                case .insights: insightsTabContent
                case .bilingual: bilingualTabContent
                case .qa: qaTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().overlay(palette.borderSubtle)
            bottomCtaBar
        }
        .frame(width: 310)
        .background(palette.surfaceCard.opacity(0.72))
    }

    // MARK: - Header & Tabs

    private var drawerHeader: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("table_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary).lineLimit(1)

            statusBadgeView
            Spacer(minLength: 2)
            languageMenu

            PlumeIconButton(
                systemImage: "arrow.clockwise", isDisabled: isBusyForActiveTab, size: 22, iconSize: 10,
                helpText: s("table_ai.drawer.refresh.help"), accessibilityLabelText: s("table_ai.drawer.refresh")
            ) {
                if activeTab == .bilingual { onRunTranslation(true) } else { onRunBrief(true) }
            }

            PlumeIconButton(
                systemImage: "xmark", isDisabled: false, size: 22, iconSize: 9.5,
                helpText: s("table_ai.drawer.close"), accessibilityLabelText: s("table_ai.drawer.close")
            ) { onClose() }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 8)
        .background(palette.surfaceCard)
    }

    private var isBusyForActiveTab: Bool {
        switch activeTab {
        case .insights: isAnalyzingBrief
        case .bilingual: isTranslating
        case .qa: isAnsweringQa
        }
    }

    @ViewBuilder
    private var statusBadgeView: some View {
        let isDemoBadge = (activeTab == .bilingual && translation?.isDemoFallback == true) || (activeTab != .bilingual && brief?.isDemoFallback == true)
        let isCachedBadge = (activeTab == .bilingual && translation?.fromCache == true) || (activeTab != .bilingual && brief?.fromCache == true)
        let isLocalBadge = activeTab != .bilingual && brief?.isHeuristicFallback == true
        if isDemoBadge {
            badgePill(s("table_ai.drawer.badge_demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
        } else if isCachedBadge {
            badgePill(s("table_ai.drawer.badge_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
        } else if isLocalBadge {
            badgePill(s("table_ai.drawer.badge_local"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    private var languageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button { onSelectLanguage(lang) } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == targetLanguage { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "globe").font(.system(size: 9.5, weight: .medium))
                Text(targetLanguage.nativeName).font(.system(size: 10, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help(s("table_ai.drawer.lang.help"))
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(EmailTableAiDrawerTab.allCases) { tab in
                let isSelected = activeTab == tab
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = tab }
                    if tab == .bilingual && translation == nil && !isTranslating { onRunTranslation(false) }
                    else if tab == .insights && brief == nil && !isAnalyzingBrief { onRunBrief(false) }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: tab.systemImage).font(.system(size: 10, weight: .semibold))
                        Text(tab.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 11, weight: isSelected ? .semibold : .medium)).lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .frame(maxWidth: .infinity).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(isSelected ? palette.accentAiSoft : Color.clear))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(isSelected ? palette.accentAi.opacity(0.28) : Color.clear, lineWidth: 0.75))
                }
                .buttonStyle(.plain).focusEffectDisabled()
            }
        }
        .padding(.horizontal, PlumeMetrics.space2).padding(.vertical, 6)
        .background(palette.canvasList.opacity(0.55))
    }

    // MARK: - Insights Tab

    private var insightsTabContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if !isAiEnabled && !isDemoActive { aiDisabledCard }

                if isAnalyzingBrief {
                    VStack(spacing: PlumeMetrics.space2) {
                        ProgressView().controlSize(.small)
                        Text(s("table_ai.insights.loading")).plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, PlumeMetrics.space4)
                } else if let brief {
                    executiveSummaryCard(brief)
                    takeawaysSection(brief)
                    anomaliesSection(brief)
                } else {
                    VStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "sparkles.rectangle.stack").font(.system(size: 22, weight: .medium)).foregroundStyle(palette.accentAi)
                        Text(s("table_ai.insights.empty_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                        Text(s("table_ai.insights.empty_subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
                        Button { onRunBrief(false) } label: { Label(s("table_ai.insights.run"), systemImage: "sparkles") }
                            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, PlumeMetrics.space4)
                }
            }
            .padding(PlumeMetrics.space3)
        }
    }

    private func executiveSummaryCard(_ brief: EmailTableAiBrief) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s("table_ai.insights.summary_section")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary).textCase(.uppercase)
            Text(brief.headline).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
            Text(brief.summary).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)

            if !brief.recommendedAction.isEmpty {
                HStack(alignment: .top, spacing: 5) {
                    Image(systemName: "arrow.turn.down.right").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.accentPrimary).padding(.top, 2)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s("table_ai.insights.next_step")).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                        Text(brief.recommendedAction).font(.system(size: 10.5)).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(7).frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentPrimarySoft.opacity(0.65)))
            }
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    @ViewBuilder
    private func takeawaysSection(_ brief: EmailTableAiBrief) -> some View {
        if !brief.takeaways.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(s("table_ai.insights.takeaways_section")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary).textCase(.uppercase)
                ForEach(brief.takeaways) { item in
                    let isHighlighted = item.citedRowIndex != nil && item.citedRowIndex == highlightedRowIndex
                    Button {
                        if let rowIdx = item.citedRowIndex { onHighlightRow(rowIdx) }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                Text(item.title).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkPrimary).multilineTextAlignment(.leading)
                                Spacer(minLength: 4)
                                if let metric = item.metricHighlight, !metric.isEmpty {
                                    Text(metric).font(.system(size: 10, weight: .semibold)).monospacedDigit()
                                        .foregroundStyle(palette.accentPrimary).padding(.horizontal, 5).padding(.vertical, 1.5)
                                        .background(Capsule().fill(palette.accentPrimarySoft))
                                }
                            }
                            Text(item.detail).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            if let rowIdx = item.citedRowIndex { rowCitationChip(rowIdx) }
                        }
                        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isHighlighted ? palette.accentPrimarySoft.opacity(0.5) : palette.surfaceSubtle.opacity(0.75)))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isHighlighted ? palette.accentPrimary : palette.borderSubtle, lineWidth: isHighlighted ? 1 : 0.75))
                    }
                    .buttonStyle(.plain).focusEffectDisabled()
                }
            }
        }
    }

    private func anomaliesSection(_ brief: EmailTableAiBrief) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(s("table_ai.insights.anomalies_section")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary).textCase(.uppercase)
                Spacer()
                if selectedInquiryCount > 0 {
                    Text(fmt1("table_ai.insights.selected_count", Int64(selectedInquiryCount))).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.accentAi)
                    Button(s("table_ai.insights.clear_selection")) { onClearSelection() }
                        .buttonStyle(.plain).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.inkTertiary)
                }
            }

            if brief.anomalies.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield.fill").font(.system(size: 11)).foregroundStyle(palette.accentSuccess)
                    Text(s("table_ai.insights.no_anomalies")).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary)
                }
                .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.6)))
            } else {
                ForEach(brief.anomalies) { anomalyCard($0) }
            }
        }
    }

    private func anomalyCard(_ anomaly: EmailTableAiAnomaly) -> some View {
        let isSelected = selectedAnomalyIds.contains(anomaly.id)
        let sevColors = severityColors(anomaly.severity)
        return HStack(alignment: .top, spacing: 6) {
            Button { onToggleAnomaly(anomaly.id) } label: {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkTertiary)
            }
            .buttonStyle(.plain).focusEffectDisabled()
            .help(s("table_ai.insights.select_for_inquiry"))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    badgePill(anomaly.severity.localizedTitle(localeCode: localeCode), fg: sevColors.fg, bg: sevColors.bg)
                    if let quoted = anomaly.quotedValue, !quoted.isEmpty {
                        Text(quoted).font(.system(size: 10, weight: .semibold)).monospacedDigit().foregroundStyle(palette.inkPrimary).lineLimit(1)
                    }
                    Spacer(minLength: 2)
                    if let rowIdx = anomaly.rowIndex {
                        Button { onHighlightRow(rowIdx) } label: { rowCitationChip(rowIdx) }
                            .buttonStyle(.plain).focusEffectDisabled()
                            .help(fmt1("table_ai.insights.row_click_help", Int64(rowIdx + 1)))
                    }
                }
                Text(anomaly.title).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                Text(anomaly.detail).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentAiSoft.opacity(0.65) : palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.accentAi.opacity(0.5) : palette.borderSubtle, lineWidth: isSelected ? 1 : 0.75))
    }

    // MARK: - Bilingual Tab

    private var bilingualTabContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if !isAiEnabled && !isDemoActive { aiDisabledCard }

                VStack(alignment: .leading, spacing: 8) {
                    Text(s("table_ai.bilingual.section_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(s("table_ai.bilingual.section_subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(s("table_ai.bilingual.display_label")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        HStack(spacing: 4) {
                            ForEach(EmailTableAiDisplayMode.allCases) { mode in
                                let active = displayMode == mode
                                Button {
                                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { displayMode = mode }
                                    if mode != .original && translation == nil && !isTranslating { onRunTranslation(false) }
                                } label: {
                                    Text(mode.localizedTitle(localeCode: localeCode))
                                        .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                                        .foregroundStyle(active ? palette.inkOnAccent : palette.inkSecondary)
                                        .frame(maxWidth: .infinity).padding(.vertical, 5)
                                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(active ? palette.accentPrimary : palette.surfaceSubtle))
                                }
                                .buttonStyle(.plain).focusEffectDisabled()
                                .disabled(mode != .original && translation == nil && !isAiEnabled && !isDemoActive)
                            }
                        }
                    }

                    Button { onRunTranslation(translation != nil) } label: {
                        HStack(spacing: 5) {
                            if isTranslating { ProgressView().controlSize(.mini).scaleEffect(0.72) }
                            else { Image(systemName: "character.book.closed.fill").font(.system(size: 11, weight: .semibold)) }
                            Text(s(translation == nil ? "table_ai.bilingual.translate_now" : "table_ai.bilingual.retranslate"))
                                .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(isTranslating || (!isAiEnabled && !isDemoActive))
                }
                .padding(10)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))

                if isTranslating {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(s("table_ai.bilingual.translating")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    }.padding(10)
                } else if let translation {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 5) {
                            Image(systemName: "lock.shield.fill").font(.system(size: 11)).foregroundStyle(palette.accentSuccess)
                            Text(s("table_ai.bilingual.shield_title")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                        }
                        statLine(icon: "number.circle.fill", color: palette.accentSuccess, text: fmt1("table_ai.bilingual.stat_skipped", Int64(translation.skippedNumericCount)))
                        statLine(icon: "book.closed.fill", color: palette.accentPrimary, text: fmt1("table_ai.bilingual.stat_glossary", Int64(translation.glossaryTermsApplied)))
                        statLine(icon: "checkmark.seal.fill", color: palette.accentAi, text: fmt1("table_ai.bilingual.stat_verified", Int64(translation.verifiedCellCount)))
                    }
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.75)))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(s("table_ai.bilingual.export_section")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary).textCase(.uppercase)
                        Button { onCopyBilingualMarkdown() } label: { Label(s("table_ai.bilingual.copy_md"), systemImage: "doc.on.clipboard").frame(maxWidth: .infinity) }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        Button { onExportTranslatedCSV() } label: { Label(s("table_ai.bilingual.export_csv"), systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    }
                    .padding(10)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                } else {
                    Text(s("table_ai.bilingual.not_translated_hint")).plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
                }
            }
            .padding(PlumeMetrics.space3)
        }
    }

    // MARK: - Q&A Tab

    private var qaTabContent: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    if !isAiEnabled && !isDemoActive { aiDisabledCard }

                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(["table_ai.qa.starter_compare", "table_ai.qa.starter_anomalies", "table_ai.qa.starter_deadlines"], id: \.self) { key in
                            let promptText = s(key)
                            Button { onAskQuestion(promptText) } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "sparkle").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                                    Text(promptText).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkPrimary).multilineTextAlignment(.leading)
                                    Spacer(minLength: 2)
                                    Image(systemName: "arrow.up.right").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                                }
                                .padding(.horizontal, 8).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                            }
                            .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                            .disabled(isAnsweringQa || (!isAiEnabled && !isDemoActive))
                        }
                    }

                    if qaTurns.isEmpty && !isAnsweringQa {
                        VStack(spacing: 5) {
                            Text(s("table_ai.qa.empty_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                            Text(s("table_ai.qa.empty_subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, PlumeMetrics.space3)
                    } else {
                        HStack {
                            Spacer()
                            Button(s("table_ai.qa.clear")) { onClearQa() }
                                .buttonStyle(.plain).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.inkTertiary)
                        }
                        ForEach(qaTurns) { turn in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(turn.question).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentPrimary).fixedSize(horizontal: false, vertical: true)
                                Text(turn.answer).font(.system(size: 11)).foregroundStyle(palette.inkPrimary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                                if !turn.citedRows.isEmpty {
                                    HStack(spacing: 4) {
                                        ForEach(turn.citedRows, id: \.self) { rowIdx in
                                            Button { onHighlightRow(rowIdx) } label: { rowCitationChip(rowIdx) }
                                                .buttonStyle(.plain).focusEffectDisabled()
                                        }
                                    }
                                }
                            }
                            .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                        }
                        if isAnsweringQa {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.mini)
                                Text(s("table_ai.qa.thinking")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            }.padding(.vertical, 4)
                        }
                    }
                }
                .padding(PlumeMetrics.space3)
            }

            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 6) {
                TextField(s("table_ai.qa.placeholder"), text: $qaInput)
                    .textFieldStyle(.plain).font(.system(size: 11)).foregroundStyle(palette.inkPrimary)
                    .onSubmit { submitQaInput() }
                    .disabled(isAnsweringQa || (!isAiEnabled && !isDemoActive))
                Button { submitQaInput() } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 17))
                        .foregroundStyle(canSubmitQa ? palette.accentAi : palette.inkTertiary)
                }
                .buttonStyle(.plain).focusEffectDisabled().disabled(!canSubmitQa).help(s("table_ai.qa.send"))
            }
            .padding(.horizontal, 10).padding(.vertical, 7).background(palette.surfaceCard)
        }
    }

    private var canSubmitQa: Bool {
        !isAnsweringQa && (isAiEnabled || isDemoActive) && !qaInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func submitQaInput() {
        let trimmed = qaInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, canSubmitQa else { return }
        qaInput = ""
        onAskQuestion(trimmed)
    }

    // MARK: - Bottom CTA & Shared Helpers

    private var bottomCtaBar: some View {
        Button { onOpenInquiryStudio() } label: {
            HStack(spacing: 6) {
                Image(systemName: "paperplane.fill").font(.system(size: 10.5, weight: .semibold))
                Text(selectedInquiryCount > 0 ? fmt1("table_ai.drawer.cta_inquiry_count", Int64(selectedInquiryCount)) : s("table_ai.drawer.cta_inquiry"))
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 8).background(palette.surfaceCard)
    }

    private var aiDisabledCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text(s("table_ai.disabled.title")).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkPrimary)
            }
            Text(s("table_ai.disabled.subtitle")).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            Button(s("table_ai.disabled.open_settings")) { onOpenAiSettings() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.55)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 0.75))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10.5)).foregroundStyle(palette.accentDanger)
            Text(message).font(.system(size: 10.5)).foregroundStyle(palette.accentDanger).lineLimit(2)
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.accentDangerSoft.opacity(0.65))
    }

    private func rowCitationChip(_ rowIndex: Int) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "arrow.left.circle.fill").font(.system(size: 9))
            Text(fmt1("table_ai.insights.row_badge", Int64(rowIndex + 1))).font(.system(size: 9.5, weight: .semibold)).monospacedDigit()
        }
        .foregroundStyle(palette.accentPrimary).padding(.horizontal, 6).padding(.vertical, 2)
        .background(Capsule().fill(palette.accentPrimarySoft))
    }

    private func statLine(icon: String, color: Color, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 10.5)).foregroundStyle(color)
            Text(text).font(.system(size: 10.5, weight: .medium)).monospacedDigit().foregroundStyle(palette.inkPrimary)
        }
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 5.5).padding(.vertical, 1.5).background(Capsule().fill(bg))
    }

    private func severityColors(_ severity: EmailTableAiSeverity) -> (fg: Color, bg: Color) {
        switch severity {
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        case .medium: (palette.accentWarning, palette.accentWarningSoft)
        case .low: (palette.accentPrimary, palette.accentPrimarySoft)
        }
    }
}
