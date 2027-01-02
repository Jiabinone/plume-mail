import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import PlumeTriageUI
import SwiftUI

struct CommandPaletteView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var query: String = ""
    @State var liveSearchResults: [MessageSummary] = []
    @State var isSearchingMessages: Bool = false
    @State var liveSearchTask: Task<Void, Never>? = nil
    @State var recentCommandIds: [String] = []
    @State var smartActionContacts: [ContactCandidate] = []
    @State var aiTranslatorTargetOverride: TranslationTargetLanguage? = nil
    @State var aiTranslatorTone: CommandPaletteAiTone = .natural
    @State var aiTranslatorResult: CommandPaletteAiTranslationResult? = nil
    @State var aiTranslatorLoading: Bool = false
    @State var aiBackTranslating: Bool = false
    @State var aiTranslatorError: String? = nil
    @State var aiTranslatorTask: Task<Void, Never>? = nil
    @State var aiBackTranslateTask: Task<Void, Never>? = nil
    @State private var selectedIndex: Int = 0
    @State private var hoveredId: String? = nil
    @State private var shouldScrollToSelection: Bool = false
    @FocusState private var searchFocused: Bool

    enum PaletteGroup: Equatable {
        case smartAction
        case recent
        case selection
        case action
        case labelOrView
        case view
        case message
    }

    struct PaletteItem: Identifiable {
        let id: String
        let group: PaletteGroup
        let title: String
        let subtitle: String
        let searchKeywords: String
        let icon: String
        let iconTintColorName: String?
        let trailingMeta: String?
        let isUnreadIndicator: Bool
        let shortcut: String?
        let action: @MainActor () -> Void

        init(
            id: String,
            group: PaletteGroup,
            title: String,
            subtitle: String,
            searchKeywords: String,
            icon: String,
            iconTintColorName: String? = nil,
            trailingMeta: String? = nil,
            isUnreadIndicator: Bool = false,
            shortcut: String?,
            action: @escaping @MainActor () -> Void
        ) {
            self.id = id
            self.group = group
            self.title = title
            self.subtitle = subtitle
            self.searchKeywords = searchKeywords
            self.icon = icon
            self.iconTintColorName = iconTintColorName
            self.trailingMeta = trailingMeta
            self.isUnreadIndicator = isUnreadIndicator
            self.shortcut = shortcut
            self.action = action
        }
    }

    private struct PaletteSectionEntry: Identifiable {
        let id: String
        let title: String
        let entries: [(offset: Int, element: PaletteItem, subtitle: String?)]
    }

    var body: some View {
        let localeCode = store.effectiveLocaleCode
        let parsed = parsedQuery
        let items = filteredItems
        let sections = groupedSections(from: items, localeCode: localeCode)
        let computedHeight = items.isEmpty ? 96 : CommandPaletteViewport.height(
            for: sections.map { section in section.entries.map { $0.subtitle != nil } }
        )

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(),
            elevation: .floating
        ) {
            VStack(spacing: 0) {
                // Search Bar
                HStack(spacing: PlumeMetrics.space2 + 2) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(query.isEmpty ? palette.inkSecondary : palette.accentPrimary)

                    TextField(store.l("palette.placeholder"), text: $query)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.windowTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .focused($searchFocused)
                        .onSubmit {
                            if parsedQuery.scope == .aiTranslate {
                                triggerImmediateAiTranslation()
                            } else {
                                executeSelected(from: items)
                            }
                        }

                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(store.l("list.search.clear"))
                    }

                    Button {
                        closePalette()
                    } label: {
                        PlumeKeycapBadge(text: "ESC")
                    }
                    .buttonStyle(PlumePressButtonStyle())
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, PlumeMetrics.space3 + 1)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                // Scope Prefix Chips Strip
                scopeChipStrip(activeScope: parsed.scope, localeCode: localeCode)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                // Results List or Inline AI Translator Studio
                if parsed.scope == .aiTranslate {
                    commandPaletteAiTranslatorPanel(term: parsed.term, localeCode: localeCode)
                } else if items.isEmpty {
                    VStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: parsed.scope == .messages ? "envelope" : "magnifyingglass")
                            .font(.system(size: 18, weight: .regular))
                            .foregroundStyle(palette.inkTertiary)
                        Text(emptyStateMessage(for: parsed, localeCode: localeCode))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                        if parsed.scope == .all {
                            Text(CommandPaletteJumpL10n.string("palette.live.hint", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkTertiary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: computedHeight)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: CommandPaletteViewport.gap) {
                                ForEach(Array(sections.enumerated()), id: \.element.id) { sectionIdx, section in
                                    sectionHeader(section.title)
                                        .padding(.top, sectionIdx == 0 ? 0 : CommandPaletteViewport.groupGap)
                                    ForEach(section.entries, id: \.element.id) { entry in
                                        paletteRow(item: entry.element, index: entry.offset, displayedSubtitle: entry.subtitle)
                                    }
                                }
                            }
                            .padding(.horizontal, PlumeMetrics.space2)
                        }
                        .contentMargins(.vertical, CommandPaletteViewport.inset, for: .scrollContent)
                        .frame(height: computedHeight)
                        .onChange(of: selectedIndex) { _, newIdx in
                            guard shouldScrollToSelection, items.indices.contains(newIdx) else { return }
                            shouldScrollToSelection = false
                            // Strictly 0ms keyboard scroll (PlumeMotion.keyboard == nil)
                            proxy.scrollTo(items[newIdx].id, anchor: .center)
                        }
                    }
                }

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                // Footer Hint Bar
                HStack(spacing: PlumeMetrics.space2) {
                    Text(store.l("palette.footer_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                    Spacer()
                    Text(
                        parsed.scope == .aiTranslate
                            ? activeTranslatorTargetLanguage(for: parsed.term).nativeName
                            : "\(items.count)"
                    )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, PlumeMetrics.space2)
                .background(palette.surfaceSubtle.opacity(0.6))
            }
        }
        .frame(width: 520)
        .onAppear {
            loadRecentCommandIds()
            loadSmartActionContacts()
            shouldScrollToSelection = false
            selectedIndex = 0
            searchFocused = true
        }
        .onDisappear {
            cancelLiveMessageSearch()
            cancelAiTranslatorTasks()
        }
        .task {
            try? await Task.sleep(for: .milliseconds(30))
            guard !Task.isCancelled else { return }
            searchFocused = true
        }
        .onChange(of: query) { _, newValue in
            shouldScrollToSelection = false
            selectedIndex = 0
            scheduleLiveMessageSearch(for: newValue)
            handleAiTranslatorQueryChange(newValue)
        }
        .onChange(of: items.count) { _, newCount in
            if newCount == 0 {
                selectedIndex = 0
            } else if selectedIndex >= newCount {
                selectedIndex = newCount - 1
            }
        }
        .onKeyPress(.downArrow) {
            guard parsedQuery.scope != .aiTranslate, !items.isEmpty else { return .ignored }
            shouldScrollToSelection = true
            selectedIndex = (selectedIndex + 1) % items.count
            return .handled
        }
        .onKeyPress(.upArrow) {
            guard parsedQuery.scope != .aiTranslate, !items.isEmpty else { return .ignored }
            shouldScrollToSelection = true
            selectedIndex = (selectedIndex - 1 + items.count) % items.count
            return .handled
        }
        .onKeyPress(.return) {
            if parsedQuery.scope == .aiTranslate {
                triggerImmediateAiTranslation()
                return .handled
            }
            executeSelected(from: items)
            return .handled
        }
        .onKeyPress(.escape) {
            closePalette()
            return .handled
        }
    }

    private func groupedSections(
        from items: [PaletteItem],
        localeCode: String
    ) -> [PaletteSectionEntry] {
        let indexed = Array(items.enumerated())
        let context = selectionContext
        let groupSpecs: [(group: PaletteGroup, id: String, title: String)] = [
            (.smartAction, "smartAction", CommandPaletteSmartActionL10n.string("palette.section.smart_actions", localeCode: localeCode)),
            (.recent, "recent", CommandPaletteJumpL10n.string("palette.section.recent", localeCode: localeCode)),
            (.selection, "selection", selectionSectionTitle),
            (.action, "action", store.l("palette.section.actions")),
            (.labelOrView, "labelOrView", CommandPaletteJumpL10n.string("palette.section.labels_views", localeCode: localeCode)),
            (.view, "view", store.l("palette.section.views")),
            (.message, "message", CommandPaletteJumpL10n.string("palette.section.messages", localeCode: localeCode)),
        ]
        return groupSpecs.compactMap { spec in
            let entries = indexed.filter { $0.element.group == spec.group }.map { entry in
                let subtitle = CommandPaletteSelectionPresentation.displayedSubtitle(
                    for: entry.element, selectionContext: context
                )
                return (entry.offset, entry.element, subtitle)
            }
            guard !entries.isEmpty else { return nil }
            return PaletteSectionEntry(id: spec.id, title: spec.title, entries: entries)
        }
    }

    @ViewBuilder
    private func scopeChipStrip(activeScope: CommandPaletteScope, localeCode: String) -> some View {
        let chips: [(scope: CommandPaletteScope, key: String)] = [
            (.all, "palette.scope.all"),
            (.commands, "palette.scope.commands"),
            (.labelsAndViews, "palette.scope.labels"),
            (.messages, "palette.scope.messages"),
            (.aiTranslate, "palette.scope.ai_translate"),
        ]
        HStack(spacing: 6) {
            ForEach(chips, id: \.scope) { chip in
                let isActive = activeScope == chip.scope
                Button {
                    let targetScope: CommandPaletteScope =
                        (isActive && chip.scope != .all) ? .all : chip.scope
                    query = CommandPaletteParsedQuery.applyingScope(targetScope, to: query)
                    searchFocused = true
                } label: {
                    Text(CommandPaletteJumpL10n.string(chip.key, localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(isActive ? .semibold : .medium)
                        .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(isActive ? palette.accentPrimarySoft : palette.surfaceSubtle)
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                isActive
                                    ? palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.25)
                                    : palette.borderSubtle,
                                lineWidth: 0.75
                            )
                        )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97, pressedOpacity: 0.9))
                .focusEffectDisabled()
            }

            Spacer(minLength: PlumeMetrics.space2)

            if isSearchingMessages {
                HStack(spacing: 5) {
                    ProgressView()
                        .controlSize(.mini)
                    Text(CommandPaletteJumpL10n.string("palette.live.searching", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(palette.surfaceSubtle.opacity(0.45))
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .plumeFont(PlumeTypography.sectionHeader)
            .foregroundStyle(palette.inkTertiary)
            .lineLimit(1)
            .truncationMode(.tail)
            .help(title)
            .padding(.horizontal, PlumeMetrics.space3)
            .frame(height: CommandPaletteViewport.header)
    }

    @ViewBuilder
    private func paletteRow(item: PaletteItem, index: Int, displayedSubtitle: String?) -> some View {
        let isSelected = index == selectedIndex
        let isHovered = hoveredId == item.id
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let customTint = item.iconTintColorName.map { plumeLabelColor($0, palette: palette) }

        Button {
            recordCommandExecution(item)
            closePalette()
            item.action()
        } label: {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                Group {
                    if item.id.hasPrefix("label-"), let swatch = customTint {
                        Circle()
                            .fill(swatch)
                            .frame(width: 10, height: 10)
                    } else {
                        Image(systemName: item.icon)
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(
                                customTint ?? (isSelected ? palette.accentPrimary : palette.inkSecondary)
                            )
                    }
                }
                .frame(width: 22, height: 22)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        if item.isUnreadIndicator {
                            Circle()
                                .fill(palette.accentPrimary)
                                .frame(width: 6, height: 6)
                        }
                        Text(item.title)
                            .plumeFont(isSelected ? PlumeTypography.rowSenderUnread : PlumeTypography.rowSenderRead)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                    }
                    if let displayedSubtitle {
                        Text(displayedSubtitle)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 6) {
                    if let meta = item.trailingMeta {
                        Text(meta)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                    }
                    if let shortcut = item.shortcut {
                        PlumeKeycapBadge(text: shortcut, prominent: isSelected)
                    }
                    if isSelected {
                        PlumeKeycapBadge(text: "⏎", prominent: true)
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .frame(height: CommandPaletteViewport.rowHeight(hasSubtitle: displayedSubtitle != nil))
            .background(
                rowShape.fill(
                    isSelected
                        ? palette.surfaceSelection
                        : (isHovered ? palette.surfaceHover : Color.clear)
                )
            )
            .overlay(
                rowShape.strokeBorder(
                    isSelected ? palette.surfaceSelectionBorder : Color.clear,
                    lineWidth: 1
                )
            )
            .contentShape(rowShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99, pressedOpacity: 0.94))
        .id(item.id)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onHover { hovering in
            hoveredId = hovering ? item.id : (hoveredId == item.id ? nil : hoveredId)
            if hovering {
                shouldScrollToSelection = false
                selectedIndex = index
            }
        }
    }

    func closePalette() {
        // Strictly 0ms open/close (PlumeMotion.keyboard == nil)
        PlumeMotion.perform(PlumeMotion.keyboard) {
            store.showCommandPalette = false
        }
    }

    private func executeSelected(from items: [PaletteItem]) {
        guard items.indices.contains(selectedIndex) else { return }
        let target = items[selectedIndex]
        recordCommandExecution(target)
        closePalette()
        target.action()
    }

    private var selectionSectionTitle: String {
        let baseTitle = TriageFlowL10n.string(
            "palette.section.selection",
            localeCode: store.effectiveLocaleCode
        )
        guard let selectionContext else { return baseTitle }
        return store.selectedMessages.count == 1
            ? "\(baseTitle) · \(selectionContext)"
            : selectionContext
    }

    func tomorrowNineAm() -> Date {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date().addingTimeInterval(86400)
        return Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    func runExport(_ operation: @escaping @MainActor () async throws -> URL?) {
        Task {
            do {
                if let url = try await operation() {
                    store.showActionToast(store.lf("export.toast.saved", url.lastPathComponent))
                }
            } catch {
                store.showActionToast(store.lf("export.toast.failed", error.localizedDescription))
            }
        }
    }

    func shortcutForSmartFolder(_ sf: SmartFolder) -> String? {
        switch sf {
        case .unifiedInbox: "⌘1"
        case .needsReply: "⌘2"
        case .verificationCodes: "⌘3"
        case .starred: "⌘4"
        case .tempMail: "⌘5"
        default: nil
        }
    }
}
