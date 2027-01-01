import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

// MARK: - Drag Preview Capsule

/// Compact frosted capsule displayed under the cursor when dragging one or more messages.
struct MessageDragPreviewView: View {
    let payload: MessageDragPayload
    let localeCode: String

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var palette: PlumePalette {
        PlumePalette.resolve(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            contrast: contrast
        )
    }

    var body: some View {
        PlumeFloatingBar(
            shape: .capsule,
            borderColor: palette.accentPrimary.opacity(palette.isDark ? 0.45 : 0.30),
            horizontalPadding: PlumeMetrics.space3,
            verticalPadding: 6
        ) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: payload.count > 1 ? "tray.2.fill" : "envelope.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)

                Text(payload.previewTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: 280, alignment: .leading)
        }
    }
}

// MARK: - Message Row Draggable Modifier

private struct MessageRowDraggableModifier: ViewModifier {
    let message: MessageSummary
    @Bindable var store: AppStore

    @ViewBuilder
    func body(content: Content) -> some View {
        let payload = store.dragPayload(for: message)
        if let encoded = payload.encodeJSON() {
            content.draggable(encoded) {
                MessageDragPreviewView(
                    payload: payload,
                    localeCode: store.effectiveLocaleCode
                )
            }
        } else {
            content
        }
    }
}

// MARK: - Sidebar Drop Target Modifier

/// Highlights eligible sidebar rows during drag hover and dispatches validated drops to `AppStore`.
/// Unsupported read-only targets intentionally omit `.dropDestination` so they never show acceptance rings.
struct SidebarDropTargetModifier: ViewModifier {
    let target: SidebarDropTarget
    @Bindable var store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isTargeted: Bool = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if !target.isDropSupported {
            content
        } else {
            let accent = target.isDestructive ? palette.accentDanger : palette.accentPrimary
            let fill = target.isDestructive ? palette.accentDangerSoft : palette.accentPrimarySoft
            let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius)

            content
                .background {
                    if isTargeted {
                        rowShape.fill(fill)
                    }
                }
                .overlay {
                    if isTargeted {
                        rowShape.strokeBorder(
                            accent.opacity(palette.isDark ? 0.85 : 0.72),
                            lineWidth: 1.5
                        )
                    }
                }
                .animation(
                    PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion),
                    value: isTargeted
                )
                .dropDestination(for: String.self) { items, _ in
                    guard let payload = items.lazy.compactMap(MessageDragPayload.decodeJSON).first else {
                        return false
                    }
                    let eligibility = MessageDragDropValidator.evaluate(payload: payload, target: target)
                    Task { @MainActor in
                        _ = await store.handleSidebarDrop(payload, onto: target)
                    }
                    return eligibility.isAccepted
                } isTargeted: { targeted in
                    isTargeted = targeted
                }
        }
    }
}

package extension View {
    func messageRowDraggable(_ message: MessageSummary, store: AppStore) -> some View {
        modifier(MessageRowDraggableModifier(message: message, store: store))
    }

    func sidebarDropTarget(_ target: SidebarDropTarget, store: AppStore) -> some View {
        modifier(SidebarDropTargetModifier(target: target, store: store))
    }
}
