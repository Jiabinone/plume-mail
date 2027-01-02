import Foundation
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import PlumeProductivityKit
import PlumeProductivityUI
import SwiftUI

extension QuickReplyBarView {
    // MARK: - Environment & Capabilities

    var isAiSmartChipsDemoMode: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var isAiSmartChipsAiEnabled: Bool {
        store.settings.ai.enabled
    }

    var isAiSmartChipsCloudBlockedByPrivacy: Bool {
        store.composeTranslateLocalOnly && isAiSmartChipsAiEnabled && !store.settings.ai.isLocalEndpoint
    }

    // MARK: - Smart Reply Strip & Studio Popover

    var aiEnhancedSmartReplyStrip: some View {
        let studioBinding = Binding(
            get: { aiChipsState.showStudioPopover },
            set: { newValue in
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    aiChipsState.showStudioPopover = newValue
                }
            }
        )

        return QuickReplySmartChipsView(
            chips: smartReplyChips,
            localeCode: store.effectiveLocaleCode,
            aiChips: aiChipsState.displayedChips,
            aiTargetLanguage: aiChipsState.activeChipSet?.targetLanguage,
            isLoadingAi: aiChipsState.isLoading,
            isStudioPresented: studioBinding,
            onSelect: { chip in
                insertSmartReplyChip(chip)
            },
            onSelectAiChip: { aiChip in
                insertAiSmartChip(aiChip)
            },
            onTriggerAiChips: {
                handleAiChipsTriggerTapped()
            },
            studioPopoverContent: {
                AnyView(
                    QuickReplyAiChipsPopoverView(
                        state: aiChipsState,
                        localeCode: store.effectiveLocaleCode,
                        isDemoMode: isAiSmartChipsDemoMode,
                        isAiEnabled: isAiSmartChipsAiEnabled,
                        onSelectTargetLanguage: { newLang in
                            selectAiChipsTargetLanguage(newLang)
                        },
                        onSelectStance: { newStance in
                            selectAiChipsStance(newStance)
                        },
                        onRegenerate: {
                            generateAiSmartChips(forceRefresh: true)
                        },
                        onInsertChip: { chip in
                            insertAiSmartChip(chip)
                        },
                        onExpandChipToCompose: { chip in
                            expandAiSmartChipToCompose(chip)
                        },
                        onDismiss: {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                aiChipsState.showStudioPopover = false
                            }
                        }
                    )
                )
            }
        )
        .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
    }

    // MARK: - Lifecycle & Sync

    func syncAiSmartChipsForCurrentMessage() {
        cancelAiSmartChipsTask()
        let isDemo = isAiSmartChipsDemoMode
        let locale = store.effectiveLocaleCode

        SenderLanguageProfileStore.shared.configureDemoModeIfNeeded(
            isDemo: isDemo,
            localeCode: locale
        )
        let senderProfile = SenderLanguageProfileStore.shared.profile(for: detail.summary.from.address)
        let detected = QuickReplyAiChipsEngine.detectReplyTargetLanguage(
            for: detail,
            senderProfileLanguage: senderProfile.resolvedReplyLanguage,
            uiLocale: locale
        )

        aiChipsState.reset(for: messageId, detectedLanguage: detected)
        _ = aiChipsState.restoreCachedIfAvailable(
            for: messageId,
            targetLanguage: detected,
            stance: aiChipsState.selectedStance
        )
    }

    func cancelAiSmartChipsTask() {
        aiChipsTask?.cancel()
        aiChipsTask = nil
        aiChipsState.activeRequestToken = nil
        aiChipsState.isLoading = false
    }

    // MARK: - Actions

    func handleAiChipsTriggerTapped() {
        let shouldOpen = !aiChipsState.showStudioPopover
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            aiChipsState.showStudioPopover = shouldOpen
        }
        if shouldOpen, !aiChipsState.hasAiChipsForCurrentSelection, !aiChipsState.isLoading {
            generateAiSmartChips(forceRefresh: false)
        }
    }

    func selectAiChipsTargetLanguage(_ targetLanguage: TranslationTargetLanguage) {
        guard aiChipsState.selectedTargetLanguage != targetLanguage else { return }
        cancelAiSmartChipsTask()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            aiChipsState.selectedTargetLanguage = targetLanguage
            aiChipsState.errorMessage = nil
        }
        generateAiSmartChips(forceRefresh: false)
    }

    func selectAiChipsStance(_ stance: QuickReplyAiStance) {
        guard aiChipsState.selectedStance != stance else { return }
        cancelAiSmartChipsTask()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            aiChipsState.selectedStance = stance
            aiChipsState.errorMessage = nil
        }
        generateAiSmartChips(forceRefresh: false)
    }

    func insertAiSmartChip(_ chip: QuickReplyAiChip) {
        let chipTarget = aiChipsState.activeChipSet?.targetLanguage ?? aiChipsState.selectedTargetLanguage
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            aiChipsState.showStudioPopover = false
            crossLangState.selectedTargetLanguage = chipTarget
        }
        draftBinding.wrappedValue = chip.replyBody
        expandAndFocus(consumeLaunchFlag: false)
    }

    func expandAiSmartChipToCompose(_ chip: QuickReplyAiChip) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            aiChipsState.showStudioPopover = false
        }
        onExpandToCompose(effectiveReplyAll, chip.replyBody)
    }

    // MARK: - AI Generation Orchestration

    func generateAiSmartChips(forceRefresh: Bool) {
        let locale = store.effectiveLocaleCode
        let targetMessageId = messageId
        let targetLang = aiChipsState.selectedTargetLanguage
        let detectedSource = aiChipsState.detectedSourceLanguage
        let stance = aiChipsState.selectedStance

        if SmartReplyChipEngine.shouldSuppress(detail: detail, selfEmail: selfEmail) {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                aiChipsState.isLoading = false
                aiChipsState.errorMessage = QuickReplyAiChipsL10n.string(
                    "ai_chips.error.suppressed",
                    localeCode: locale
                )
            }
            return
        }

        if !forceRefresh,
           aiChipsState.restoreCachedIfAvailable(
               for: targetMessageId,
               targetLanguage: targetLang,
               stance: stance
           ) {
            return
        }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: isAiSmartChipsDemoMode,
            localeCode: locale
        )

        if isAiSmartChipsCloudBlockedByPrivacy {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                aiChipsState.isLoading = false
                aiChipsState.isCloudBlockedByPrivacy = true
                aiChipsState.errorMessage = QuickReplyAiChipsL10n.string(
                    "ai_chips.error.local_only",
                    localeCode: locale
                )
            }
            return
        }

        if !isAiSmartChipsAiEnabled && !isAiSmartChipsDemoMode {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                aiChipsState.isLoading = false
                aiChipsState.errorMessage = QuickReplyAiChipsL10n.string(
                    "ai_chips.error.not_configured",
                    localeCode: locale
                )
            }
            return
        }

        if !isAiSmartChipsAiEnabled && isAiSmartChipsDemoMode {
            let demoSet = QuickReplyAiChipsEngine.makeDemoChipSet(
                detail: detail,
                detectedSource: detectedSource,
                targetLanguage: targetLang,
                stance: stance,
                uiLocale: locale
            )
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                aiChipsState.isLoading = false
                aiChipsState.errorMessage = nil
                aiChipsState.isCloudBlockedByPrivacy = false
                aiChipsState.store(demoSet)
            }
            return
        }

        cancelAiSmartChipsTask()
        let requestToken = UUID()
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let promptPair = QuickReplyAiChipsEngine.buildPrompt(
            detail: detail,
            targetLanguage: targetLang,
            stance: stance,
            uiLocale: locale,
            glossary: glossaryParams
        )
        let currentDetail = detail
        let isDemoFallbackAllowed = isAiSmartChipsDemoMode

        aiChipsState.activeRequestToken = requestToken
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            aiChipsState.isLoading = true
            aiChipsState.errorMessage = nil
            aiChipsState.isCloudBlockedByPrivacy = false
        }

        aiChipsTask = Task { @MainActor in
            do {
                let res = try await store.client.aiCompleteText(
                    system: promptPair.system,
                    prompt: promptPair.user,
                    scenario: "draft_reply",
                    outputLanguage: targetLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                guard !Task.isCancelled,
                      aiChipsState.activeRequestToken == requestToken,
                      store.selectedMessageId == targetMessageId else {
                    return
                }

                if let parsed = QuickReplyAiChipsEngine.parseResponse(
                    rawText: res.text,
                    messageId: targetMessageId,
                    detectedSource: detectedSource,
                    targetLanguage: targetLang,
                    stance: stance,
                    uiLocale: locale
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        aiChipsState.isLoading = false
                        aiChipsState.errorMessage = nil
                        aiChipsState.store(parsed)
                    }
                } else if isDemoFallbackAllowed {
                    let demoSet = QuickReplyAiChipsEngine.makeDemoChipSet(
                        detail: currentDetail,
                        detectedSource: detectedSource,
                        targetLanguage: targetLang,
                        stance: stance,
                        uiLocale: locale
                    )
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        aiChipsState.isLoading = false
                        aiChipsState.errorMessage = nil
                        aiChipsState.store(demoSet)
                    }
                } else {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        aiChipsState.isLoading = false
                        aiChipsState.errorMessage = QuickReplyAiChipsL10n.string(
                            "ai_chips.error.parse_failed",
                            localeCode: locale
                        )
                    }
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled,
                      aiChipsState.activeRequestToken == requestToken,
                      store.selectedMessageId == targetMessageId else {
                    return
                }
                if isDemoFallbackAllowed {
                    let demoSet = QuickReplyAiChipsEngine.makeDemoChipSet(
                        detail: currentDetail,
                        detectedSource: detectedSource,
                        targetLanguage: targetLang,
                        stance: stance,
                        uiLocale: locale
                    )
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        aiChipsState.isLoading = false
                        aiChipsState.errorMessage = nil
                        aiChipsState.store(demoSet)
                    }
                } else {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        aiChipsState.isLoading = false
                        aiChipsState.errorMessage = QuickReplyAiChipsL10n.format(
                            "ai_chips.error.failed",
                            localeCode: locale,
                            error.localizedDescription
                        )
                    }
                }
            }
        }
    }
}
