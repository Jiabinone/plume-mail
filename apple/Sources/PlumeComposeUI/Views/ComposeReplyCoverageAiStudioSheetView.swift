import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Full 920×620 two-pane Plume Atelier Studio Sheet for Compose Bilingual Reply-Coverage & Q&A Auditing.
/// Left pane: Coverage progress, conflict banner, target language + register pickers, and multi-select ask checklist.
/// Right pane: Selected item deep comparison + Bilingual Missing-Answer / Polite Deferral Generator
/// powered by `store.client.aiCompleteText(..., scenario: "compose", ...)`, back-translation, and draft insertion.
package struct ComposeReplyCoverageAiStudioSheetView: View {
    @Bindable package var store: AppStore
    @Binding package var report: ReplyCoverageAuditReport?
    @Binding package var targetLanguage: TranslationTargetLanguage
    @Binding package var selectedRegister: ComposeCulturalRegister
    package let isAuditing: Bool
    package let errorMessage: String?
    package let isDemoActive: Bool
    package let onReaudit: () -> Void
    package let onToggleDefer: (String) -> Void
    package let onLoadDemoReply: () -> Void
    package let onInsertDraftText: (_ snippet: String, _ coveredItemIds: [String], _ isDeferral: Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedFilter: ReplyCoverageFilter = .all
    @State private var focusedItemId: String? = nil
    @State private var checkedItemIds: Set<String> = []
    @State private var generatedDraft: ReplyMissingAnswerDraft? = nil
    @State private var editedTargetSnippet: String = ""
    @State private var isGenerating: Bool = false
    @State private var generationError: String? = nil
    @State private var copiedFeedback: Bool = false
    @State private var insertedFeedback: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        report: Binding<ReplyCoverageAuditReport?>,
        targetLanguage: Binding<TranslationTargetLanguage>,
        selectedRegister: Binding<ComposeCulturalRegister>,
        isAuditing: Bool,
        errorMessage: String?,
        isDemoActive: Bool,
        onReaudit: @escaping () -> Void,
        onToggleDefer: @escaping (String) -> Void,
        onLoadDemoReply: @escaping () -> Void,
        onInsertDraftText: @escaping (String, [String], Bool) -> Void
    ) {
        self.store = store; self._report = report; self._targetLanguage = targetLanguage
        self._selectedRegister = selectedRegister; self.isAuditing = isAuditing
        self.errorMessage = errorMessage; self.isDemoActive = isDemoActive
        self.onReaudit = onReaudit; self.onToggleDefer = onToggleDefer
        self.onLoadDemoReply = onLoadDemoReply; self.onInsertDraftText = onInsertDraftText
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool { store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint }

    private var focusedItem: ReplyCoverageItem? {
        guard let report else { return nil }
        if let id = focusedItemId, let found = report.items.first(where: { $0.id == id }) { return found }
        return report.items.first(where: { $0.status.isActionable }) ?? report.items.first
    }

    private var selectedItemsForGeneration: [ReplyCoverageItem] {
        guard let report else { return [] }
        let checked = report.items.filter { checkedItemIds.contains($0.id) }
        if !checked.isEmpty { return checked }
        if let focused = focusedItem, focused.status.isActionable { return [focused] }
        return []
    }

    private func l(_ key: String) -> String { ComposeReplyCoverageAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeReplyCoverageAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            if isCloudBlockedByPrivacy || (!isAiEnabled && !isDemoActive) || errorMessage != nil {
                statusBanners
                    .padding(.horizontal, PlumeMetrics.space4)
                    .padding(.top, PlumeMetrics.space2 + 2)
                    .background(palette.canvasDetail)
            }
            if let currentReport = report {
                HStack(spacing: 0) {
                    leftChecklistPane(currentReport).frame(width: 348).background(palette.canvasList)
                    Divider().overlay(palette.borderSubtle)
                    rightInspectorAndGeneratorPane.frame(maxWidth: .infinity, maxHeight: .infinity).background(palette.canvasDetail)
                }
            } else if isAuditing {
                loadingPane
            } else {
                emptyStudioPane
            }
            SettingsFooterBar { footerContent }
        }
        .frame(width: 920, height: 620)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            syncSelectionDefaults()
            if report == nil { onReaudit() }
        }
        .onChange(of: report?.items) { _, _ in syncSelectionDefaults() }
        .onDisappear {
            generationTask?.cancel(); generationTask = nil
            feedbackTask?.cancel(); feedbackTask = nil
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "checklist.checked").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("reply_cov.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("reply_cov.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            glossaryPill
            sourceModeBadge

            Button { onReaudit() } label: {
                HStack(spacing: 4) {
                    if isAuditing { ProgressView().controlSize(.mini) }
                    else { Image(systemName: "arrow.clockwise").font(.system(size: 10.5, weight: .semibold)) }
                    Text(isAuditing ? l("reply_cov.drawer.reauditing") : l("reply_cov.drawer.reaudit"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isAuditing)

            Button(l("reply_cov.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var glossaryPill: some View {
        let count = TranslationGlossaryStore.shared.enabledCount
        let label = count > 0 ? lf("reply_cov.badge.glossary_locked_fmt", Int64(count)) : l("reply_cov.badge.glossary_none")
        return HStack(spacing: 4) {
            Image(systemName: count > 0 ? "lock.doc" : "doc.text").font(.system(size: 10, weight: .semibold))
            Text(label)
        }
        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
        .foregroundStyle(count > 0 ? palette.accentPrimary : palette.inkSecondary)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().fill(count > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle))
    }

    @ViewBuilder
    private var sourceModeBadge: some View {
        if isAiEnabled && !isCloudBlockedByPrivacy && (report?.source == .ai || !isDemoActive) {
            let text = isLocalEndpoint ? lf("reply_cov.badge.live_local_fmt", endpointHost) : lf("reply_cov.badge.live_cloud_fmt", endpointHost)
            pillBadge(text, fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary, bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft)
        } else if isDemoActive {
            pillBadge(l("reply_cov.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
        } else {
            pillBadge(l("reply_cov.badge.local_heuristic"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    // MARK: - Left Pane: Coverage Summary, Language/Register & Multi-Select Checklist

    private func leftChecklistPane(_ report: ReplyCoverageAuditReport) -> some View {
        let score = report.liveCoverageScore
        let filteredItems = report.items.filter { $0.matches(filter: selectedFilter) }
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    pillBadge(lf("reply_cov.drawer.lang_pair_fmt", report.parentLanguage, report.draftLanguage), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    Spacer()
                    Text("\(score)%")
                        .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(scoreAccentColor(score: score, hasConflicts: report.conflictCount > 0))
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.borderSubtle)
                        Capsule()
                            .fill(scoreAccentColor(score: score, hasConflicts: report.conflictCount > 0))
                            .frame(width: max(6, proxy.size.width * CGFloat(score) / 100.0))
                            .animation(reduceMotion ? nil : PlumeMotion.snappy, value: score)
                    }
                }
                .frame(height: 6)
                Text(report.executiveVerdict).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))

            if report.totalMismatchCount > 0 {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentDanger).padding(.top, 1)
                    Text(lf("reply_cov.sheet.conflict_banner_fmt", Int64(report.totalMismatchCount)))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentDanger).fixedSize(horizontal: false, vertical: true)
                }
                .padding(8)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft.opacity(0.85)))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentDanger.opacity(0.32), lineWidth: 1))
            }

            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("reply_cov.sheet.target_lang")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { lang in Text(lang.nativeName).tag(lang) }
                    }
                    .labelsHidden().controlSize(.small)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    Text(l("reply_cov.sheet.register")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $selectedRegister) {
                        ForEach(ComposeCulturalRegister.allCases) { reg in Text(reg.localizedTitle(localeCode: localeCode)).tag(reg) }
                    }
                    .labelsHidden().controlSize(.small)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 5) {
                ForEach(ReplyCoverageFilter.allCases) { filter in
                    let isSel = selectedFilter == filter
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedFilter = filter }
                    } label: {
                        Text(filter.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp).fontWeight(isSel ? .semibold : .medium)
                            .foregroundStyle(isSel ? palette.accentPrimary : palette.inkSecondary)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).fill(isSel ? palette.accentPrimarySoft : palette.surfaceSubtle))
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 2)
                Button(l("reply_cov.sheet.select_all_gaps")) {
                    checkedItemIds = Set(report.items.filter { $0.status.isActionable }.map(\.id))
                }
                .buttonStyle(.plain).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary)
            }

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 6) { ForEach(filteredItems) { checklistRow($0) } }
            }
        }
        .padding(PlumeMetrics.space3)
    }

    private func checklistRow(_ item: ReplyCoverageItem) -> some View {
        let isFocused = focusedItem?.id == item.id
        let isChecked = checkedItemIds.contains(item.id)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        return HStack(alignment: .top, spacing: 7) {
            if item.status.isActionable {
                Button {
                    if isChecked { checkedItemIds.remove(item.id) } else { checkedItemIds.insert(item.id) }
                } label: {
                    Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(isChecked ? palette.accentAi : palette.inkTertiary).padding(.top, 1.5)
                }
                .buttonStyle(.plain).focusEffectDisabled()
            } else {
                Image(systemName: item.status.sfSymbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(statusColor(item.status)).padding(.top, 2)
            }

            VStack(alignment: .leading, spacing: 3.5) {
                HStack(spacing: 5) {
                    Text("Q\(item.index)").font(.system(size: 9.5, weight: .bold, design: .monospaced)).foregroundStyle(palette.inkTertiary)
                    pillBadge(item.status.localizedTitle(localeCode: localeCode), fg: statusColor(item.status), bg: statusSoftColor(item.status))
                    Spacer(minLength: 2)
                    if !item.factMismatches.isEmpty {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10)).foregroundStyle(palette.accentDanger)
                    }
                }
                Text(item.parentTranslatedAsk)
                    .plumeFont(PlumeTypography.caption).fontWeight(isFocused ? .semibold : .medium)
                    .foregroundStyle(palette.inkPrimary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8.5).padding(.vertical, 7.5)
        .background(shape.fill(isFocused ? palette.surfaceSelection : palette.surfaceCard))
        .overlay(shape.strokeBorder(isFocused ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: isFocused ? 1.25 : 1))
        .contentShape(shape)
        .onTapGesture {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { focusedItemId = item.id }
        }
    }

    // MARK: - Right Pane: Deep Comparison + Bilingual Generator

    private var rightInspectorAndGeneratorPane: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if let item = focusedItem {
                    askComparisonCard(item)
                } else {
                    Text(l("reply_cov.sheet.select_item_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).padding(PlumeMetrics.space4)
                }
                bilingualGeneratorCard
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func askComparisonCard(_ item: ReplyCoverageItem) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 6) {
                Text("Q\(item.index)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentPrimarySoft))
                Label(item.category.localizedTitle(localeCode: localeCode), systemImage: item.category.sfSymbol)
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                pillBadge(item.status.localizedTitle(localeCode: localeCode), fg: statusColor(item.status), bg: statusSoftColor(item.status))
                Spacer(minLength: 4)
                Button { onToggleDefer(item.id) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: item.status == .deferred ? "arrow.uturn.backward" : "clock").font(.system(size: 10, weight: .semibold))
                        Text(item.status == .deferred ? l("reply_cov.drawer.reopen_ask") : l("reply_cov.drawer.mark_deferred"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                comparisonBox(title: l("reply_cov.drawer.original_label"), bodyText: item.parentOriginalQuote)
                comparisonBox(title: l("reply_cov.drawer.translated_label"), bodyText: item.parentTranslatedAsk)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("reply_cov.sheet.draft_evidence")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                let hasEvidence = !(item.draftEvidenceExcerpt?.isEmpty ?? true)
                Text(hasEvidence ? (item.draftEvidenceExcerpt ?? "") : l("reply_cov.sheet.no_draft_evidence"))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(hasEvidence ? palette.inkPrimary : palette.inkTertiary)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            }

            if !item.factMismatches.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text(l("reply_cov.sheet.mismatches_title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentDanger)
                    ForEach(item.factMismatches) { mismatch in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: mismatch.kind.sfSymbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentDanger).padding(.top, 1.5)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 8) {
                                    Text(lf("reply_cov.sheet.parent_val_fmt", mismatch.parentValue)).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(palette.accentSuccess)
                                    Text("→").foregroundStyle(palette.inkTertiary)
                                    Text(lf("reply_cov.sheet.draft_val_fmt", mismatch.draftValue)).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(palette.accentDanger)
                                }
                                if !mismatch.explanation.isEmpty {
                                    Text(mismatch.explanation).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(8).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft.opacity(0.6)))
                    }
                }
            } else if !item.gapExplanation.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "info.circle").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentPrimary).padding(.top, 1)
                    Text(item.gapExplanation).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func comparisonBox(title: String, bodyText: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
            Text(bodyText).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private var bilingualGeneratorCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let queued = selectedItemsForGeneration
        let canGenerate = !queued.isEmpty && !isGenerating
        let canInsert = !editedTargetSnippet.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 8) {
                Image(systemName: "wand.and.sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text(l("reply_cov.gen.title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                pillBadge(
                    queued.isEmpty ? l("reply_cov.gen.none_selected") : lf("reply_cov.gen.selected_count_fmt", Int64(queued.count)),
                    fg: queued.isEmpty ? palette.inkSecondary : palette.accentAi,
                    bg: queued.isEmpty ? palette.surfaceSubtle : palette.accentAiSoft
                )
                Spacer(minLength: 4)
            }

            HStack(spacing: PlumeMetrics.space2) {
                Button { triggerGeneration(items: queued, isDeferral: false) } label: {
                    HStack(spacing: 5) {
                        if isGenerating { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold)) }
                        Text(isGenerating ? l("reply_cov.gen.generating") : l("reply_cov.gen.generate_answer"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).disabled(!canGenerate)

                Button { triggerGeneration(items: queued, isDeferral: true) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "clock.badge.checkmark").font(.system(size: 10.5, weight: .semibold))
                        Text(l("reply_cov.gen.generate_deferral"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(!canGenerate)

                Spacer(minLength: 4)
                if let draft = generatedDraft, !draft.registerNote.isEmpty {
                    pillBadge(draft.registerNote, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }
            }

            if let generationError, !generationError.isEmpty {
                Text(generationError).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentDanger)
            }

            if let draft = generatedDraft {
                VStack(alignment: .leading, spacing: 4) {
                    Text(lf("reply_cov.gen.target_editor_fmt", draft.targetLanguage.nativeName))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                    TextEditor(text: $editedTargetSnippet)
                        .font(PlumeTypography.body.font).foregroundStyle(palette.inkPrimary).scrollContentBackground(.hidden)
                        .padding(6).frame(minHeight: 88, maxHeight: 132)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                        Text(l("reply_cov.gen.back_translation_title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    }
                    Text(draft.backTranslationText)
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft.opacity(0.45)))
                }

                if !draft.preservedFacts.isEmpty {
                    HStack(spacing: 5) {
                        Text(l("reply_cov.gen.preserved_facts")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                        ForEach(draft.preservedFacts.prefix(5), id: \.self) { pillBadge($0, fg: palette.accentSuccess, bg: palette.accentSuccessSoft) }
                    }
                }

                HStack(spacing: PlumeMetrics.space2) {
                    Button {
                        onInsertDraftText(editedTargetSnippet, draft.coveredItemIds, draft.isDeferral)
                        showTransientFeedback(inserted: true)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "text.badge.plus").font(.system(size: 11, weight: .semibold))
                            Text(draft.isDeferral ? l("reply_cov.gen.insert_deferral") : l("reply_cov.gen.insert_into_draft"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false)).disabled(!canInsert)

                    Button { copyBilingualDraft(draft) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "doc.on.doc").font(.system(size: 10.5, weight: .semibold))
                            Text(l("reply_cov.gen.copy_bilingual"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false)).disabled(!canInsert)

                    if copiedFeedback {
                        Label(l("reply_cov.gen.copied"), systemImage: "checkmark.circle.fill").plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
                    } else if insertedFeedback {
                        Label(l("reply_cov.gen.inserted_feedback"), systemImage: "checkmark.circle.fill").plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 2)
            } else {
                Text(l("reply_cov.gen.empty_prompt")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).padding(.vertical, 6)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    // MARK: - Banners, Empty, Loading & Footer

    @ViewBuilder
    private var statusBanners: some View {
        VStack(alignment: .leading, spacing: 6) {
            if isCloudBlockedByPrivacy {
                alertBanner(icon: "lock.shield", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                            title: l("reply_cov.banner.privacy_title"), subtitle: l("reply_cov.banner.privacy_subtitle"))
            } else if !isAiEnabled && !isDemoActive {
                alertBanner(icon: "sparkles.rectangle.stack", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                            title: l("reply_cov.banner.disabled_title"), subtitle: l("reply_cov.banner.disabled_subtitle"))
            }
            if let errorMessage, !errorMessage.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
                    Text(errorMessage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(2)
                    Spacer()
                }
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
            }
        }
    }

    private func alertBanner(icon: String, tint: Color, bg: Color, title: String, subtitle: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(subtitle).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("reply_cov.banner.open_settings")) { store.selectedSettingsTab = .ai; dismiss(); openSettings() }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(10).background(shape.fill(bg.opacity(0.65))).overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    private var loadingPane: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ProgressView().controlSize(.regular)
            Text(l("reply_cov.drawer.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyStudioPane: some View {
        VStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: "checklist.checked").font(.system(size: 28, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(l("reply_cov.drawer.empty_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(l("reply_cov.drawer.empty_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: 460)
            if isDemoActive {
                Button(l("reply_cov.drawer.load_demo")) { onLoadDemoReply() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false)).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space6)
    }

    private var footerContent: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "checkmark.shield").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentSuccess)
            Text(l("reply_cov.footer.note")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1)
            Spacer(minLength: PlumeMetrics.space2)
            if isDemoActive {
                Button(l("reply_cov.footer.load_demo_draft")) { onLoadDemoReply() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
    }

    // MARK: - AI Missing-Answer Generation & Helpers

    private func syncSelectionDefaults() {
        guard let report else { return }
        if focusedItemId == nil || !report.items.contains(where: { $0.id == focusedItemId }) {
            focusedItemId = report.items.first(where: { $0.status.isActionable })?.id ?? report.items.first?.id
        }
        if checkedItemIds.isEmpty {
            checkedItemIds = Set(report.items.filter { $0.status.isActionable }.map(\.id))
        }
    }

    private func triggerGeneration(items: [ReplyCoverageItem], isDeferral: Bool) {
        guard !items.isEmpty else { return }
        generationTask?.cancel()
        generationTask = Task { await runMissingAnswerGeneration(items: items, isDeferral: isDeferral) }
    }

    @MainActor
    private func runMissingAnswerGeneration(items: [ReplyCoverageItem], isDeferral: Bool) async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        generationError = nil; isGenerating = true; defer { isGenerating = false }

        if !isAiEnabled || isCloudBlockedByPrivacy {
            applyGeneratedDraft(ComposeReplyCoverageAiEngine.demoMissingAnswerDraft(
                items: items, targetLanguage: targetLanguage, register: selectedRegister, localeCode: localeCode, isDeferral: isDeferral
            ))
            return
        }

        do {
            let prompt = ComposeReplyCoverageAiEngine.buildMissingAnswerPrompt(
                items: items, draftBody: store.composeState.body, targetLanguage: targetLanguage,
                register: selectedRegister, userLocaleCode: localeCode, glossary: glossaryEntries, isDeferral: isDeferral
            )
            let res = try await store.client.aiCompleteText(
                system: prompt.system, prompt: prompt.user, scenario: "compose",
                outputLanguage: targetLanguage.aiLanguageCode, responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            guard !Task.isCancelled else { return }
            applyGeneratedDraft(ComposeReplyCoverageAiEngine.parseMissingAnswerResponse(
                rawText: res.text, items: items, targetLanguage: targetLanguage,
                register: selectedRegister, localeCode: localeCode, isDeferral: isDeferral, usedLiveAi: true
            ))
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                applyGeneratedDraft(ComposeReplyCoverageAiEngine.demoMissingAnswerDraft(
                    items: items, targetLanguage: targetLanguage, register: selectedRegister, localeCode: localeCode, isDeferral: isDeferral
                ))
            } else {
                generationError = lf("reply_cov.error.prefix_fmt", error.localizedDescription)
            }
        }
    }

    private func applyGeneratedDraft(_ draft: ReplyMissingAnswerDraft) {
        generatedDraft = draft
        editedTargetSnippet = draft.targetLanguageText
    }

    private func copyBilingualDraft(_ draft: ReplyMissingAnswerDraft) {
        let payload = "[\(draft.targetLanguage.nativeName)]\n\(editedTargetSnippet.trimmingCharacters(in: .whitespacesAndNewlines))\n\n[\(l("reply_cov.gen.back_translation_title"))]\n\(draft.backTranslationText.trimmingCharacters(in: .whitespacesAndNewlines))"
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(payload, forType: .string)
        showTransientFeedback(inserted: false)
    }

    private func showTransientFeedback(inserted: Bool) {
        insertedFeedback = inserted; copiedFeedback = !inserted
        feedbackTask?.cancel()
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { insertedFeedback = false; copiedFeedback = false }
        }
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule(style: .continuous).fill(bg)).lineLimit(1)
    }

    private func scoreAccentColor(score: Int, hasConflicts: Bool) -> Color {
        (hasConflicts || score < 50) ? palette.accentDanger : (score < 85 ? palette.accentWarning : palette.accentSuccess)
    }

    private func statusColor(_ status: ReplyCoverageStatus) -> Color {
        switch status {
        case .covered: palette.accentSuccess; case .partial: palette.accentWarning
        case .missing, .conflict: palette.accentDanger; case .deferred: palette.inkSecondary
        }
    }

    private func statusSoftColor(_ status: ReplyCoverageStatus) -> Color {
        switch status {
        case .covered: palette.accentSuccessSoft; case .partial: palette.accentWarningSoft
        case .missing, .conflict: palette.accentDangerSoft; case .deferred: palette.surfaceSubtle
        }
    }
}
