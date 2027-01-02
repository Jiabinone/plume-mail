import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 820×620 Plume Atelier modal studio for auditing cross-language factual drift,
/// contradictions, and scope creep across an email thread and drafting clarification replies.
@MainActor
package struct ThreadFactDriftAuditorStudioSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let onOpenCompose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var scope: FactDriftAuditScope
    @State private var outputLanguage: TranslationTargetLanguage
    @State private var replyTargetLanguage: TranslationTargetLanguage
    @State private var selectedCategory: FactDriftCategory = .all
    @State private var report: ThreadFactDriftReport? = nil
    @State private var selectedFindingIds: Set<String> = []
    @State private var hydratedBodies: [String: String] = [:]
    @State private var showBackTranslation: Bool = true
    @State private var isAuditing: Bool = false
    @State private var warningMessage: String? = nil
    @State private var feedbackMessage: String? = nil
    @State private var aiTask: Task<Void, Never>? = nil
    @State private var feedbackResetTask: Task<Void, Never>? = nil
    @State private var lastBootstrappedKey: String? = nil

    private var cache: ThreadFactDriftAuditorCache { .shared }

    package init(
        store: AppStore,
        detail: MessageDetail,
        onOpenCompose: @escaping () -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onOpenCompose = onOpenCompose
        let defaultScope: FactDriftAuditScope = store.threadMessages.count > 1 ? .fullThread : .singleMessage
        _scope = State(initialValue: defaultScope)
        _outputLanguage = State(initialValue: TranslationTargetLanguage.from(code: store.effectiveLocaleCode))
        let detectedReply = detectComposeTargetLanguage(from: "\(detail.summary.subject)\n\(detail.textBody)")
            ?? TranslationTargetLanguage.from(code: store.effectiveLocaleCode)
        _replyTargetLanguage = State(initialValue: detectedReply)
    }

    private var uiLocaleCode: String { store.effectiveLocaleCode }
    private var outputLocaleCode: String { outputLanguage.rawValue }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool {
        store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint
    }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func l(_ key: String) -> String {
        ThreadFactDriftAuditorL10n.string(key, localeCode: uiLocaleCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ThreadFactDriftAuditorL10n.string(key, localeCode: uiLocaleCode)
        return String(format: template, locale: Locale(identifier: uiLocaleCode), arguments: args)
    }

    private var preScan: FactDriftLocalCandidateSummary {
        ThreadFactDriftAuditorEngine.localPreScan(
            detail: detail,
            threadMessages: store.threadMessages,
            messageBodiesById: hydratedBodies
        )
    }

    private var filteredFindings: [FactDriftFinding] {
        guard let report else { return [] }
        if selectedCategory == .all { return report.findings }
        return report.findings.filter { $0.category == selectedCategory }
    }

    private var composedClarification: (targetDraft: String, backTranslation: String) {
        guard let report else { return ("", "") }
        return ThreadFactDriftAuditorEngine.composeClarificationReply(
            from: report,
            selectedIds: selectedFindingIds,
            detail: detail,
            targetLanguage: replyTargetLanguage,
            uiLocaleCode: uiLocaleCode
        )
    }

    private var currentCacheKey: String {
        cache.cacheKey(
            messageId: detail.summary.id,
            threadCount: max(1, store.threadMessages.count),
            scope: scope,
            outputLocaleCode: outputLocaleCode,
            replyTargetCode: replyTargetLanguage.rawValue
        )
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsToolbar
            Divider().overlay(palette.borderSubtle)
            statusBanners
            mainContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 820, height: 620)
        .background(palette.canvasDetail)
        .onExitCommand {
            aiTask?.cancel()
            aiTask = nil
            dismiss()
        }
        .onAppear {
            if lastBootstrappedKey != currentCacheKey {
                lastBootstrappedKey = currentCacheKey
                bootstrapAudit(forceLiveAi: false)
            }
        }
        .onDisappear {
            aiTask?.cancel()
            aiTask = nil
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1)
                Image(systemName: "arrow.triangle.branch")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("fact_drift.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if let report {
                        modeBadge(for: report)
                    }
                    if isAiEnabled && !isCloudBlockedByPrivacy && !isDemoActive {
                        endpointBadge
                    }
                }
                Text(l("fact_drift.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(
                title: l(
                    isAuditing
                        ? "fact_drift.action.running"
                        : ((report?.isAiEnriched == true && report?.isDemoData == false) ? "fact_drift.action.re_audit" : "fact_drift.action.run_ai")
                ),
                systemImage: "sparkles",
                prominentTint: palette.accentAi,
                horizontalPadding: 11,
                isLoading: isAuditing,
                isDisabled: isCloudBlockedByPrivacy
            ) {
                bootstrapAudit(forceLiveAi: true)
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("fact_drift.sheet.close"),
                accessibilityLabelText: l("fact_drift.sheet.close")
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var controlsToolbar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Picker("", selection: $scope) {
                ForEach(FactDriftAuditScope.allCases) { item in
                    Text(item.localizedTitle(localeCode: uiLocaleCode)).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 220)
            .onChange(of: scope) { _, _ in
                selectedCategory = .all
                bootstrapAudit(forceLiveAi: false)
            }

            Spacer(minLength: PlumeMetrics.space2)

            languagePickerMenu(
                label: l("fact_drift.lang.explain_in"),
                selection: $outputLanguage
            ) {
                bootstrapAudit(forceLiveAi: false)
            }

            languagePickerMenu(
                label: l("fact_drift.lang.reply_in"),
                selection: $replyTargetLanguage
            ) {
                bootstrapAudit(forceLiveAi: false)
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard.opacity(0.65))
    }

    private func languagePickerMenu(
        label: String,
        selection: Binding<TranslationTargetLanguage>,
        onChanged: @escaping () -> Void
    ) -> some View {
        let supported: [TranslationTargetLanguage] = [.zhHans, .en, .ja, .de, .fr, .ko, .es]
        return Menu {
            ForEach(supported) { lang in
                Button {
                    selection.wrappedValue = lang
                    onChanged()
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == selection.wrappedValue {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe")
                    .font(.system(size: 11, weight: .semibold))
                Text("\(label): \(selection.wrappedValue.nativeName)")
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func modeBadge(for report: ThreadFactDriftReport) -> some View {
        let (key, fg, bg): (String, Color, Color) = if report.isDemoData {
            ("fact_drift.badge.demo", palette.accentPrimary, palette.accentPrimarySoft)
        } else if report.isAiEnriched {
            ("fact_drift.badge.ai", palette.accentAi, palette.accentAiSoft)
        } else {
            ("fact_drift.badge.local", palette.accentOtp, palette.accentOtpSoft)
        }
        return pillTag(text: l(key), foreground: fg, background: bg)
    }

    private var endpointBadge: some View {
        let key = isLocalEndpoint ? "fact_drift.badge.local_endpoint" : "fact_drift.badge.cloud_endpoint"
        let fg = isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary
        let bg = isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft
        return pillTag(text: lf(key, endpointHost), foreground: fg, background: bg)
    }

    private func pillTag(text: String, foreground: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(foreground)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(background))
            .lineLimit(1)
    }

    // MARK: - Privacy & Status Banners

    @ViewBuilder
    private var statusBanners: some View {
        if isDemoActive && !isAiEnabled {
            bannerStrip(icon: "sparkles", tint: palette.accentAi, background: palette.accentAiSoft.opacity(0.6), text: l("fact_drift.demo.banner"))
        } else if isCloudBlockedByPrivacy {
            bannerStrip(
                icon: "lock.shield.fill",
                tint: palette.accentWarning,
                background: palette.accentWarningSoft,
                text: lf("fact_drift.privacy.cloud_blocked", endpointHost),
                showSettingsButton: true
            )
        } else if !isAiEnabled && !isDemoActive {
            bannerStrip(
                icon: "sparkles",
                tint: palette.accentAi,
                background: palette.accentAiSoft.opacity(0.6),
                text: l("fact_drift.ai_disabled.banner"),
                showSettingsButton: true
            )
        } else if isAiEnabled && !isDemoActive {
            let noticeKey = isLocalEndpoint ? "fact_drift.privacy.local_notice" : "fact_drift.privacy.cloud_notice"
            bannerStrip(
                icon: isLocalEndpoint ? "checkmark.shield.fill" : "icloud.and.arrow.up",
                tint: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                background: (isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft).opacity(0.55),
                text: lf(noticeKey, endpointHost)
            )
        }

        if let warningMessage {
            bannerStrip(icon: "exclamationmark.triangle.fill", tint: palette.accentWarning, background: palette.accentWarningSoft, text: warningMessage)
        }
    }

    private func bannerStrip(
        icon: String,
        tint: Color,
        background: Color,
        text: String,
        showSettingsButton: Bool = false
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer()
            if showSettingsButton {
                PlumeSubtlePillButton(
                    title: l("fact_drift.ai_disabled.settings"),
                    prominentTint: palette.accentPrimary,
                    horizontalPadding: 9
                ) {
                    store.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 7)
        .background(background)
    }

    // MARK: - Main Scrollable Body

    @ViewBuilder
    private var mainContent: some View {
        if isAuditing && report == nil {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("fact_drift.loading.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("fact_drift.loading.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    ThreadFactDriftScorecardView(report: report, localeCode: uiLocaleCode)

                    if !report.findings.isEmpty {
                        ThreadFactDriftCategoryFilterBar(
                            findings: report.findings,
                            selectedCategory: $selectedCategory,
                            localeCode: uiLocaleCode
                        )
                    }

                    if report.findings.isEmpty {
                        emptyStateCard(
                            icon: "checkmark.seal",
                            title: l("fact_drift.empty.title"),
                            subtitle: l("fact_drift.empty.subtitle")
                        )
                    } else if filteredFindings.isEmpty {
                        emptyStateCard(
                            icon: "line.3.horizontal.decrease.circle",
                            title: l("fact_drift.empty_filter.title"),
                            subtitle: l("fact_drift.empty_filter.subtitle")
                        )
                    } else {
                        ForEach(filteredFindings) { finding in
                            ThreadFactDriftFindingCardView(
                                finding: finding,
                                isSelected: selectedFindingIds.contains(finding.id),
                                localeCode: uiLocaleCode
                            ) {
                                toggleSelection(finding.id)
                            }
                        }

                        ThreadFactDriftClarificationPreviewCard(
                            targetDraft: composedClarification.targetDraft,
                            backTranslation: composedClarification.backTranslation,
                            selectedCount: selectedFindingIds.count,
                            totalCount: report.findings.count,
                            replyLanguage: replyTargetLanguage,
                            localeCode: uiLocaleCode,
                            showBackTranslation: $showBackTranslation,
                            onSelectAll: {
                                selectedFindingIds = Set(report.findings.map(\.id))
                            },
                            onClearSelection: {
                                selectedFindingIds.removeAll()
                            }
                        )
                    }
                }
                .padding(PlumeMetrics.space5)
            }
        }
    }

    private func emptyStateCard(icon: String, title: String, subtitle: String) -> some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: icon)
                    .font(.system(size: 24))
                    .foregroundStyle(palette.inkTertiary)
                Text(title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(subtitle)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, PlumeMetrics.space4)
        }
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let feedbackMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentSuccess)
                    Text(feedbackMessage)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                }
            } else {
                Text(
                    lf(
                        "fact_drift.footer.candidate_hint",
                        Int64(preScan.currencyShifts),
                        Int64(preScan.dateShifts),
                        Int64(preScan.percentageShifts)
                    )
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let report {
                PlumeSubtlePillButton(
                    title: l("fact_drift.action.copy_ledger"),
                    systemImage: "tablecells",
                    horizontalPadding: 10,
                    isDisabled: report.findings.isEmpty
                ) {
                    copyAuditLedger(report)
                }

                PlumeSubtlePillButton(
                    title: l("fact_drift.action.draft_reply"),
                    systemImage: "arrowshape.turn.up.left",
                    prominentTint: selectedFindingIds.isEmpty ? nil : palette.accentPrimary,
                    horizontalPadding: 11,
                    isDisabled: selectedFindingIds.isEmpty
                ) {
                    openClarificationInCompose(replyAll: false)
                }

                PlumeSubtlePillButton(
                    title: l("fact_drift.action.draft_reply_all"),
                    systemImage: "arrowshape.turn.up.left.2",
                    prominentTint: selectedFindingIds.isEmpty ? nil : palette.accentAi,
                    horizontalPadding: 11,
                    isDisabled: selectedFindingIds.isEmpty
                ) {
                    openClarificationInCompose(replyAll: true)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 10)
        .background(palette.surfaceCard)
    }

    // MARK: - Execution & Actions

    private func bootstrapAudit(forceLiveAi: Bool) {
        aiTask?.cancel()
        warningMessage = nil
        let key = currentCacheKey
        lastBootstrappedKey = key

        if !forceLiveAi, let cached = cache.report(forKey: key) {
            applyReport(cached)
            isAuditing = false
            return
        }

        if isDemoActive && !forceLiveAi {
            let demo = ThreadFactDriftAuditorEngine.demoReport(
                for: detail,
                threadMessages: store.threadMessages,
                scope: scope,
                outputLocaleCode: outputLocaleCode,
                replyTargetLanguage: replyTargetLanguage
            )
            cache.store(demo, forKey: key)
            applyReport(demo)
            isAuditing = false
            return
        }

        hydratedBodies[detail.summary.id] = detail.textBody
        let localBaseline = ThreadFactDriftAuditorEngine.buildLocalFallbackReport(
            detail: detail,
            threadMessages: store.threadMessages,
            messageBodiesById: hydratedBodies,
            scope: scope,
            outputLocaleCode: outputLocaleCode,
            replyTargetLanguage: replyTargetLanguage
        )

        if !isAiEnabled || isCloudBlockedByPrivacy {
            let fallback = isDemoActive
                ? ThreadFactDriftAuditorEngine.demoReport(
                    for: detail,
                    threadMessages: store.threadMessages,
                    scope: scope,
                    outputLocaleCode: outputLocaleCode,
                    replyTargetLanguage: replyTargetLanguage
                )
                : localBaseline
            cache.store(fallback, forKey: key)
            applyReport(fallback)
            isAuditing = false
            return
        }

        if report == nil {
            applyReport(localBaseline)
        }
        runLiveAiAudit(cacheKey: key, fallback: localBaseline)
    }

    private func runLiveAiAudit(cacheKey: String, fallback: ThreadFactDriftReport) {
        let activeDetail = detail
        let threadList = store.threadMessages
        let chosenScope = scope
        let outLocale = outputLocaleCode
        let replyLang = replyTargetLanguage
        let uiLocale = uiLocaleCode
        let aiOutLang = outputLanguage.aiLanguageCode
        let demoOn = isDemoActive
        let client = store.client

        isAuditing = true
        aiTask = Task {
            // Hydrate thread message bodies before prompting when auditing full thread.
            var bodies = hydratedBodies
            if chosenScope == .fullThread {
                let ordered = ThreadTimelineHelper.orderedChronologically(
                    threadList.isEmpty ? [activeDetail.summary] : threadList
                )
                for msg in ordered.suffix(ThreadFactDriftAuditorEngine.maxThreadMessages) where bodies[msg.id] == nil {
                    if Task.isCancelled { return }
                    if let msgDetail = try? await client.readMessage(id: msg.id, allowRemote: false) {
                        bodies[msg.id] = msgDetail.textBody
                    }
                }
            }
            guard !Task.isCancelled else { return }
            hydratedBodies = bodies

            let promptPair = ThreadFactDriftAuditorEngine.buildAuditPrompts(
                detail: activeDetail,
                threadMessages: threadList,
                messageBodiesById: bodies,
                scope: chosenScope,
                outputLocaleCode: outLocale,
                replyTargetLanguage: replyLang.aiLanguageCode
            )
            let msgCount = chosenScope == .singleMessage ? 1 : max(1, threadList.count)

            do {
                let res = try await client.aiCompleteText(
                    system: promptPair.system,
                    prompt: promptPair.prompt,
                    scenario: "analysis",
                    outputLanguage: aiOutLang,
                    responseFormat: "json"
                )
                guard !Task.isCancelled else { return }

                if let parsed = ThreadFactDriftAuditorEngine.parseAiResponse(
                    res.text,
                    fallbackScope: chosenScope,
                    outputLocaleCode: outLocale,
                    replyTargetLanguage: replyLang.rawValue,
                    messageCount: msgCount
                ) {
                    cache.store(parsed, forKey: cacheKey)
                    applyReport(parsed)
                    isAuditing = false
                } else {
                    handleAiFailure(
                        message: "Invalid JSON",
                        fallback: fallback,
                        demoOn: demoOn,
                        cacheKey: cacheKey,
                        uiLocale: uiLocale
                    )
                }
            } catch {
                guard !Task.isCancelled else { return }
                handleAiFailure(
                    message: error.localizedDescription,
                    fallback: fallback,
                    demoOn: demoOn,
                    cacheKey: cacheKey,
                    uiLocale: uiLocale
                )
            }
        }
    }

    private func handleAiFailure(
        message: String,
        fallback: ThreadFactDriftReport,
        demoOn: Bool,
        cacheKey: String,
        uiLocale: String
    ) {
        let effective = demoOn
            ? ThreadFactDriftAuditorEngine.demoReport(
                for: detail,
                threadMessages: store.threadMessages,
                scope: scope,
                outputLocaleCode: outputLocaleCode,
                replyTargetLanguage: replyTargetLanguage
            )
            : fallback
        cache.store(effective, forKey: cacheKey)
        applyReport(effective)
        isAuditing = false
        if !demoOn {
            warningMessage = ThreadFactDriftAuditorL10n.format("fact_drift.error.ai_failed", localeCode: uiLocale, message)
        }
    }

    private func applyReport(_ newReport: ThreadFactDriftReport) {
        report = newReport
        selectedFindingIds = Set(newReport.findings.map(\.id))
    }

    private func toggleSelection(_ id: String) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if selectedFindingIds.contains(id) {
                selectedFindingIds.remove(id)
            } else {
                selectedFindingIds.insert(id)
            }
        }
    }

    private func copyAuditLedger(_ report: ThreadFactDriftReport) {
        let markdown = ThreadFactDriftAuditorEngine.formatMarkdownLedger(
            from: report,
            detail: detail,
            localeCode: uiLocaleCode
        )
        let msg = l("fact_drift.toast.copied_ledger")
        store.copyWithToast(value: markdown, label: msg)
        showFeedback(msg)
    }

    private func openClarificationInCompose(replyAll: Bool) {
        let draft = composedClarification.targetDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draft.isEmpty else { return }
        store.prepareReply(detail: detail, replyAll: replyAll)
        store.composeState.body = ReplyTemplateRenderer.insertRendered(
            draft,
            into: store.composeState.body
        )
        store.composeState.suggestedTranslateLanguage = replyTargetLanguage
        store.showActionToast(l("fact_drift.toast.opened_compose"))
        dismiss()
        onOpenCompose()
    }

    private func showFeedback(_ text: String) {
        feedbackResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            feedbackMessage = text
        }
        feedbackResetTask = Task {
            try? await Task.sleep(for: .seconds(3.0))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                feedbackMessage = nil
            }
        }
    }
}
