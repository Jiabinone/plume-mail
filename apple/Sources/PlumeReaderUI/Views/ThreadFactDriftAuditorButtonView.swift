import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact Reader toolbar trigger that opens the Thread AI Bilingual Fact-Drift,
/// Contradiction & Scope-Creep Auditor Studio.
@MainActor
package struct ThreadFactDriftAuditorButtonView: View {
    package let store: AppStore
    package let detail: MessageDetail
    package let onOpenCompose: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showStudio: Bool = false

    private var cache: ThreadFactDriftAuditorCache { .shared }

    private var preScan: FactDriftLocalCandidateSummary {
        ThreadFactDriftAuditorEngine.localPreScan(
            detail: detail,
            threadMessages: store.threadMessages
        )
    }

    private var isCached: Bool {
        cache.hasAnyReport(forMessageId: detail.summary.id)
    }

    private var helpText: String {
        if preScan.candidateCount > 0 {
            return ThreadFactDriftAuditorL10n.format(
                "fact_drift.trigger.detected_count",
                localeCode: store.effectiveLocaleCode,
                Int64(preScan.candidateCount)
            )
        }
        return ThreadFactDriftAuditorL10n.string(
            "fact_drift.trigger.help",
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
            systemImage: "arrow.triangle.branch",
            isActive: showStudio,
            activeTint: palette.accentAi,
            helpText: helpText,
            accessibilityLabelText: helpText
        ) {
            showStudio = true
        }
        .overlay(alignment: .topTrailing) {
            if isCached || preScan.candidateCount > 0 {
                Circle()
                    .fill(preScan.candidateCount > 0 ? palette.accentWarning : palette.accentAi)
                    .frame(width: 5.5, height: 5.5)
                    .padding(3)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityIdentifier("reader.toolbar.threadFactDriftAuditor")
        .sheet(isPresented: $showStudio) {
            ThreadFactDriftAuditorStudioSheetView(
                store: store,
                detail: detail,
                onOpenCompose: onOpenCompose
            )
            .environment(\.plumePalette, palette)
        }
    }
}
