import PlumeAppCore
import PlumeAttachmentsKit
import SwiftUI

/// Compact Atelier pill trigger rendered inside `AttachmentsHubDetailView` for image and PDF attachments.
package struct AttachmentOcrBilingualTriggerView: View {
    package let localeCode: String
    package let isDisabled: Bool
    package let action: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        localeCode: String,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self.isDisabled = isDisabled
        self.action = action
    }

    private var title: String {
        AttachmentOcrBilingualL10n.string("ocr_studio.hub.button", localeCode: localeCode)
    }

    private var helpText: String {
        AttachmentOcrBilingualL10n.string("ocr_studio.hub.button_help", localeCode: localeCode)
    }

    package var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "doc.text.viewfinder")
                    .font(.system(size: 11.5, weight: .semibold))
                Text(title)
            }
            .plumeFont(PlumeTypography.callout)
            .fontWeight(.medium)
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, 7)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .fill(palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .disabled(isDisabled)
        .help(helpText)
        .accessibilityLabel(title)
    }
}
