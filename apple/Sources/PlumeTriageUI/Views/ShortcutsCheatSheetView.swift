import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

package struct ShortcutsCheatSheetView: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette
    @FocusState private var isFocused: Bool
    @State private var shortcutStore = KeyboardShortcutStore.shared
    @State private var showStudioSheet: Bool = false
    @State private var showChordGuide = false
    @State private var gridContentHeight: CGFloat = 0

    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    private var groups: [ShortcutGroup] {
        ShortcutsCatalog.groups(
            localeCode: store.effectiveLocaleCode,
            otpShortcutDisplay: store.otpQuickPasteShortcut.displayString,
            customBindings: shortcutStore.resolvedBindings
        )
    }

    private var chordGuide: some View {
        let locale = store.effectiveLocaleCode
        return ShortcutChordGuide(
            title: GoToChordL10n.string("shortcuts.item.goto_chords", localeCode: locale),
            localeCode: locale,
            guide: ShortcutsCatalog.goToChordGuide(
                localeCode: locale, resolvedBindings: shortcutStore.resolvedBindings
            ),
            showsAll: $showChordGuide
        )
    }

    private let columns: [GridItem] = [
        GridItem(.flexible(), spacing: PlumeMetrics.space4, alignment: .top),
        GridItem(.flexible(), spacing: PlumeMetrics.space4, alignment: .top),
    ]


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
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
                    Group {
                        if showChordGuide {
                            chordGuide
                        } else {
                            LazyVGrid(columns: columns, alignment: .leading, spacing: PlumeMetrics.space4) {
                                ForEach(groups) { group in
                                    groupCard(group)
                                }
                            }
                        }
                    }
                    .padding(PlumeMetrics.space4)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { height in
                        gridContentHeight = height
                    }
                }
                .id(showChordGuide)
                .frame(maxHeight: min(gridContentHeight > 0 ? gridContentHeight : 540, 560))

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                footerBar
            }
        }
        .frame(maxWidth: 680)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear {
            isFocused = true
        }
        .task(id: isDemoActive) {
            shortcutStore.configureDemoModeIfNeeded(isDemo: isDemoActive)
        }
        .onKeyPress(.escape) {
            guard !showStudioSheet else { return .ignored }
            closeSheet()
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "?")) { _ in
            guard !showStudioSheet else { return .ignored }
            closeSheet()
            return .handled
        }
        .sheet(isPresented: $showStudioSheet) {
            KeyboardShortcutsStudioSheetView(store: store, shortcutStore: shortcutStore)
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

            Text(shortcutStore.activePreset.localizedTitle(localeCode: store.effectiveLocaleCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule(style: .continuous).fill(palette.accentPrimarySoft))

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
                    Group {
                        if entry.id == "shortcuts.item.goto_chords" {
                            chordGuide
                        } else {
                            HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                                Text(entry.title)
                                    .plumeFont(PlumeTypography.callout)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                HStack(spacing: 4) {
                                    ForEach(Array(entry.keys.enumerated()), id: \.offset) { _, key in
                                        PlumeKeycapBadge(text: key)
                                    }
                                }
                                .fixedSize()
                            }
                        }
                    }
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.vertical, 5)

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
            Text(store.lf("shortcuts.footer", shortcutStore.resolvedBindings[.cheatSheet]?.displayString ?? "⌘/"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer(minLength: 0)
            Button(KeyboardShortcutL10n.string("shortcuts.cheatsheet.customize", localeCode: store.effectiveLocaleCode)) {
                showStudioSheet = true
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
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
