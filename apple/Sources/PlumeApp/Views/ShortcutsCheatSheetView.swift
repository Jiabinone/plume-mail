import PlumeModels
import SwiftUI

struct ShortcutsCheatSheetView: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @FocusState private var isFocused: Bool

    private var groups: [ShortcutGroup] {
        ShortcutsCatalog.groups(
            localeCode: store.effectiveLocaleCode,
            otpShortcutDisplay: store.otpQuickPasteShortcut.displayString
        )
    }

    private let columns: [GridItem] = [
        GridItem(.flexible(), spacing: PlumeMetrics.space4, alignment: .top),
        GridItem(.flexible(), spacing: PlumeMetrics.space4, alignment: .top),
    ]

    var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(),
            elevation: .floating
        ) {
            VStack(spacing: 0) {
                headerBar

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                ScrollView {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: PlumeMetrics.space4) {
                        ForEach(groups) { group in
                            groupCard(group)
                        }
                    }
                    .padding(PlumeMetrics.space4)
                }
                .frame(maxHeight: 460)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                footerBar
            }
        }
        .frame(width: 680)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear {
            isFocused = true
        }
        .onKeyPress(.escape) {
            closeSheet()
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "?")) { _ in
            closeSheet()
            return .handled
        }
    }

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        palette.accentPrimary.opacity(palette.isDark ? 0.32 : 0.22),
                        lineWidth: 1
                    )
                Image(systemName: "keyboard")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(store.l("shortcuts.title"))
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(store.l("shortcuts.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space3)

            Button {
                closeSheet()
            } label: {
                PlumeKeycapBadge(text: "ESC")
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .accessibilityLabel(store.l("action.close"))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3 + 1)
    }

    private func groupCard(_ group: ShortcutGroup) -> some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: group.icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                    .frame(width: 16, alignment: .center)
                Text(group.title)
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, PlumeMetrics.space2 + 1)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            VStack(spacing: 0) {
                ForEach(Array(group.entries.enumerated()), id: \.element.id) { index, entry in
                    HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                        Text(entry.title)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        HStack(spacing: 4) {
                            ForEach(entry.keys, id: \.self) { key in
                                PlumeKeycapBadge(text: key)
                            }
                        }
                        .fixedSize()
                    }
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.vertical, 7)

                    if index < group.entries.count - 1 {
                        Rectangle()
                            .fill(palette.borderSubtle.opacity(0.65))
                            .frame(height: 1)
                            .padding(.leading, PlumeMetrics.space3)
                    }
                }
            }
        }
        .background(
            cardShape.fill(
                palette.isDark
                    ? palette.surfaceSubtle.opacity(0.45)
                    : palette.surfaceSubtle.opacity(0.65)
            )
        )
        .overlay(
            cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(store.l("shortcuts.footer"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceSubtle.opacity(0.6))
    }

    private func closeSheet() {
        PlumeMotion.perform(PlumeMotion.keyboard) {
            store.showShortcutsSheet = false
        }
    }
}
