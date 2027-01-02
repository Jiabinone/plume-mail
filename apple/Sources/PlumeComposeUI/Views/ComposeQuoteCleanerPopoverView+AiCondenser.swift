import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeQuoteCleanerButton {
    var quoteAiProfile: ComposeQuoteChainProfile {
        ComposeQuoteAiEngine.analyzeProfile(in: store.composeState.body)
    }

    var aiCondenserStudioSheet: some View {
        ComposeQuoteAiStudioSheetView(
            store: store,
            selectedMode: $selectedAiMode,
            isDemoActive: isDemoActive,
            canUndo: canUndo,
            onApplyReplacement: { newBody in
                applyAiCondensedBody(newBody)
            },
            onUndo: {
                undoLastCleanupOrCondense()
            },
            onLoadDemoMultilingual: {
                loadMultilingualDemoThread()
            }
        )
        .plumeThemeScope()
    }

    func applyAiCondensedBody(_ newBody: String) {
        let before = store.composeState.body
        guard newBody != before else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            lastCleanupSnapshot = CleanupSnapshot(before: before, after: newBody)
            store.composeState.body = newBody
            onMutated()
        }
    }

    func undoLastCleanupOrCondense() {
        guard let snapshot = lastCleanupSnapshot,
              snapshot.after == store.composeState.body else {
            return
        }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.body = snapshot.before
            lastCleanupSnapshot = nil
            onMutated()
        }
    }

    func loadMultilingualDemoThread() {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            lastCleanupSnapshot = nil
            store.composeState.body = ComposeQuoteAiEngine.demoMultilingualQuoteThread(
                localeCode: localeCode
            )
            onMutated()
        }
    }
}

extension ComposeQuoteCleanerPopoverView {
    var aiCondenserSection: some View {
        ComposeQuoteAiCondenserDrawerView(
            profile: quoteAiProfile,
            selectedMode: $selectedAiMode,
            localeCode: localeCode,
            isDemoActive: isDemoActive,
            onLoadDemoMultilingual: onLoadDemoMultilingualSample,
            onOpenStudio: onOpenAiStudio
        )
    }
}
