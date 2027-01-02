import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// AI Portfolio Signal-to-Noise Auditor trigger button, sheet presentation, and bulk-selection
/// handoff for `SubscriptionHubListView`.
extension SubscriptionHubListView {
    var isDemoActiveForPortfolioAi: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var portfolioAiAuditButton: some View {
        let locale = store.effectiveLocaleCode
        return Button {
            showPortfolioAiAudit = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(SubscriptionDigestAiL10n.string("subs_ai.hub.audit_button", localeCode: locale))
                    .lineLimit(1)
            }
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.semibold)
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, 5)
            .background(Capsule().fill(palette.accentAiSoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(SubscriptionDigestAiL10n.string("subs_ai.hub.audit_help", localeCode: locale))
    }

    var portfolioAiAuditSheet: some View {
        SubscriptionPortfolioAiAuditSheetView(
            store: store,
            senders: store.subscriptions,
            isDemoActive: isDemoActiveForPortfolioAi,
            onApplyUnsubscribeCandidates: { candidateAddresses in
                applyPortfolioAuditCandidateSelection(candidateAddresses)
            }
        )
    }

    func applyPortfolioAuditCandidateSelection(_ candidateAddresses: Set<String>) {
        let activeAddresses = Set(
            store.subscriptions
                .filter { !$0.isUnsubscribed }
                .map(\.senderAddr)
        )
        let matched = candidateAddresses.intersection(activeAddresses)
        let targets = matched.isEmpty ? candidateAddresses : matched
        guard !targets.isEmpty else { return }

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if feedController.mode != .manage {
                feedController.mode = .manage
            }
            if !scope.isSelecting {
                scope.toggleBulkSelection()
            }
            scope.selectedAddresses = targets
        }

        store.showActionToast(
            SubscriptionDigestAiL10n.formatted(
                "subs_ai.portfolio.toast_selected",
                localeCode: store.effectiveLocaleCode,
                Int64(targets.count)
            )
        )
    }
}
