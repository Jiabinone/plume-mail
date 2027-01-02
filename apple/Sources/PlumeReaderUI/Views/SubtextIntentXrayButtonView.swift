import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact Reader toolbar trigger that opens the Cross-Language Subtext, Cultural Pragmatics
/// & Hidden Intent X-Ray Studio for the active email.
@MainActor
package struct SubtextIntentXrayButtonView: View {
    package let store: AppStore
    package let detail: MessageDetail
    package let onOpenCompose: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showStudio: Bool = false

    private var cache: SubtextIntentXrayCache { .shared }

    private var cueCount: Int {
        SubtextIntentXrayEngine.detectLocalCueCount(in: detail)
    }

    private var isCached: Bool {
        cache.hasCachedReport(
            forMessageId: detail.summary.id,
            outputLocaleCode: store.effectiveLocaleCode
        ) || cache.hasAnyCachedReport(forMessageId: detail.summary.id)
    }

    private var helpText: String {
        if cueCount > 0 {
            return SubtextIntentXrayL10n.format(
                "xray.trigger.cues_detected",
                localeCode: store.effectiveLocaleCode,
                Int64(cueCount)
            )
        }
        return SubtextIntentXrayL10n.string(
            "xray.trigger.help",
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
            systemImage: "waveform.and.magnifyingglass",
            isActive: showStudio,
            activeTint: palette.accentAi,
            helpText: helpText,
            accessibilityLabelText: helpText
        ) {
            showStudio = true
        }
        .overlay(alignment: .topTrailing) {
            if isCached || cueCount > 0 {
                Circle()
                    .fill(isCached ? palette.accentAi : palette.accentWarning)
                    .frame(width: 5.5, height: 5.5)
                    .padding(3)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityIdentifier("reader.toolbar.subtextIntentXray")
        .sheet(isPresented: $showStudio) {
            SubtextIntentXrayStudioSheetView(
                store: store,
                detail: detail,
                onOpenCompose: onOpenCompose
            )
            .environment(\.plumePalette, palette)
        }
    }
}
