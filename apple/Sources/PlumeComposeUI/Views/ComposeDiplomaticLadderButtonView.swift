import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact Compose footer toolbar trigger for the Cross-Cultural Diplomatic Tone Ladder Studio.
/// Live-scans the current draft for blunt or high-friction phrases and surfaces a subtle risk badge.
package struct ComposeDiplomaticLadderButtonView: View {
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

    private var inferredProfile: DiplomaticCulturalProfile {
        ComposeDiplomaticLadderEngine.inferDefaultProfile(
            suggestedLanguage: store.composeState.suggestedTranslateLanguage,
            recipientAddresses: [store.composeState.to, store.composeState.cc],
            fallbackLocale: localeCode
        )
    }

    private var deterministicRisks: [CulturalLandmineFinding] {
        ComposeDiplomaticLadderEngine.detectDeterministicLandmines(
            subject: store.composeState.subject,
            body: store.composeState.body,
            profile: inferredProfile,
            localeCode: localeCode
        )
    }

    private func l(_ key: String) -> String {
        ComposeDiplomaticLadderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeDiplomaticLadderL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let riskCount = deterministicRisks.count
        let hasRisks = riskCount > 0
        let isHighlighted = showStudioSheet || hasRisks

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showStudioSheet = true
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "scale.3d")
                    .font(.system(size: 12, weight: .medium))

                if !compact && !hasRisks {
                    Text(l("diplomatic.toolbar.label"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }

                if hasRisks {
                    let badgeText = compact
                        ? "\(riskCount)"
                        : lf("diplomatic.toolbar.risk_badge_fmt", Int64(riskCount))
                    Text(badgeText)
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(showStudioSheet ? palette.accentPrimary : palette.accentWarning)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 0.5)
                        .background(
                            Capsule().fill(
                                (showStudioSheet ? palette.accentPrimary : palette.accentWarning)
                                    .opacity(palette.isDark ? 0.22 : 0.14)
                            )
                        )
                        .lineLimit(1)
                }
            }
            .foregroundStyle(
                showStudioSheet
                    ? palette.accentPrimary
                    : (hasRisks ? palette.accentWarning : palette.inkSecondary)
            )
            .padding(.horizontal, hasRisks ? (compact ? 6 : 7.5) : (compact ? 7 : 8.5))
            .padding(.vertical, 6)
            .background(
                pillShape.fill(
                    showStudioSheet
                        ? palette.accentPrimarySoft
                        : (hasRisks ? palette.accentWarningSoft : palette.surfaceSubtle)
                )
            )
            .overlay(
                pillShape.strokeBorder(
                    isHighlighted
                        ? (showStudioSheet ? palette.accentPrimary : palette.accentWarning).opacity(0.32)
                        : palette.borderStrong.opacity(0.72),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize()
        .help(l("diplomatic.toolbar.help"))
        .accessibilityLabel(l("diplomatic.toolbar.accessibility"))
        .sheet(isPresented: $showStudioSheet) {
            ComposeDiplomaticLadderStudioSheetView(
                store: store,
                onDraftMutated: onDraftMutated
            )
        }
    }
}
