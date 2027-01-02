import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact inline-capsule trigger that opens the Thread Bilingual Transcript
/// & Multi-Language Unifier Studio for the active email thread.
@MainActor
package struct ThreadBilingualTranscriptButtonView: View {
    package let store: AppStore
    package let detail: MessageDetail
    package let onOpenReplyWithSummary: (String) -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showStudio: Bool = false

    package init(
        store: AppStore,
        detail: MessageDetail,
        onOpenReplyWithSummary: @escaping (String) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onOpenReplyWithSummary = onOpenReplyWithSummary
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var flowStats: ThreadLanguageFlowStats {
        let turns = ThreadBilingualTranscriptEngine.buildTurnInputs(
            detail: detail,
            threadMessages: store.threadMessages,
            hydratedBodiesById: [:]
        )
        return ThreadBilingualTranscriptEngine.analyzeLanguageFlow(turns: turns)
    }

    private var hasMultilingualSignal: Bool {
        isDemoActive || flowStats.isMultilingual
    }

    private var helpText: String {
        if flowStats.switchCount > 0 {
            return ThreadBilingualTranscriptL10n.format(
                "transcript.trigger.help_multilingual",
                localeCode: localeCode,
                Int64(flowStats.switchCount)
            )
        }
        return ThreadBilingualTranscriptL10n.string("transcript.trigger.help", localeCode: localeCode)
    }

    package var body: some View {
        ZStack(alignment: .topTrailing) {
            PlumeIconButton(
                systemImage: "captions.bubble",
                isActive: showStudio,
                activeTint: palette.accentAi,
                size: 22,
                iconSize: 11.5,
                helpText: helpText,
                accessibilityLabelText: helpText
            ) {
                showStudio = true
            }

            if hasMultilingualSignal {
                Circle()
                    .fill(flowStats.isMultilingual ? palette.accentPrimary : palette.accentAi)
                    .frame(width: 5.5, height: 5.5)
                    .offset(x: -1.5, y: 2)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityIdentifier("reader.translation.threadBilingualTranscript")
        .onReceive(NotificationCenter.default.publisher(for: .openThreadBilingualTranscriptStudio)) { note in
            if (note.object as? String) == detail.summary.id {
                showStudio = true
            }
        }
        .sheet(isPresented: $showStudio) {
            ThreadBilingualTranscriptStudioSheetView(
                store: store,
                detail: detail,
                onOpenReplyWithSummary: onOpenReplyWithSummary
            )
            .plumeThemeScope()
        }
    }
}
