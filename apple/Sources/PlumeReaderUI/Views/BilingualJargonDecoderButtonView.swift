import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact Reader toolbar trigger that opens the Bilingual Jargon, Acronym & Domain Term
/// Decoder Studio for the active email.
@MainActor
package struct BilingualJargonDecoderButtonView: View {
    package let store: AppStore
    package let detail: MessageDetail
    package let onOpenCompose: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showStudio: Bool = false

    private var cache: BilingualJargonDecoderCache { .shared }

    private var candidateCount: Int {
        BilingualJargonDecoderEngine.detectLocalCandidateCount(in: detail)
    }

    private var isCached: Bool {
        cache.hasCachedReport(
            forMessageId: detail.summary.id,
            outputLocaleCode: store.effectiveLocaleCode
        ) || cache.hasAnyCachedReport(forMessageId: detail.summary.id)
    }

    private var helpText: String {
        if candidateCount > 0 {
            return BilingualJargonDecoderL10n.format(
                "jargon.trigger.detected_count",
                localeCode: store.effectiveLocaleCode,
                Int64(candidateCount)
            )
        }
        return BilingualJargonDecoderL10n.string(
            "jargon.trigger.help",
            localeCode: store.effectiveLocaleCode
        )
    }

    package init(
        store: AppStore,
        detail: MessageDetail,
        onOpenCompose: @escaping () -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onOpenCompose = onOpenCompose
    }

    package var body: some View {
        PlumeIconButton(
            systemImage: "character.book.closed",
            isActive: showStudio,
            activeTint: palette.accentAi,
            helpText: helpText,
            accessibilityLabelText: helpText
        ) {
            showStudio = true
        }
        .overlay(alignment: .topTrailing) {
            if isCached || candidateCount > 0 {
                Circle()
                    .fill(isCached ? palette.accentAi : palette.accentWarning)
                    .frame(width: 5.5, height: 5.5)
                    .padding(3)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityIdentifier("reader.toolbar.bilingualJargonDecoder")
        .sheet(isPresented: $showStudio) {
            BilingualJargonDecoderStudioSheetView(
                store: store,
                detail: detail,
                onOpenCompose: onOpenCompose
            )
            .environment(\.plumePalette, palette)
        }
    }
}
