import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Floating Plume Atelier pill at the bottom of the message list offering one-click
/// or `⌘Z` reversal for the most recent single or batch triage action.
package struct TriageUndoToastView: View {
    package let entry: TriageUndoEntry
    package let localeCode: String
    package let isUndoing: Bool
    package let onUndo: () -> Void
    package let onDismiss: () -> Void

    @Environment(\.plumePalette) private var palette


    package init(
        entry: TriageUndoEntry,
        localeCode: String,
        isUndoing: Bool,
        onUndo: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.entry = entry
        self.localeCode = localeCode
        self.isUndoing = isUndoing
        self.onUndo = onUndo
        self.onDismiss = onDismiss
    }
    package var body: some View {
        PlumeFloatingBar(
            shape: .capsule,
            horizontalPadding: PlumeMetrics.space3,
            verticalPadding: PlumeMetrics.space2 - 1
        ) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                if isUndoing {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.75)
                        .frame(width: 14, height: 14)
                } else {
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }

                Text(entry.localizedSummary(localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Button(action: onUndo) {
                    HStack(spacing: 5) {
                        Text(TriageFlowL10n.string("undo.button", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                        Text("⌘Z")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(Color.white.opacity(0.18))
                            )
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, PlumeMetrics.space2 + 2)
                    .padding(.vertical, PlumeMetrics.space1)
                    .background(Capsule().fill(palette.accentPrimary))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(isUndoing)

                PlumeIconButton(
                    systemImage: "xmark",
                    size: 22,
                    iconSize: 10,
                    helpText: TriageFlowL10n.string("undo.dismiss_help", localeCode: localeCode),
                    accessibilityLabelText: TriageFlowL10n.string("undo.dismiss_help", localeCode: localeCode),
                    action: onDismiss
                )
            }
        }
        .accessibilityElement(children: .contain)
    }
}
