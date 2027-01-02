import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact Compose footer toolbar trigger for the Bilingual Commitment & Pre-Send Risk Gate Studio.
/// Runs a zero-latency deterministic scan on the current draft and surfaces a risk count pill.
package struct ComposeCommitmentGateButtonView: View {
    @Bindable package var store: AppStore
    package var compact: Bool = false
    package let onDraftMutated: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showStudioSheet: Bool = false

    package init(
        store: AppStore,
        compact: Bool = false,
        onDraftMutated: @escaping () -> Void
    ) {
        self.store = store
        self.compact = compact
        self.onDraftMutated = onDraftMutated
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var localReport: ComposeCommitmentGateReport {
        ComposeCommitmentGateEngine.localScan(
            subject: store.composeState.subject,
            body: store.composeState.body,
            suggestedLanguage: store.composeState.suggestedTranslateLanguage,
            localeCode: localeCode
        )
    }

    private func l(_ key: String) -> String {
        ComposeCommitmentGateL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeCommitmentGateL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let report = localReport
        let riskCount = report.findings.count
        let hasRisks = riskCount > 0
        let isHighRisk = report.verdict == .highRisk
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        let activeTint: Color = showStudioSheet
            ? palette.accentPrimary
            : (isHighRisk ? palette.accentDanger : (hasRisks ? palette.accentWarning : palette.inkSecondary))
        let activeSoftBg: Color = showStudioSheet
            ? palette.accentPrimarySoft
            : (isHighRisk ? palette.accentDangerSoft : (hasRisks ? palette.accentWarningSoft : palette.surfaceSubtle))
        let iconName = isHighRisk ? "exclamationmark.shield" : "shield.lefthalf.filled.badge.checkmark"

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showStudioSheet = true
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: iconName)
                    .font(.system(size: 12, weight: .medium))

                if !compact && !hasRisks {
                    Text(l("commit_gate.toolbar.label"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }

                if hasRisks {
                    let badgeText = compact
                        ? "\(riskCount)"
                        : (isHighRisk
                            ? lf("commit_gate.toolbar.badge_high_fmt", Int64(riskCount))
                            : lf("commit_gate.toolbar.badge_risk_fmt", Int64(riskCount)))
                    Text(badgeText)
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(activeTint)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 0.5)
                        .background(
                            Capsule().fill(
                                activeTint.opacity(palette.isDark ? 0.22 : 0.14)
                            )
                        )
                        .lineLimit(1)
                }
            }
            .foregroundStyle(activeTint)
            .padding(.horizontal, hasRisks ? (compact ? 6 : 7.5) : (compact ? 7 : 8.5))
            .padding(.vertical, 6)
            .background(
                pillShape.fill(activeSoftBg)
            )
            .overlay(
                pillShape.strokeBorder(
                    (showStudioSheet || hasRisks)
                        ? activeTint.opacity(0.34)
                        : palette.borderStrong.opacity(0.72),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize()
        .help(l("commit_gate.toolbar.help"))
        .accessibilityLabel(l("commit_gate.toolbar.accessibility"))
        .sheet(isPresented: $showStudioSheet) {
            ComposeCommitmentGateStudioSheetView(
                store: store,
                onDraftMutated: onDraftMutated
            )
        }
    }
}
