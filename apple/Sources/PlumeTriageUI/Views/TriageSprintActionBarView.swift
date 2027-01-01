import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Two-tier bottom action bar for `TriageSprintSheetView`:
/// Row 1 renders the 6 primary triage actions (`E/U/H/S/R/D`);
/// Row 2 renders the secondary deck controls (`Space` Skip, `Z` Undo) plus a compact `Esc` exit hint.
package struct TriageSprintActionBarView: View {
    package let isStarred: Bool
    package let canUndo: Bool
    package let isApplyingAction: Bool
    package let localeCode: String
    @Binding package var showSnoozePicker: Bool
    package let onAction: (TriageSprintActionKind) -> Void
    package let onSnoozePreset: (TriageSprintSnoozePreset) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        isStarred: Bool,
        canUndo: Bool,
        isApplyingAction: Bool,
        localeCode: String,
        showSnoozePicker: Binding<Bool>,
        onAction: @escaping (TriageSprintActionKind) -> Void,
        onSnoozePreset: @escaping (TriageSprintSnoozePreset) -> Void
    ) {
        self.isStarred = isStarred
        self.canUndo = canUndo
        self.isApplyingAction = isApplyingAction
        self.localeCode = localeCode
        self._showSnoozePicker = showSnoozePicker
        self.onAction = onAction
        self.onSnoozePreset = onSnoozePreset
    }

    package var body: some View {
        let model = TriageSprintActionBarModel.descriptors(
            isStarred: isStarred,
            canUndo: canUndo,
            localeCode: localeCode
        )

        VStack(spacing: PlumeMetrics.space2) {
            primaryTriageRow(descriptors: model.primary)
            secondaryControlsRow(descriptors: model.secondary)
        }
        .disabled(isApplyingAction)
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    private func primaryTriageRow(descriptors: [TriageSprintActionDescriptor]) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                ForEach(descriptors) { descriptor in
                    actionButton(for: descriptor, attachSnoozePopover: descriptor.kind == .snooze)
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)

            PlumeFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                ForEach(descriptors) { descriptor in
                    actionButton(for: descriptor, attachSnoozePopover: false)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func secondaryControlsRow(descriptors: [TriageSprintActionDescriptor]) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 8) {
                ForEach(descriptors) { descriptor in
                    actionButton(for: descriptor, attachSnoozePopover: false)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(TriageSprintL10n.string("sprint.action.deck_group_label", localeCode: localeCode))

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 6) {
                PlumeKeycapBadge(text: "Esc")
                Text(TriageSprintL10n.string("sprint.hint.esc_exit", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder
    private func actionButton(
        for descriptor: TriageSprintActionDescriptor,
        attachSnoozePopover: Bool
    ) -> some View {
        let tint = tintColor(for: descriptor.kind)
        let isEnabled = descriptor.isEnabled
        let baseButton = Button {
            onAction(descriptor.kind)
        } label: {
            HStack(spacing: 5) {
                PlumeKeycapBadge(
                    text: descriptor.keycap,
                    prominent: isEnabled && !descriptor.isDestructive && descriptor.isProminent
                )
                Image(systemName: descriptor.icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(descriptor.label)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .allowsTightening(false)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(isEnabled ? tint : palette.inkTertiary.opacity(0.55))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(
                        descriptor.isDestructive && isEnabled
                            ? palette.accentDangerSoft.opacity(0.6)
                            : palette.surfaceSubtle
                    )
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(!isEnabled)

        if attachSnoozePopover {
            baseButton.popover(isPresented: $showSnoozePicker, arrowEdge: .top) {
                snoozePopoverContent
            }
        } else {
            baseButton
        }
    }

    private func tintColor(for kind: TriageSprintActionKind) -> Color {
        switch kind {
        case .archive:
            palette.accentPrimary
        case .markRead, .reply:
            palette.inkPrimary
        case .snooze:
            palette.accentAi
        case .toggleStar:
            palette.accentStar
        case .delete:
            palette.accentDanger
        case .skip, .undo:
            palette.inkSecondary
        }
    }

    private var snoozePopoverContent: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(TriageSprintL10n.string("sprint.snooze.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .padding(.horizontal, PlumeMetrics.space1)
            ForEach(Array(TriageSprintSnoozePreset.allCases.enumerated()), id: \.element.id) { idx, preset in
                Button {
                    showSnoozePicker = false
                    onSnoozePreset(preset)
                } label: {
                    HStack(spacing: PlumeMetrics.space2) {
                        PlumeKeycapBadge(text: "\(idx + 1)")
                        Text(preset.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Spacer(minLength: PlumeMetrics.space3)
                    }
                    .padding(.horizontal, PlumeMetrics.space2)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(width: 230)
        .environment(\.plumePalette, palette)
    }
}
