import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

extension SelectionTranslatePopoverView {
    // MARK: - Footer Loop Actions & Studio Drawer Toggles

    func cardFooterActions(translationText: String, suggestedAngle: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                footerActionButton(
                    title: s(recentlyCopiedTranslation ? "selection_assist.action.copied" : "selection_assist.action.copy_translation"),
                    systemImage: recentlyCopiedTranslation ? "checkmark" : "doc.on.doc",
                    isPrimary: false,
                    tint: recentlyCopiedTranslation ? palette.accentSuccess : palette.inkPrimary
                ) {
                    onCopyTranslation(translationText)
                    copiedResetTask?.cancel()
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        recentlyCopiedTranslation = true
                    }
                    copiedResetTask = Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(1500))
                        guard !Task.isCancelled else { return }
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            recentlyCopiedTranslation = false
                        }
                    }
                }

                footerActionButton(
                    title: s("selection_assist.action.copy_bilingual"),
                    systemImage: "rectangle.split.2x1",
                    isPrimary: false,
                    tint: palette.inkSecondary
                ) {
                    onCopyBilingual(translationText)
                }

                if canReply {
                    footerActionButton(
                        title: s("selection_assist.action.quote_reply"),
                        systemImage: "arrowshape.turn.up.left",
                        isPrimary: true,
                        tint: palette.accentPrimary
                    ) {
                        onQuoteAndReply(translationText, suggestedAngle)
                    }
                }

                Spacer(minLength: 0)

                PlumeIconButton(
                    systemImage: "arrow.clockwise",
                    size: 26,
                    iconSize: 11,
                    helpText: s("selection_assist.action.regenerate"),
                    accessibilityLabelText: s("selection_assist.action.regenerate"),
                    action: onRegenerate
                )
            }

            HStack(spacing: 6) {
                studioTogglePill(
                    title: SelectionStreamingQaL10n.string("qa_studio.footer.lock_term", localeCode: localeCode),
                    systemImage: isGlossaryDrawerExpanded ? "lock.fill" : "lock",
                    isActive: isGlossaryDrawerExpanded,
                    accent: palette.accentPrimary,
                    softAccent: palette.accentPrimarySoft
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isGlossaryDrawerExpanded.toggle()
                    }
                }

                studioTogglePill(
                    title: SelectionStreamingQaL10n.string("qa_studio.footer.ask_followup", localeCode: localeCode),
                    systemImage: "waveform.and.magnifyingglass",
                    isActive: isStreamingQaExpanded,
                    accent: palette.accentAi,
                    softAccent: palette.accentAiSoft
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isStreamingQaExpanded.toggle()
                    }
                }

                Spacer(minLength: 0)
            }
        }
    }

    func footerActionButton(
        title: String,
        systemImage: String,
        isPrimary: Bool,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(isPrimary ? palette.accentPrimary : tint)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 5)
            .background(
                shape.fill(isPrimary ? palette.accentPrimarySoft : palette.surfaceSubtle)
            )
            .overlay(
                shape.strokeBorder(
                    isPrimary ? palette.accentPrimary.opacity(0.26) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .fixedSize()
    }

    private func studioTogglePill(
        title: String,
        systemImage: String,
        isActive: Bool,
        accent: Color,
        softAccent: Color,
        action: @escaping () -> Void
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isActive ? .semibold : .medium)
                    .lineLimit(1)
                Image(systemName: isActive ? "chevron.up" : "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .opacity(0.8)
            }
            .foregroundStyle(isActive ? accent : palette.inkSecondary)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 4.5)
            .background(shape.fill(isActive ? softAccent : palette.surfaceSubtle))
            .overlay(
                shape.strokeBorder(
                    isActive ? accent.opacity(0.32) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .fixedSize()
    }
}
