import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeAttachmentsUI
import PlumeClient
import PlumeModels
import SwiftUI

extension AttachmentsHubDetailView {
    @ViewBuilder
    func attachmentSafetyAiDrawer(
        item: IndexedAttachmentItem,
        safetyReport: AttachmentSafetyReport
    ) -> some View {
        AttachmentSafetyAiDrawerView(
            item: item,
            safetyReport: safetyReport,
            aiReport: safetyAiReports[item.id],
            isLoading: safetyAiLoadingIds.contains(item.id),
            errorMessage: safetyAiErrors[item.id],
            localeCode: store.effectiveLocaleCode,
            isDemoActive: store.isDemoMode || store.launchDemoMode,
            isAiLive: store.settings.ai.enabled,
            onRunForensics: {
                Task { await runAttachmentSafetyAi(item: item, safetyReport: safetyReport) }
            },
            onOpenStudio: { tab in
                safetyAiStudioTarget = AttachmentSafetyAiLaunchTarget(
                    item: item,
                    safetyReport: safetyReport,
                    initialTab: tab
                )
            }
        )
    }

    func attachmentSafetyAiStudioSheet(_ target: AttachmentSafetyAiLaunchTarget) -> some View {
        AttachmentSafetyAiStudioSheetView(
            store: store,
            item: target.item,
            safetyReport: target.safetyReport,
            initialTab: target.initialTab,
            initialReport: safetyAiReports[target.item.id],
            onReportGenerated: { generated in
                safetyAiReports[target.item.id] = generated
                safetyAiErrors[target.item.id] = nil
            },
            onOpenCompose: { recipient, subject, body, suggestedLanguage in
                openSafetyAiComposeDraft(
                    recipient: recipient,
                    subject: subject,
                    body: body,
                    suggestedLanguage: suggestedLanguage
                )
            }
        )
    }

    func runAttachmentSafetyAi(
        item: IndexedAttachmentItem,
        safetyReport: AttachmentSafetyReport,
        targetLanguage: TranslationTargetLanguage? = nil,
        tone: AttachmentVerificationTone = .politePartner
    ) async {
        guard !safetyAiLoadingIds.contains(item.id) else { return }
        safetyAiLoadingIds.insert(item.id)
        safetyAiErrors[item.id] = nil
        defer { safetyAiLoadingIds.remove(item.id) }

        let extractedPreview = store.attachmentContentRecord(for: item.id)?.extractedText
        let resolvedLanguage = targetLanguage ?? AttachmentSafetyAiEngine.detectPreferredSenderLanguage(
            for: item,
            fallbackLocaleCode: store.effectiveLocaleCode
        )
        let input = AttachmentSafetyAiInput(
            item: item,
            safetyReport: safetyReport,
            extractedTextPreview: extractedPreview,
            targetLanguage: resolvedLanguage,
            verificationTone: tone
        )
        let client = store.client
        let localeCode = store.effectiveLocaleCode
        let isDemo = store.isDemoMode || store.launchDemoMode
        let aiEnabled = store.settings.ai.enabled

        let report = await AttachmentSafetyAiEngine.analyzeSafety(
            input: input,
            localeCode: localeCode,
            completeText: { system, prompt, scenario, outputLanguage, responseFormat in
                try await client.aiCompleteText(
                    system: system,
                    prompt: prompt,
                    scenario: scenario,
                    outputLanguage: outputLanguage,
                    responseFormat: responseFormat
                )
            },
            isDemo: isDemo,
            aiEnabled: aiEnabled
        )
        safetyAiReports[item.id] = report
    }

    func openSafetyAiComposeDraft(
        recipient: String,
        subject: String,
        body: String,
        suggestedLanguage: TranslationTargetLanguage?
    ) {
        let trimmedRecipient = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        let pastePayload = trimmedRecipient.isEmpty
            ? "Subject: \(subject)\n\n\(body)"
            : "To: \(trimmedRecipient)\nSubject: \(subject)\n\n\(body)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(pastePayload, forType: .string)

        store.prepareNewCompose()
        let acctId = store.composeState.accountId.isEmpty
            ? (store.accounts.first?.id ?? "")
            : store.composeState.accountId
        store.composeState.to = trimmedRecipient
        store.composeState.subject = subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: body,
            signature: store.signatureForAccount(id: acctId, context: .reply)
        )
        store.composeState.suggestedTranslateLanguage = suggestedLanguage
        store.lastComposeError = nil
        openWindow(id: "compose")
    }
}
