import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Bridges `ThreadTimelineView` and `AppStore` into the AI Bilingual Narrative Arc
/// inline drawer strip and full-featured Catch-Up Studio sheet.
extension ThreadTimelineView {
    var isAiArcDemoActive: Bool {
        store.isDemoMode
            || store.launchDemoMode
            || CommandLine.arguments.contains("--demo")
    }

    var aiArcPreviewReport: ThreadTimelineAiArcReport {
        let locale = store.effectiveLocaleCode
        let targetLang = ThreadArcTargetLanguage.auto
        if isAiArcDemoActive && orderedMessages.count <= 1 {
            return ThreadTimelineAiArcEngine.demoReport(
                targetLanguage: targetLang,
                localeCode: locale
            )
        }

        var bodyById: [String: String] = [:]
        if let detail = store.selectedDetail, !detail.textBody.isEmpty {
            bodyById[detail.summary.id] = detail.textBody
        }
        let localReport = ThreadTimelineAiArcEngine.analyzeLocally(
            messages: orderedMessages,
            bodyTextById: bodyById,
            targetLanguage: targetLang,
            localeCode: locale,
            isDemo: isAiArcDemoActive
        )
        if isAiArcDemoActive && localReport.inflections.isEmpty {
            return ThreadTimelineAiArcEngine.demoReport(
                targetLanguage: targetLang,
                localeCode: locale
            )
        }
        return localReport
    }

    var aiArcInlineStrip: some View {
        VStack(spacing: 0) {
            ThreadTimelineAiArcDrawerView(
                report: aiArcPreviewReport,
                localeCode: store.effectiveLocaleCode,
                onJumpToTurn: { messageId, turnIndex in
                    jumpToArcTurn(messageId: messageId, turnIndex: turnIndex)
                },
                onOpenStudio: {
                    showAiArcSheet = true
                }
            )
            Rectangle()
                .fill(palette.borderSubtle.opacity(0.55))
                .frame(height: 1)
        }
    }

    var aiArcStudioSheet: some View {
        ThreadTimelineAiArcSheetView(
            store: store,
            orderedMessages: orderedMessages,
            isDemoActive: isAiArcDemoActive,
            refreshToken: aiArcAutoRefreshToken,
            onJumpToTurn: { messageId, turnIndex in
                showAiArcSheet = false
                jumpToArcTurn(messageId: messageId, turnIndex: turnIndex)
            }
        )
        .environment(\.plumePalette, palette)
    }

    func jumpToArcTurn(messageId: String, turnIndex: Int) {
        if orderedMessages.contains(where: { $0.id == messageId }) {
            Task { await store.openThreadMessage(id: messageId) }
            return
        }
        let zeroBased = turnIndex - 1
        if zeroBased >= 0 && zeroBased < orderedMessages.count {
            let fallbackId = orderedMessages[zeroBased].id
            Task { await store.openThreadMessage(id: fallbackId) }
        }
    }
}
