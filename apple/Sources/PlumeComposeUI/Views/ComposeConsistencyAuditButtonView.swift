import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact Compose footer toolbar trigger for the AI Glossary Compliance,
/// Source-Thread Fact Reconciliation & Bilingual Consistency Studio.
package struct ComposeConsistencyAuditButtonView: View {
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

    private var localFindings: [ConsistencyAuditFinding] {
        ComposeConsistencyAuditEngine.runLocalPreAudit(
            subject: store.composeState.subject,
            body: store.composeState.body,
            sourceDetail: store.selectedDetail,
            glossaryEntries: TranslationGlossaryStore.shared.enabledEntries,
            activeSignature: store.activeComposeSignature,
            localeCode: localeCode
        )
    }

    private func l(_ key: String) -> String {
        ComposeConsistencyAuditL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeConsistencyAuditL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let findings = localFindings
        let issueCount = findings.count
        let hasIssues = issueCount > 0
        let hasHigh = findings.contains { $0.severity == .high }
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        let activeTint: Color = showStudioSheet
            ? palette.accentPrimary
            : (hasHigh ? palette.accentWarning : (hasIssues ? palette.accentAi : palette.inkSecondary))
        let activeSoftBg: Color = showStudioSheet
            ? palette.accentPrimarySoft
            : (hasHigh ? palette.accentWarningSoft : (hasIssues ? palette.accentAiSoft : palette.surfaceSubtle))

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showStudioSheet = true
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "checklist.checked")
                    .font(.system(size: 12, weight: .medium))

                if !compact && !hasIssues {
                    Text(l("consistency.toolbar.label"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }

                if hasIssues {
                    let badgeText = compact
                        ? "\(issueCount)"
                        : lf(
                            issueCount == 1
                                ? "consistency.toolbar.badge_fmt"
                                : "consistency.toolbar.badge_plural_fmt",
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
        .help(l("consistency.toolbar.help"))
        .accessibilityLabel(l("consistency.toolbar.accessibility"))
        .sheet(isPresented: $showStudioSheet) {
            ComposeConsistencyAuditStudioSheetView(
                store: store,
                onDraftMutated: onDraftMutated
            )
            .plumeThemeScope()
        }
    }
}
