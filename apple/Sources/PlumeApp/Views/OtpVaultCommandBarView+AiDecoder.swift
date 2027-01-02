import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import PlumeTriageUI
import SwiftUI

extension OtpVaultCommandBarView {
    @ViewBuilder
    func aiSecurityDrawerSection(hero: OtpHeroItem?, now: Date) -> some View {
        if let store {
            let burstReport = OtpVaultAiDecoderEngine.analyzeBurstAnomalies(
                messages: messages,
                now: now,
                localeCode: localeCode
            )
            let focusMessage = hero?.message ?? messages.first
            let heroPreAssess: OtpVaultAiDecodeResult? = focusMessage.map { target in
                OtpVaultAiDecoderEngine.localPreAssess(
                    message: target,
                    body: target.snippet,
                    code: hero?.code ?? target.otpCode,
                    localeCode: localeCode,
                    glossaryCount: TranslationGlossaryStore.shared.enabledCount,
                    isDemo: isDemoMode
                )
            }

            OtpVaultAiDecoderDrawerView(
                heroPreAssess: heroPreAssess,
                burstReport: burstReport,
                isDemoMode: isDemoMode,
                isAiEnabled: store.settings.ai.enabled,
                localeCode: localeCode,
                onOpenDecodeStudio: { preferredId in
                    studioInitialMessageId = preferredId ?? focusMessage?.id
                    studioInitialTab = .decode
                    showAiSecurityStudio = true
                },
                onOpenEscalationStudio: { preferredId in
                    studioInitialMessageId = preferredId ?? focusMessage?.id
                    studioInitialTab = .escalation
                    showAiSecurityStudio = true
                }
            )
        }
    }

    @ViewBuilder
    var aiSecurityStudioSheet: some View {
        if let store {
            OtpVaultAiSecuritySheetView(
                store: store,
                otpMessages: messages,
                initialMessageId: studioInitialMessageId ?? messages.first?.id,
                initialTab: studioInitialTab
            )
            .environment(\.plumePalette, palette)
        }
    }
}
