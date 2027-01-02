import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact Reader toolbar trigger that opens the AI Bilingual Decision Matrix
/// & Weighted Trade-Off Studio sheet.
@MainActor
package struct ReaderDecisionMatrixButtonView: View {
    package let store: AppStore
    package let detail: MessageDetail
    package let onOpenCompose: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showStudio: Bool = false

    private var cache: ReaderDecisionMatrixCache { .shared }

    private var isCached: Bool {
        cache.hasAnyReport(forMessageId: detail.summary.id)
    }

    private var helpText: String {
        ReaderDecisionMatrixL10n.string(
            "decision_matrix.trigger.help",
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
            systemImage: "scale.3d",
            isActive: showStudio,
            activeTint: palette.accentAi,
            helpText: helpText,
            accessibilityLabelText: helpText
        ) {
            showStudio = true
        }
        .overlay(alignment: .topTrailing) {
            if isCached {
                Circle()
                    .fill(palette.accentAi)
                    .frame(width: 5.5, height: 5.5)
                    .padding(3)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityIdentifier("reader.toolbar.decisionMatrix")
        .sheet(isPresented: $showStudio) {
            ReaderDecisionMatrixStudioSheetView(
                store: store,
                detail: detail,
                onOpenCompose: onOpenCompose
            )
            .environment(\.plumePalette, palette)
        }
    }
}
