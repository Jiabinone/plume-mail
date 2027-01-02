import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

// MARK: - Settings General Card AI Extensions

extension NotificationRulesSettingsCard {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    func aiT(_ key: String) -> String {
        NotificationRulesAiL10n.string(key, localeCode: locale)
    }

    func aiTF(_ key: String, _ args: CVarArg...) -> String {
        NotificationRulesAiL10n.format(key, localeCode: locale, arguments: args)
    }

    var currentCardAuditReport: NotificationAiAuditReport {
        aiAuditReport ?? NotificationRulesAiEngine.auditLocally(
            config: rulesStore.config,
            accounts: store.accounts,
            localeCode: locale,
            isDemoFallback: isDemoActive
        )
    }

    var aiCardHeaderAccessory: some View {
        let report = currentCardAuditReport
        let fg = aiSeverityColor(report.overallSeverity)
        let bg = aiSeverityBg(report.overallSeverity)

        return HStack(spacing: 6) {
            Button {
                toggleCardAiDrawer()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(aiTF("notif_ai.entry.calm_pill", Int64(report.calmScore)))
                        .lineLimit(1)
                    Image(systemName: showAiDrawer ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                }
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(showAiDrawer ? palette.inkOnAccent : fg)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule(style: .continuous).fill(showAiDrawer ? palette.accentAi : bg))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder((showAiDrawer ? palette.accentAi : fg).opacity(0.26), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .help(aiT("notif_ai.entry.auditor_help"))

            Button {
                aiSheetInitialTab = .compiler
                showAiArchitectSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(aiT("notif_ai.entry.architect_button"))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentAi)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .help(aiT("notif_ai.entry.architect_help"))
        }
    }

    var aiCardDrawerSection: some View {
        NotificationRulesAiDrawerView(
            localeCode: locale,
            isDemoActive: isDemoActive,
            isAiEnabled: store.settings.ai.enabled,
            report: currentCardAuditReport,
            isLoading: isRunningAiAudit,
            errorMessage: aiAuditError,
            feedbackMessage: aiPatchFeedback,
            canUndoPatch: lastUndoConfigSnapshot != nil,
            onRefresh: { scheduleCardAiAudit(forceRefresh: true) },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            },
            onOpenArchitect: {
                aiSheetInitialTab = currentCardAuditReport.findings.isEmpty ? .compiler : .auditor
                showAiArchitectSheet = true
            },
            onApplyPatch: { patch in
                applyCardSafePatch(patch)
            },
            onUndoPatch: {
                undoCardSafePatch()
            },
            onDismissFeedback: {
                aiPatchFeedback = nil
                lastUndoConfigSnapshot = nil
            },
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
            }
        )
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }

    var aiCardArchitectSheetContent: some View {
        NotificationRulesAiArchitectSheetView(
            store: store,
            rulesStore: rulesStore,
            localeCode: locale,
            isDemoActive: isDemoActive,
            initialTab: aiSheetInitialTab,
            initialAuditReport: currentCardAuditReport,
            onAuditUpdated: { updated in
                aiAuditReport = updated
            },
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
            }
        )
    }

    func toggleCardAiDrawer() {
        let opening = !showAiDrawer
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiDrawer = opening
        }
        if opening {
            scheduleCardAiAudit(forceRefresh: false)
        }
    }

    func refreshCardLocalAudit() {
        aiAuditReport = NotificationRulesAiEngine.auditLocally(
            config: rulesStore.config,
            accounts: store.accounts,
            localeCode: locale,
            isDemoFallback: isDemoActive
        )
    }

    func scheduleCardAiAudit(forceRefresh: Bool) {
        aiAuditTask?.cancel()
        aiAuditTask = Task {
            await runCardAiAudit(forceRefresh: forceRefresh)
        }
    }

    func runCardAiAudit(forceRefresh: Bool) async {
        aiAuditError = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)
        let local = NotificationRulesAiEngine.auditLocally(
            config: rulesStore.config,
            accounts: store.accounts,
            localeCode: locale,
            isDemoFallback: isDemoActive
        )
        aiAuditReport = local

        guard !isDemoActive, store.settings.ai.enabled else { return }

        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let cacheKey = NotificationRulesAiEngine.auditCacheKey(
            config: rulesStore.config,
            accounts: store.accounts,
            glossaryFingerprint: glossaryFp,
            outputLocale: locale
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = NotificationRulesAiEngine.decodeCache(NotificationAiAuditReport.self, from: cachedJson) {
            cached.fromCache = true
            aiAuditReport = cached
            return
        }

        guard !Task.isCancelled else { return }
        isRunningAiAudit = true
        defer { isRunningAiAudit = false }

        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let prompt = NotificationRulesAiEngine.buildAuditPrompt(
            config: rulesStore.config,
            accounts: store.accounts,
            localReport: local,
            glossary: glossaryParams,
            outputLocale: locale
        )
        let targetLang = NotificationRulesAiL10n.isChineseLocale(locale) ? "zh-CN" : "en"

        do {
            let res = try await store.client.aiCompleteText(
                system: "Plume Notification Hygiene Audit",
                prompt: prompt,
                scenario: "analysis",
                outputLanguage: targetLang,
                responseFormat: "json",
                glossary: glossaryParams
            )
            guard !Task.isCancelled else { return }
            if let enhanced = NotificationRulesAiEngine.parseAuditEnhancement(res.text, baseReport: local) {
                aiAuditReport = enhanced
                if let encoded = NotificationRulesAiEngine.encodeCache(enhanced) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiAuditError = error.localizedDescription
        }
    }

    func applyCardSafePatch(_ patch: NotificationAiPatchAction) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            lastUndoConfigSnapshot = rulesStore.config
            rulesStore.config = patch.apply(to: rulesStore.config)
            refreshCardLocalAudit()
            aiPatchFeedback = aiTF("notif_ai.drawer.patch_applied", patch.localizedTitle(localeCode: locale))
        }
    }

    func undoCardSafePatch() {
        guard let snapshot = lastUndoConfigSnapshot else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            rulesStore.config = snapshot
            lastUndoConfigSnapshot = nil
            refreshCardLocalAudit()
            aiPatchFeedback = aiT("notif_ai.drawer.patch_undone")
        }
    }

    private func aiSeverityColor(_ severity: NotificationAiRiskSeverity) -> Color {
        switch severity {
        case .calm: palette.accentSuccess
        case .caution: palette.accentWarning
        case .noisyOrLeaky: palette.accentDanger
        }
    }

    private func aiSeverityBg(_ severity: NotificationAiRiskSeverity) -> Color {
        switch severity {
        case .calm: palette.accentSuccessSoft
        case .caution: palette.accentWarningSoft
        case .noisyOrLeaky: palette.accentDangerSoft
        }
    }
}

