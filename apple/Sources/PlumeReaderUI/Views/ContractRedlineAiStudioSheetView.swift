import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 860×640 Atelier studio sheet for AI contract & terms bilingual risk decoding,
/// numeric Fact-Guard verification, and cross-language redline counter-proposal drafting.
struct ContractRedlineAiStudioSheetView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    let detection: ContractSignalDetection
    let onOpenReplyDraft: (_ subject: String, _ body: String, _ targetLanguage: TranslationTargetLanguage?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var report: ContractRedlineAiReport? = nil
    @State private var isLoadingReport: Bool = false
    @State private var reportNotice: String? = nil
    @State private var riskFilter: ContractClauseRiskLevel? = nil
    @State private var dimensionFilter: ContractClauseDimension? = nil
    @State private var expandedFindingIds: Set<String> = []
    @State private var selectedFindingIds: Set<String> = []
    @State private var isCounterDrawerExpanded: Bool = false
    @State private var stance: ContractNegotiationStance = .firmCommercial
    @State private var targetLanguageOverride: TranslationTargetLanguage? = nil
    @State private var userConstraintNote: String = ""
    @State private var counterDraft: ContractCounterProposalDraft? = nil
    @State private var isGeneratingCounter: Bool = false
    @State private var didCopyBrief: Bool = false
    @State private var auditTask: Task<Void, Never>? = nil
    @State private var counterTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var autoTargetLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: report?.detectedLanguageCode ?? detection.detectedLanguageCode)
    }
    private var effectiveTargetLanguage: TranslationTargetLanguage { targetLanguageOverride ?? autoTargetLanguage }
    private var nativeLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var filteredFindings: [ContractClauseAiFinding] {
        (report?.findings ?? []).filter { (riskFilter == nil || $0.riskLevel == riskFilter) && (dimensionFilter == nil || $0.dimension == dimensionFilter) }
    }
    private var selectedFindings: [ContractClauseAiFinding] {
        (report?.findings ?? []).filter { selectedFindingIds.contains($0.id) }
    }

    private func s(_ key: String) -> String { ContractRedlineAiL10n.string(key, localeCode: localeCode) }
    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ContractRedlineAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            if isLoadingReport && report == nil {
                VStack(spacing: PlumeMetrics.space3) {
                    ProgressView().controlSize(.regular)
                    Text(s("contract_ai.studio.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let report {
                heroSummaryStrip(report)
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                filterToolbar(report)
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                clauseFindingsScrollList
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                counterProposalDrawer(report)
            }

            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 860, height: 640)
        .background(palette.canvasDetail)
        .onAppear { loadAudit(forceLive: false) }
        .onDisappear {
            auditTask?.cancel(); auditTask = nil
            counterTask?.cancel(); counterTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    // MARK: - Header & Hero

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "scale.3d").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("contract_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(s("contract_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let report { sourceChip(report.source) }

            Button { loadAudit(forceLive: true) } label: {
                Label(s("contract_ai.studio.reanalyze"), systemImage: "arrow.clockwise").plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isLoadingReport)
            .help(s("contract_ai.studio.reanalyze_help"))

            Button { dismiss() } label: {
                Text(s("contract_ai.studio.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private func heroSummaryStrip(_ report: ContractRedlineAiReport) -> some View {
        let gradeFg = gradeColor(for: report.overallGrade)
        let gradeBg = gradeSoftColor(for: report.overallGrade)
        let unverifiedTotal = report.unverifiedFindingCount + report.unverifiedDeadlineCount

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(spacing: 1) {
                    Text(report.overallGrade).font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(gradeFg)
                    Text(sf("contract_ai.studio.risk_score", Int64(report.riskScore))).font(.system(size: 9.5, weight: .semibold).monospacedDigit()).foregroundStyle(gradeFg)
                }
                .frame(width: 68, height: 48)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(gradeBg))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(gradeFg.opacity(0.32), lineWidth: 1))

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        badgePill(text: report.documentType, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        badgePill(text: sf("contract_ai.studio.lang_badge", report.detectedLanguageCode.uppercased()), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        badgePill(
                            text: unverifiedTotal == 0 ? s("contract_ai.fact_guard.all_verified") : sf("contract_ai.fact_guard.unverified_warning", Int64(unverifiedTotal)),
                            fg: unverifiedTotal == 0 ? palette.accentSuccess : palette.accentWarning,
                            bg: unverifiedTotal == 0 ? palette.accentSuccessSoft : palette.accentWarningSoft,
                            icon: unverifiedTotal == 0 ? "checkmark.shield.fill" : "exclamationmark.shield.fill"
                        )
                        Spacer(minLength: 4)
                    }
                    Text(report.localizedExecutiveSummary(localeCode: localeCode))
                        .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
            }

            if !report.deadlines.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text(s("contract_ai.studio.deadlines_title")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        ForEach(report.deadlines) { dl in
                            HStack(spacing: 4) {
                                Image(systemName: dl.isVerifiedInSource ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                    .font(.system(size: 9.5)).foregroundStyle(dl.isVerifiedInSource ? palette.accentSuccess : palette.accentWarning)
                                Text("\(dl.localizedLabel(localeCode: localeCode)): \(dl.rawExpression)").font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkPrimary)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(palette.surfaceCard))
                            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                            .help(dl.isVerifiedInSource ? s("contract_ai.fact_guard.verified") : s("contract_ai.studio.deadline_unverified"))
                        }
                    }
                }
            }

            if let reportNotice {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill").font(.system(size: 11)).foregroundStyle(palette.accentWarning)
                    Text(reportNotice).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).lineLimit(1)
                    Spacer()
                    if !isAiLive {
                        Button(s("contract_ai.notice.open_ai_settings")) {
                            dismiss(); store.selectedSettingsTab = .ai; openSettings()
                        }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    }
                }
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentWarningSoft))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard.opacity(0.65))
    }

    // MARK: - Filter Toolbar

    private func filterToolbar(_ report: ContractRedlineAiReport) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            riskChip(label: s("contract_ai.risk.all"), level: nil)
            ForEach(ContractClauseRiskLevel.allCases) { level in
                riskChip(label: level.localizedTitle(localeCode: localeCode), level: level)
            }

            Menu {
                Button(s("contract_ai.dim.all")) { dimensionFilter = nil }
                Divider()
                ForEach(ContractClauseDimension.allCases) { dim in
                    Button { dimensionFilter = dim } label: { Label(dim.localizedTitle(localeCode: localeCode), systemImage: dim.systemImage) }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: dimensionFilter?.systemImage ?? "line.3.horizontal.decrease.circle").font(.system(size: 10.5))
                    Text(dimensionFilter?.localizedTitle(localeCode: localeCode) ?? s("contract_ai.dim.all")).font(.system(size: 11, weight: .medium)).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .semibold))
                }
                .foregroundStyle(dimensionFilter == nil ? palette.inkSecondary : palette.accentPrimary)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(dimensionFilter == nil ? palette.surfaceSubtle : palette.accentPrimarySoft))
            }
            .menuStyle(.borderlessButton).fixedSize()

            Spacer(minLength: PlumeMetrics.space2)

            Text(sf("contract_ai.filter.selected_count", Int64(selectedFindingIds.count), Int64(report.findings.count)))
                .font(.system(size: 10.5, weight: .medium).monospacedDigit()).foregroundStyle(palette.inkTertiary)

            Button(s("contract_ai.filter.select_high")) {
                selectedFindingIds = Set(report.findings.filter { $0.riskLevel == .critical || $0.riskLevel == .high }.map(\.id))
            }.buttonStyle(.plain).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)

            Button(s("contract_ai.filter.select_all")) {
                selectedFindingIds = Set(report.findings.map(\.id))
            }.buttonStyle(.plain).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkSecondary)

            Button(s("contract_ai.filter.clear_all")) {
                selectedFindingIds.removeAll()
            }.buttonStyle(.plain).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6).background(palette.canvasDetail)
    }

    private func riskChip(label: String, level: ContractClauseRiskLevel?) -> some View {
        let isActive = riskFilter == level
        let tint = level.map(riskColor(for:)) ?? palette.accentPrimary
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { riskFilter = level }
        } label: {
            Text(label).font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? tint : palette.inkSecondary)
                .padding(.horizontal, 8).padding(.vertical, 3.5)
                .background(Capsule().fill(isActive ? tint.opacity(palette.isDark ? 0.22 : 0.14) : palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(isActive ? tint.opacity(0.42) : Color.clear, lineWidth: 0.75))
        }.buttonStyle(PlumePressButtonStyle())
    }

    // MARK: - Clause Cards List

    private var clauseFindingsScrollList: some View {
        ScrollView {
            LazyVStack(spacing: PlumeMetrics.space2) {
                if filteredFindings.isEmpty {
                    Text(s("contract_ai.filter.empty")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, PlumeMetrics.space6)
                } else {
                    ForEach(filteredFindings) { clauseFindingCard($0) }
                }
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func clauseFindingCard(_ finding: ContractClauseAiFinding) -> some View {
        let isExpanded = expandedFindingIds.contains(finding.id)
        let isSelected = selectedFindingIds.contains(finding.id)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                Button {
                    if isSelected { selectedFindingIds.remove(finding.id) } else { selectedFindingIds.insert(finding.id) }
                } label: {
                    Image(systemName: isSelected ? "checkmark.square.fill" : "square").font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                }.buttonStyle(.plain).help(s("contract_ai.clause.include_toggle"))

                badgePill(text: finding.riskLevel.localizedTitle(localeCode: localeCode), fg: riskColor(for: finding.riskLevel), bg: riskSoftColor(for: finding.riskLevel), icon: finding.riskLevel.systemImage)
                badgePill(text: finding.dimension.localizedTitle(localeCode: localeCode), fg: palette.inkSecondary, bg: palette.surfaceSubtle, icon: finding.dimension.systemImage)

                Text(finding.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Spacer(minLength: PlumeMetrics.space2)

                badgePill(
                    text: finding.factGuardStatus.localizedTitle(localeCode: localeCode),
                    fg: finding.factGuardStatus == .verified ? palette.accentSuccess : palette.accentWarning,
                    bg: finding.factGuardStatus == .verified ? palette.accentSuccessSoft : palette.accentWarningSoft,
                    icon: finding.factGuardStatus == .verified ? "checkmark.shield.fill" : "exclamationmark.triangle.fill"
                )

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        if isExpanded { expandedFindingIds.remove(finding.id) } else { expandedFindingIds.insert(finding.id) }
                    }
                } label: {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary).frame(width: 24, height: 24).contentShape(Rectangle())
                }.buttonStyle(.plain).help(s(isExpanded ? "contract_ai.clause.collapse" : "contract_ai.clause.expand"))
            }

            if !isExpanded {
                Text(finding.localizedExplanation(localeCode: localeCode)).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .lineLimit(2).padding(.leading, 22)
            } else {
                expandedClauseBody(finding).padding(.leading, 22)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(isSelected ? palette.surfaceCardElevated : palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(isSelected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
    }

    private func expandedClauseBody(_ finding: ContractClauseAiFinding) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            if !finding.verbatimQuote.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text(s("contract_ai.clause.verbatim_quote")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    Text("“\(finding.verbatimQuote)”").font(.system(size: 11.5, design: .serif)).italic().foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled).padding(.leading, 8)
                        .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 1.5).fill(palette.borderStrong).frame(width: 2.5) }
                }
            }
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                bilingualInfoBox(title: s("contract_ai.clause.plain_impact_en"), content: finding.plainExplanationEn, tint: palette.surfaceSubtle)
                bilingualInfoBox(title: s("contract_ai.clause.plain_impact_zh"), content: finding.plainExplanationZh, tint: palette.surfaceSubtle)
            }
            bilingualInfoBox(title: s("contract_ai.clause.market_benchmark"), content: finding.localizedBenchmark(localeCode: localeCode), tint: palette.accentPrimarySoft.opacity(0.55))
            if !finding.suggestedRedlineTargetLang.isEmpty || !finding.suggestedRedlineBackTranslation.isEmpty {
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    bilingualInfoBox(title: s("contract_ai.clause.suggested_redline"), content: finding.suggestedRedlineTargetLang, tint: palette.accentAiSoft.opacity(0.55))
                    bilingualInfoBox(title: s("contract_ai.clause.back_translation"), content: finding.suggestedRedlineBackTranslation, tint: palette.accentSuccessSoft.opacity(0.45))
                }
            }
            if !finding.numericTokens.isEmpty {
                Text(sf("contract_ai.clause.tokens_label", finding.numericTokens.joined(separator: " · ")))
                    .font(.system(size: 10, weight: .medium).monospaced()).foregroundStyle(palette.inkTertiary)
            }
        }
    }

    private func bilingualInfoBox(title: String, content: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            Text(content).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
        .padding(PlumeMetrics.space2).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(tint))
    }

    // MARK: - Cross-Language Counter-Proposal Drawer

    private func counterProposalDrawer(_ report: ContractRedlineAiReport) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "text.bubble.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text(s("contract_ai.counter.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)

                Menu {
                    ForEach(ContractNegotiationStance.allCases) { item in
                        Button { stance = item } label: { Label(item.localizedTitle(localeCode: localeCode), systemImage: item.systemImage) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: stance.systemImage).font(.system(size: 10.5))
                        Text(stance.localizedTitle(localeCode: localeCode)).font(.system(size: 11, weight: .medium))
                        Image(systemName: "chevron.down").font(.system(size: 8.5))
                    }
                    .foregroundStyle(palette.inkPrimary).padding(.horizontal, 8).padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }.menuStyle(.borderlessButton).fixedSize()

                Menu {
                    Button(sf("contract_ai.counter.auto_lang", autoTargetLanguage.nativeName)) { targetLanguageOverride = nil }
                    Divider()
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Button(lang.nativeName) { targetLanguageOverride = lang }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "globe").font(.system(size: 10.5))
                        Text(effectiveTargetLanguage.nativeName).font(.system(size: 11, weight: .medium))
                        Image(systemName: "chevron.down").font(.system(size: 8.5))
                    }
                    .foregroundStyle(palette.inkPrimary).padding(.horizontal, 8).padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }.menuStyle(.borderlessButton).fixedSize()

                TextField(s("contract_ai.counter.instruction_placeholder"), text: $userConstraintNote)
                    .textFieldStyle(.roundedBorder).font(.system(size: 11)).frame(minWidth: 160, maxWidth: 260)

                Spacer(minLength: 4)

                Button { generateCounterProposal(for: report) } label: {
                    Label(s(counterDraft == nil ? "contract_ai.counter.generate" : "contract_ai.counter.regenerate"), systemImage: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(selectedFindings.isEmpty || isGeneratingCounter)

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { isCounterDrawerExpanded.toggle() }
                } label: {
                    Image(systemName: isCounterDrawerExpanded ? "chevron.down" : "chevron.up").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary).frame(width: 24, height: 24)
                }.buttonStyle(.plain).help(s(isCounterDrawerExpanded ? "contract_ai.counter.hide_drawer" : "contract_ai.counter.show_drawer"))
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 7).background(palette.surfaceCard)

            if isCounterDrawerExpanded {
                Divider().overlay(palette.borderSubtle)
                counterDrawerBody.frame(height: 186)
            }
        }
    }

    @ViewBuilder
    private var counterDrawerBody: some View {
        if isGeneratingCounter {
            HStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.small)
                Text(s("contract_ai.counter.generating")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let draft = counterDraft {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(sf("contract_ai.counter.subject_prefix", draft.subject)).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    Spacer()
                    badgePill(
                        text: draft.unverifiedNumbers.isEmpty ? s("contract_ai.counter.verified_nums") : sf("contract_ai.counter.unverified_nums", draft.unverifiedNumbers.joined(separator: ", ")),
                        fg: draft.unverifiedNumbers.isEmpty ? palette.accentSuccess : palette.accentWarning,
                        bg: draft.unverifiedNumbers.isEmpty ? palette.accentSuccessSoft : palette.accentWarningSoft,
                        icon: draft.unverifiedNumbers.isEmpty ? "checkmark.shield.fill" : "exclamationmark.triangle.fill"
                    )
                }
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    draftScrollPane(title: sf("contract_ai.counter.target_pane", draft.targetLanguage.nativeName), text: draft.targetLanguageBody, tint: palette.surfaceCard)
                    draftScrollPane(title: sf("contract_ai.counter.back_pane", nativeLanguage.nativeName), text: draft.backTranslationBody, tint: palette.surfaceSubtle)
                }
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2).background(palette.canvasDetail)
        } else {
            Text(s("contract_ai.counter.need_selection")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func draftScrollPane(title: String, text: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            ScrollView {
                Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .padding(PlumeMetrics.space2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(tint))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "info.circle").font(.system(size: 11)).foregroundStyle(palette.inkTertiary)
            Text(s("contract_ai.footer.disclaimer")).font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary).lineLimit(1)
            Spacer(minLength: PlumeMetrics.space2)

            Button { copyMarkdownBrief() } label: {
                Label(s(didCopyBrief ? "contract_ai.footer.copied_brief" : "contract_ai.footer.copy_brief"), systemImage: didCopyBrief ? "checkmark" : "doc.on.doc")
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(report == nil)

            Button { sendToReplyComposer() } label: {
                Label(s("contract_ai.footer.open_reply_draft"), systemImage: "paperplane.fill")
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(report == nil || (counterDraft == nil && selectedFindings.isEmpty))
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 1).background(palette.surfaceCard)
    }

    // MARK: - Actions & AI Execution

    private func loadAudit(forceLive: Bool) {
        auditTask?.cancel()
        reportNotice = nil

        if detection.isDemoTrigger && (!forceLive || !isAiLive) {
            applyLoadedReport(ContractRedlineAiEngine.demoReport(for: detail.summary.id), autoGenerateDemoDraft: true)
            return
        }
        if !isAiLive {
            let local = ContractRedlineAiEngine.localFallbackReport(detail: detail, detection: detection, localeCode: localeCode)
            reportNotice = s("contract_ai.notice.ai_disabled")
            applyLoadedReport(local, autoGenerateDemoDraft: isDemoActive)
            return
        }

        isLoadingReport = true
        let prompt = ContractRedlineAiEngine.buildAuditPrompt(detail: detail, outputLanguageCode: localeCode)
        let outputLang = ContractRedlineAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans" ? "zh-CN" : "en"
        let startedAt = Date()

        auditTask = Task { @MainActor in
            defer { isLoadingReport = false }
            do {
                let res = try await store.client.aiCompleteText(system: nil, prompt: prompt, scenario: "analysis", outputLanguage: outputLang, responseFormat: "json")
                guard !Task.isCancelled else { return }
                let latency = max(1, Int(Date().timeIntervalSince(startedAt) * 1000))
                if let parsed = ContractRedlineAiEngine.parseAuditResponse(rawText: res.text, messageId: detail.summary.id, sourceText: detail.textBody, source: .liveAi, latencyMs: latency) {
                    applyLoadedReport(parsed, autoGenerateDemoDraft: false)
                } else {
                    let local = ContractRedlineAiEngine.localFallbackReport(detail: detail, detection: detection, localeCode: localeCode)
                    reportNotice = sf("contract_ai.notice.error_fallback", "JSON parse fallback")
                    applyLoadedReport(local, autoGenerateDemoDraft: false)
                }
            } catch {
                guard !Task.isCancelled else { return }
                let local = ContractRedlineAiEngine.localFallbackReport(detail: detail, detection: detection, localeCode: localeCode)
                reportNotice = sf("contract_ai.notice.error_fallback", error.localizedDescription)
                applyLoadedReport(local, autoGenerateDemoDraft: false)
            }
        }
    }

    private func applyLoadedReport(_ loaded: ContractRedlineAiReport, autoGenerateDemoDraft: Bool) {
        report = loaded
        selectedFindingIds = Set(loaded.findings.filter(\.selectedForCounterProposal).map(\.id))
        if selectedFindingIds.isEmpty { selectedFindingIds = Set(loaded.findings.prefix(2).map(\.id)) }
        expandedFindingIds = Set(loaded.findings.prefix(2).map(\.id))
        if autoGenerateDemoDraft && !selectedFindings.isEmpty {
            counterDraft = ContractRedlineAiEngine.fallbackCounterProposal(
                report: loaded, selectedFindings: selectedFindings, stance: stance,
                targetLanguage: effectiveTargetLanguage, nativeLanguage: nativeLanguage,
                originalSubject: detail.summary.subject, userNote: userConstraintNote
            )
            isCounterDrawerExpanded = true
        }
    }

    private func generateCounterProposal(for activeReport: ContractRedlineAiReport) {
        let chosen = selectedFindings
        guard !chosen.isEmpty else { return }
        counterTask?.cancel()
        isCounterDrawerExpanded = true
        let targetLang = effectiveTargetLanguage
        let nativeLang = nativeLanguage

        if !isAiLive || (detection.isDemoTrigger && isDemoActive) {
            counterDraft = ContractRedlineAiEngine.fallbackCounterProposal(
                report: activeReport, selectedFindings: chosen, stance: stance,
                targetLanguage: targetLang, nativeLanguage: nativeLang,
                originalSubject: detail.summary.subject, userNote: userConstraintNote
            )
            return
        }

        isGeneratingCounter = true
        let prompt = ContractRedlineAiEngine.buildCounterProposalPrompt(
            report: activeReport, selectedFindings: chosen, stance: stance,
            targetLanguage: targetLang, nativeLanguage: nativeLang, userNote: userConstraintNote
        )
        counterTask = Task { @MainActor in
            defer { isGeneratingCounter = false }
            do {
                let res = try await store.client.aiCompleteText(system: nil, prompt: prompt, scenario: "analysis", outputLanguage: targetLang.aiLanguageCode, responseFormat: "json")
                guard !Task.isCancelled else { return }
                counterDraft = ContractRedlineAiEngine.parseCounterProposalResponse(
                    rawText: res.text, stance: stance, targetLanguage: targetLang,
                    fallbackSubject: detail.summary.subject, selectedFindings: chosen, sourceText: detail.textBody
                ) ?? ContractRedlineAiEngine.fallbackCounterProposal(
                    report: activeReport, selectedFindings: chosen, stance: stance,
                    targetLanguage: targetLang, nativeLanguage: nativeLang,
                    originalSubject: detail.summary.subject, userNote: userConstraintNote
                )
            } catch {
                guard !Task.isCancelled else { return }
                counterDraft = ContractRedlineAiEngine.fallbackCounterProposal(
                    report: activeReport, selectedFindings: chosen, stance: stance,
                    targetLanguage: targetLang, nativeLanguage: nativeLang,
                    originalSubject: detail.summary.subject, userNote: userConstraintNote
                )
            }
        }
    }

    private func copyMarkdownBrief() {
        guard let report else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(ContractRedlineAiEngine.buildMarkdownBrief(report: report, draft: counterDraft, localeCode: localeCode), forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyBrief = true }
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyBrief = false }
        }
    }

    private func sendToReplyComposer() {
        guard let report else { return }
        let draftToUse: ContractCounterProposalDraft
        if let existing = counterDraft {
            draftToUse = existing
        } else {
            guard !selectedFindings.isEmpty else { return }
            draftToUse = ContractRedlineAiEngine.fallbackCounterProposal(
                report: report, selectedFindings: selectedFindings, stance: stance,
                targetLanguage: effectiveTargetLanguage, nativeLanguage: nativeLanguage,
                originalSubject: detail.summary.subject, userNote: userConstraintNote
            )
        }
        onOpenReplyDraft(draftToUse.subject, draftToUse.targetLanguageBody, draftToUse.targetLanguage)
        dismiss()
    }

    // MARK: - Visual Styling Helpers

    private func sourceChip(_ source: ContractReportSource) -> some View {
        let (fg, bg): (Color, Color) = switch source {
        case .liveAi: (palette.accentAi, palette.accentAiSoft)
        case .localFallback: (palette.accentWarning, palette.accentWarningSoft)
        case .demo: (palette.inkSecondary, palette.surfaceSubtle)
        }
        return badgePill(text: source.localizedTitle(localeCode: localeCode), fg: fg, bg: bg)
    }

    private func riskColor(for level: ContractClauseRiskLevel) -> Color {
        switch level { case .critical: palette.accentDanger; case .high: palette.accentWarning; case .moderate: palette.accentPrimary; case .favorable: palette.accentSuccess }
    }

    private func riskSoftColor(for level: ContractClauseRiskLevel) -> Color {
        switch level { case .critical: palette.accentDangerSoft; case .high: palette.accentWarningSoft; case .moderate: palette.accentPrimarySoft; case .favorable: palette.accentSuccessSoft }
    }

    private func gradeColor(for grade: String) -> Color {
        switch grade.uppercased() { case "A", "B": palette.accentSuccess; case "C": palette.accentWarning; default: palette.accentDanger }
    }

    private func gradeSoftColor(for grade: String) -> Color {
        switch grade.uppercased() { case "A", "B": palette.accentSuccessSoft; case "C": palette.accentWarningSoft; default: palette.accentDangerSoft }
    }

    private func badgePill(text: String, fg: Color, bg: Color, icon: String? = nil) -> some View {
        HStack(spacing: 3.5) {
            if let icon { Image(systemName: icon).font(.system(size: 9.5, weight: .semibold)) }
            Text(text).font(.system(size: 10, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(fg).padding(.horizontal, 6.5).padding(.vertical, 2.5)
        .background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }
}
