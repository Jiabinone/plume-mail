import PlumeAppCore
import PlumeAttachmentsKit
import PlumeModels
import SwiftUI

package enum AttachmentsHubAiSummaryViewMode: String, CaseIterable, Identifiable {
    case bilingual, native, parallel
    package var id: String { rawValue }
    var l10nKey: String { "hub_ai.matrix.display.\(rawValue)" }
}

/// Compact Atelier synthesis drawer displaying bilingual executive brief,
/// Fact Guard verification, discrepancy & missing-deliverable radar, and comparison matrix cards.
package struct AttachmentsHubAiMatrixDrawerView: View {
    package let result: AttachmentsHubAiSynthesisResult
    package let docs: [AttachmentsHubAiDocInput]
    package let localeCode: String
    package let isAiLive: Bool
    package let isDemoActive: Bool
    package let onOpenAiSettings: () -> Void
    package let onCopyMarkdown: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var summaryViewMode: AttachmentsHubAiSummaryViewMode = .bilingual

    package init(
        result: AttachmentsHubAiSynthesisResult, docs: [AttachmentsHubAiDocInput],
        localeCode: String, isAiLive: Bool, isDemoActive: Bool,
        onOpenAiSettings: @escaping () -> Void, onCopyMarkdown: @escaping () -> Void
    ) {
        self.result = result; self.docs = docs; self.localeCode = localeCode
        self.isAiLive = isAiLive; self.isDemoActive = isDemoActive
        self.onOpenAiSettings = onOpenAiSettings; self.onCopyMarkdown = onCopyMarkdown
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
            if !isAiLive && !result.usedLiveAi { aiNoticeBanner }
            executiveSummaryCard
            discrepancyRadarSection
            if !result.missingDeliverables.isEmpty { missingDeliverablesCard }
            comparisonMatrixSection
        }
    }

    private var aiNoticeBanner: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: isDemoActive ? "sparkles" : "bolt.slash")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isDemoActive ? palette.accentAi : palette.accentWarning)
            Text(l("hub_ai.matrix.ai_disabled_notice"))
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(l("hub_ai.matrix.open_settings"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(isDemoActive ? palette.accentAiSoft : palette.accentWarningSoft))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var executiveSummaryCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space4, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space4, trailing: PlumeMetrics.space4),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("hub_ai.matrix.summary_heading"))
                        .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary).textCase(.uppercase)
                    sourceBadge
                    if result.cached {
                        pillBadge(l("hub_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    }
                    Spacer(minLength: PlumeMetrics.space2)
                    summaryModePicker
                    Button(action: onCopyMarkdown) {
                        Label(l("hub_ai.matrix.copy_md"), systemImage: "doc.on.doc")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .fixedSize(horizontal: true, vertical: false)
                }

                Text(result.headline)
                    .plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                summaryContentBlock
                factGuardBar
            }
        }
    }

    @ViewBuilder
    private var summaryContentBlock: some View {
        let targetName = TranslationTargetLanguage.from(code: result.targetLanguage).nativeName
        switch summaryViewMode {
        case .bilingual:
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                nativeSummaryBox
                parallelSummaryBox(targetName: targetName)
            }
        case .native:
            nativeSummaryBox
        case .parallel:
            parallelSummaryBox(targetName: targetName)
        }
    }

    private var nativeSummaryBox: some View {
        Text(result.executiveSummary)
            .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
    }

    private func parallelSummaryBox(targetName: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(targetName).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
            Text(result.parallelSummary).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentAiSoft.opacity(0.65)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }

    private var summaryModePicker: some View {
        HStack(spacing: 2) {
            ForEach(AttachmentsHubAiSummaryViewMode.allCases) { mode in
                let active = summaryViewMode == mode
                Button { summaryViewMode = mode } label: {
                    Text(l(mode.l10nKey))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(active ? .semibold : .medium)
                        .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 8).padding(.vertical, 3.5)
                        .background(Capsule().fill(active ? palette.surfaceSelection : Color.clear))
                }
                .buttonStyle(.plain).focusEffectDisabled()
            }
        }
        .padding(2).background(Capsule().fill(palette.surfaceSubtle))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var factGuardBar: some View {
        let fgReport = result.factGuard
        let toneColor: Color = fgReport.checkedCount == 0 ? palette.inkSecondary : (fgReport.passed ? palette.accentSuccess : palette.accentWarning)
        let bgColor: Color = fgReport.checkedCount == 0 ? palette.surfaceSubtle : (fgReport.passed ? palette.accentSuccessSoft : palette.accentWarningSoft)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: fgReport.passed ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(toneColor)
                Text(factGuardTitle(fgReport))
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(toneColor)
                Spacer(minLength: 0)
            }
            if !fgReport.missingTokens.isEmpty {
                HStack(spacing: 6) {
                    Text(l("hub_ai.factguard.missing_prefix")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                        ForEach(fgReport.missingTokens.prefix(8), id: \.self) { token in
                            Text(token)
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.accentWarning)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Capsule().fill(palette.surfaceCard))
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bgColor))
    }

    private func factGuardTitle(_ fgReport: AttachmentsHubAiFactGuardReport) -> String {
        if fgReport.checkedCount == 0 { return l("hub_ai.factguard.empty") }
        if fgReport.passed { return lf("hub_ai.factguard.passed", Int64(fgReport.preservedCount), Int64(fgReport.checkedCount)) }
        return lf("hub_ai.factguard.warning", Int64(fgReport.preservedCount), Int64(fgReport.checkedCount), Int64(fgReport.missingTokens.count))
    }

    private var discrepancyRadarSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(lf("hub_ai.matrix.discrepancies_heading", Int64(result.discrepancies.count)))
                .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary).textCase(.uppercase)
            if result.discrepancies.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentSuccess)
                    Text(l("hub_ai.matrix.no_discrepancies")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
            } else {
                ForEach(result.discrepancies) { discrepancyCard($0) }
            }
        }
    }

    private func discrepancyCard(_ item: AttachmentsHubAiDiscrepancy) -> some View {
        let tone = severityTint(item.severity)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space3, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space3),
            elevation: .flat, accentBarColor: tone
        ) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: item.severity.sfSymbolName).font(.system(size: 11, weight: .semibold)).foregroundStyle(tone)
                    pillBadge(l(item.severity.l10nKey), fg: tone, bg: severitySoftBg(item.severity))
                    Text(item.title).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Spacer(minLength: 0)
                }
                Text(item.detail).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                if !item.affectedFilenames.isEmpty {
                    AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                        ForEach(item.affectedFilenames, id: \.self) { name in
                            Text(name).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule().fill(palette.surfaceSubtle))
                        }
                    }
                }
                if !item.recommendedResolution.isEmpty {
                    HStack(alignment: .top, spacing: 5) {
                        Text(l("hub_ai.matrix.resolution_label")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                        Text(item.recommendedResolution).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    }
                }
            }
        }
    }

    private var missingDeliverablesCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "doc.badge.ellipsis").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentWarning)
                Text(l("hub_ai.matrix.missing_heading")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkPrimary)
            }
            ForEach(result.missingDeliverables, id: \.self) { gap in
                HStack(alignment: .top, spacing: 6) {
                    Text("•").foregroundStyle(palette.accentWarning)
                    Text(gap).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                }
            }
        }
        .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentWarningSoft.opacity(0.65)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.accentWarning.opacity(0.28), lineWidth: 1))
    }

    private var comparisonMatrixSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(lf("hub_ai.matrix.table_heading", Int64(result.matrixRows.count)))
                .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary).textCase(.uppercase)
            ForEach(result.matrixRows) { matrixRowCard($0) }
        }
    }

    private func matrixRowCard(_ row: AttachmentsHubAiMatrixRow) -> some View {
        let langLabel = AttachmentsHubAiEngine.languageDisplayName(row.detectedLanguage, localeCode: localeCode)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space3, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space3),
            elevation: .flat
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 7) {
                    Image(systemName: "doc.text").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                    Text(row.filename).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.middle)
                    pillBadge(langLabel, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    Spacer(minLength: 4)
                    pillBadge(l(row.riskLevel.l10nKey), fg: riskTint(row.riskLevel), bg: riskSoftBg(row.riskLevel))
                }
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    matrixCell(label: l("hub_ai.matrix.col_scope"), value: row.scope)
                    matrixCell(label: l("hub_ai.matrix.col_commercial"), value: row.commercialTerms, monospaced: true)
                    matrixCell(label: l("hub_ai.matrix.col_dates"), value: row.keyDates, monospaced: true)
                }
                if !row.translatedTakeaway.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Text(l("hub_ai.matrix.col_takeaway")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                        Text(row.translatedTakeaway).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                    }
                    .padding(.horizontal, 9).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }
            }
        }
    }

    private func matrixCell(label: String, value: String, monospaced: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            Text(value)
                .font(monospaced ? .system(size: 11.5, weight: .medium, design: .monospaced) : PlumeTypography.caption.font)
                .foregroundStyle(palette.inkPrimary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var sourceBadge: some View {
        if result.usedLiveAi {
            pillBadge(l("hub_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
        } else if isDemoActive {
            pillBadge(l("hub_ai.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
        } else {
            pillBadge(l("hub_ai.badge.local"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
            .foregroundStyle(fg).padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    private func riskTint(_ r: AttachmentsHubAiRiskLevel) -> Color {
        r == .low ? palette.accentSuccess : (r == .medium ? palette.accentWarning : palette.accentDanger)
    }
    private func riskSoftBg(_ r: AttachmentsHubAiRiskLevel) -> Color {
        r == .low ? palette.accentSuccessSoft : (r == .medium ? palette.accentWarningSoft : palette.accentDangerSoft)
    }
    private func severityTint(_ s: AttachmentsHubAiDiscrepancySeverity) -> Color {
        s == .high ? palette.accentDanger : (s == .medium ? palette.accentWarning : palette.accentPrimary)
    }
    private func severitySoftBg(_ s: AttachmentsHubAiDiscrepancySeverity) -> Color {
        s == .high ? palette.accentDangerSoft : (s == .medium ? palette.accentWarningSoft : palette.accentPrimarySoft)
    }
    private func l(_ key: String) -> String { AttachmentsHubAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}

/// Bilingual outreach email composer & back-translation verification tab panel.
package struct AttachmentsHubAiOutreachPanelView: View {
    package let synthesis: AttachmentsHubAiSynthesisResult
    package let docs: [AttachmentsHubAiDocInput]
    package let localeCode: String
    package let nativeLanguage: TranslationTargetLanguage
    @Binding package var outreachMode: AttachmentsHubAiOutreachMode
    @Binding package var outreachLanguage: TranslationTargetLanguage
    @Binding package var editableSubject: String
    @Binding package var editableBody: String
    package let draftResult: AttachmentsHubAiDraftResult?
    package let isGeneratingDraft: Bool
    package let draftError: String?
    package let onGenerate: (Bool) -> Void
    package let onCopyBilingual: () -> Void
    package let onOpenInCompose: () -> Void
    package let onClose: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        synthesis: AttachmentsHubAiSynthesisResult,
        docs: [AttachmentsHubAiDocInput],
        localeCode: String,
        nativeLanguage: TranslationTargetLanguage,
        outreachMode: Binding<AttachmentsHubAiOutreachMode>,
        outreachLanguage: Binding<TranslationTargetLanguage>,
        editableSubject: Binding<String>,
        editableBody: Binding<String>,
        draftResult: AttachmentsHubAiDraftResult?,
        isGeneratingDraft: Bool,
        draftError: String?,
        onGenerate: @escaping (Bool) -> Void,
        onCopyBilingual: @escaping () -> Void,
        onOpenInCompose: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.synthesis = synthesis
        self.docs = docs
        self.localeCode = localeCode
        self.nativeLanguage = nativeLanguage
        self._outreachMode = outreachMode
        self._outreachLanguage = outreachLanguage
        self._editableSubject = editableSubject
        self._editableBody = editableBody
        self.draftResult = draftResult
        self.isGeneratingDraft = isGeneratingDraft
        self.draftError = draftError
        self.onGenerate = onGenerate
        self.onCopyBilingual = onCopyBilingual
        self.onOpenInCompose = onOpenInCompose
        self.onClose = onClose
    }

    package var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    modePicker
                    controlsRow
                    if let draftError { errorStrip(draftError) }
                    if isGeneratingDraft {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(l("hub_ai.outreach.generating")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        }.padding(PlumeMetrics.space3)
                    } else if let draft = draftResult {
                        draftEditorCard(draft: draft)
                        backTranslationCard(draft: draft)
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
    }

    private var modePicker: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(AttachmentsHubAiOutreachMode.allCases) { mode in
                let selected = outreachMode == mode
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                Button { outreachMode = mode; onGenerate(false) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Image(systemName: mode.sfSymbolName).font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                            Text(l(mode.l10nKey)).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        }
                        Text(l(mode.descL10nKey)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(9)
                    .background(shape.fill(selected ? palette.accentAiSoft : palette.surfaceCard))
                    .overlay(shape.strokeBorder(selected ? palette.accentAi.opacity(0.42) : palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain).focusEffectDisabled()
            }
        }
    }

    private var controlsRow: some View {
        let liveReport = AttachmentsHubAiEngine.verifyFactGuard(docs: docs, outputText: "\(editableSubject)\n\(editableBody)")
        let fgText = liveReport.checkedCount == 0 ? l("hub_ai.factguard.empty")
            : (liveReport.passed ? lf("hub_ai.factguard.passed", Int64(liveReport.preservedCount), Int64(liveReport.checkedCount))
                : lf("hub_ai.factguard.warning", Int64(liveReport.preservedCount), Int64(liveReport.checkedCount), Int64(liveReport.missingTokens.count)))
        return HStack(spacing: PlumeMetrics.space2) {
            Picker("", selection: $outreachLanguage) {
                ForEach(TranslationTargetLanguage.allCases) { Text($0.nativeName).tag($0) }
            }.labelsHidden().frame(width: 120).onChange(of: outreachLanguage) { _, _ in onGenerate(false) }

            Button { onGenerate(true) } label: {
                Label(draftResult == nil ? l("hub_ai.outreach.generate") : l("hub_ai.outreach.regenerate"), systemImage: "sparkles")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).disabled(isGeneratingDraft)
            Spacer()
            Text(fgText).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                .foregroundStyle(liveReport.passed ? palette.accentSuccess : palette.accentWarning)
                .padding(.horizontal, 8).padding(.vertical, 3.5)
                .background(Capsule().fill(liveReport.passed ? palette.accentSuccessSoft : palette.accentWarningSoft))
        }.id(synthesis.generatedAt)
    }

    private func draftEditorCard(draft: AttachmentsHubAiDraftResult) -> some View {
        let langName = TranslationTargetLanguage.from(code: draft.targetLanguage).nativeName
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space3, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space3),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack {
                    Text(lf("hub_ai.outreach.draft_card", langName)).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary).textCase(.uppercase)
                    Spacer()
                    if draft.cached {
                        Text(l("hub_ai.badge.cached")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                            .foregroundStyle(palette.accentSuccess).padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(palette.accentSuccessSoft))
                    }
                }
                Text(l("hub_ai.outreach.subject_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                TextField("", text: $editableSubject).textFieldStyle(.plain).plumeFont(PlumeTypography.callout).fontWeight(.semibold)
                    .padding(8).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                Text(l("hub_ai.outreach.body_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                TextEditor(text: $editableBody).font(PlumeTypography.callout.font).scrollContentBackground(.hidden)
                    .frame(minHeight: 160, maxHeight: 220).padding(8)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private func backTranslationCard(draft: AttachmentsHubAiDraftResult) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space3, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space3),
            elevation: .flat
        ) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(lf("hub_ai.outreach.back_card", nativeLanguage.nativeName)).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentAi).textCase(.uppercase)
                    Spacer()
                    Text(l("hub_ai.outreach.back_hint")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
                Text(draft.backTranslationSubject).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                Text(draft.backTranslation).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
            }
        }
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(action: onCopyBilingual) { Label(l("hub_ai.outreach.copy_bilingual"), systemImage: "doc.on.doc") }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(draftResult == nil)
            Spacer()
            Button(l("hub_ai.studio.close"), action: onClose).buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            Button(action: onOpenInCompose) { Label(l("hub_ai.outreach.open_compose"), systemImage: "square.and.pencil") }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).disabled(draftResult == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasList)
    }

    private func errorStrip(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(2)
            Spacer(minLength: 4)
            Button(l("hub_ai.studio.refresh")) { onGenerate(true) }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, 10).padding(.vertical, 7).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func l(_ key: String) -> String { AttachmentsHubAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}
