import Foundation
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

struct ShortcutChordGuide: View {
    let title: String
    let localeCode: String
    let guide: ShortcutChordGuideContent

    @Environment(\.plumePalette) private var palette
    @State private var isPresented = false

    var body: some View {
        HStack(spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)

                if let example = guide.example {
                    HStack(spacing: 6) {
                        sequence(example)
                        Text(example.title)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    Text(l("shortcuts.goto.blocked_short"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(l("shortcuts.goto.all_keys")) {
                isPresented = true
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize()
            .popover(isPresented: $isPresented, arrowEdge: .trailing) {
                destinationList
            }
        }
    }

    private var destinationList: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(title)
                .plumeFont(PlumeTypography.sectionHeader)
                .accessibilityAddTraits(.isHeader)

            Text(instructions)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            ScrollView {
                VStack(spacing: PlumeMetrics.space2) {
                    ForEach(guide.destinations) { destination in
                        HStack {
                            Text(destination.title)
                                .plumeFont(PlumeTypography.callout)
                            Spacer(minLength: PlumeMetrics.space2)
                            sequence(destination)
                        }
                        .opacity(guide.blockingActions.isEmpty ? 1 : 0.6)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.trailing, 6)
            }
            .frame(height: 260)
        }
        .padding(PlumeMetrics.space4)
        .frame(width: 270)
    }

    private var instructions: String {
        guard !guide.blockingActions.isEmpty else {
            return l("shortcuts.goto.instructions")
        }
        let actions = guide.blockingActions
            .map { $0.localizedTitle(localeCode: localeCode) }
            .joined(separator: " / ")
        let key = guide.blockingActions.count == 1 ? "shortcuts.goto.blocked" : "shortcuts.goto.duplicate"
        return String(format: l(key), actions)
    }

    private func sequence(_ entry: ShortcutEntry) -> some View {
        let first = entry.keys[0]
        let second = entry.keys[1]
        return HStack(spacing: 4) {
            PlumeKeycapBadge(text: first)
            Image(systemName: "arrow.right")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(palette.inkSecondary)
            PlumeKeycapBadge(text: second)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            String(format: l("shortcuts.goto.sequence"), first, second == "," ? l("shortcuts.goto.comma") : second)
        )
    }

    private func l(_ key: String) -> String {
        GoToChordL10n.string(key, localeCode: localeCode)
    }
}