// MARK: - Notification Rules Studio Sheet AI & Live Simulator Extensions

extension NotificationRulesStudioSheetView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    func aiT(_ key: String) -> String {
        NotificationRulesAiL10n.string(key, localeCode: locale)
    }

    func aiTF(_ key: String, _ args: CVarArg...) -> String {
        NotificationRulesAiL10n.format(key, localeCode: locale, arguments: args)
    }

    var currentStudioAuditReport: NotificationAiAuditReport {
        studioAiAuditReport ?? NotificationRulesAiEngine.auditLocally(
            config: rulesStore.config,
            accounts: store.accounts,
            localeCode: locale,
            isDemoFallback: isDemoActive
        )
    }

    var studioAiHeaderControls: some View {
        let report = currentStudioAuditReport
        let fg = studioSeverityColor(report.overallSeverity)
        let bg = studioSeverityBg(report.overallSeverity)

        return HStack(spacing: 6) {
            Button {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showStudioAiDrawer.toggle()
                }
                if showStudioAiDrawer {
                    refreshStudioLocalAudit()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(aiTF("notif_ai.entry.calm_pill", Int64(report.calmScore)))
                        .lineLimit(1)
                }
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(showStudioAiDrawer ? palette.inkOnAccent : fg)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule(style: .continuous).fill(showStudioAiDrawer ? palette.accentAi : bg))
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .help(aiT("notif_ai.entry.auditor_help"))

            Button {
                studioAiInitialTab = .compiler
                showStudioAiArchitectSheet = true
            } label: {
                Label(aiT("notif_ai.entry.architect_button"), systemImage: "wand.and.stars")
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .help(aiT("notif_ai.entry.architect_help"))
        }
    }

    var studioAiDrawerSection: some View {
        NotificationRulesAiDrawerView(
            localeCode: locale,
            isDemoActive: isDemoActive,
            isAiEnabled: store.settings.ai.enabled,
            report: currentStudioAuditReport,
            isLoading: false,
            errorMessage: nil,
            feedbackMessage: studioAiPatchFeedback,
            canUndoPatch: studioUndoConfigSnapshot != nil,
            onRefresh: { refreshStudioLocalAudit() },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showStudioAiDrawer = false
                }
            },
            onOpenArchitect: {
                studioAiInitialTab = currentStudioAuditReport.findings.isEmpty ? .compiler : .auditor
                showStudioAiArchitectSheet = true
            },
            onApplyPatch: { patch in
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    studioUndoConfigSnapshot = rulesStore.config
                    rulesStore.config = patch.apply(to: rulesStore.config)
                    refreshStudioLocalAudit()
                    studioAiPatchFeedback = aiTF("notif_ai.drawer.patch_applied", patch.localizedTitle(localeCode: locale))
                }
            },
            onUndoPatch: {
                guard let snapshot = studioUndoConfigSnapshot else { return }
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    rulesStore.config = snapshot
                    studioUndoConfigSnapshot = nil
                    refreshStudioLocalAudit()
                    studioAiPatchFeedback = aiT("notif_ai.drawer.patch_undone")
                }
            },
            onDismissFeedback: {
                studioAiPatchFeedback = nil
                studioUndoConfigSnapshot = nil
            },
            onOpenAiSettings: {
                dismiss()
                store.selectedSettingsTab = .ai
            }
        )
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }

    var studioAiArchitectSheetContent: some View {
        NotificationRulesAiArchitectSheetView(
            store: store,
            rulesStore: rulesStore,
            localeCode: locale,
            isDemoActive: isDemoActive,
            initialTab: studioAiInitialTab,
            initialAuditReport: currentStudioAuditReport,
            onAuditUpdated: { updated in
                studioAiAuditReport = updated
            },
            onOpenAiSettings: {
                dismiss()
                store.selectedSettingsTab = .ai
            }
        )
    }

    func refreshStudioLocalAudit() {
        studioAiAuditReport = NotificationRulesAiEngine.auditLocally(
            config: rulesStore.config,
            accounts: store.accounts,
            localeCode: locale,
            isDemoFallback: isDemoActive
        )
    }

    var liveRuleSimulatorCard: some View {
        let simInput = NotificationEvalInput(
            accountId: simAccountId.isEmpty ? nil : simAccountId,
            senderAddress: simSenderAddress,
            senderName: simSenderAddress,
            subject: l("notif_rules.studio.preview_sample_subject"),
            snippet: l("notif_rules.studio.preview_sample_snippet"),
            category: simCategory,
            isVip: simIsVip,
            isOtp: simIsOtp,
            otpCode: simIsOtp ? "482910" : nil,
            localeCode: locale
        )
        let eval = NotificationRulesEngine.evaluate(
            config: rulesStore.config,
            input: simInput,
            focusDecision: .deliver
        )

        let statusStyle: (label: String, icon: String, fg: Color, bg: Color) = if !eval.shouldNotify {
            (l("notif_rules.studio.sim_result_suppressed"), "bell.slash.fill", palette.accentDanger, palette.accentDangerSoft)
        } else if eval.shouldPlaySound {
            (l("notif_rules.studio.sim_result_banner_sound"), "bell.badge.fill", palette.accentSuccess, palette.accentSuccessSoft)
        } else {
            (l("notif_rules.studio.sim_result_silent"), "bell.fill", palette.accentWarning, palette.accentWarningSoft)
        }

        return SettingsSectionCard(title: l("notif_rules.studio.simulator_header")) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("notif_rules.studio.sim_account"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $simAccountId) {
                    Text(l("notif_rules.studio.sim_any_account")).tag("")
                    ForEach(store.accounts) { account in
                        Text(account.displayName).tag(account.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity)

                Text(l("notif_rules.studio.sim_category"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $simCategory) {
                    ForEach(MailCategory.allCases) { cat in
                        Text(cat.localizedTitle(localeCode: locale)).tag(cat)
                    }
                }
                .labelsHidden()
                .frame(width: 140)
            }

            HStack(spacing: PlumeMetrics.space2) {
                Text(l("notif_rules.studio.sim_sender"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                TextField("sender@domain.com", text: $simSenderAddress)
                    .textFieldStyle(.roundedBorder)
                    .plumeFont(PlumeTypography.callout)

                Toggle(l("notif_rules.studio.sim_vip"), isOn: $simIsVip)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)

                Toggle(l("notif_rules.studio.sim_otp"), isOn: $simIsOtp)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)
            }

            HStack(spacing: PlumeMetrics.space2) {
                ForEach(["ceo@acme.io", "deals@promo.example", "ci@github.com"], id: \.self) { sample in
                    Button(sample) {
                        simSenderAddress = sample
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule(style: .continuous).fill(palette.surfaceSubtle))
                    .overlay(Capsule(style: .continuous).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                Spacer()
            }

            HStack(spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: 5) {
                    Image(systemName: statusStyle.icon)
                        .font(.system(size: 11, weight: .semibold))
                    Text(statusStyle.label)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(statusStyle.fg)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule(style: .continuous).fill(statusStyle.bg))

                Text(eval.localizedReasonSummary(localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }
            .padding(PlumeMetrics.space2 + 2)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )
        }
    }

    private func studioSeverityColor(_ severity: NotificationAiRiskSeverity) -> Color {
        switch severity {
        case .calm: palette.accentSuccess
        case .caution: palette.accentWarning
        case .noisyOrLeaky: palette.accentDanger
        }
    }

    private func studioSeverityBg(_ severity: NotificationAiRiskSeverity) -> Color {
        switch severity {
        case .calm: palette.accentSuccessSoft
        case .caution: palette.accentWarningSoft
        case .noisyOrLeaky: palette.accentDangerSoft
        }
    }
}

// MARK: - Wrapping Pill Layout

struct NotificationPillFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        var maxUsedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if rowWidth > 0 && rowWidth + horizontalSpacing + size.width > maxWidth {
                totalHeight += rowHeight + verticalSpacing
                maxUsedWidth = max(maxUsedWidth, rowWidth)
                rowWidth = size.width
                rowHeight = size.height
            } else {
                rowWidth = rowWidth == 0 ? size.width : rowWidth + horizontalSpacing + size.width
                rowHeight = max(rowHeight, size.height)
            }
        }
        totalHeight += rowHeight
        maxUsedWidth = max(maxUsedWidth, rowWidth)
        return CGSize(width: maxWidth.isFinite ? maxWidth : maxUsedWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
