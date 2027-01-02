import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact Compose footer toolbar trigger for the AI Native-Fluency Proofreader,
/// L1-Interference & Honorifics Studio. Runs a zero-latency local pre-scan for live badge counts.
package struct ComposeNativeProofreaderButtonView: View {
    @Bindable package var store: AppStore
    package var compact: Bool = false
    package let onDraftMutated: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showStudioSheet: Bool = false
    @State private var undoBodySnapshot: String? = nil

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

    private var inferredRegister: TargetRegisterProfile {
        ComposeNativeProofreaderEngine.inferDefaultRegister(
            suggestedLanguage: store.composeState.suggestedTranslateLanguage,
            subject: store.composeState.subject,
            body: store.composeState.body,
            fallbackLocale: localeCode
        )
    }

    private var localReport: ComposeNativeProofreadReport {
        ComposeNativeProofreaderEngine.localScan(
            subject: store.composeState.subject,
            body: store.composeState.body,
            nativeL1: .auto,
            register: inferredRegister,
            localeCode: localeCode
        )
    }

    private func l(_ key: String) -> String {
        ComposeNativeProofreaderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeNativeProofreaderL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let report = localReport
        let issueCount = report.findings.count
        let hasIssues = issueCount > 0
        let hasCritical = report.findings.contains { $0.severity == .critical }
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        let activeTint: Color = showStudioSheet
            ? palette.accentPrimary
            : (hasCritical ? palette.accentWarning : (hasIssues ? palette.accentAi : palette.inkSecondary))
        let activeSoftBg: Color = showStudioSheet
            ? palette.accentPrimarySoft
            : (hasCritical ? palette.accentWarningSoft : (hasIssues ? palette.accentAiSoft : palette.surfaceSubtle))

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showStudioSheet = true
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "text.badge.checkmark")
                    .font(.system(size: 12, weight: .medium))

                if !compact && !hasIssues {
                    Text(l("native_proof.toolbar.label"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }

                if hasIssues {
                    let badgeText: String = compact
                        ? "\(issueCount)"
                        : lf(
                            issueCount == 1
                                ? "native_proof.toolbar.badge_fmt"
                                : "native_proof.toolbar.badge_plural_fmt",
                            Int64(issueCount)
                        )
                    Text(badgeText)
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(activeTint)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 0.5)
                        .background(
                            Capsule().fill(activeTint.opacity(palette.isDark ? 0.22 : 0.14))
                        )
                        .lineLimit(1)
                }
            }
            .foregroundStyle(activeTint)
            .padding(.horizontal, hasIssues ? (compact ? 6 : 7.5) : (compact ? 7 : 8.5))
            .padding(.vertical, 6)
            .background(pillShape.fill(activeSoftBg))
            .overlay(
                pillShape.strokeBorder(
                    (showStudioSheet || hasIssues)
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
        .help(l("native_proof.toolbar.help"))
        .accessibilityLabel(l("native_proof.toolbar.accessibility"))
        .sheet(isPresented: $showStudioSheet) {
            ComposeNativeProofreaderStudioSheetView(
                store: store,
                undoBodySnapshot: $undoBodySnapshot,
                onDraftMutated: onDraftMutated
            )
            .plumeThemeScope()
        }
    }
}
