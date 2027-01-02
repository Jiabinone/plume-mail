import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import PlumeTriageKit
import PlumeTriageUI
import SwiftUI

// MARK: - SentReplyRadarBarView AI Strategist Wiring

extension SentReplyRadarBarView {
    var aiPortfolioFingerprint: String {
        let msgs = allSentMessages.prefix(24).map { "\($0.id)|\($0.dateTs)|\($0.followUpAtTs ?? 0)" }.joined(separator: ",")
        let counts = threadCounts.sorted(by: { $0.key < $1.key }).prefix(24).map { "\($0.key):\($0.value)" }.joined(separator: ",")
        let aiEnabled = store?.settings.ai.enabled ?? false
        let isDemo = (store?.isDemoMode ?? false) || (store?.launchDemoMode ?? false)
        return "\(msgs)|\(counts)|\(localeCode)|\(aiEnabled)|\(isDemo)"
    }

    @ViewBuilder
    var aiStrategistTriggerButton: some View {
        if store != nil {
            let highCount = aiPortfolioReport?.highOrCriticalCount ?? summary.overdue
            let hasRisk = highCount > 0
            let tint = hasRisk ? palette.accentWarning : palette.accentAi
            let soft = hasRisk ? palette.accentWarningSoft : palette.accentAiSoft

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAiStrategistDrawer.toggle()
                }
                if showAiStrategistDrawer && aiPortfolioReport == nil {
                    triggerAiPortfolioAudit(forceRefresh: false)
                }
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: hasRisk ? "exclamationmark.triangle.fill" : "sparkles")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(SentReplyAiStrategistL10n.string("sent_ai.trigger.title", localeCode: localeCode))
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                    if hasRisk {
                        Text(SentReplyAiStrategistL10n.format("sent_ai.trigger.risk_badge", localeCode: localeCode, Int64(highCount)))
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .padding(.horizontal, 4)
                            .padding(.vertical, 0.5)
                            .background(Capsule().fill(palette.surfaceCardElevated))
                            .lineLimit(1)
                    }
                }
                .foregroundStyle(tint)
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(soft))
                .overlay(Capsule().strokeBorder(tint.opacity(palette.isDark ? 0.40 : 0.28), lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .help(SentReplyAiStrategistL10n.string("sent_ai.trigger.help", localeCode: localeCode))
            .accessibilityLabel(SentReplyAiStrategistL10n.string("sent_ai.trigger.help", localeCode: localeCode))
        }
    }

    @ViewBuilder
    var aiStrategistDrawerSection: some View {
        if showAiStrategistDrawer {
            SentReplyAiStrategistDrawerView(
                report: aiPortfolioReport,
                isLoading: isAuditingAiPortfolio,
                localeCode: localeCode,
                onRefresh: {
                    triggerAiPortfolioAudit(forceRefresh: true)
                },
                onOpenStudio: { preferredId in
                    if let preferredId,
                       let match = allSentMessages.first(where: { $0.id == preferredId }) {
                        aiNudgeFocusMessage = match
                    } else {
                        aiNudgeFocusMessage = selectedMessage
                    }
                    showAiNudgeSheet = true
                },
                onCollapse: {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showAiStrategistDrawer = false
                    }
                }
            )
        }
    }

    @ViewBuilder
    var aiNudgeSheetContent: some View {
        if let store {
            SentReplyAiNudgeSheetView(
                store: store,
                sentMessages: allSentMessages,
                threadCounts: threadCounts,
                initialMessage: aiNudgeFocusMessage ?? selectedMessage,
                initialPortfolioReport: aiPortfolioReport,
                preferredLanguageResolver: preferredLanguageResolver,
                onOpenDraft: { draft in
                    if let onOpenAiNudgeDraft {
                        onOpenAiNudgeDraft(draft)
                    } else if let targetMsg = aiNudgeFocusMessage ?? selectedMessage {
                        onNudge(targetMsg)
                    }
                },
                onTrack3Days: { msg in
                    onTrack3Days(msg)
                }
            )
            .environment(\.plumePalette, palette)
        }
    }

    func triggerAiPortfolioAudit(forceRefresh: Bool) {
        aiAuditTask?.cancel()
        aiAuditTask = Task { @MainActor in
            await runAiPortfolioAudit(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    private func runAiPortfolioAudit(forceRefresh: Bool) async {
        guard let store else { return }
        let isDemoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        let isAiLive = !isDemoActive && store.settings.ai.enabled

        store.configureTranslationGlossaryForCurrentMode()
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint

        if isDemoActive {
            aiPortfolioReport = SentReplyAiStrategistEngine.demoPortfolioReport(
                messages: allSentMessages,
                threadCounts: threadCounts,
                localeCode: localeCode,
                glossaryCount: glossaryCount
            )
            return
        }

        isAuditingAiPortfolio = true
        defer { isAuditingAiPortfolio = false }

        let ownAddresses = Set(
            store.accounts.map { $0.email.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )
        var hintsByAddr: [String: String] = [:]
        if let preferredLanguageResolver {
            for msg in allSentMessages {
                let recipient = SentReplyAiStrategistEngine.resolveRecipient(for: msg, ownAddresses: ownAddresses)
                if let hint = preferredLanguageResolver(recipient.address) {
                    hintsByAddr[recipient.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = hint
                }
            }
        }

        let baseline = SentReplyAiStrategistEngine.analyzePortfolioLocally(
            messages: allSentMessages,
            threadCounts: threadCounts,
            preferredLanguagesByAddress: hintsByAddr,
            localeCode: localeCode,
            glossaryCount: glossaryCount,
            isDemo: false
        )

        guard !baseline.assessments.isEmpty else {
            aiPortfolioReport = baseline
            return
        }

        let targetIds = baseline.assessments.prefix(12).map(\.messageId)
        let cacheKey = SentReplyAiStrategistEngine.cacheKey(parts: [
            "portfolio",
            targetIds.joined(separator: ","),
            SentReplyAiStrategistL10n.resolvedLocaleCode(from: localeCode),
            glossaryFp
        ])

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = SentReplyAiStrategistEngine.decodeCache(cachedJson, as: SentReplyPortfolioReport.self) {
            guard !Task.isCancelled else { return }
            cached.fromCache = true
            aiPortfolioReport = cached
            return
        }

        aiPortfolioReport = baseline

        guard isAiLive, store.isConnected else { return }

        let outputLang = TranslationTargetLanguage.from(code: localeCode).aiLanguageCode
        if let batch = try? await store.client.aiBatchAnalyze(
            messageIds: targetIds,
            mode: "triage",
            outputLanguage: outputLang,
            uiLocale: SentReplyAiStrategistL10n.resolvedLocaleCode(from: localeCode),
            forceRefresh: forceRefresh
        ), !Task.isCancelled {
            let merged = SentReplyAiStrategistEngine.mergeLivePortfolioBatchResult(
                batch,
                baseline: baseline,
                localeCode: localeCode
            )
            aiPortfolioReport = merged
            if let encoded = SentReplyAiStrategistEngine.encodeCache(merged, isDemo: false, usedLiveAi: merged.usedLiveAi) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        }
    }
}

// MARK: - MessageListView Language Hint & Compose Open Helpers

extension MessageListView {
    func sentLanguageHint(for recipientAddress: String) -> String? {
        let profileStore = SenderLanguageProfileStore.shared
        profileStore.configureDemoModeIfNeeded(
            isDemo: store.isDemoMode || store.launchDemoMode,
            localeCode: store.effectiveLocaleCode
        )
        let profile = profileStore.profile(for: recipientAddress)
        return profile.preferredReplyLanguage ?? profile.preferredTranslationTarget
    }

    func openSentAiNudgeDraft(_ draft: SentNudgeDraft) {
        store.cancelActiveDraftStream()
        let selectedSent = displayedMessages.first(where: { store.selectedMessageIds.contains($0.id) })
            ?? store.selectedMessages.first
        let matchedByHeader = draft.inReplyTo.flatMap { header in
            store.messages.first(where: { $0.messageIdHeader == header })
        }
        let sourceMsg = matchedByHeader ?? selectedSent
        let accountId = sourceMsg.flatMap { msg in
            store.accounts.contains(where: { $0.id == msg.accountId }) ? msg.accountId : nil
        } ?? store.preferredAccountId

        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: draft.body,
            signature: store.signatureForAccount(id: accountId, context: .reply)
        )
        store.composeState = ComposeDraftState(
            accountId: accountId,
            to: draft.recipientAddress,
            cc: "",
            bcc: "",
            subject: draft.subject,
            body: bodyWithSignature,
            inReplyTo: draft.inReplyTo,
            references: draft.inReplyTo.map { [$0] } ?? []
        )
        store.lastComposeError = nil
        openWindow(id: "compose")
    }
}
