import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Modal Atelier workbench presenting the 2x2 AI Bilingual Eisenhower Priority & Effort Matrix
/// with custom focus goal steering, manual quadrant overrides, and Q2/Q4 batch execution.
package struct InboxEisenhowerMatrixStudioSheetView: View {
    @Bindable package var store: AppStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedPreset: EisenhowerFocusPreset = .balanced
    @State private var customGoalInput: String = ""
    @State private var snapshot: EisenhowerMatrixSnapshot? = nil
    @State private var isRunningAi: Bool = false
    @State private var busyQuadrant: EisenhowerQuadrant? = nil
    @State private var aiError: String? = nil
    @State private var feedbackBanner: String? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil
    @State private var aiTask: Task<Void, Never>? = nil
    @State private var runGeneration: Int = 0

    package init(store: AppStore) {
        self.store = store
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var isAiEnabled: Bool { store.settings.ai.enabled }

    private func t(_ key: String) -> String {
        InboxEisenhowerMatrixL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = InboxEisenhowerMatrixL10n.resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en")
        return String(format: t(key), locale: locale, arguments: args)
    }

    private let gridColumns: [GridItem] = [
        GridItem(.flexible(), spacing: PlumeMetrics.space3, alignment: .top),
        GridItem(.flexible(), spacing: PlumeMetrics.space3, alignment: .top),
    ]

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            focusControlBar
            hairlineDivider

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    bannersSection
                    matrixGridSection
                }
                .padding(PlumeMetrics.space4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)

            hairlineDivider
            footerBar
        }
        .frame(minWidth: 860, idealWidth: 940, minHeight: 620, idealHeight: 680)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .onAppear { bootstrapMatrixIfNeeded() }
        .onDisappear {
            aiTask?.cancel()
            feedbackTask?.cancel()
        }
    }

    private var hairlineDivider: some View {
        Rectangle().fill(palette.borderSubtle).frame(height: 1)
    }

    // MARK: - Header & Focus Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                    .frame(width: 34, height: 34)
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(t("matrix.studio.title"))
                        .plumeFont(PlumeTypography.windowTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let snapshot {
                        if snapshot.isDemoPreview && !isAiEnabled {
                            badgePill(t("matrix.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
                        } else if snapshot.usedLiveAi {
                            badgePill(t("matrix.badge.ai_enriched"), fg: palette.accentAi, bg: palette.accentAiSoft)
                        } else {
                            badgePill(t("matrix.badge.local_preview"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        }
                    }
                }

                HStack(spacing: 8) {
                    Text(t("matrix.studio.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)

                    if let snapshot {
                        badgePill(
                            tf("matrix.kpi.items", Int64(snapshot.items.count)),
                            fg: palette.inkSecondary,
                            bg: palette.surfaceSubtle
                        )
                        badgePill(
                            tf("matrix.kpi.total_minutes", Int64(snapshot.totalEstimatedMinutes)),
                            fg: palette.accentPrimary,
                            bg: palette.accentPrimarySoft
                        )
                        if snapshot.crossLanguageCount > 0 {
                            badgePill(
                                tf("matrix.kpi.cross_lang", Int64(snapshot.crossLanguageCount)),
                                fg: palette.accentAi,
                                bg: palette.accentAiSoft
                            )
                        }
                    }
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 8)

            Button {
                copyActionPlan(onlyQuadrant: nil)
            } label: {
                Label(t("matrix.studio.copy_markdown"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(snapshot?.items.isEmpty ?? true)

            Button {
                triggerRanking(preferAi: isAiEnabled)
            } label: {
                if isRunningAi {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small).scaleEffect(0.7)
                        Text(t("matrix.studio.running_ai"))
                    }
                } else {
                    Label(
                        t(isAiEnabled ? "matrix.studio.run_ai" : "matrix.studio.refresh"),
                        systemImage: isAiEnabled ? "sparkles" : "arrow.clockwise"
                    )
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isRunningAi || (store.messages.isEmpty && !isDemoActive))

            Button(t("matrix.studio.close")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var focusControlBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 8) {
                Text(t("matrix.focus.label"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(EisenhowerFocusPreset.allCases) { preset in
                            focusPresetPill(preset)
                        }
                    }
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Image(systemName: "scope")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.accentAi)
                    TextField(t("matrix.focus.placeholder"), text: $customGoalInput)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .onSubmit {
                            triggerRanking(preferAi: isAiEnabled)
                        }

                    if !customGoalInput.isEmpty {
                        Button {
                            customGoalInput = ""
                            triggerRanking(preferAi: false)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                        .help(t("matrix.focus.clear"))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )

                Button(t("matrix.focus.apply")) {
                    triggerRanking(preferAi: isAiEnabled)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isRunningAi)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList)
    }

    private func focusPresetPill(_ preset: EisenhowerFocusPreset) -> some View {
        let isSelected = selectedPreset == preset
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedPreset = preset
            }
            triggerRanking(preferAi: isAiEnabled)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: preset.sfSymbol)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                Text(preset.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
            }
            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    isSelected
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.38 : 0.26)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    // MARK: - Banners & 2x2 Matrix Grid

    @ViewBuilder
    private var bannersSection: some View {
        if let feedbackBanner, !feedbackBanner.isEmpty {
            hintBanner(
                icon: "checkmark.circle.fill",
                tint: palette.accentSuccess,
                bg: palette.accentSuccessSoft,
                message: feedbackBanner,
                showSettingsButton: false
            )
        }

        if isRunningAi {
            PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat, tint: palette.accentAiSoft) {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(t("matrix.loading.ai"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                }
            }
        } else if let aiError, !aiError.isEmpty {
            hintBanner(
                icon: "exclamationmark.triangle.fill",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                message: tf("matrix.hint.fallback_error", aiError),
                showSettingsButton: false
            )
        } else if !isAiEnabled && !isDemoActive {
            hintBanner(
                icon: "sparkles",
                tint: palette.accentPrimary,
                bg: palette.accentPrimarySoft,
                message: t("matrix.hint.ai_disabled"),
                showSettingsButton: true
            )
        }

        if let snapshot, !snapshot.items.isEmpty {
            PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat, tint: palette.accentAiSoft) {
                HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t("matrix.summary.label"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.accentAi)
                        Text(snapshot.executiveSummary(for: localeCode))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    @ViewBuilder
    private var matrixGridSection: some View {
        if let snapshot, !snapshot.items.isEmpty {
            LazyVGrid(columns: gridColumns, spacing: PlumeMetrics.space3) {
                ForEach(EisenhowerQuadrant.allCases) { quadrant in
                    InboxEisenhowerMatrixQuadrantCard(
                        quadrant: quadrant,
                        items: snapshot.items(in: quadrant),
                        estimatedMinutes: snapshot.estimatedMinutes(in: quadrant),
                        localeCode: localeCode,
                        isBatchBusy: busyQuadrant == quadrant,
                        onBatchAction: batchHandler(for: quadrant),
                        onOpenEmail: { openEmail($0) },
                        onDraftReply: { item in
                            Task { await draftReply(for: item) }
                        },
                        onCopyStarter: { copyStarter(for: $0) },
                        onMoveQuadrant: { item, target in
                            moveItem(item, to: target)
                        }
                    )
                }
            }
        } else {
            PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
                Text(t("matrix.empty.no_messages"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, PlumeMetrics.space6)
            }
        }
    }

    private func batchHandler(for quadrant: EisenhowerQuadrant) -> (() -> Void)? {
        switch quadrant {
        case .doNow:
            return { copyActionPlan(onlyQuadrant: .doNow) }
        case .schedule:
            return { Task { await snoozeQ2ToTomorrowMorning() } }
        case .quickDelegate:
            return nil
        case .lowPrioritySweep:
            return { Task { await archiveQ4Noise() } }
        }
    }

    private var footerBar: some View {
        HStack {
            let text: String = {
                if snapshot?.isDemoPreview == true && !isAiEnabled { return t("matrix.footer.demo") }
                if snapshot?.usedLiveAi == true { return t("matrix.footer.ai") }
                return t("matrix.footer.local")
            }()
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    private func hintBanner(
        icon: String,
        tint: Color,
        bg: Color,
        message: String,
        showSettingsButton: Bool
    ) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if showSettingsButton {
                Button(t("matrix.hint.open_settings")) {
                    dismiss()
                    openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg))
            .fixedSize()
    }

    // MARK: - Matrix Generation & AI Orchestration

    private func bootstrapMatrixIfNeeded() {
        guard snapshot == nil else { return }
        snapshot = buildImmediateSnapshot()
        if isAiEnabled && !store.messages.isEmpty {
            triggerRanking(preferAi: true)
        }
    }

    private func buildImmediateSnapshot() -> EisenhowerMatrixSnapshot {
        let targetLang = store.preferredAiTargetLanguage
        if isDemoActive {
            return InboxEisenhowerMatrixEngine.buildDemoSnapshot(
                messages: store.messages,
                focusPreset: selectedPreset,
                customGoal: customGoalInput,
                targetLanguage: targetLang,
                localeCode: localeCode
            )
        }
        return InboxEisenhowerMatrixEngine.buildHeuristicMatrix(
            messages: store.messages,
            focusPreset: selectedPreset,
            customGoal: customGoalInput,
            targetLanguage: targetLang,
            localeCode: localeCode
        )
    }

    private func triggerRanking(preferAi: Bool) {
        aiTask?.cancel()
        runGeneration &+= 1
        let gen = runGeneration
        aiError = nil

        let immediate = buildImmediateSnapshot()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            snapshot = immediate
        }

        guard preferAi, !store.messages.isEmpty else {
            isRunningAi = false
            return
        }

        isRunningAi = true
        let scopedMessages = store.messages
        let currentLocale = localeCode
        let targetLang = store.preferredAiTargetLanguage
        let preset = selectedPreset
        let goal = customGoalInput
        let demoActive = isDemoActive

        aiTask = Task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(
                isDemo: demoActive,
                localeCode: currentLocale
            )
            let built = InboxEisenhowerMatrixEngine.buildAiRankingPrompt(
                messages: scopedMessages,
                focusGoal: goal,
                focusPreset: preset,
                targetLanguage: targetLang,
                localeCode: currentLocale
            )
            do {
                let result = try await store.client.aiCompleteText(
                    system: built.system,
                    prompt: built.prompt,
                    scenario: "triage",
                    outputLanguage: currentLocale,
                    responseFormat: "json",
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                guard !Task.isCancelled, gen == runGeneration else { return }
                if let parsed = InboxEisenhowerMatrixEngine.parseAiRankingResponse(
                    result.text,
                    fallbackSnapshot: immediate
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        snapshot = parsed
                    }
                    isRunningAi = false
                    return
                }
                aiError = "JSON format mismatch"
            } catch {
                guard !Task.isCancelled, gen == runGeneration else { return }
                aiError = error.localizedDescription
            }
            guard !Task.isCancelled, gen == runGeneration else { return }
            isRunningAi = false
        }
    }

    // MARK: - Single-Card & Quadrant Batch Actions

    private func openEmail(_ item: EisenhowerMatrixItem) {
        if store.messages.contains(where: { $0.id == item.messageId }) {
            dismiss()
            Task {
                await store.openMessageById(item.messageId)
            }
        } else {
            showTransientFeedback(t("matrix.toast.no_live_match"))
        }
    }

    private func draftReply(for item: EisenhowerMatrixItem) async {
        let starter = item.suggestedReplyStarter?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let detail = try? await store.client.readMessage(id: item.messageId, allowRemote: false) {
            store.prepareReply(detail: detail, replyAll: false)
            if !starter.isEmpty {
                store.composeState.body = starter + "\n\n" + store.composeState.body
            }
        } else {
            store.prepareNewCompose()
            let acctId = store.composeState.accountId
            let sig = store.signatureForAccount(id: acctId, context: .reply)
            store.composeState.to = item.senderAddress
            store.composeState.subject = item.originalSubject.lowercased().hasPrefix("re:")
                ? item.originalSubject
                : "Re: \(item.originalSubject)"
            store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: starter, signature: sig)
        }
        store.showActionToast(t("matrix.toast.draft_ready"))
        openWindow(id: "compose")
        dismiss()
    }

    private func copyStarter(for item: EisenhowerMatrixItem) {
        guard let starter = item.suggestedReplyStarter, !starter.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(starter, forType: .string)
        let msg = t("matrix.toast.copied_starter")
        store.showActionToast(msg)
        showTransientFeedback(msg)
    }

    private func moveItem(_ item: EisenhowerMatrixItem, to target: EisenhowerQuadrant) {
        guard let current = snapshot else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            snapshot = InboxEisenhowerMatrixEngine.reassign(
                messageId: item.messageId,
                to: target,
                in: current
            )
        }
        let msg = tf("matrix.toast.moved_quadrant", target.localizedTitle(localeCode: localeCode))
        showTransientFeedback(msg)
    }

    private func copyActionPlan(onlyQuadrant: EisenhowerQuadrant?) {
        guard let snapshot else { return }
        let markdown = InboxEisenhowerMatrixEngine.buildMarkdownActionPlan(
            snapshot: snapshot,
            localeCode: localeCode,
            onlyQuadrant: onlyQuadrant
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        let msg = onlyQuadrant == .doNow ? t("matrix.toast.copied_q1") : t("matrix.toast.copied_plan")
        store.showActionToast(msg)
        showTransientFeedback(msg)
    }

    private func snoozeQ2ToTomorrowMorning() async {
        guard busyQuadrant == nil, var current = snapshot else { return }
        let q2Items = current.items(in: .schedule)
        let q2Ids = Set(q2Items.map(\.messageId))
        let targets = store.messages.filter { q2Ids.contains($0.id) }
        guard !targets.isEmpty else {
            showTransientFeedback(t("matrix.toast.no_live_match"))
            return
        }

        busyQuadrant = .schedule
        defer { busyQuadrant = nil }

        let tomorrowMorning = InboxEisenhowerMatrixEngine.nextMorningNineAm()
        for msg in targets {
            await store.snoozeMessage(msg, until: tomorrowMorning)
        }

        let snoozedIds = Set(targets.map(\.id))
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            current.items.removeAll { snoozedIds.contains($0.messageId) }
            snapshot = current
        }
        let msg = tf("matrix.toast.snoozed_q2", Int64(targets.count))
        store.showActionToast(msg)
        showTransientFeedback(msg)
    }

    private func archiveQ4Noise() async {
        guard busyQuadrant == nil, var current = snapshot else { return }
        let q4Items = current.items(in: .lowPrioritySweep)
        let q4Ids = Set(q4Items.map(\.messageId))
        let targets = store.messages.filter { q4Ids.contains($0.id) }
        guard !targets.isEmpty else {
            showTransientFeedback(t("matrix.toast.no_live_match"))
            return
        }

        busyQuadrant = .lowPrioritySweep
        defer { busyQuadrant = nil }

        let ok = await store.archiveMessages(targets)
        if ok {
            let archivedIds = Set(targets.map(\.id))
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                current.items.removeAll { archivedIds.contains($0.messageId) }
                snapshot = current
            }
            let msg = tf("matrix.toast.archived_q4", Int64(targets.count))
            store.showActionToast(msg)
            showTransientFeedback(msg)
        }
    }

    private func showTransientFeedback(_ message: String) {
        feedbackTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            feedbackBanner = message
        }
        feedbackTask = Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                feedbackBanner = nil
            }
        }
    }
}
