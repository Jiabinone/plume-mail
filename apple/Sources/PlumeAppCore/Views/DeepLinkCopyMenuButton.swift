import PlumeModels
import SwiftUI

package struct DeepLinkCopyMenuButton: View {
    package let summary: MessageSummary
    package let store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering: Bool = false


    package init(
        summary: MessageSummary,
        store: AppStore
    ) {
        self.summary = summary
        self.store = store
    }
    package var body: some View {
        let localeCode = store.effectiveLocaleCode
        let helpText = DeepLinkL10n.string("deeplink.menu.help", localeCode: localeCode)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        Menu {
            Section(DeepLinkL10n.string("deeplink.menu.section_copy", localeCode: localeCode)) {
                Button {
                    DeepLinkCopyService.copy(.deepLink, for: summary, store: store)
                } label: {
                    Label(
                        DeepLinkL10n.string("deeplink.action.copy_deep_link", localeCode: localeCode),
                        systemImage: "link"
                    )
                }

                Button {
                    DeepLinkCopyService.copy(.markdownLink, for: summary, store: store)
                } label: {
                    Label(
                        "\(DeepLinkL10n.string("deeplink.action.copy_markdown", localeCode: localeCode))  ⇧⌘C",
                        systemImage: "doc.on.doc"
                    )
                }

                Button {
                    DeepLinkCopyService.copy(.taskSnippet, for: summary, store: store)
                } label: {
                    Label(
                        DeepLinkL10n.string("deeplink.action.copy_task_snippet", localeCode: localeCode),
                        systemImage: "checklist"
                    )
                }
            }
        } label: {
            Image(systemName: "link")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isHovering ? palette.inkPrimary : palette.inkSecondary)
                .frame(width: PlumeMetrics.iconButtonSize, height: PlumeMetrics.iconButtonSize)
                .background(shape.fill(isHovering ? palette.surfaceHover : .clear))
                .contentShape(shape)
                .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovering)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
        .onHover { isHovering = $0 }
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}
