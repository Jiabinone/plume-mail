import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Sidebar Smart Tools row launching the Inbox AI Bilingual Eisenhower Priority & Effort Matrix Studio.
package struct InboxEisenhowerMatrixSidebarRow: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var showMatrixStudio: Bool = false

    private var localeCode: String { store.effectiveLocaleCode }

    private var urgentCount: Int {
        InboxEisenhowerMatrixEngine.quickQ1Count(messages: store.messages)
    }

    package init(store: AppStore) {
        self.store = store
    }

    package var body: some View {
        Button {
            showMatrixStudio = true
        } label: {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(palette.accentAi)
                    .frame(width: 20)

                Text(InboxEisenhowerMatrixL10n.string("matrix.sidebar.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary.opacity(0.9))
                    .lineLimit(1)

                Spacer(minLength: PlumeMetrics.space1)

                if urgentCount > 0 {
                    Text("\(urgentCount)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(palette.accentDanger)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.accentDangerSoft))
                }
            }
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius)
                    .fill(isHovered ? palette.surfaceHover : .clear)
            )
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius))
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985, pressedOpacity: 0.94))
        .focusEffectDisabled()
        .help(InboxEisenhowerMatrixL10n.string("matrix.sidebar.help", localeCode: localeCode))
        .onHover { hovering in
            isHovered = hovering
        }
        .sheet(isPresented: $showMatrixStudio) {
            InboxEisenhowerMatrixStudioSheetView(store: store)
        }
    }
}
