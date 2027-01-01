import Foundation
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

struct ShortcutChordGuide: View {
    let title: String
    let localeCode: String
    let guide: ShortcutChordGuideContent
    @Binding var showsAll: Bool

    @Environment(\.plumePalette) private var palette

    var body: some View {
        if showsAll {
            destinationList
        } else {
            summary
        }
    }

    private var summary: some View {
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
                showsAll = true
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize()
        }
    }

    private var destinationList: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space3) {
                Button {
                    showsAll = false
                } label: {
                    Label(l("shortcuts.goto.back"), systemImage: "chevron.left")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                Text(title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .accessibilityAddTraits(.isHeader)
            }

            Text(instructions)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 12)], spacing: 8) {
                ForEach(guide.destinations) { destination in
                    HStack {
                        Image(systemName: destination.icon)
                            .foregroundStyle(palette.accentPrimary)
                            .frame(width: 18)
                            .accessibilityHidden(true)
                        Text(destination.title)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer(minLength: PlumeMetrics.space2)
                        sequence(destination)
                    }
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.vertical, PlumeMetrics.space2)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .accessibilityElement(children: .combine)
                }
            }
        }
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

    private func sequence(_ entry: ShortcutChordGuideContent.Destination) -> some View {
        let first = "G"
        let second = entry.keycap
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
