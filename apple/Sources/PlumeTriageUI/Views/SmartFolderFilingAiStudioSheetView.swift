#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// 780×580 Atelier Studio Sheet for cross-language smart folder routing,
/// missing taxonomy gap suggestions, one-click auto-filing rules, and inbox batch pre-filing.
package struct SmartFolderFilingAiStudioSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedMode: SmartFolderFilingMode = .currentMessage
    @State private var report: SmartFolderFilingReport? = nil
    @State private var batchItems: [SmartFolderBatchFilingItem] = []
    @State private var isLoadingSingle: Bool = false
    @State private var isLoadingBatch: Bool = false
    @State private var fallbackReason: String? = nil
    @State private var showBothLanguages: Bool = false
    @State private var movingFolderPath: String? = nil
    @State private var movedFolderPath: String? = nil
    @State private var isSavingRule: Bool = false
    @State private var savedRuleName: String? = nil
    @State private var ruleSaveError: String? = nil
    @State private var isBatchMoving: Bool = false
    @State private var singleGeneration: Int = 0
    @State private var batchGeneration: Int = 0
    @State private var singleTask: Task<Void, Never>? = nil
    @State private var batchTask: Task<Void, Never>? = nil

    package init(store: AppStore, detail: MessageDetail) {
        self.store = store
        self.detail = detail
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var isAiEnabled: Bool { store.settings.ai.enabled }

    private var candidateFolders: [SmartFolderCandidate] {
        SmartFolderFilingAiEngine.candidateFolders(
            from: store.folders,
            accountId: detail.summary.accountId,
            isDemoMode: isDemoActive
        )
    }

    private var eligibleBatchMessages: [MessageSummary] {
        let filtered = store.messages.filter { !$0.isDraft && !store.isMessageInTrash($0) }
        return filtered.isEmpty ? [detail.summary] : Array(filtered.prefix(8))
    }

    private func t(_ key: String) -> String { SmartFolderFilingAiL10n.string(key, localeCode: localeCode) }
    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = SmartFolderFilingAiL10n.resolvedLocaleCode(from: localeCode)
        return String(format: t(key), locale: Locale(identifier: resolved), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            modeControlsBar
            hairlineDivider

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    statusHintBanner
                    switch selectedMode {
                    case .currentMessage: currentMessageBody
                    case .inboxBatch: inboxBatchBody
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            hairlineDivider
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .onAppear { if report == nil { scheduleSingleLoad() } }
        .onDisappear { singleTask?.cancel(); batchTask?.cancel() }
    }

    private var hairlineDivider: some View { Rectangle().fill(palette.borderSubtle).frame(height: 1) }

    // MARK: - Header & Mode Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft).frame(width: 34, height: 34)
                Image(systemName: "folder.badge.gearshape").font(.system(size: 15, weight: .semibold)).foregroundStyle(palette.accentAi)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(t("folder_ai.studio.title")).plumeFont(PlumeTypography.windowTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if let report {
                        badgePill(
                            report.source.localizedBadge(localeCode: localeCode),
                            fg: report.source == .liveAi ? palette.accentAi : palette.accentPrimary,
                            bg: report.source == .liveAi ? palette.accentAiSoft : palette.accentPrimarySoft
                        )
                        if report.latencyMs > 0 {
                            badgePill(tf("folder_ai.studio.latency_ms", Int64(report.latencyMs)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        }
                    }
                }
                Text(t("folder_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            .layoutPriority(1)

            Spacer(minLength: 8)

            Button {
                if selectedMode == .currentMessage { scheduleSingleLoad() } else { scheduleBatchLoad() }
            } label: {
                Label(t(selectedMode == .currentMessage ? "folder_ai.studio.refresh" : "folder_ai.batch.rescan"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(selectedMode == .currentMessage ? isLoadingSingle : isLoadingBatch)

            Button(t("folder_ai.studio.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var modeControlsBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Picker("", selection: Binding(
                get: { selectedMode },
                set: { nextMode in
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedMode = nextMode }
                    if nextMode == .inboxBatch && batchItems.isEmpty && !isLoadingBatch { scheduleBatchLoad() }
                }
            )) {
                ForEach(SmartFolderFilingMode.allCases) { mode in
                    Label(mode.localizedTitle(localeCode: localeCode), systemImage: mode.systemImage).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 340)

            Spacer(minLength: 8)

            let detectedLang = report?.detectedSourceLanguage ?? SmartFolderFilingAiEngine.detectLanguageTag(for: detail.summary.subject)
            badgePill(tf("folder_ai.studio.source_lang", detectedLang), fg: palette.accentAi, bg: palette.accentAiSoft)
            badgePill(tf("folder_ai.studio.folders_pool", Int64(candidateFolders.count)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)

            if selectedMode == .currentMessage {
                Toggle(t("folder_ai.studio.bilingual_toggle"), isOn: $showBothLanguages)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private var statusHintBanner: some View {
        if let fallbackReason, !fallbackReason.isEmpty {
            hintBanner(icon: "exclamationmark.triangle.fill", tint: palette.accentWarning, softBg: palette.accentWarningSoft, message: tf("folder_ai.studio.ai_fallback_hint", fallbackReason))
        } else if !isAiEnabled && !isDemoActive {
            hintBanner(icon: "sparkles", tint: palette.accentPrimary, softBg: palette.accentPrimarySoft, message: t("folder_ai.studio.ai_off_hint"))
        }
    }

    private func hintBanner(icon: String, tint: Color, softBg: Color, message: String) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(2)
            Spacer(minLength: 8)
            Button(t("folder_ai.studio.open_ai_settings")) { dismiss(); openSettings() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(softBg))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }

    // MARK: - Tab 1: Current Message Filing

    @ViewBuilder
    private var currentMessageBody: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(detail.summary.subject).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    Text("\(detail.summary.from.displayLabel) <\(detail.summary.from.address)> · \(detail.summary.folderPath)")
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                if let movedFolderPath {
                    badgePill("\(t("folder_ai.recs.moved")) → \(movedFolderPath)", fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                }
            }
        }

        if isLoadingSingle && report == nil {
            loadingCard(text: t("folder_ai.studio.loading"))
        } else if let report {
            recommendationsSection(report.recommendations)
            if let gap = report.missingFolderProposal { missingGapSection(gap) }
            if let draft = report.autoRuleDraft { autoRuleSection(draft) }
        } else {
            loadingCard(text: t("folder_ai.studio.loading"))
        }
    }

    @ViewBuilder
    private func recommendationsSection(_ recommendations: [SmartFolderRecommendation]) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(t("folder_ai.recs.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            if recommendations.isEmpty {
                PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
                    Text(t("folder_ai.recs.empty")).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkSecondary).frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                ForEach(Array(recommendations.enumerated()), id: \.element.id) { idx, rec in
                    recommendationCard(rec, rank: idx + 1)
                }
            }
        }
    }

    private func recommendationCard(_ rec: SmartFolderRecommendation, rank: Int) -> some View {
        let isAlreadyHere = detail.summary.folderPath.caseInsensitiveCompare(rec.folderPath) == .orderedSame
        let isMovedHere = movedFolderPath == rec.folderPath
        let isMovingHere = movingFolderPath == rec.folderPath
        let confColor = confidenceTint(rec.confidence)

        return PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: rank == 1 ? .card : .flat, accentBarColor: rank == 1 ? palette.accentAi : nil) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                    badgePill(tf("folder_ai.recs.rank", Int64(rank)), fg: rank == 1 ? palette.accentAi : palette.inkSecondary, bg: rank == 1 ? palette.accentAiSoft : palette.surfaceSubtle)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(rec.folderDisplayName).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        Text(rec.folderPath).font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(palette.inkTertiary).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    badgePill(rec.matchedLanguageCue, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    badgePill(tf("folder_ai.recs.confidence", Int64(rec.confidence)), fg: confColor, bg: confColor.opacity(palette.isDark ? 0.18 : 0.12))
                    Button {
                        Task { await moveCurrentMessage(to: rec) }
                    } label: {
                        if isMovingHere { Text(t("folder_ai.recs.moving")) }
                        else if isMovedHere { Label(t("folder_ai.recs.moved"), systemImage: "checkmark") }
                        else if isAlreadyHere { Text(tf("folder_ai.recs.current_folder", rec.folderDisplayName)) }
                        else { Label(t("folder_ai.recs.move_now"), systemImage: "folder.fill") }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: rank == 1 && !isMovedHere ? .primary : .secondary, compact: true))
                    .disabled(isAlreadyHere || isMovedHere || movingFolderPath != nil)
                }

                ProgressView(value: Double(rec.confidence), total: 100).tint(confColor).scaleEffect(x: 1, y: 0.72, anchor: .center)

                Text(rec.rationale(localeCode: localeCode)).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)

                if showBothLanguages {
                    let secondary = SmartFolderFilingAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans" ? rec.rationaleEn : rec.rationaleZh
                    if !secondary.isEmpty {
                        Text(secondary).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                    }
                }

                if !rec.matchedSignals.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(rec.matchedSignals, id: \.self) { badgePill($0, fg: palette.inkSecondary, bg: palette.surfaceSubtle) }
                    }
                }
            }
        }
    }

    private func missingGapSection(_ gap: SmartFolderMissingGapProposal) -> some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat, accentBarColor: palette.accentWarning) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(t("folder_ai.gap.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    badgePill(t("folder_ai.gap.badge"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                    if !gap.parentPath.isEmpty {
                        badgePill(tf("folder_ai.gap.parent", gap.parentPath), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    }
                    Spacer()
                    Button { copyText(gap.suggestedPath, toast: tf("folder_ai.toast.copied_path", gap.suggestedPath)) } label: {
                        Label(t("folder_ai.gap.copy_path"), systemImage: "doc.on.doc")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                HStack(spacing: PlumeMetrics.space2) {
                    Text(gap.bilingualName).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(gap.suggestedPath).font(.system(size: 11.5, weight: .medium, design: .monospaced)).foregroundStyle(palette.accentWarning)
                }
                Text(gap.rationale(localeCode: localeCode)).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func autoRuleSection(_ draft: SmartFolderAutoRuleDraft) -> some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .card, accentBarColor: palette.accentPrimary) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(t("folder_ai.rule.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    badgePill(t("folder_ai.rule.badge"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    Spacer()
                    if let savedRuleName {
                        badgePill("\(t("folder_ai.rule.saved")): \(savedRuleName)", fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    } else {
                        Button { Task { await saveAutoFilingRule(draft) } } label: {
                            Label(t(isSavingRule ? "folder_ai.rule.saving" : "folder_ai.rule.create"), systemImage: "plus.circle.fill")
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                        .disabled(isSavingRule)
                    }
                }
                Text(draft.ruleName).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(draft.summary(localeCode: localeCode)).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                HStack(spacing: 6) {
                    if !draft.senderDomain.isEmpty {
                        badgePill(tf("folder_ai.rule.when_domain", draft.senderDomain), fg: palette.inkPrimary, bg: palette.surfaceSubtle)
                    }
                    ForEach(draft.subjectKeywords.prefix(2), id: \.self) {
                        badgePill(tf("folder_ai.rule.when_subject", $0), fg: palette.inkPrimary, bg: palette.surfaceSubtle)
                    }
                    badgePill(tf("folder_ai.rule.then_move", draft.targetFolderPath), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }
                if let ruleSaveError, !ruleSaveError.isEmpty {
                    Text(ruleSaveError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger)
                }
            }
        }
    }

    // MARK: - Tab 2: Inbox Batch Pre-Filing

    @ViewBuilder
    private var inboxBatchBody: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            HStack(spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("folder_ai.batch.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(t("folder_ai.batch.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                Spacer()
                if !batchItems.isEmpty {
                    Button(t("folder_ai.batch.select_all")) { setAllBatchSelection(true) }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    Button(t("folder_ai.batch.deselect_all")) { setAllBatchSelection(false) }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
        }

        if isLoadingBatch && batchItems.isEmpty {
            loadingCard(text: t("folder_ai.batch.loading"))
        } else if batchItems.isEmpty {
            PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
                Text(t("folder_ai.batch.empty")).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkSecondary).frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            ForEach($batchItems) { $item in batchRowCard(item: $item) }
        }
    }

    private func batchRowCard(item: Binding<SmartFolderBatchFilingItem>) -> some View {
        let val = item.wrappedValue
        let confColor = confidenceTint(val.confidence)
        return PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                Toggle("", isOn: item.isSelected).toggleStyle(.checkbox).labelsHidden().disabled(val.isApplied).padding(.top, 2)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(val.subject).plumeFont(PlumeTypography.rowSubjectUnread).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        badgePill(val.detectedLanguage, fg: palette.accentAi, bg: palette.accentAiSoft)
                        Spacer(minLength: 6)
                        if val.isApplied {
                            badgePill(t("folder_ai.batch.applied_badge"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                        } else {
                            badgePill(tf("folder_ai.recs.confidence", Int64(val.confidence)), fg: confColor, bg: confColor.opacity(palette.isDark ? 0.18 : 0.12))
                        }
                    }
                    HStack(spacing: 8) {
                        Text(val.senderLabel).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
                        Text("→ \(val.recommendedFolderPath)").font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(palette.accentPrimary).lineLimit(1)
                    }
                    Text(val.rationale(localeCode: localeCode)).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
                }
            }
        }
    }

    // MARK: - Footer & Helpers

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            let footerText: String = {
                if report?.source == .liveAi { return t("folder_ai.studio.footer_live") }
                if isDemoActive { return t("folder_ai.studio.footer_demo") }
                return t("folder_ai.studio.footer_local")
            }()
            Text(footerText).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1)
            Spacer()
            if selectedMode == .inboxBatch {
                let selectedCount = batchItems.filter { $0.isSelected && !$0.isApplied }.count
                Text(tf("folder_ai.batch.selected_count", Int64(selectedCount))).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Button { Task { await applyBatchMove() } } label: {
                    Text(isBatchMoving ? t("folder_ai.batch.moving") : tf("folder_ai.batch.move_selected", Int64(selectedCount)))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(selectedCount == 0 || isBatchMoving)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private func loadingCard(text: String) -> some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            HStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.small)
                Text(text).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, PlumeMetrics.space2)
        }
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg))
            .fixedSize()
    }

    private func confidenceTint(_ confidence: Int) -> Color {
        if confidence >= 85 { return palette.accentSuccess }
        if confidence >= 70 { return palette.accentPrimary }
        return palette.accentWarning
    }

    private func copyText(_ text: String, toast: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        store.showActionToast(toast)
    }

    private func setAllBatchSelection(_ selected: Bool) {
        for idx in batchItems.indices where !batchItems[idx].isApplied { batchItems[idx].isSelected = selected }
    }

    // MARK: - Async Load & Mutation Actions

    private func scheduleSingleLoad() {
        singleTask?.cancel()
        singleGeneration &+= 1
        let gen = singleGeneration
        isLoadingSingle = true
        fallbackReason = nil

        singleTask = Task {
            let candidates = candidateFolders
            let excerpt = SmartFolderFilingAiEngine.bodyExcerpt(from: detail)
            let fallbackLang = SmartFolderFilingAiEngine.detectLanguageTag(for: "\(detail.summary.subject)\n\(excerpt)")
            let domain = detail.summary.from.address.split(separator: "@").last.map(String.init) ?? ""

            if isAiEnabled {
                let startedAt = Date()
                let built = SmartFolderFilingAiEngine.buildSingleFilingPrompt(detail: detail, candidates: candidates, localeCode: localeCode)
                do {
                    let result = try await store.client.aiCompleteText(system: built.system, prompt: built.prompt, scenario: "triage", outputLanguage: localeCode, responseFormat: "json")
                    guard !Task.isCancelled, gen == singleGeneration else { return }
                    let latency = max(1, Int(Date().timeIntervalSince(startedAt) * 1000))
                    if let parsed = SmartFolderFilingAiEngine.parseSingleFilingResponse(
                        result.text, messageId: detail.summary.id, candidates: candidates,
                        fallbackSourceLang: fallbackLang, fallbackDomain: domain, fallbackSubject: detail.summary.subject, latencyMs: latency
                    ) {
                        report = parsed; isLoadingSingle = false; return
                    }
                    fallbackReason = "JSON parse mismatch"
                } catch {
                    guard !Task.isCancelled, gen == singleGeneration else { return }
                    fallbackReason = error.localizedDescription
                }
            }

            guard !Task.isCancelled, gen == singleGeneration else { return }
            report = SmartFolderFilingAiEngine.fallbackSingleReport(detail: detail, candidates: candidates, isDemo: isDemoActive)
            isLoadingSingle = false
        }
    }

    private func scheduleBatchLoad() {
        batchTask?.cancel()
        batchGeneration &+= 1
        let gen = batchGeneration
        isLoadingBatch = true

        batchTask = Task {
            let candidates = candidateFolders
            let messages = eligibleBatchMessages
            if isAiEnabled && !messages.isEmpty {
                let built = SmartFolderFilingAiEngine.buildBatchFilingPrompt(messages: messages, candidates: candidates, localeCode: localeCode)
                do {
                    let result = try await store.client.aiCompleteText(system: built.system, prompt: built.prompt, scenario: "triage", outputLanguage: localeCode, responseFormat: "json")
                    guard !Task.isCancelled, gen == batchGeneration else { return }
                    if let parsed = SmartFolderFilingAiEngine.parseBatchFilingResponse(result.text, messages: messages, candidates: candidates) {
                        batchItems = parsed; isLoadingBatch = false; return
                    }
                } catch {
                    guard !Task.isCancelled, gen == batchGeneration else { return }
                    if fallbackReason == nil { fallbackReason = error.localizedDescription }
                }
            }
            guard !Task.isCancelled, gen == batchGeneration else { return }
            batchItems = SmartFolderFilingAiEngine.fallbackBatchItems(messages: messages, candidates: candidates)
            isLoadingBatch = false
        }
    }

    private func moveCurrentMessage(to recommendation: SmartFolderRecommendation) async {
        guard movingFolderPath == nil else { return }
        movingFolderPath = recommendation.folderPath
        await store.moveMessages([detail.summary], toFolder: recommendation.folderPath)
        movingFolderPath = nil
        movedFolderPath = recommendation.folderPath
        store.showActionToast(tf("folder_ai.toast.moved_one", recommendation.folderDisplayName))
    }

    private func saveAutoFilingRule(_ draft: SmartFolderAutoRuleDraft) async {
        guard !isSavingRule else { return }
        isSavingRule = true
        ruleSaveError = nil
        let rule = draft.toMailRule(accountId: detail.summary.accountId)
        let ok = await store.saveMailRule(rule)
        isSavingRule = false
        if ok {
            savedRuleName = rule.name
            store.showActionToast(tf("folder_ai.toast.rule_saved", rule.name))
        } else {
            let reason = store.ruleErrorMessage ?? ""
            ruleSaveError = reason.isEmpty ? tf("folder_ai.error.rule_save", "unknown") : reason
        }
    }

    private func applyBatchMove() async {
        let targets = batchItems.filter { $0.isSelected && !$0.isApplied }
        guard !targets.isEmpty, !isBatchMoving else { return }
        isBatchMoving = true
        defer { isBatchMoving = false }

        var summaryById: [String: MessageSummary] = [detail.summary.id: detail.summary]
        for msg in store.messages { summaryById[msg.id] = msg }

        var grouped: [String: [MessageSummary]] = [:]
        for item in targets {
            if let summary = summaryById[item.messageId] {
                grouped[item.recommendedFolderPath, default: []].append(summary)
            }
        }

        var movedIds: Set<String> = []
        for (folderPath, group) in grouped where !group.isEmpty {
            await store.moveMessages(group, toFolder: folderPath)
            movedIds.formUnion(group.map(\.id))
        }

        for idx in batchItems.indices where movedIds.contains(batchItems[idx].messageId) {
            batchItems[idx].isApplied = true
            batchItems[idx].isSelected = false
        }
        if !movedIds.isEmpty {
            store.showActionToast(tf("folder_ai.toast.batch_moved", Int64(movedIds.count), Int64(grouped.count)))
        }
    }
}
