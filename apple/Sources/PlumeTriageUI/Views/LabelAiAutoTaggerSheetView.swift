import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

// MARK: - AI Inbox Auto-Tagger Preview & Batch Apply Studio (840×600)

package struct LabelAiAutoTaggerSheetView: View {
    @Bindable package var store: AppStore
    package let localeCode: String
    package let isDemoActive: Bool
    package let initialTargetLanguage: TranslationTargetLanguage
    package let onApplied: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette

    @State private var scope: LabelAiAutoTagScope = .unlabeledFirst
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var report: LabelAiAutoTagBatchReport? = nil
    @State private var selectedMessageIds: Set<String> = []
    @State private var isAnalyzing: Bool = false
    @State private var isApplying: Bool = false
    @State private var errorMessage: String? = nil
    @State private var statusBanner: String? = nil
    @State private var analysisTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        localeCode: String,
        isDemoActive: Bool,
        initialTargetLanguage: TranslationTargetLanguage,
        onApplied: @escaping () -> Void
    ) {
        self.store = store
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self.initialTargetLanguage = initialTargetLanguage
        self.onApplied = onApplied
        self._targetLanguage = State(initialValue: initialTargetLanguage)
    }

    private func l(_ key: String) -> String {
        LabelAiTaxonomyL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    private var labelById: [String: MailLabel] {
        Dictionary(uniqueKeysWithValues: store.labels.map { ($0.id, $0) })
    }

    private var selectedProposals: [LabelAiAutoTagProposal] {
        (report?.proposals ?? []).filter { selectedMessageIds.contains($0.messageId) }
    }

    private var selectedTagAssignmentCount: Int {
        selectedProposals.reduce(0) { $0 + $1.recommendedLabelIds.count }
    }

    package var body: some View {
        VStack(spacing: 0) {
            sheetHeader
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                controlToolbar

                if !isDemoActive && !store.settings.ai.enabled {
                    aiDisabledBanner
                }
                if let statusBanner, !statusBanner.isEmpty {
                    toastBanner(statusBanner, icon: "checkmark.circle.fill", tint: palette.accentSuccess, bg: palette.accentSuccessSoft) {
                        self.statusBanner = nil
                    }
                }
                if let errorMessage, !errorMessage.isEmpty {
                    toastBanner(errorMessage, icon: "exclamationmark.triangle.fill", tint: palette.accentDanger, bg: palette.accentDangerSoft) {
                        self.errorMessage = nil
                    }
                }

                if let report, !report.proposals.isEmpty {
                    selectionBar(totalCount: report.proposals.count, evaluatedCount: report.evaluatedCount)
                }

                proposalListArea
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            stickyFooter
        }
        .frame(width: 840, height: 600)
        .background(palette.canvasDetail)
        .onAppear {
            scheduleAnalysis(forceRefresh: false)
        }
        .onDisappear {
            analysisTask?.cancel()
            analysisTask = nil
        }
    }

    // MARK: - Header & Controls

    private var sheetHeader: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("labels_ai.autotag.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("labels_ai.autotag.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let report {
                sourceBadge(report: report)
            }

            Button(l("labels_ai.autotag.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var controlToolbar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Picker(l("labels_ai.autotag.scope.label"), selection: $scope) {
                ForEach(LabelAiAutoTagScope.allCases) { item in
                    Text(item.localizedTitle(localeCode: localeCode)).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 240)
            .onChange(of: scope) { _, _ in
                scheduleAnalysis(forceRefresh: false)
            }

            HStack(spacing: 6) {
                Text(l("labels_ai.autotag.lang_label"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .focusEffectDisabled()
                .onChange(of: targetLanguage) { _, _ in
                    scheduleAnalysis(forceRefresh: false)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                scheduleAnalysis(forceRefresh: true)
            } label: {
                Label(l("labels_ai.autotag.refresh"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(isAnalyzing || isApplying || store.labels.isEmpty || store.messages.isEmpty)
        }
    }

    private func selectionBar(totalCount: Int, evaluatedCount: Int) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(l("labels_ai.autotag.select_high")) {
                let ids = (report?.proposals ?? []).filter { $0.confidence >= 80 }.map(\.messageId)
                selectedMessageIds = Set(ids)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()

            Button(l("labels_ai.autotag.select_all")) {
                selectedMessageIds = Set((report?.proposals ?? []).map(\.messageId))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()

            Button(l("labels_ai.autotag.clear")) {
                selectedMessageIds.removeAll()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(selectedMessageIds.isEmpty)

            Spacer(minLength: 4)

            Text(lf("labels_ai.autotag.evaluated_meta", Int64(evaluatedCount)))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

            Text("·")
                .foregroundStyle(palette.inkTertiary)

            Text(lf("labels_ai.autotag.selected_count", Int64(selectedMessageIds.count), Int64(totalCount)))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
        }
    }

    // MARK: - Proposals List

    @ViewBuilder
    private var proposalListArea: some View {
        if store.labels.isEmpty {
            emptyStateCard(icon: "tag", text: l("labels_ai.autotag.empty_labels"))
        } else if store.messages.isEmpty {
            emptyStateCard(icon: "tray", text: l("labels_ai.autotag.empty_messages"))
        } else if isAnalyzing && report == nil {
            VStack(spacing: 10) {
                ProgressView()
                Text(l("labels_ai.autotag.loading"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report, report.proposals.isEmpty {
            emptyStateCard(icon: "checkmark.seal", text: l("labels_ai.autotag.empty_proposals"))
        } else if let report {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(report.proposals) { proposal in
                        proposalRow(proposal)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func proposalRow(_ proposal: LabelAiAutoTagProposal) -> some View {
        let isSelected = selectedMessageIds.contains(proposal.messageId)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let confTint: Color = proposal.confidence >= 80
            ? palette.accentSuccess
            : (proposal.confidence >= 60 ? palette.accentPrimary : palette.inkSecondary)
        let confBg: Color = proposal.confidence >= 80
            ? palette.accentSuccessSoft
            : (proposal.confidence >= 60 ? palette.accentPrimarySoft : palette.surfaceSubtle)

        return HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            Button {
                if isSelected {
                    selectedMessageIds.remove(proposal.messageId)
                } else {
                    selectedMessageIds.insert(proposal.messageId)
                }
            } label: {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(proposal.senderDisplay)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Text(proposal.detectedLanguageCode.uppercased())
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(palette.surfaceSubtle))

                    Spacer(minLength: 4)

                    Text(lf("labels_ai.autotag.confidence", Int64(proposal.confidence)))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(confTint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(confBg))
                }

                Text(proposal.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? l("labels_ai.autotag.no_subject")
                     : proposal.subject)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    let existing = proposal.existingLabelIds.compactMap { labelById[$0] }
                    if !existing.isEmpty {
                        Text(l("labels_ai.autotag.existing_prefix"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        ForEach(existing) { lbl in
                            MailLabelPillView(label: lbl, compact: true)
                        }
                        Image(systemName: "arrow.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                    }

                    Text(l("labels_ai.autotag.recommended_prefix"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentAi)

                    ForEach(proposal.recommendedLabelIds.compactMap { labelById[$0] }) { lbl in
                        recommendedChip(lbl)
                    }
                }

                Text(proposal.rationale)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 10)
        .background(shape.fill(isSelected ? palette.accentPrimarySoft.opacity(0.35) : palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                isSelected ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if isSelected {
                selectedMessageIds.remove(proposal.messageId)
            } else {
                selectedMessageIds.insert(proposal.messageId)
            }
        }
    }

    private func recommendedChip(_ label: MailLabel) -> some View {
        let tint = plumeLabelColor(label.color, palette: palette)
        return HStack(spacing: 4) {
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)
            Text(label.name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Capsule().fill(tint.opacity(palette.isDark ? 0.24 : 0.14)))
        .overlay(Capsule().strokeBorder(tint.opacity(0.42), lineWidth: 0.75))
    }

    // MARK: - Footer & Helpers

    private var stickyFooter: some View {
        HStack(spacing: PlumeMetrics.space3) {
            if isAnalyzing {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(l("labels_ai.autotag.loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
            }
            Spacer(minLength: 4)
            Button(l("labels_ai.autotag.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
            .focusEffectDisabled()

            Button {
                Task { await applySelectedTags() }
            } label: {
                if isApplying {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(l("labels_ai.autotag.applying"))
                    }
                } else {
                    Text(lf("labels_ai.autotag.apply_button", Int64(selectedTagAssignmentCount)))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary))
            .focusEffectDisabled()
            .disabled(isApplying || isAnalyzing || selectedTagAssignmentCount == 0)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var aiDisabledBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("labels_ai.disabled.body"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
            Spacer(minLength: 4)
            Button(l("labels_ai.disabled.cta")) {
                store.selectedSettingsTab = .ai
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(shape.fill(palette.accentAiSoft))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private func toastBanner(
        _ text: String,
        icon: String,
        tint: Color,
        bg: Color,
        onDismiss: @escaping () -> Void
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 6)
        .background(shape.fill(bg))
        .overlay(shape.strokeBorder(tint.opacity(0.25), lineWidth: 1))
    }

    private func emptyStateCard(icon: String, text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundStyle(palette.inkTertiary)
            Text(text)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sourceBadge(report: LabelAiAutoTagBatchReport) -> some View {
        let text: String
        let fg: Color
        let bg: Color
        if report.isDemo {
            text = l("labels_ai.badge.demo")
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if report.isHeuristic {
            text = l("labels_ai.badge.heuristic")
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        } else {
            text = l("labels_ai.badge.live")
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        }
        return HStack(spacing: 5) {
            if report.fromCache {
                Text(l("labels_ai.badge.cached"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                    .fixedSize(horizontal: true, vertical: false)
            }
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .lineLimit(1)
                .foregroundStyle(fg)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(bg))
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    // MARK: - Analysis & Batch Execution

    private func scheduleAnalysis(forceRefresh: Bool = false) {
        analysisTask?.cancel()
        analysisTask = Task {
            await runAnalysis(forceRefresh: forceRefresh)
        }
    }

    private func runAnalysis(forceRefresh: Bool) async {
        errorMessage = nil
        let labels = store.labels
        let messages = store.messages
        guard !labels.isEmpty, !messages.isEmpty else {
            report = nil
            selectedMessageIds.removeAll()
            return
        }

        if isDemoActive {
            // Strictly isolate --demo runs from SQLite KV cache (never read or write).
            let demo = LabelAiTaxonomyEngine.demoAutoTagBatch(
                labels: labels,
                messages: messages,
                scope: scope,
                targetLanguage: targetLanguage,
                localeCode: localeCode
            )
            applyReport(demo)
            return
        }

        let candidates = LabelAiTaxonomyEngine.candidateMessages(from: messages, scope: scope, limit: 18)
        let cacheKey = LabelAiTaxonomyEngine.autoTagCacheKey(
            scope: scope,
            labels: labels,
            messages: messages,
            targetLanguage: targetLanguage
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = LabelAiTaxonomyEngine.decodeAutoTagCache(cachedJson),
           (!cached.isHeuristic || !store.settings.ai.enabled) {
            guard !Task.isCancelled else { return }
            let byId = Dictionary(uniqueKeysWithValues: candidates.map { ($0.id, $0) })
            cached.proposals = LabelAiTaxonomyEngine.validatedAutoTagProposals(
                cached.proposals,
                validLabels: labels,
                messagesById: byId
            )
            cached.fromCache = true
            applyReport(cached)
            return
        }

        guard !Task.isCancelled else { return }

        if store.settings.ai.enabled, let anchorId = candidates.first?.id {
            isAnalyzing = true
            defer { isAnalyzing = false }

            let prompt = LabelAiTaxonomyEngine.buildAutoTaggerPrompt(
                labels: labels,
                messages: messages,
                scope: scope,
                targetLanguage: targetLanguage,
                localeCode: localeCode
            )
            do {
                let res = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: targetLanguage.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                if let parsed = LabelAiTaxonomyEngine.parseAutoTaggerResponse(
                    res.body,
                    labels: labels,
                    messages: messages,
                    scope: scope,
                    targetLanguage: targetLanguage,
                    localeCode: localeCode
                ) {
                    applyReport(parsed)
                    if let encoded = LabelAiTaxonomyEngine.encodeAutoTagCache(parsed) {
                        try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                    }
                    return
                }
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        }

        let heuristic = LabelAiTaxonomyEngine.heuristicAutoTagBatch(
            labels: labels,
            messages: messages,
            scope: scope,
            targetLanguage: targetLanguage,
            localeCode: localeCode
        )
        applyReport(heuristic)
    }

    private func applyReport(_ next: LabelAiAutoTagBatchReport) {
        report = next
        selectedMessageIds = Set(next.proposals.filter { $0.confidence >= 80 }.map(\.messageId))
    }

    private func applySelectedTags() async {
        let selected = selectedProposals
        let groups = LabelAiTaxonomyEngine.groupAssignmentsByLabelId(selected)
        guard !groups.isEmpty else { return }

        isApplying = true
        defer { isApplying = false }

        if !isDemoActive || store.isConnected {
            for group in groups {
                await store.batchSetMessageLabels(
                    messageIds: group.messageIds,
                    addLabelIds: [group.labelId],
                    removeLabelIds: []
                )
            }
        } else {
            // In-memory demo fallback when daemon is offline
            let labelsMap = labelById
            for group in groups {
                guard let labelObj = labelsMap[group.labelId] else { continue }
                let msgSet = Set(group.messageIds)
                var addedCount: UInt64 = 0
                for idx in store.messages.indices where msgSet.contains(store.messages[idx].id) {
                    if !store.messages[idx].labels.contains(where: { $0.id == group.labelId }) {
                        store.messages[idx].labels.append(labelObj)
                        addedCount += 1
                    }
                }
                if let lIdx = store.labels.firstIndex(where: { $0.id == group.labelId }) {
                    store.labels[lIdx].messageCount += addedCount
                }
            }
        }

        let assignmentCount = selected.reduce(0) { $0 + $1.recommendedLabelIds.count }
        let msg = lf("labels_ai.autotag.toast_applied", Int64(assignmentCount), Int64(groups.count))
        statusBanner = msg
        store.showActionToast(msg)
        onApplied()

        let appliedMsgIds = Set(selected.map(\.messageId))
        if var current = report {
            current.proposals.removeAll { appliedMsgIds.contains($0.messageId) }
            report = current
        }
        selectedMessageIds.subtract(appliedMsgIds)
    }
}
