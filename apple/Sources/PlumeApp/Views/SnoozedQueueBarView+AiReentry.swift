import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import PlumeTriageUI
import SwiftUI

extension SnoozedQueueBarView {
    var aiQueueAuditFingerprint: String {
        let msgs = snoozedMessages.prefix(24).map { "\($0.id)|\($0.snoozeUntilTs ?? 0)|\($0.subject)" }.joined(separator: ",")
        return "\(msgs)|\(localeCode)|\(store.settings.ai.enabled)|\(store.isDemoMode || store.launchDemoMode)"
    }

    var aiReentryTriggerPill: some View {
        let driftCount = queueAuditResult?.driftRiskCount ?? 0
        let hasDrift = driftCount > 0
        let tint = hasDrift ? palette.accentWarning : palette.accentAi
        let soft = hasDrift ? palette.accentWarningSoft : palette.accentAiSoft

        return HStack(spacing: 3) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAiDrawer.toggle()
                }
                if showAiDrawer && queueAuditResult == nil {
                    triggerQueueAudit(forceRefresh: false)
                }
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: hasDrift ? "exclamationmark.triangle.fill" : "sparkles")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(SnoozedAiReentryL10n.string("snoozed_ai.trigger.title", localeCode: localeCode))
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                    if hasDrift {
                        Text(SnoozedAiReentryL10n.format("snoozed_ai.trigger.drift_badge", localeCode: localeCode, Int64(driftCount)))
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .padding(.horizontal, 4.5)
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
            .help(SnoozedAiReentryL10n.string("snoozed_ai.trigger.help", localeCode: localeCode))
            .accessibilityLabel(SnoozedAiReentryL10n.string("snoozed_ai.trigger.help", localeCode: localeCode))
        }
    }

    var aiReentryDrawerSection: some View {
        SnoozedAiReentryDrawerView(
            audit: queueAuditResult,
            isLoading: isAuditingQueue,
            localeCode: localeCode,
            onRefresh: {
                triggerQueueAudit(forceRefresh: true)
            },
            onOpenStudio: { preferredId in
                studioInitialMessageId = preferredId ?? selectedMessage?.id ?? snoozedMessages.first?.id
                showAiStudioSheet = true
            },
            onWakeNow: { messageId in
                if let msg = snoozedMessages.first(where: { $0.id == messageId }) {
                    onWakeNow(msg)
                }
            },
            onApplySuggestedWake: { messageId, targetDate in
                if let msg = snoozedMessages.first(where: { $0.id == messageId }) {
                    Task { await store.snoozeMessage(msg, until: targetDate) }
                }
            },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            }
        )
    }

    var aiReentryStudioSheet: some View {
        SnoozedAiReentrySheetView(
            store: store,
            snoozedMessages: snoozedMessages,
            initialSelectedMessageId: studioInitialMessageId ?? selectedMessage?.id ?? snoozedMessages.first?.id,
            onOpenComposeDraft: { msg, subject, body, targetLanguage, wakeAfterOpen in
                onOpenComposeDraft(msg, subject, body, targetLanguage, wakeAfterOpen)
            },
            onWakeNow: { msg in
                onWakeNow(msg)
            },
            onApplySuggestedWake: { msg, targetDate in
                Task { await store.snoozeMessage(msg, until: targetDate) }
            }
        )
        .environment(\.plumePalette, palette)
    }

    func triggerQueueAudit(forceRefresh: Bool) {
        queueAuditTask?.cancel()
        queueAuditTask = Task { @MainActor in
            await runLightweightQueueAudit(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    private func runLightweightQueueAudit(forceRefresh: Bool) async {
        guard !snoozedMessages.isEmpty else {
            queueAuditResult = nil
            return
        }

        isAuditingQueue = true
        defer { isAuditingQueue = false }

        let isDemoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        let isAiLive = !isDemoActive && store.settings.ai.enabled

        store.configureTranslationGlossaryForCurrentMode()
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let cacheKey = SnoozedAiReentryEngine.auditCacheKey(
            messages: snoozedMessages,
            localeCode: localeCode,
            glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint
        )

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = SnoozedAiReentryEngine.decodeEnvelope(cachedJson, as: SnoozedAiQueueAuditResult.self) {
            guard !Task.isCancelled else { return }
            queueAuditResult = cached
            return
        }

        if isAiLive, let anchorId = snoozedMessages.first?.id {
            let prompt = SnoozedAiReentryEngine.buildAuditPrompt(
                messages: snoozedMessages,
                bodiesById: [:],
                uiLocale: localeCode,
                glossaryEntries: glossaryEntries
            )
            let targetLang = SnoozedAiReentryEngine.nativeUiLanguage(for: localeCode)
            let glossaryParams = SnoozedAiReentryEngine.glossaryParams(from: glossaryEntries)
            if let rawText = await fetchLiveQueueAuditRaw(
                anchorId: anchorId,
                prompt: prompt,
                targetLanguage: targetLang.aiLanguageCode,
                glossaryParams: glossaryParams
            ), !Task.isCancelled {
                let parsed = SnoozedAiReentryEngine.parseAuditResponse(
                    rawText: rawText,
                    messages: snoozedMessages,
                    bodiesById: [:],
                    localeCode: localeCode,
                    glossaryCount: glossaryEntries.count
                )
                queueAuditResult = parsed
                if let encoded = SnoozedAiReentryEngine.encodeEnvelope(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            }
        }

        guard !Task.isCancelled else { return }
        queueAuditResult = SnoozedAiReentryEngine.auditQueueLocal(
            messages: snoozedMessages,
            bodiesById: [:],
            localeCode: localeCode,
            glossaryCount: glossaryEntries.count,
            isDemo: isDemoActive
        )
    }

    private func fetchLiveQueueAuditRaw(
        anchorId: String,
        prompt: String,
        targetLanguage: String,
        glossaryParams: [TranslationGlossaryParam]
    ) async -> String? {
        if let res = try? await store.client.aiDraftReply(
            messageId: anchorId,
            instruction: prompt,
            outputLanguage: targetLanguage
        ) {
            return res.body
        }
        if let res = try? await store.client.aiCompleteText(
            system: "Snoozed Queue Audit",
            prompt: prompt,
            scenario: "analysis",
            outputLanguage: targetLanguage,
            responseFormat: "json",
            glossary: glossaryParams
        ) {
            return res.text
        }
        return nil
    }
}

extension MessageListView {
    func openSnoozedAiCompose(
        _ msg: MessageSummary,
        subject: String,
        body: String,
        targetLanguage: TranslationTargetLanguage?,
        wakeAfterOpen: Bool
    ) {
        store.cancelActiveDraftStream()
        let ownAddresses = Set(
            store.accounts.map { $0.email.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )
        let senderLower = msg.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let recipientAddress: String = {
            if ownAddresses.contains(senderLower),
               let external = msg.to.first(where: {
                   !ownAddresses.contains($0.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
               }) {
                return external.address
            }
            return msg.from.address
        }()

        let accountId = store.accounts.contains(where: { $0.id == msg.accountId })
            ? msg.accountId
            : store.preferredAccountId
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: body,
            signature: store.signatureForAccount(id: accountId, context: .reply)
        )
        store.composeState = ComposeDraftState(
            accountId: accountId,
            to: recipientAddress,
            cc: "",
            bcc: "",
            subject: subject,
            body: bodyWithSignature,
            inReplyTo: msg.messageIdHeader,
            references: msg.messageIdHeader.map { [$0] } ?? [],
            suggestedTranslateLanguage: targetLanguage
        )
        store.lastComposeError = nil
        openWindow(id: "compose")

        if wakeAfterOpen {
            Task { await store.unsnoozeMessage(msg) }
        }
    }
}
