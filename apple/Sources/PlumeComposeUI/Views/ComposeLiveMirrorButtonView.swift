import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact Compose footer toolbar trigger for the Live Bilingual Mirror-Draft & Paragraph-Lock Studio.
/// Surfaces dirty or locked paragraph counts from the active compose session cache.
package struct ComposeLiveMirrorButtonView: View {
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

    private func l(_ key: String) -> String {
        ComposeLiveMirrorL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeLiveMirrorL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let summary = ComposeLiveMirrorSessionCache.shared.badgeSummary(for: store.composeState.sessionId)
        let hasDirty = summary.dirtyCount > 0
        let hasLocked = summary.lockedCount > 0
        let hasBadge = hasDirty || hasLocked
        let badgeTint: Color = showStudioSheet
            ? palette.accentPrimary
            : (hasDirty ? palette.accentWarning : palette.accentAi)

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showStudioSheet = true
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "rectangle.split.2x1")
                    .font(.system(size: 12, weight: .medium))

                if !compact && !hasBadge {
                    Text(l("mirror.toolbar.label"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }

                if hasDirty {
                    let text = compact
                        ? "\(summary.dirtyCount)"
                        : lf("mirror.toolbar.badge_dirty_fmt", Int64(summary.dirtyCount))
                    badgeChip(text, tint: badgeTint)
                } else if hasLocked {
                    let text = compact
                        ? "\(summary.lockedCount)"
                        : lf("mirror.toolbar.badge_locked_fmt", Int64(summary.lockedCount))
                    badgeChip(text, tint: badgeTint)
                }
            }
            .foregroundStyle(
                showStudioSheet
                    ? palette.accentPrimary
                    : (hasBadge ? badgeTint : palette.inkSecondary)
            )
            .padding(.horizontal, hasBadge ? (compact ? 6 : 7.5) : (compact ? 7 : 8.5))
            .padding(.vertical, 6)
            .background(
                pillShape.fill(
                    showStudioSheet
                        ? palette.accentPrimarySoft
                        : (hasDirty
                            ? palette.accentWarningSoft
                            : (hasLocked ? palette.accentAiSoft : palette.surfaceSubtle))
                )
            )
            .overlay(
                pillShape.strokeBorder(
                    (showStudioSheet || hasBadge)
                        ? badgeTint.opacity(0.32)
                        : palette.borderStrong.opacity(0.72),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize()
        .help(l("mirror.toolbar.help"))
        .accessibilityLabel(l("mirror.toolbar.accessibility"))
        .sheet(isPresented: $showStudioSheet) {
            ComposeLiveMirrorStudioSheetView(
                store: store,
                onDraftMutated: onDraftMutated
            )
        }
    }

    private func badgeChip(_ text: String, tint: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.badgeCount)
            .foregroundStyle(tint)
            .padding(.horizontal, 5)
            .padding(.vertical, 0.5)
            .background(
                Capsule().fill(tint.opacity(palette.isDark ? 0.22 : 0.14))
            )
            .lineLimit(1)
    }
}
