import PlumeAppCore
import PlumeAttachmentsKit
import PlumeAttachmentsUI
import SwiftUI

extension AttachmentsHubListView {
    var aiCrossDocButton: some View {
        AttachmentsHubAiCrossDocButton(localeCode: store.effectiveLocaleCode) {
            showAiCrossDocStudio = true
        }
    }

    var aiCrossDocStudioSheet: some View {
        AttachmentsHubAiSynthesizerSheetView(store: store)
    }
}

private struct AttachmentsHubAiCrossDocButton: View {
    let localeCode: String
    let action: () -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(AttachmentsHubAiL10n.string("hub_ai.hub.open_button", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(Capsule().fill(palette.accentAiSoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(AttachmentsHubAiL10n.string("hub_ai.hub.open_help", localeCode: localeCode))
    }
}
