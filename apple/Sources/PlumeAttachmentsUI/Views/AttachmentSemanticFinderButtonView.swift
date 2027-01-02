import PlumeAppCore
import PlumeAttachmentsKit
import SwiftUI

/// Compact Atelier pill button mounted inside `AttachmentsHubView`'s wrapping toolbar
/// to open the Cross-Language AI Semantic Finder & Grounded Multi-File Q&A Studio.
package struct AttachmentSemanticFinderButtonView: View {
    package let localeCode: String
    package let action: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(localeCode: String, action: @escaping () -> Void) {
        self.localeCode = localeCode
        self.action = action
    }

    package var body: some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: "sparkle.magnifyingglass")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(AttachmentSemanticFinderL10n.string("semfinder.hub.open_button", localeCode: localeCode))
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
        .help(AttachmentSemanticFinderL10n.string("semfinder.hub.open_help", localeCode: localeCode))
    }
}
