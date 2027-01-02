import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact Compose footer toolbar trigger for the AI Multi-Touch Cross-Language
/// Follow-Up Sequence Architect Studio.
package struct ComposeFollowUpSequenceButtonView: View {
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
        ComposeFollowUpSequenceL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let activeTint: Color = showStudioSheet ? palette.accentPrimary : palette.accentAi
        let activeBg: Color = showStudioSheet ? palette.accentPrimarySoft : palette.surfaceSubtle

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showStudioSheet = true
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 12, weight: .medium))

                if !compact {
                    Text(l("compose_seq.toolbar.label"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(showStudioSheet ? activeTint : palette.inkPrimary)
            .padding(.horizontal, compact ? 7 : 8.5)
            .padding(.vertical, 6)
            .background(pillShape.fill(activeBg))
            .overlay(
                pillShape.strokeBorder(
                    showStudioSheet
                        ? activeTint.opacity(0.36)
                        : palette.borderStrong.opacity(0.72),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize()
        .help(l("compose_seq.toolbar.help"))
        .accessibilityLabel(l("compose_seq.toolbar.accessibility"))
        .sheet(isPresented: $showStudioSheet) {
            ComposeFollowUpSequenceStudioSheetView(
                store: store,
                onDraftMutated: onDraftMutated
            )
            .plumeThemeScope()
        }
    }
}
