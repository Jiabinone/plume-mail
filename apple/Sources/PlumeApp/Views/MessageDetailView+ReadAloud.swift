import PlumeModels
import PlumeAppCore
import PlumeReaderUI
import PlumeReaderKit
import SwiftUI

extension MessageDetailView {
    // MARK: - Native Read-Aloud Controls

    func readAloudToolbarButton(_ detail: MessageDetail) -> some View {
        let isDraft = isDraftDetail(detail)
        let hasText = !isDraft && EmailReadAloudService.hasSpeakableContent(for: detail)
        let isActive = readAloudService.isActive(for: detail.summary.id)
        let localeCode = store.effectiveLocaleCode

        let helpKey: String = if isDraft {
            "read_aloud.button.draft_disabled"
        } else if !hasText {
            "read_aloud.button.empty_body"
        } else if isActive {
            "read_aloud.button.stop"
        } else {
            "read_aloud.button.start"
        }

        return PlumeIconButton(
            systemImage: isActive ? "speaker.wave.2.fill" : "speaker.wave.2",
            isActive: isActive,
            activeTint: palette.accentPrimary,
            isDisabled: isDraft || !hasText,
            helpText: EmailReadAloudL10n.l(helpKey, localeCode: localeCode),
            accessibilityLabelText: EmailReadAloudL10n.l(helpKey, localeCode: localeCode)
        ) {
            readAloudService.configureForDemoIfNeeded(isDemo: isEffectiveDemoModeForActionTasks)
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                readAloudService.toggle(for: detail)
            }
        }
    }

    func readAloudPlayerBar(_ detail: MessageDetail) -> some View {
        EmailReadAloudBarView(
            service: readAloudService,
            detail: detail,
            localeCode: store.effectiveLocaleCode
        )
        .padding(.horizontal, PlumeMetrics.space6)
        .padding(.bottom, PlumeMetrics.space2)
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }
}
