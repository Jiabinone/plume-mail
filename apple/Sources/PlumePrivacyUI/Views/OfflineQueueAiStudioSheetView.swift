#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

package enum OfflineQueueAiStudioTab: String, CaseIterable, Identifiable {
    case triage
    case reports

    package var id: String { rawValue }
    func localizedTitle(localeCode: String) -> String {
        OfflineQueueAiL10n.string("oq_ai.studio.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// 780×580 Modal Studio for per-item conflict triage, safe-only replay orchestration,
/// 7-language Markdown audit export, and catch-up apology note drafting with back-translation.
package struct OfflineQueueAiStudioSheetView: View {
    @Bindable package var store: AppStore
    @Binding package var report: OfflineQueueAiAuditReport?
    package let isLoadingAudit: Bool
    package let isReplayingSafe: Bool
    package let isDemoActive: Bool
    package let onRefreshAudit: () -> Void
    package let onReplaySafeOnly: () async -> Void
    package let onRetryItem: (String) async -> Void
    package let onDiscardItem: (String) async -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: OfflineQueueAiStudioTab = .triage
    @State private var riskFilter: OfflineQueueAiRiskFilter = .all
    @State private var selectedItemId: String? = nil
    @State private var confirmSafeReplay: Bool = false

    @State private var reportMode: OfflineQueueAiReportMode = .catchUpNote
    @State private var targetLanguage: OfflineQueueAiLanguage
    @State private var userNote: String = ""
    @State private var catchUpSubject: String = ""
    @State private var catchUpBody: String = ""
    @State private var backTranslationSubject: String = ""
    @State private var backTranslationBody: String = ""
    @State private var draftUsedLiveAi: Bool = false
    @State private var draftIsFromCache: Bool = false
    @State private var isGeneratingDraft: Bool = false
    @State private var draftError: String? = nil
    @State private var didCopy: Bool = false

    @State private var draftTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var uiLanguage: OfflineQueueAiLanguage { OfflineQueueAiLanguage.from(code: localeCode) }

    private var activeReport: OfflineQueueAiAuditReport {
        if let report { return report }
        if isDemoActive && store.offlineQueue.items.isEmpty {
            return OfflineQueueAiEngine.demoAuditReport(
                localeCode: localeCode, glossaryEntries: TranslationGlossaryStore.shared.enabledEntries
            )
        }
        return OfflineQueueAiEngine.analyzeLocally(
            items: store.offlineQueue.items, accounts: store.accounts, localeCode: localeCode,
            glossaryEntries: TranslationGlossaryStore.shared.enabledEntries, isDemoData: isDemoActive
        )
    }

    private var filteredFindings: [OfflineQueueAiItemFinding] {
        activeReport.findings.filter { riskFilter.matches($0) }
    }

    private var selectedFinding: OfflineQueueAiItemFinding? {
        if let selectedItemId,
           let match = filteredFindings.first(where: { $0.itemId == selectedItemId })
            ?? activeReport.findings.first(where: { $0.itemId == selectedItemId }) {
            return match
        }
        return filteredFindings.first ?? activeReport.findings.first
    }

    private var markdownReportText: String {
        OfflineQueueAiEngine.exportAuditMarkdown(report: activeReport, language: targetLanguage)
    }

    package init(
        store: AppStore,
        report: Binding<OfflineQueueAiAuditReport?>,
        isLoadingAudit: Bool,
        isReplayingSafe: Bool,
        isDemoActive: Bool,
        onRefreshAudit: @escaping () -> Void,
        onReplaySafeOnly: @escaping () async -> Void,
        onRetryItem: @escaping (String) async -> Void,
        onDiscardItem: @escaping (String) async -> Void
    ) {
        self.store = store
        self._report = report
        self.isLoadingAudit = isLoadingAudit
        self.isReplayingSafe = isReplayingSafe
        self.isDemoActive = isDemoActive
        self.onRefreshAudit = onRefreshAudit
        self.onReplaySafeOnly = onReplaySafeOnly
        self.onRetryItem = onRetryItem
        self.onDiscardItem = onDiscardItem
        let initialLang: OfflineQueueAiLanguage = AppLanguage.from(code: store.effectiveLocaleCode) == .zhHans ? .en : .zhHans
        self._targetLanguage = State(initialValue: initialLang)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            tabBar
            hairlineDivider
            tabBody.frame(maxWidth: .infinity, maxHeight: .infinity)
            hairlineDivider
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if selectedItemId == nil { selectedItemId = activeReport.topRiskFindings.first?.itemId }
            if catchUpSubject.isEmpty { triggerCatchUpGeneration(forceRefresh: false) }
        }
        .onDisappear {
            draftTask?.cancel(); draftTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    // MARK: - Chrome

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                    .font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("oq_ai.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    sourceBadge
                }
                Text(l("oq_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button { dismiss() } label: {
                Text(l("oq_ai.studio.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Picker("", selection: $activeTab) {
                ForEach(OfflineQueueAiStudioTab.allCases) { tab in
                    Text(tab.localizedTitle(localeCode: localeCode)).tag(tab)
                }
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 460)
            Spacer(minLength: PlumeMetrics.space2)
            PlumeSubtlePillButton(
                title: l("oq_ai.drawer.action.refresh"), systemImage: "arrow.clockwise",
                horizontalPadding: 8, isLoading: isLoadingAudit
            ) { onRefreshAudit() }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private var tabBody: some View {
        switch activeTab {
        case .triage: triageSplitView
        case .reports: reportsTabView
        }
    }

    // MARK: - Tab 1: Triage & Safe Replay

    private var triageSplitView: some View {
        HStack(spacing: 0) {
            leftTriageList.frame(width: 292).background(palette.canvasList)
            Rectangle().fill(palette.borderSubtle).frame(width: 1)
            rightTriageDetail.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var leftTriageList: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    filterChip(.all, title: lf("oq_ai.studio.filter.all", Int64(activeReport.findings.count)))
                    filterChip(.safeToReplay, title: lf("oq_ai.studio.filter.safe", Int64(activeReport.safeCount)))
                    filterChip(.reviewBeforeReplay, title: lf("oq_ai.studio.filter.review", Int64(activeReport.reviewCount)))
                }
                HStack(spacing: 4) {
                    filterChip(.staleOrConflictRisk, title: lf("oq_ai.studio.filter.conflict", Int64(activeReport.conflictCount)))
                    filterChip(.likelyPermanentFailure, title: lf("oq_ai.studio.filter.permanent", Int64(activeReport.permanentFailureCount)))
                }
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.top, PlumeMetrics.space3)

            Divider().overlay(palette.borderSubtle)

            if filteredFindings.isEmpty {
                Text(l("oq_ai.drawer.empty")).plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary).padding(PlumeMetrics.space3)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(filteredFindings) { finding in triageListRow(finding) }
                    }
                    .padding(.horizontal, PlumeMetrics.space2 + 2)
                    .padding(.vertical, PlumeMetrics.space2)
                }
            }
        }
    }

    private func filterChip(_ filter: OfflineQueueAiRiskFilter, title: String) -> some View {
        let selected = riskFilter == filter
        return Button {
            riskFilter = filter
            if let first = activeReport.findings.first(where: { filter.matches($0) }) { selectedItemId = first.itemId }
        } label: {
            Text(title).plumeFont(PlumeTypography.badgeCount)
                .foregroundStyle(selected ? palette.inkOnAccent : palette.inkSecondary)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(Capsule(style: .continuous).fill(selected ? palette.accentPrimary : palette.surfaceSubtle))
        }
        .buttonStyle(.plain)
    }

    private func triageListRow(_ finding: OfflineQueueAiItemFinding) -> some View {
        let isSelected = selectedFinding?.itemId == finding.itemId
        return Button { selectedItemId = finding.itemId } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: finding.riskLevel.systemImage)
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(riskColor(finding.riskLevel))
                    Text(l("oq_ai.kind.\(finding.kind.rawValue)"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    if finding.isDestructive {
                        pill(l("oq_ai.drawer.destructive_tag"), fg: palette.accentDanger, bg: palette.accentDangerSoft)
                    }
                    Spacer(minLength: 2)
                    Text(lf("oq_ai.studio.attempts", Int64(finding.attempts), Int64(finding.maxAttempts)))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
                Text(finding.originalSubject).plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.tail)
                if finding.translatedSubject != finding.originalSubject {
                    Text(finding.translatedSubject).plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentPrimary).lineLimit(1).truncationMode(.tail)
                }
                HStack(spacing: 6) {
                    Text(finding.accountName).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(l("oq_ai.status.\(finding.status.rawValue)")).plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(finding.status == .failed ? palette.accentDanger : palette.accentWarning)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.surfaceSelection : palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var rightTriageDetail: some View {
        if let finding = selectedFinding {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    detailHeaderCard(finding)

                    if finding.isDestructive {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.octagon.fill")
                                .font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentDanger)
                            Text(l("oq_ai.studio.detail.destructive_warning"))
                                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentDanger.opacity(0.35), lineWidth: 1))
                    }

                    detailBlock(title: l("oq_ai.drawer.original_subject")) {
                        Text(finding.originalSubject).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                        Divider().overlay(palette.borderSubtle)
                        Text(l("oq_ai.drawer.translated_subject")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentPrimary)
                        Text(finding.translatedSubject).plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                    }

                    detailBlock(title: l("oq_ai.studio.detail.root_cause")) {
                        Text(finding.rootCauseHeadline).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                        Text(finding.bilingualExplanation).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    }

                    detailBlock(title: l("oq_ai.studio.detail.conflict_hint")) {
                        pill(finding.recommendedAction.localizedTitle(localeCode: localeCode), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        Text(finding.conflictHint).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let err = finding.lastError, !err.isEmpty {
                        detailBlock(title: l("oq_ai.studio.detail.raw_error")) {
                            Text(err).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(palette.inkSecondary)
                                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    HStack(spacing: PlumeMetrics.space2) {
                        Button { Task { await onRetryItem(finding.itemId) } } label: {
                            Text(l("oq_ai.studio.detail.retry_item")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: finding.riskLevel == .safeToReplay ? .primary : .secondary, compact: true))

                        Button { Task { await onDiscardItem(finding.itemId) } } label: {
                            Text(l("oq_ai.studio.detail.discard_item")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                        Spacer(minLength: 0)
                    }
                }
                .padding(PlumeMetrics.space4)
            }
        } else {
            VStack {
                Spacer()
                Text(l("oq_ai.studio.detail.empty")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                Spacer()
            }
        }
    }

    private func detailHeaderCard(_ finding: OfflineQueueAiItemFinding) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                pill(l("oq_ai.kind.\(finding.kind.rawValue)"), fg: palette.inkPrimary, bg: palette.surfaceSubtle)
                pill(finding.riskLevel.localizedTitle(localeCode: localeCode), fg: riskColor(finding.riskLevel), bg: riskSoftBg(finding.riskLevel))
                pill(
                    l(finding.isDestructive ? "oq_ai.studio.detail.reversibility_destructive" : "oq_ai.studio.detail.reversibility_safe"),
                    fg: finding.isDestructive ? palette.accentDanger : palette.accentSuccess,
                    bg: finding.isDestructive ? palette.accentDangerSoft : palette.accentSuccessSoft
                )
                Spacer(minLength: 0)
            }
            HStack(spacing: PlumeMetrics.space3) {
                Text("\(finding.accountName) · \(l("oq_ai.studio.detail.folder")): \(finding.folderPath)")
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                Text(lf("oq_ai.studio.attempts", Int64(finding.attempts), Int64(finding.maxAttempts)))
                    .plumeFont(PlumeTypography.badgeCount).foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 2: 7-Language Reports & Catch-Up Note

    private var reportsTabView: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space3) {
                Picker("", selection: $reportMode) {
                    ForEach(OfflineQueueAiReportMode.allCases) { mode in
                        Text(mode.localizedTitle(localeCode: localeCode)).tag(mode)
                    }
                }
                .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 370)

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 6) {
                    Text(l("oq_ai.reports.target_language")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(OfflineQueueAiLanguage.allCases) { lang in Text(lang.nativeName).tag(lang) }
                    }
                    .labelsHidden().frame(width: 130)
                    .onChange(of: targetLanguage) { _, _ in
                        if reportMode == .catchUpNote { triggerCatchUpGeneration(forceRefresh: false) }
                    }
                }
            }

            if reportMode == .auditMarkdown {
                auditMarkdownView
            } else {
                catchUpNoteView
            }
        }
        .padding(PlumeMetrics.space4)
    }

    private var auditMarkdownView: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            ScrollView {
                Text(markdownReportText)
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled).padding(12)
            }
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            HStack {
                Spacer()
                Button { copyToPasteboard(markdownReportText) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: didCopy ? "checkmark" : "doc.on.doc").font(.system(size: 11, weight: .semibold))
                        Text(l(didCopy ? "oq_ai.reports.copied" : "oq_ai.reports.copy_markdown"))
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
    }

    private var catchUpNoteView: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                TextField(l("oq_ai.reports.user_note_placeholder"), text: $userNote)
                    .textFieldStyle(.roundedBorder).font(.system(size: 12))
                PlumeSubtlePillButton(
                    title: l("oq_ai.reports.regenerate"), systemImage: "sparkles",
                    prominentTint: palette.accentAi, horizontalPadding: 9, isLoading: isGeneratingDraft
                ) { triggerCatchUpGeneration(forceRefresh: true) }
                    .fixedSize(horizontal: true, vertical: false)
            }

            if let draftError, !draftError.isEmpty {
                Text(draftError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning)
            }

            if isGeneratingDraft && catchUpSubject.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(l("oq_ai.reports.generating_draft")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(l("oq_ai.reports.subject_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                            Spacer()
                            if draftIsFromCache {
                                pill(l("oq_ai.drawer.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                            } else if draftUsedLiveAi {
                                pill(l("oq_ai.drawer.badge.live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                            }
                        }
                        TextField("", text: $catchUpSubject).textFieldStyle(.roundedBorder).font(.system(size: 12.5, weight: .medium))
                        Text(l("oq_ai.reports.body_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                        TextEditor(text: $catchUpBody).font(.system(size: 12.5)).scrollContentBackground(.hidden).padding(6)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(lf("oq_ai.reports.back_translation_title", uiLanguage.nativeName))
                            .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentPrimary)
                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(backTranslationSubject).plumeFont(PlumeTypography.callout).fontWeight(.semibold)
                                    .foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                                Divider().overlay(palette.borderSubtle)
                                Text(backTranslationBody).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .frame(width: 280)
                }

                HStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Button { copyToPasteboard("\(catchUpSubject)\n\n\(catchUpBody)") } label: {
                        HStack(spacing: 4) {
                            Image(systemName: didCopy ? "checkmark" : "doc.on.doc").font(.system(size: 11, weight: .semibold))
                            Text(l(didCopy ? "oq_ai.reports.copied" : "oq_ai.reports.copy_draft")).plumeFont(PlumeTypography.caption)
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                    Button { openDraftInCompose() } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "square.and.pencil").font(.system(size: 11, weight: .semibold))
                            Text(l("oq_ai.reports.open_compose")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(catchUpSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "checkmark.shield").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            Text(lf("oq_ai.drawer.fact_guard.passed", Int64(activeReport.factCheck.verifiedItemCount), Int64(activeReport.findings.count)))
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            Spacer(minLength: PlumeMetrics.space2)

            if activeTab == .triage {
                if confirmSafeReplay {
                    Text(lf("oq_ai.studio.footer.confirm_replay", Int64(activeReport.riskyOrDestructiveCount), Int64(activeReport.safeItemIds.count)))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning)
                    Button {
                        confirmSafeReplay = false
                        Task { await onReplaySafeOnly() }
                    } label: {
                        Text(l("oq_ai.studio.footer.confirm_action")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).disabled(isReplayingSafe)

                    Button { confirmSafeReplay = false } label: {
                        Text(l("oq_ai.studio.footer.cancel")).plumeFont(PlumeTypography.caption)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                } else {
                    Button { confirmSafeReplay = true } label: {
                        HStack(spacing: 5) {
                            if isReplayingSafe { ProgressView().controlSize(.mini) }
                            Text(lf("oq_ai.studio.footer.replay_selected_safe", Int64(activeReport.safeItemIds.count)))
                                .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(activeReport.safeItemIds.isEmpty || isReplayingSafe)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList)
    }

    // MARK: - Actions & Helpers

    private func triggerCatchUpGeneration(forceRefresh: Bool) {
        draftTask?.cancel()
        draftTask = Task {
            isGeneratingDraft = true
            draftError = nil
            defer { isGeneratingDraft = false }
            let result = await OfflineQueueSectionView.generateCatchUpDraft(
                store: store, report: activeReport, language: targetLanguage,
                userNote: userNote, isDemoActive: isDemoActive, forceRefresh: forceRefresh
            )
            guard !Task.isCancelled else { return }
            catchUpSubject = result.draft.subject
            catchUpBody = result.draft.body
            backTranslationSubject = result.draft.backTranslationSubject
            backTranslationBody = result.draft.backTranslationBody
            draftUsedLiveAi = result.draft.usedLiveAi
            draftIsFromCache = result.draft.isFromCache
            draftError = result.errorMessage
        }
    }

    private func copyToPasteboard(_ text: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        store.showActionToast(l("oq_ai.reports.toast_copied"))
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopy = true }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopy = false }
        }
    }

    private func openDraftInCompose() {
        let draft = OfflineQueueAiCatchUpDraft(
            language: targetLanguage, subject: catchUpSubject, body: catchUpBody,
            backTranslationSubject: backTranslationSubject, backTranslationBody: backTranslationBody,
            usedLiveAi: draftUsedLiveAi, isFromCache: draftIsFromCache, isDemoData: isDemoActive
        )
        OfflineQueueSectionView.openCatchUpInCompose(store: store, draft: draft, targetAccountId: selectedFinding?.accountId)
        dismiss()
        openWindow(id: "compose")
        store.showActionToast(l("oq_ai.reports.toast_compose_ready"))
    }

    private var sourceBadge: some View {
        let (label, fg, bg): (String, Color, Color) = if activeReport.isFromCache {
            (l("oq_ai.drawer.badge.cached"), palette.accentPrimary, palette.accentPrimarySoft)
        } else if activeReport.usedLiveAi {
            (l("oq_ai.drawer.badge.live"), palette.accentSuccess, palette.accentSuccessSoft)
        } else if activeReport.isDemoData {
            (l("oq_ai.drawer.badge.demo"), palette.accentAi, palette.accentAiSoft)
        } else {
            (l("oq_ai.drawer.badge.local"), palette.inkSecondary, palette.surfaceSubtle)
        }
        return pill(label, fg: fg, bg: bg)
    }

    private var hairlineDivider: some View { Rectangle().fill(palette.borderSubtle).frame(height: 1) }

    private func detailBlock<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
            content()
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.badgeCount).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(bg))
            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
    }

    private func riskColor(_ risk: OfflineQueueAiRiskLevel) -> Color {
        switch risk {
        case .safeToReplay: palette.accentSuccess
        case .reviewBeforeReplay: palette.accentWarning
        case .staleOrConflictRisk, .likelyPermanentFailure: palette.accentDanger
        }
    }

    private func riskSoftBg(_ risk: OfflineQueueAiRiskLevel) -> Color {
        switch risk {
        case .safeToReplay: palette.accentSuccessSoft
        case .reviewBeforeReplay: palette.accentWarningSoft
        case .staleOrConflictRisk, .likelyPermanentFailure: palette.accentDangerSoft
        }
    }

    private func l(_ key: String) -> String { OfflineQueueAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        OfflineQueueAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }
}
