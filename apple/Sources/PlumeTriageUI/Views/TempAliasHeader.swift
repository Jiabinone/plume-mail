import PlumeAppCore
import PlumeModels
import SwiftUI

struct TempAliasHeader: View {
    let alias: TempAlias
    let nowTs: Int64
    let localeCode: String
    let copied: Bool
    let onCopy: () -> Void
    let onDelete: () -> Void

    @Environment(\.plumePalette) private var palette
    @ScaledMetric(relativeTo: .title3) private var addressFontSize: CGFloat = 15

    var body: some View {
        TempAliasHeaderLayout {
            identity
            actions
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3 + 2)
        .background(palette.canvasDetail)
    }

    private var identity: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(palette.accentAiSoft)
                Image(systemName: "envelope.badge.shield.half.filled")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                    .accessibilityHidden(true)
            }
            .frame(width: 36, height: 36)
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.34 : 0.20), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: alias.address)
                    .font(.system(size: addressFontSize, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .help(alias.address)

                HStack(spacing: PlumeMetrics.space2) {
                    if let note = alias.note, !note.isEmpty {
                        Text(verbatim: note)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .frame(maxWidth: 144, alignment: .leading)
                            .help(note)
                    }
                    TempMailLiveExpiryBadge(
                        expiresAtTs: alias.expiresAtTs,
                        nowTs: nowTs,
                        localeCode: localeCode
                    )
                    .layoutPriority(1)
                }
            }
        }
    }

    private var actions: some View {
        let copyTitle = L10n.string("tempmail.copy_address", localeCode: localeCode)
        let copiedTitle = L10n.string("action.copied", localeCode: localeCode)
        let deleteTitle = L10n.string("tempmail.delete_alias", localeCode: localeCode)

        return HStack(spacing: PlumeMetrics.space3) {
            Button(action: onCopy) {
                HStack(spacing: 5) {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(width: 14)
                    // 复制状态切换时保持操作宽度，避免按钮跳到另一行。
                    ZStack {
                        Text(copyTitle).hidden()
                        Text(copiedTitle).hidden()
                        Text(copied ? copiedTitle : copyTitle)
                    }
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                }
                .foregroundStyle(copied ? palette.accentSuccess : palette.inkPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .fill(copied ? palette.accentSuccessSoft : palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .strokeBorder(
                            copied ? palette.accentSuccess.opacity(0.35) : palette.borderSubtle,
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .accessibilityLabel(TempAlias.actionLabel(copyTitle, address: alias.address))
            .accessibilityValue(copied ? copiedTitle : "")

            PlumeIconButton(
                systemImage: "trash",
                isDestructive: true,
                helpText: deleteTitle,
                accessibilityLabelText: TempAlias.actionLabel(deleteTitle, address: alias.address),
                action: onDelete
            )
        }
        .fixedSize()
    }
}

private struct TempAliasHeaderLayout: Layout {
    private let spacing = PlumeMetrics.space3

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let positions = measure(width: proposal.width, subviews: subviews)
        return CGSize(
            width: positions.width,
            height: positions.inline
                ? max(positions.identity.height, positions.actions.height)
                : positions.identity.height + spacing + positions.actions.height
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let positions = measure(width: bounds.width, subviews: subviews)
        let actionOffset = positions.inline
            ? max(0, (positions.identity.height - positions.actions.height) / 2)
            : positions.identity.height + spacing
        let identityOffset = positions.inline
            ? max(0, (positions.actions.height - positions.identity.height) / 2)
            : 0

        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + identityOffset),
            anchor: .topLeading,
            proposal: ProposedViewSize(width: positions.identityWidth, height: nil)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.maxX, y: bounds.minY + actionOffset),
            anchor: .topTrailing,
            proposal: .unspecified
        )
    }

    private func measure(width: CGFloat?, subviews: Subviews)
        -> (width: CGFloat, identityWidth: CGFloat, identity: CGSize, actions: CGSize, inline: Bool)
    {
        // 只有完整内容和两个操作都放得下时，才将操作放在地址旁边。
        let identityIdeal = subviews[0].sizeThatFits(.unspecified)
        let actions = subviews[1].sizeThatFits(.unspecified)
        let inlineWidth = identityIdeal.width + spacing + actions.width
        let availableWidth = width ?? inlineWidth
        let inline = inlineWidth <= availableWidth
        let identityWidth = inline ? availableWidth - spacing - actions.width : availableWidth
        let identity = subviews[0].sizeThatFits(ProposedViewSize(width: identityWidth, height: nil))
        return (availableWidth, identityWidth, identity, actions, inline)
    }
}

extension TempAlias {
    static func actionLabel(_ title: String, address: String) -> String {
        "\(title), \(address)"
    }
}
