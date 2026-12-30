import PlumeModels
import SwiftUI

struct MessageListView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @FocusState private var isSearchFocused: Bool
    @Namespace private var splitInboxNamespace
    @State private var hoveredSplitTab: InboxTriageFilter? = nil
    @State private var showQuickFilterPopover: Bool = false
    @State private var quickFilterFromDraft: String = ""
    @State private var showSaveViewPopover: Bool = false
    @State private var saveViewNameDraft: String = ""
    @State private var saveViewIconDraft: String = "bookmark.fill"
    @State private var saveViewColorDraft: String = "indigo"
    @State private var isSavingView: Bool = false
    @State private var showBulkLabelPopover: Bool = false

    private var isBulkSelecting: Bool {
        if case .smart(.scheduled) = store.selection {
            return false
        }
        return store.selectedMessageIds.count > 1
    }

    private var dateSections: [MessageDateSection<MessageSummary>] {
        MessageDateGroup.groupMessages(store.messages)
    }

    var body: some View {
        VStack(spacing: 0) {
            if case .smart(.scheduled) = store.selection {
                scheduledHeaderBar
            } else {
                searchAndFilterHeader
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
                .overlay(alignment: .bottom) {
                    HairlineSyncProgressBar(activity: store.syncActivity, isSyncing: store.isSyncing)
                }

            ZStack(alignment: .bottom) {
                contentBody

                VStack(spacing: PlumeMetrics.space2) {
                    if let undoEntry = store.activeTriageUndoEntry {
                        TriageUndoToastView(
                            entry: undoEntry,
                            localeCode: store.effectiveLocaleCode,
                            isUndoing: store.isPerformingTriageUndo,
                            onUndo: {
                                Task { await store.performTriageUndo() }
                            },
                            onDismiss: {
                                store.dismissTriageUndoToast()
                            }
                        )
                        .transition(PlumeMotion.scaleRevealTransition(anchor: .bottom, reduceMotion: reduceMotion))
                    }

                    if isBulkSelecting {
                        bulkActionBar
                            .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
                    }
                }
                .padding(.horizontal, PlumeMetrics.space3)
                .padding(.bottom, PlumeMetrics.space3)
            }
            .animation(
                PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                value: isBulkSelecting
            )
            .animation(
                PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                value: store.activeTriageUndoEntry?.id
            )
        }
        .background(palette.canvasList)
        .navigationTitle(headerTitle)
        .alert(store.l("trash.empty_confirm.title"), isPresented: $store.showEmptyTrashConfirm) {
            Button(store.l("action.cancel"), role: .cancel) {}
            Button(store.l("trash.empty_confirm.confirm"), role: .destructive) {
                Task { await store.emptyCurrentTrash() }
            }
        } message: {
            Text(store.lf("trash.empty_confirm.message", Int64(store.messages.count)))
        }
    }

    // MARK: - Compact Unified Header

    private var scheduledHeaderBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(store.lf("scheduled.count", Int64(store.outboxItems.count)))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var searchAndFilterHeader: some View {
        VStack(spacing: 6) {
            // Refined search capsule
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isSearchFocused ? palette.accentPrimary : palette.inkTertiary)
                    .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isSearchFocused)

                TextField(store.l("search.placeholder"), text: $store.searchText)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .focused($isSearchFocused)
                    .onSubmit {
                        Task { await store.loadMessages() }
                    }
                    .onChange(of: store.searchText) { oldValue, newValue in
                        store.handleSearchTextChanged(from: oldValue, to: newValue)
                    }

                if store.isLoadingMessages && !store.isParsingAiSearch {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.68)
                        .frame(width: 14, height: 14)
                }

                if !store.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    aiSearchParseButton
                    saveViewBookmarkButton
                }

                if !store.searchText.isEmpty {
                    PlumeIconButton(
                        systemImage: "xmark.circle.fill",
                        size: 20,
                        iconSize: 12,
                        helpText: store.l("list.search.clear"),
                        accessibilityLabelText: store.l("list.search.clear")
                    ) {
                        store.activeSavedSearchId = nil
                        store.clearSearch()
                    }
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .fill(palette.surfaceCard)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .strokeBorder(
                        isSearchFocused
                            ? palette.accentPrimary.opacity(palette.isDark ? 0.65 : 0.48)
                            : (palette.increasedContrast ? palette.borderStrong : palette.borderSubtle),
                        lineWidth: 1
                    )
            )
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isSearchFocused)

            let activeChips = store.parsedSearchChips
            if !activeChips.isEmpty {
                activeSearchChipsBar(activeChips)
            }

            if let explanation = store.aiSearchExplanation, !explanation.isEmpty {
                aiSearchExplanationPill(explanation)
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }

            if store.selection == .smart(.unifiedInbox)
                && store.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                inboxTriageFilterBar
            }

            // Compact filter & metadata row
            let showArchiveAllPromos = !InboxTriageFilter.noiseArchiveTargets(
                in: store.messages,
                isUnifiedInbox: store.selection == .smart(.unifiedInbox),
                activeFilter: store.inboxTriageFilter,
                isLoading: store.isLoadingMessages,
                searchText: store.searchText
            ).isEmpty
            let showMarkAllRead = !InboxTriageFilter.markAllReadTargets(
                in: store.messages,
                isUnifiedInbox: store.selection == .smart(.unifiedInbox),
                activeFilter: store.inboxTriageFilter,
                isLoading: store.isLoadingMessages,
                searchText: store.searchText
            ).isEmpty
            let showEmptyTrash = store.isViewingTrash && !store.messages.isEmpty
            let showSearchScope = !store.searchText.isEmpty
            let showTrailingBatchAction = showArchiveAllPromos || showMarkAllRead || showEmptyTrash || showSearchScope

            HStack(spacing: 6) {
                unreadFilterPill

                quickFilterMenuButton

                Spacer(minLength: PlumeMetrics.space1)

                if showSearchScope {
                    searchScopePill
                }

                if showArchiveAllPromos {
                    archiveAllNoisePill
                }

                if showMarkAllRead {
                    markAllReadPill
                }

                if showEmptyTrash {
                    Button(role: .destructive) {
                        store.showEmptyTrashConfirm = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "trash")
                                .font(.system(size: 10.5, weight: .medium))
                            Text(store.l("action.empty_trash"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.accentDanger)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(palette.accentDangerSoft))
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentDanger.opacity(palette.isDark ? 0.34 : 0.24),
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .fixedSize(horizontal: true, vertical: false)
                }

                if !showTrailingBatchAction {
                    Text(store.lf("list.item_count", Int64(visibleItemCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.top, PlumeMetrics.space2)
        .padding(.bottom, PlumeMetrics.space2)
    }

    private func splitTabAccentColor(for filter: InboxTriageFilter) -> Color {
        switch filter {
        case .primary: palette.accentPrimary
        case .vip: palette.accentStar
        case .updates: palette.accentOtp
        case .newsletters: palette.accentAi
        case .promotions: palette.accentWarning
        case .all: palette.inkPrimary
        }
    }

    private var inboxTriageFilterBar: some View {
        HStack(spacing: 2) {
            ForEach(InboxTriageFilter.allCases) { filter in
                let isActive = store.inboxTriageFilter == filter
                let isHovered = hoveredSplitTab == filter
                let count = filter.count(from: store.smartCounts)
                let tint = splitTabAccentColor(for: filter)
                let title = filter.localizedTitle(localeCode: store.effectiveLocaleCode)

                Button {
                    Task { await store.setInboxTriageFilter(filter) }
                } label: {
                    HStack(spacing: isActive ? 4 : 2.5) {
                        Image(systemName: isActive ? filter.activeSystemImage : filter.systemImage)
                            .font(.system(size: isActive ? 10.5 : 11, weight: isActive ? .semibold : .medium))
                            .foregroundStyle(
                                isActive
                                    ? tint
                                    : (isHovered ? palette.inkPrimary : palette.inkSecondary)
                            )

                        if isActive {
                            Text(title)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }

                        if count > 0 && filter != .all {
                            Text(count > 99 ? "99+" : "\(count)")
                                .font(.system(size: isActive ? 9.5 : 9, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(
                                    isActive
                                        ? tint
                                        : (isHovered ? palette.inkSecondary : palette.inkTertiary)
                                )
                                .padding(.horizontal, isActive ? 4.5 : 2.5)
                                .padding(.vertical, 0.5)
                                .background {
                                    if isActive {
                                        Capsule().fill(tint.opacity(palette.isDark ? 0.18 : 0.13))
                                    }
                                }
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .frame(maxWidth: isActive ? nil : .infinity, minHeight: 22)
                    .padding(.horizontal, isActive ? 9 : 4)
                    .padding(.vertical, 2.5)
                    .background {
                        if isActive {
                            Capsule()
                                .fill(palette.surfaceCardElevated)
                                .overlay(
                                    Capsule().fill(tint.opacity(palette.isDark ? 0.10 : 0.06))
                                )
                                .overlay(
                                    Capsule().strokeBorder(
                                        tint.opacity(palette.isDark ? 0.34 : 0.22),
                                        lineWidth: 0.75
                                    )
                                )
                                .matchedGeometryEffect(id: "activeInboxSplitTab", in: splitInboxNamespace)
                        } else if isHovered {
                            Capsule().fill(palette.surfaceHover)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97, pressedOpacity: 0.92))
                .focusEffectDisabled()
                .layoutPriority(isActive ? 2 : 0)
                .onHover { hovering in
                    hoveredSplitTab = hovering ? filter : (hoveredSplitTab == filter ? nil : hoveredSplitTab)
                }
                .help(
                    store.lf(
                        "triage.filter.tooltip",
                        title,
                        Int64(count),
                        Int64(filter.shortcutIndex)
                    )
                )
                .accessibilityLabel(title)
            }
        }
        .padding(2.5)
        .background(Capsule().fill(palette.surfaceSubtle))
        .overlay(
            Capsule().strokeBorder(
                palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .animation(
            PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
            value: store.inboxTriageFilter
        )
    }

    private var markAllReadPill: some View {
        Button {
            Task { await store.markAllCurrentTabRead() }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "envelope.open")
                    .font(.system(size: 10.5, weight: .medium))
                Text(store.l("triage.action.mark_all_read"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(palette.accentPrimarySoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.24),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    private var archiveAllNoisePill: some View {
        Button {
            Task { await store.archiveAllInboxNoise() }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "archivebox")
                    .font(.system(size: 10.5, weight: .medium))
                Text(store.l("triage.action.archive_all"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(palette.accentPrimarySoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.24),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    private var unreadFilterPill: some View {
        Button {
            store.unreadOnly.toggle()
            Task { await store.loadMessages() }
        } label: {
            HStack(spacing: 4.5) {
                Image(systemName: store.unreadOnly ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    .font(.system(size: 11, weight: store.unreadOnly ? .semibold : .medium))
                Text(store.l("filter.unread"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(store.unreadOnly ? .semibold : .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(store.unreadOnly ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 3.5)
            .background(
                Capsule().fill(store.unreadOnly ? palette.accentPrimarySoft : palette.surfaceSubtle)
            )
            .overlay(
                Capsule().strokeBorder(
                    store.unreadOnly
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.38 : 0.26)
                        : (palette.increasedContrast ? palette.borderStrong : palette.borderSubtle),
                    lineWidth: 1
                )
            )
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: store.unreadOnly)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    private var aiSearchParseButton: some View {
        Button {
            Task { await store.parseSearchWithAI() }
        } label: {
            Group {
                if store.isParsingAiSearch {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.62)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                }
            }
            .frame(width: 22, height: 20)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                        lineWidth: 0.75
                    )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(store.isParsingAiSearch)
        .help(store.l(store.isParsingAiSearch ? "search.ai.parsing" : "search.ai.parse_help"))
        .accessibilityLabel(store.l(store.isParsingAiSearch ? "search.ai.parsing" : "search.ai.parse_help"))
    }

    private var trimmedSearchQuery: String {
        store.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchingSavedSearch: SavedSearch? {
        let q = trimmedSearchQuery
        guard !q.isEmpty else { return nil }
        if let activeId = store.activeSavedSearchId,
           let active = store.savedSearches.first(where: {
               $0.id == activeId && $0.query.trimmingCharacters(in: .whitespacesAndNewlines) == q
           }) {
            return active
        }
        return store.savedSearches.first {
            $0.query.trimmingCharacters(in: .whitespacesAndNewlines) == q
        }
    }

    private var saveViewBookmarkButton: some View {
        let isAlreadySaved = matchingSavedSearch != nil
        return Button {
            if let existing = matchingSavedSearch {
                saveViewNameDraft = existing.name
                saveViewIconDraft = existing.icon
                saveViewColorDraft = existing.color
            } else {
                saveViewNameDraft = ""
                saveViewIconDraft = "bookmark.fill"
                saveViewColorDraft = "indigo"
            }
            showSaveViewPopover.toggle()
        } label: {
            Image(systemName: isAlreadySaved ? "bookmark.fill" : "bookmark")
                .font(.system(size: 11.5, weight: isAlreadySaved ? .semibold : .medium))
                .foregroundStyle(isAlreadySaved ? palette.accentPrimary : palette.inkSecondary)
                .frame(width: 20, height: 20)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(isAlreadySaved ? palette.accentPrimarySoft : .clear)
                )
                .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(store.l("saved_views.save_button_help"))
        .accessibilityLabel(store.l("saved_views.save_button_help"))
        .popover(isPresented: $showSaveViewPopover, arrowEdge: .bottom) {
            saveViewPopoverContent
        }
    }

    private var saveViewPopoverContent: some View {
        let selectedTint = savedViewTint(for: saveViewColorDraft)
        let canSave = !saveViewNameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !trimmedSearchQuery.isEmpty
            && !isSavingView

        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text(store.l("saved_views.popover.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                Text(trimmedSearchQuery)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
                    )
            }

            TextField(store.l("saved_views.popover.name_placeholder"), text: $saveViewNameDraft)
                .textFieldStyle(.roundedBorder)
                .plumeFont(PlumeTypography.callout)
                .onSubmit {
                    if canSave {
                        submitSaveView()
                    }
                }

            VStack(alignment: .leading, spacing: 5) {
                Text(store.l("saved_views.popover.icon_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4),
                    spacing: 6
                ) {
                    ForEach(SavedSearch.presetIcons, id: \.self) { iconName in
                        let isPicked = saveViewIconDraft == iconName
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                saveViewIconDraft = iconName
                            }
                        } label: {
                            Image(systemName: iconName)
                                .font(.system(size: 13, weight: isPicked ? .semibold : .regular))
                                .foregroundStyle(isPicked ? selectedTint : palette.inkSecondary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 30)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(
                                            isPicked
                                                ? selectedTint.opacity(palette.isDark ? 0.22 : 0.14)
                                                : palette.surfaceSubtle
                                        )
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(
                                            isPicked
                                                ? selectedTint.opacity(palette.isDark ? 0.55 : 0.42)
                                                : palette.borderSubtle,
                                            lineWidth: isPicked ? 1.25 : 0.75
                                        )
                                )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(store.l("saved_views.popover.color_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)

                HStack(spacing: 10) {
                    ForEach(SavedSearch.presetColors, id: \.self) { colorToken in
                        let dotColor = savedViewTint(for: colorToken)
                        let isPicked = saveViewColorDraft == colorToken
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                saveViewColorDraft = colorToken
                            }
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(dotColor)
                                    .frame(width: 18, height: 18)
                                if isPicked {
                                    Circle()
                                        .strokeBorder(dotColor, lineWidth: 1.75)
                                        .frame(width: 24, height: 24)
                                }
                            }
                            .frame(width: 24, height: 24)
                            .contentShape(Circle())
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                    }
                    Spacer(minLength: 0)
                }
            }

            Button {
                submitSaveView()
            } label: {
                HStack(spacing: 6) {
                    if isSavingView {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.7)
                    }
                    Text(store.l("saved_views.popover.save"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(canSave ? palette.accentPrimary : palette.accentPrimary.opacity(0.45))
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(!canSave)
        }
        .padding(12)
        .frame(width: 248)
    }

    private func savedViewTint(for color: String) -> Color {
        switch color.lowercased() {
        case "indigo": palette.accentPrimary
        case "blue": .blue
        case "teal": palette.accentOtp
        case "purple": palette.accentAi
        case "amber": palette.accentStar
        case "green": palette.accentSuccess
        default: palette.accentPrimary
        }
    }

    private func submitSaveView() {
        let name = saveViewNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !trimmedSearchQuery.isEmpty, !isSavingView else { return }
        let existingId = matchingSavedSearch?.id ?? ""
        isSavingView = true
        Task {
            let saved = await store.saveSavedSearch(
                id: existingId,
                name: name,
                query: store.searchText,
                icon: saveViewIconDraft,
                color: saveViewColorDraft
            )
            isSavingView = false
            if saved != nil {
                showSaveViewPopover = false
            }
        }
    }

    private func activeSearchChipsBar(_ chips: [SearchFilterChip]) -> some View {
        PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
            ForEach(chips) { chip in
                SearchFilterChipView(
                    chip: chip,
                    store: store
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 1)
    }

    private func aiSearchExplanationPill(_ explanation: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(explanation)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            Button {
                store.dismissAiSearchExplanation()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(store.l("search.ai.dismiss_explanation"))
            .accessibilityLabel(store.l("search.ai.dismiss_explanation"))
        }
        .padding(.horizontal, 8.5)
        .padding(.vertical, 5)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.accentAiSoft)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(
                    palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22),
                    lineWidth: 0.75
                )
        )
    }

    private var quickFilterMenuButton: some View {
        let hasChips = !store.parsedSearchChips.isEmpty
        return Button {
            showQuickFilterPopover.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 10.5, weight: hasChips ? .semibold : .medium))
                Text(store.l("search.filter.menu_button"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(hasChips ? .semibold : .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(hasChips ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                Capsule().fill(hasChips ? palette.accentPrimarySoft : palette.surfaceSubtle)
            )
            .overlay(
                Capsule().strokeBorder(
                    hasChips
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.38 : 0.26)
                        : (palette.increasedContrast ? palette.borderStrong : palette.borderSubtle),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(store.l("search.filter.menu_help"))
        .popover(isPresented: $showQuickFilterPopover, arrowEdge: .bottom) {
            quickFilterPopoverContent
        }
    }

    private var quickFilterPopoverContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                quickFilterRowButton(
                    icon: "paperclip",
                    title: store.l("search.filter.quick.has_attachment")
                ) {
                    store.applySearchChip(SearchFilterChip(kind: .hasAttachment, value: "true"))
                    showQuickFilterPopover = false
                }
                quickFilterRowButton(
                    icon: "star.fill",
                    title: store.l("search.filter.quick.starred")
                ) {
                    store.applySearchChip(SearchFilterChip(kind: .starred, value: "true"))
                    showQuickFilterPopover = false
                }
                quickFilterRowButton(
                    icon: "crown.fill",
                    title: store.l("search.filter.quick.vip")
                ) {
                    store.applySearchChip(SearchFilterChip(kind: .vip, value: "true"))
                    showQuickFilterPopover = false
                }
                quickFilterRowButton(
                    icon: "pin.fill",
                    title: store.l("search.filter.quick.pinned")
                ) {
                    store.applySearchChip(SearchFilterChip(kind: .pinned, value: "true"))
                    showQuickFilterPopover = false
                }
                quickFilterRowButton(
                    icon: "calendar",
                    title: store.l("search.filter.quick.last_7_days")
                ) {
                    let dateStr = SearchQueryParser.utcDateString(daysAgo: 7)
                    store.applySearchChip(SearchFilterChip(kind: .after, value: dateStr))
                    showQuickFilterPopover = false
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 5) {
                Text(store.l("search.filter.quick.categories"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 4)

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 6),
                        GridItem(.flexible(), spacing: 6),
                    ],
                    spacing: 6
                ) {
                    ForEach(MailCategory.allCases) { cat in
                        Button {
                            store.applySearchChip(SearchFilterChip(kind: .category, value: cat.rawValue))
                            showQuickFilterPopover = false
                        } label: {
                            Text(cat.localizedTitle(localeCode: store.effectiveLocaleCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(palette.surfaceSubtle))
                                .overlay(
                                    Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75)
                                )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 5) {
                Text(store.l("search.filter.quick.from"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 4)

                HStack(spacing: 6) {
                    TextField(store.l("search.filter.quick.from_prompt"), text: $quickFilterFromDraft)
                        .textFieldStyle(.roundedBorder)
                        .plumeFont(PlumeTypography.caption)
                        .onSubmit {
                            applyQuickFromFilter()
                        }

                    Button {
                        applyQuickFromFilter()
                    } label: {
                        Text(store.l("search.chip.edit.apply"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.accentPrimarySoft)
                            )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .disabled(quickFilterFromDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            if store.accounts.count > 1 {
                Divider()

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("search.filter.quick.accounts"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 2)

                    ForEach(store.accounts) { account in
                        quickFilterRowButton(
                            icon: "at",
                            title: account.displayName
                        ) {
                            store.applySearchChip(SearchFilterChip(kind: .account, value: account.id))
                            showQuickFilterPopover = false
                        }
                    }
                }
            }
        }
        .padding(10)
        .frame(width: 236)
    }

    private func quickFilterRowButton(
        icon: String,
        title: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 14)
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle.opacity(0.65))
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    private func applyQuickFromFilter() {
        let trimmed = quickFilterFromDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.applySearchChip(SearchFilterChip(kind: .from, value: trimmed))
        quickFilterFromDraft = ""
        showQuickFilterPopover = false
    }

    private var searchScopePill: some View {
        HStack(spacing: 2) {
            scopeSegmentButton(title: store.l("search.scope.local"), isRemote: false)
            scopeSegmentButton(title: store.l("search.scope.remote"), isRemote: true)
        }
        .padding(2)
        .background(Capsule().fill(palette.surfaceSubtle))
        .overlay(
            Capsule().strokeBorder(
                palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    private func scopeSegmentButton(title: String, isRemote: Bool) -> some View {
        let isActive = store.remoteSearch == isRemote
        return Button {
            guard store.remoteSearch != isRemote else { return }
            store.remoteSearch = isRemote
            Task { await store.loadMessages() }
        } label: {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(isActive ? .semibold : .regular)
                .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
                .lineLimit(1)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill(isActive ? palette.surfaceCardElevated : .clear)
                )
                .overlay(
                    Capsule().strokeBorder(
                        isActive ? palette.borderSubtle : .clear,
                        lineWidth: 0.75
                    )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    // MARK: - Main Content Body

    @ViewBuilder
    private var contentBody: some View {
        if case .smart(.scheduled) = store.selection {
            scheduledOutboxList
        } else if store.isLoadingMessages && store.messages.isEmpty {
            ProgressView()
                .controlSize(.regular)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if store.messages.isEmpty {
            contextualEmptyStateView
        } else {
            messageList
        }
    }

    @ViewBuilder
    private var contextualEmptyStateView: some View {
        if !store.searchText.isEmpty {
            PlumeListEmptyState(
                systemImage: "magnifyingglass",
                title: store.l("list.search_empty.title"),
                subtitle: store.l("list.search_empty.description"),
                actionTitle: store.l("list.search.clear"),
                action: { store.clearSearch() }
            )
        } else if InboxZeroEligibility.shouldShowInboxZero(
            isUnifiedInbox: store.selection == .smart(.unifiedInbox),
            searchText: store.searchText,
            unreadOnly: store.unreadOnly,
            isLoading: store.isLoadingMessages,
            messageCount: store.messages.count
        ) {
            InboxZeroStateView(
                localeCode: store.effectiveLocaleCode,
                activeFilter: store.inboxTriageFilter,
                todayTriagedCount: store.todayTriagedCount,
                smartCounts: store.smartCounts,
                isSyncing: store.isSyncing,
                onJumpSmartFolder: { sf in
                    store.selectSidebar(.smart(sf))
                },
                onShowAllInbox: {
                    Task { await store.setInboxTriageFilter(.all) }
                },
                onSyncNow: {
                    Task { await store.syncAllAccounts() }
                }
            )
        } else {
            switch store.selection {
            case .smart(.snoozed):
                PlumeListEmptyState(
                    systemImage: "clock",
                    title: store.l("snoozed.empty.title"),
                    subtitle: store.l("snoozed.empty.description"),
                    actionTitle: nil,
                    action: nil
                )
            case .smart(.followUp):
                PlumeListEmptyState(
                    systemImage: "bell.badge",
                    title: store.l("followup.empty.title"),
                    subtitle: store.l("followup.empty.description"),
                    actionTitle: nil,
                    action: nil
                )
            case .smart(.unifiedInbox) where store.inboxTriageFilter != .all:
                let filter = store.inboxTriageFilter
                let filterTitle = filter.localizedTitle(localeCode: store.effectiveLocaleCode)
                PlumeListEmptyState(
                    systemImage: filter.systemImage,
                    title: store.lf("triage.filter.empty.title", filterTitle),
                    subtitle: store.l(
                        filter == .vip
                            ? "triage.filter.empty.vip_description"
                            : "triage.filter.empty.description"
                    ),
                    actionTitle: store.l("triage.filter.empty.show_all"),
                    action: {
                        Task { await store.setInboxTriageFilter(.all) }
                    }
                )
            case .label:
                PlumeListEmptyState(
                    systemImage: "tag",
                    title: store.l("list.empty.title"),
                    subtitle: store.l("list.empty.description"),
                    actionTitle: nil,
                    action: nil
                )
            default:
                PlumeListEmptyState(
                    systemImage: "tray",
                    title: store.l("list.empty.title"),
                    subtitle: store.l("list.empty.description"),
                    actionTitle: nil,
                    action: nil
                )
            }
        }
    }

    private var messageList: some View {
        let sections = dateSections
        let density = store.effectiveListDensity
        let bulkMode = isBulkSelecting

        return List(selection: $store.selectedMessageIds) {
            ForEach(sections) { section in
                PlumeDateDivider(
                    group: section.group,
                    localeCode: store.effectiveLocaleCode,
                    count: section.items.count
                )
                .selectionDisabled(true)
                .listRowSeparator(.hidden)
                .listRowBackground(palette.canvasList)
                .listRowInsets(EdgeInsets(
                    top: section.group == sections.first?.group ? 6 : 12,
                    leading: PlumeMetrics.space3,
                    bottom: 2,
                    trailing: PlumeMetrics.space3
                ))

                ForEach(section.items) { msg in
                    let isSelected = store.selectedMessageIds.contains(msg.id)
                    let isLastInSection = section.items.last?.id == msg.id
                    let msgInTrash = store.isMessageInTrash(msg)
                    let msgInTrashOrArchive = msgInTrash || store.isMessageInArchive(msg)
                    let contextTargets: [MessageSummary] =
                        (isSelected && store.selectedMessageIds.count > 1)
                        ? store.selectedMessages
                        : [msg]
                    let contextAllInTrash = contextTargets.allSatisfy { store.isMessageInTrash($0) }
                    let contextAllInTrashOrArchive = contextTargets.allSatisfy {
                        store.isMessageInTrash($0) || store.isMessageInArchive($0)
                    }
                    let contextShouldMarkRead = contextTargets.contains { !$0.isRead }

                    MessageRowView(
                        message: msg,
                        isSelected: isSelected,
                        isBulkSelecting: bulkMode,
                        isLastInSection: isLastInSection,
                        density: density,
                        accountColor: accountColor(for: msg.accountId),
                        showAccountBar: store.isMultiAccountUnifiedView,
                        isInTrashOrArchive: msgInTrashOrArchive,
                        isInTrash: msgInTrash,
                        localeCode: store.effectiveLocaleCode,
                        onCopyOtp: { code in store.copyOtp(code) },
                        onArchiveOrRestore: {
                            Task {
                                if msgInTrashOrArchive {
                                    await store.moveToInbox(msg)
                                } else {
                                    await store.archiveMessage(msg)
                                }
                            }
                        },
                        onDelete: {
                            Task { await store.deleteMessage(msg) }
                        },
                        onToggleStar: {
                            Task { await store.toggleStar(msg) }
                        },
                        onToggleRead: {
                            Task { await store.toggleRead(msg) }
                        }
                    )
                    .tag(msg.id)
                    .listRowSeparator(.hidden)
                    .listRowBackground(palette.canvasList)
                    .listRowInsets(EdgeInsets(top: 1, leading: 6, bottom: 1, trailing: 6))
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        if msgInTrashOrArchive {
                            Button {
                                Task { await store.moveToInbox(msg) }
                            } label: {
                                Label(store.l("action.move_to_inbox"), systemImage: "tray.and.arrow.down")
                            }
                            .tint(palette.accentPrimary)
                        } else {
                            Button {
                                Task { await store.archiveMessage(msg) }
                            } label: {
                                Label(store.l("action.archive"), systemImage: "archivebox")
                            }
                            .tint(palette.accentAi)
                        }

                        Button(role: .destructive) {
                            Task { await store.deleteMessage(msg) }
                        } label: {
                            Label(
                                store.l(msgInTrash ? "action.delete_permanently" : "action.delete"),
                                systemImage: "trash"
                            )
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            Task { await store.toggleRead(msg) }
                        } label: {
                            Label(
                                msg.isRead ? store.l("action.unread") : store.l("action.read"),
                                systemImage: msg.isRead ? "envelope.badge" : "envelope.open"
                            )
                        }
                        .tint(palette.accentPrimary)
                    }
                    .contextMenu {
                        if contextTargets.count == 1 {
                            if msg.isDraft {
                                Button {
                                    Task { await editDraft(for: msg) }
                                } label: {
                                    Label(store.l("action.edit_draft"), systemImage: "square.and.pencil")
                                }
                                Divider()
                            } else {
                                Button {
                                    Task { await forwardMessage(for: msg) }
                                } label: {
                                    Label(store.l("action.forward"), systemImage: "arrowshape.turn.up.right")
                                }
                                Divider()
                            }
                        }
                        Button {
                            Task { await store.setMessagesRead(contextTargets, isRead: contextShouldMarkRead) }
                        } label: {
                            Label(
                                store.l(contextShouldMarkRead ? "action.mark_read" : "action.mark_unread"),
                                systemImage: "envelope"
                            )
                        }
                        Button {
                            Task { await store.toggleStar(contextTargets) }
                        } label: {
                            Label(
                                store.l(contextTargets.allSatisfy(\.isStarred) ? "action.remove_star" : "action.star"),
                                systemImage: "star"
                            )
                        }
                        let allPinned = contextTargets.allSatisfy(\.isPinned)
                        Button {
                            Task { await store.togglePin(contextTargets) }
                        } label: {
                            Label(
                                store.l(allPinned ? "action.unpin" : "action.pin"),
                                systemImage: allPinned ? "pin.slash" : "pin"
                            )
                        }
                        let allNeedsReply = contextTargets.allSatisfy(\.needsReply)
                        Button {
                            Task { await store.setMessagesNeedsReply(contextTargets, needsReply: !allNeedsReply) }
                        } label: {
                            Label(
                                store.l(allNeedsReply ? "action.clear_needs_reply" : "action.mark_needs_reply"),
                                systemImage: allNeedsReply ? "checkmark.circle" : "arrowshape.turn.up.left.circle"
                            )
                        }
                        if contextTargets.count == 1 {
                            Button {
                                Task { await store.toggleThreadMute(for: msg) }
                            } label: {
                                Label(
                                    store.l(msg.isMuted ? "action.unmute_thread" : "action.mute_thread"),
                                    systemImage: msg.isMuted ? "bell" : "bell.slash"
                                )
                            }
                            let isVip = msg.isVip || store.isSenderVip(address: msg.from.address)
                            Button {
                                Task {
                                    await store.toggleSenderVip(
                                        senderAddr: msg.from.address,
                                        displayName: msg.from.displayLabel
                                    )
                                }
                            } label: {
                                Label(
                                    store.l(isVip ? "vip.action.remove" : "vip.action.add"),
                                    systemImage: isVip ? "crown.fill" : "crown"
                                )
                            }
                            if !store.labels.isEmpty {
                                Menu {
                                    ForEach(store.labels) { label in
                                        let hasLabel = msg.labels.contains(where: { $0.id == label.id })
                                        Button {
                                            Task {
                                                await store.toggleMessageLabel(messageId: msg.id, labelId: label.id)
                                            }
                                        } label: {
                                            if hasLabel {
                                                Label(label.name, systemImage: "checkmark")
                                            } else {
                                                Text(label.name)
                                            }
                                        }
                                    }
                                } label: {
                                    Label(store.l("labels.context_menu"), systemImage: "tag")
                                }
                            }
                            if !msg.isDraft {
                                Menu {
                                    ForEach(MailCategory.allCases) { category in
                                        Button {
                                            Task {
                                                await store.setMessageCategory(
                                                    messageId: msg.id,
                                                    category: category,
                                                    applyToSender: true
                                                )
                                            }
                                        } label: {
                                            if msg.category == category {
                                                Label(
                                                    category.localizedTitle(localeCode: store.effectiveLocaleCode),
                                                    systemImage: "checkmark"
                                                )
                                            } else {
                                                Text(category.localizedTitle(localeCode: store.effectiveLocaleCode))
                                            }
                                        }
                                    }
                                } label: {
                                    Label(store.l("triage.context.move_to"), systemImage: "tray.2")
                                }
                            }
                            if msg.snoozeUntilTs != nil {
                                Button {
                                    Task { await store.unsnoozeMessage(msg) }
                                } label: {
                                    Label(store.l("action.unsnooze"), systemImage: "bell.slash")
                                }
                            }
                            Menu {
                                Button(store.l("snooze.1h")) { Task { await store.snoozeMessage(msg, hours: 1) } }
                                Button(store.l("snooze.4h")) { Task { await store.snoozeMessage(msg, hours: 4) } }
                                Button(store.l("snooze.tomorrow")) { Task { await store.snoozeMessage(msg, until: tomorrowNineAm()) } }
                                Button(store.l("snooze.next_week")) { Task { await store.snoozeMessage(msg, hours: 168) } }
                            } label: {
                                Label(store.l("action.snooze"), systemImage: "clock")
                            }
                            if !msg.isDraft {
                                Menu {
                                    Button(store.l("followup.1d")) { Task { await store.setFollowUp(msg, days: 1) } }
                                    Button(store.l("followup.3d")) { Task { await store.setFollowUp(msg, days: 3) } }
                                    Button(store.l("followup.7d")) { Task { await store.setFollowUp(msg, days: 7) } }
                                    if msg.followUpAtTs != nil {
                                        Divider()
                                        Button(store.l("action.cancel_follow_up")) {
                                            Task { await store.dismissFollowUp(msg) }
                                        }
                                    }
                                } label: {
                                    Label(store.l("action.follow_up"), systemImage: "bell.badge")
                                }
                            }
                        }
                        Divider()
                        if contextAllInTrashOrArchive {
                            Button { Task { await store.moveMessagesToInbox(contextTargets) } } label: {
                                Label(store.l("action.move_to_inbox"), systemImage: "tray.and.arrow.down")
                            }
                        } else {
                            Button { Task { await store.archiveMessages(contextTargets) } } label: {
                                Label(store.l("action.archive"), systemImage: "archivebox")
                            }
                        }
                        Button(role: .destructive) {
                            Task { await store.deleteMessages(contextTargets) }
                        } label: {
                            Label(
                                store.l(contextAllInTrash ? "action.delete_permanently" : "action.delete"),
                                systemImage: "trash"
                            )
                        }
                    }
                }
            }

            if bulkMode || store.activeTriageUndoEntry != nil {
                Color.clear
                    .frame(height: bulkMode && store.activeTriageUndoEntry != nil ? 104 : 58)
                    .selectionDisabled(true)
                    .listRowSeparator(.hidden)
                    .listRowBackground(palette.canvasList)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(palette.canvasList)
        .onDeleteCommand {
            let targets = store.selectedMessages
            if !targets.isEmpty {
                Task { await store.deleteMessages(targets) }
            }
        }
        .onChange(of: store.selectedMessageIds) { _, newIds in
            store.syncSelectionFromMultiSelect(newIds)
        }
    }

    // MARK: - Floating Multi-Select Bulk-Action Bar

    private var bulkActionBar: some View {
        let targets = store.selectedMessages
        let shouldMarkRead = targets.contains { !$0.isRead }
        let allStarred = !targets.isEmpty && targets.allSatisfy(\.isStarred)
        let allInTrashOrArchive = !targets.isEmpty && targets.allSatisfy {
            store.isMessageInTrash($0) || store.isMessageInArchive($0)
        }
        let allInTrash = !targets.isEmpty && targets.allSatisfy { store.isMessageInTrash($0) }

        return PlumeFloatingBar(
            shape: .capsule,
            horizontalPadding: 10,
            verticalPadding: 6
        ) {
            HStack(spacing: 4) {
                Text(store.lf("list.bulk.selected_count", Int64(store.selectedMessageIds.count)))
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                    .lineLimit(1)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(width: 1, height: 16)
                    .padding(.horizontal, 2)

                PlumeIconButton(
                    systemImage: shouldMarkRead ? "envelope.open" : "envelope.badge",
                    size: 26,
                    iconSize: 12.5,
                    helpText: store.l(shouldMarkRead ? "action.mark_read" : "action.mark_unread")
                ) {
                    Task { await store.setMessagesRead(targets, isRead: shouldMarkRead) }
                }

                PlumeIconButton(
                    systemImage: allStarred ? "star.fill" : "star",
                    isActive: allStarred,
                    activeTint: palette.accentStar,
                    size: 26,
                    iconSize: 12.5,
                    helpText: store.l(allStarred ? "action.remove_star" : "action.star")
                ) {
                    Task { await store.toggleStar(targets) }
                }

                PlumeIconButton(
                    systemImage: "tag",
                    isActive: showBulkLabelPopover,
                    activeTint: palette.accentPrimary,
                    size: 26,
                    iconSize: 12.5,
                    helpText: store.lf("labels.picker.bulk_title", Int64(store.selectedMessageIds.count))
                ) {
                    showBulkLabelPopover.toggle()
                }
                .popover(isPresented: $showBulkLabelPopover, arrowEdge: .top) {
                    LabelPickerPopover(
                        store: store,
                        messageIds: Array(store.selectedMessageIds),
                        currentLabelIds: [],
                        isBulkMode: true,
                        onDismiss: { showBulkLabelPopover = false }
                    )
                }

                PlumeIconButton(
                    systemImage: allInTrashOrArchive ? "tray.and.arrow.down" : "archivebox",
                    size: 26,
                    iconSize: 12.5,
                    helpText: store.l(allInTrashOrArchive ? "action.move_to_inbox" : "action.archive")
                ) {
                    Task {
                        if allInTrashOrArchive {
                            await store.moveMessagesToInbox(targets)
                        } else {
                            await store.archiveMessages(targets)
                        }
                    }
                }

                PlumeIconButton(
                    systemImage: "trash",
                    isDestructive: true,
                    size: 26,
                    iconSize: 12.5,
                    helpText: store.l(allInTrash ? "action.delete_permanently" : "action.delete")
                ) {
                    Task { await store.deleteMessages(targets) }
                }

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(width: 1, height: 16)
                    .padding(.horizontal, 2)

                PlumeIconButton(
                    systemImage: "xmark",
                    size: 24,
                    iconSize: 11,
                    helpText: store.l("action.clear_selection"),
                    accessibilityLabelText: store.l("action.clear_selection")
                ) {
                    store.selectSingleMessage(nil)
                }
            }
        }
    }

    // MARK: - Scheduled Outbox List

    private var scheduledOutboxList: some View {
        Group {
            if store.outboxItems.isEmpty {
                PlumeListEmptyState(
                    systemImage: "calendar.badge.clock",
                    title: store.l("scheduled.empty"),
                    subtitle: nil,
                    actionTitle: nil,
                    action: nil
                )
            } else {
                List(selection: $store.selectedOutboxId) {
                    ForEach(store.outboxItems) { item in
                        let isSelected = store.selectedOutboxId == item.id
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: PlumeMetrics.space2) {
                                Text(item.subject.isEmpty ? store.l("common.no_subject") : item.subject)
                                    .plumeFont(PlumeTypography.cardTitle)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text(item.status.localizedTitle(localeCode: store.effectiveLocaleCode))
                                    .plumeFont(PlumeTypography.badgeCount)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(palette.accentPrimarySoft))
                                    .foregroundStyle(palette.accentPrimary)
                            }
                            Text(store.lf("common.to_prefix", item.to.map(\.address).joined(separator: ", ")))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                            if let sendAt = item.sendAtTs {
                                let formatted = Date(timeIntervalSince1970: TimeInterval(sendAt)).formatted(
                                    Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
                                )
                                Text(store.lf("scheduled.send_at", formatted))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            if item.status == .scheduled || item.status == .undoWindow {
                                let isCanceling = store.cancelingOutboxIds.contains(item.id)
                                Button(role: .destructive) {
                                    Task { await store.undoSend(outboxId: item.id) }
                                } label: {
                                    HStack(spacing: 5) {
                                        if isCanceling {
                                            ProgressView()
                                                .controlSize(.small)
                                                .scaleEffect(0.7)
                                                .frame(width: 12, height: 12)
                                        }
                                        Text(store.l("action.cancel_send"))
                                            .plumeFont(PlumeTypography.caption)
                                            .fontWeight(.medium)
                                    }
                                    .foregroundStyle(palette.accentDanger)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .fill(isSelected ? palette.surfaceCardElevated : palette.accentDangerSoft)
                                    )
                                    .overlay(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .strokeBorder(
                                                palette.accentDanger.opacity(isSelected ? 0.42 : 0.28),
                                                lineWidth: 1
                                            )
                                    )
                                }
                                .buttonStyle(PlumePressButtonStyle())
                                .disabled(isCanceling)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .fill(isSelected ? palette.surfaceSelection : Color.clear)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .strokeBorder(
                                    isSelected
                                        ? (palette.isDark || palette.increasedContrast
                                            ? palette.surfaceSelectionBorder
                                            : palette.accentPrimary.opacity(0.18))
                                        : Color.clear,
                                    lineWidth: 1
                                )
                        )
                        .tag(item.id)
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.canvasList)
                        .listRowInsets(EdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 6))
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(palette.canvasList)
            }
        }
    }

    // MARK: - Helpers

    private var visibleItemCount: Int {
        if case .smart(.scheduled) = store.selection {
            return store.outboxItems.count
        }
        return store.messages.count
    }

    private var headerTitle: String {
        switch store.selection {
        case .smart(let sf):
            return sf.localizedTitle(localeCode: store.effectiveLocaleCode)
        case .folder(let accountId, let path, let name):
            if let folder = store.folders.first(where: { $0.accountId == accountId && $0.path == path }),
               let localized = folder.specialUse.localizedTitle(localeCode: store.effectiveLocaleCode) {
                return localized
            }
            return name
        case .label(let labelId):
            return store.labels.first(where: { $0.id == labelId })?.name ?? store.l("labels.manage")
        }
    }

    private func accountColor(for accountId: String) -> Color {
        store.accounts.first(where: { $0.id == accountId })?.color.swiftUIColor ?? palette.accentPrimary
    }

    private func tomorrowNineAm() -> Date {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date().addingTimeInterval(86400)
        return Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    private func fetchDetail(for msg: MessageSummary) async -> MessageDetail? {
        if let existing = store.selectedDetail, existing.summary.id == msg.id {
            return existing
        }
        do {
            return try await store.client.readMessage(id: msg.id, allowRemote: false)
        } catch {
            store.showError(error.localizedDescription)
            return nil
        }
    }

    private func editDraft(for msg: MessageSummary) async {
        guard let detail = await fetchDetail(for: msg) else { return }
        store.prepareEditDraft(detail: detail)
        openWindow(id: "compose")
    }

    private func forwardMessage(for msg: MessageSummary) async {
        guard let detail = await fetchDetail(for: msg) else { return }
        store.prepareForward(detail: detail)
        openWindow(id: "compose")
    }
}

// MARK: - Editorial Message Row

private struct MessageRowView: View {
    let message: MessageSummary
    let isSelected: Bool
    let isBulkSelecting: Bool
    let isLastInSection: Bool
    let density: ListDensity
    let accountColor: Color
    let showAccountBar: Bool
    let isInTrashOrArchive: Bool
    let isInTrash: Bool
    let localeCode: String
    let onCopyOtp: (String) -> Void
    let onArchiveOrRestore: () -> Void
    let onDelete: () -> Void
    let onToggleStar: () -> Void
    let onToggleRead: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var isHovered: Bool = false
    @State private var otpCopied: Bool = false
    @State private var otpResetTask: Task<Void, Never>? = nil

    private var verticalPadding: CGFloat {
        density == .compact
            ? PlumeMetrics.rowVerticalPaddingCompact
            : PlumeMetrics.rowVerticalPaddingComfortable
    }

    private var snippetLineLimit: Int {
        density == .compact ? 1 : 2
    }

    private var contentSpacing: CGFloat {
        density == .compact ? 2.5 : 4
    }

    private var showHoverRail: Bool {
        isHovered && !isBulkSelecting
    }

    private var hasBadges: Bool {
        message.otpCode != nil
            || message.needsReply
            || message.snoozeUntilTs != nil
            || message.followUpAtTs != nil
            || message.category != .primary
    }

    private var hasSnippet: Bool {
        !message.snippet.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        HStack(alignment: .top, spacing: 8) {
            // Unread indicator dot
            Circle()
                .fill(message.isRead ? Color.clear : palette.accentPrimary)
                .frame(width: 7, height: 7)
                .padding(.top, 5)

            // 3-step editorial typography stack
            VStack(alignment: .leading, spacing: contentSpacing) {
                HStack(alignment: .center, spacing: 5) {
                    if message.isVip {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.accentStar)
                    }
                    Text(message.from.displayLabel)
                        .plumeFont(message.isRead ? PlumeTypography.rowSenderRead : PlumeTypography.rowSenderUnread)
                        .foregroundStyle(message.isRead ? palette.inkSecondary : palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 6)

                    // Trailing metadata recedes cleanly under the frosted hover rail
                    HStack(spacing: 5) {
                        if message.isMuted {
                            Image(systemName: "bell.slash.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        if message.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.accentPrimary)
                        }
                        if message.hasAttachments {
                            Image(systemName: "paperclip")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        if message.isStarred {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(palette.accentStar)
                        }
                        Text(relativeTimeString(for: message.date, localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .opacity(showHoverRail ? 0 : 1)
                    .animation(
                        PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion),
                        value: showHoverRail
                    )
                }

                Text(message.subject.isEmpty ? L10n.string("common.no_subject", localeCode: localeCode) : message.subject)
                    .plumeFont(message.isRead ? PlumeTypography.rowSubjectRead : PlumeTypography.rowSubjectUnread)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if hasSnippet {
                    Text(message.snippet)
                        .plumeFont(PlumeTypography.rowSnippet)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(snippetLineLimit)
                        .truncationMode(.tail)
                }

                if hasBadges {
                    HStack(spacing: 6) {
                        if let code = message.otpCode {
                            otpPill(code: code)
                        }

                        if message.category != .primary {
                            categoryMicroBadge(for: message.category)
                        }

                        if message.needsReply {
                            Text(L10n.string("badge.needs_reply", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.accentPrimarySoft))
                                .lineLimit(1)
                        }

                        if let snoozeTs = message.snoozeUntilTs {
                            let label = ReminderTimeFormatter.compactLabel(
                                until: Date(timeIntervalSince1970: TimeInterval(snoozeTs)),
                                localeCode: localeCode
                            )
                            HStack(spacing: 3) {
                                Image(systemName: "clock")
                                    .font(.system(size: 9.5, weight: .medium))
                                Text(label)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                            }
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentAiSoft))
                            .lineLimit(1)
                            .help(L10n.string("badge.snoozed", localeCode: localeCode))
                        }

                        if let followUpTs = message.followUpAtTs {
                            let label = ReminderTimeFormatter.compactLabel(
                                until: Date(timeIntervalSince1970: TimeInterval(followUpTs)),
                                localeCode: localeCode
                            )
                            HStack(spacing: 3) {
                                Image(systemName: "bell.badge")
                                    .font(.system(size: 9.5, weight: .medium))
                                Text(label)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                            }
                            .foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentWarningSoft))
                            .lineLimit(1)
                            .help(L10n.string("badge.follow_up", localeCode: localeCode))
                        }
                    }
                    .padding(.top, density == .compact ? 1 : 2.5)
                }

                if !message.labels.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(Array(message.labels.prefix(2))) { label in
                            MailLabelPillView(label: label, compact: true)
                        }
                        if message.labels.count > 2 {
                            Text(
                                L10n.format(
                                    "labels.overflow_count",
                                    localeCode: localeCode,
                                    Int64(message.labels.count - 2)
                                )
                            )
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.surfaceSubtle))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.top, density == .compact ? 1 : 2)
                }
            }
        }
        .padding(.leading, showAccountBar ? 11 : 8)
        .padding(.trailing, 10)
        .padding(.vertical, verticalPadding)
        .overlay(alignment: .leading) {
            if showAccountBar {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(accountColor.opacity(palette.isDark ? 0.88 : 0.80))
                    .frame(width: 2.5)
                    .padding(.vertical, max(5, verticalPadding - 1))
                    .padding(.leading, 4)
            }
        }
        .background {
            if isSelected {
                rowShape.fill(palette.surfaceSelection)
            } else {
                rowShape
                    .fill(isHovered ? palette.surfaceHover : Color.clear)
                    .animation(
                        PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion),
                        value: isHovered
                    )
            }
        }
        .overlay {
            if isSelected {
                rowShape.strokeBorder(
                    palette.isDark || palette.increasedContrast
                        ? palette.surfaceSelectionBorder
                        : palette.accentPrimary.opacity(0.18),
                    lineWidth: 1
                )
            }
        }
        .overlay(alignment: .bottom) {
            if !isSelected && !isHovered && !isLastInSection {
                Rectangle()
                    .fill(palette.borderSubtle.opacity(0.75))
                    .frame(height: 1)
                    .padding(.leading, showAccountBar ? 26 : 23)
                    .padding(.trailing, 10)
            }
        }
        .overlay(alignment: .topTrailing) {
            hoverActionRail
                .padding(.top, max(4, verticalPadding - 3))
                .padding(.trailing, 7)
                .opacity(showHoverRail ? 1 : 0)
                .allowsHitTesting(showHoverRail)
                .animation(
                    PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion),
                    value: showHoverRail
                )
        }
        .contentShape(rowShape)
        .onHover { hovering in
            isHovered = hovering
        }
        .onDisappear {
            otpResetTask?.cancel()
            otpResetTask = nil
        }
    }

    // MARK: - Frosted Hover Quick-Action Rail

    private var hoverActionRail: some View {
        HStack(spacing: 2) {
            PlumeIconButton(
                systemImage: isInTrashOrArchive ? "tray.and.arrow.down" : "archivebox",
                size: 22,
                iconSize: 11,
                helpText: L10n.string(
                    isInTrashOrArchive ? "action.move_to_inbox" : "action.archive",
                    localeCode: localeCode
                ),
                action: onArchiveOrRestore
            )

            PlumeIconButton(
                systemImage: "trash",
                isDestructive: true,
                size: 22,
                iconSize: 11,
                helpText: L10n.string(
                    isInTrash ? "action.delete_permanently" : "action.delete",
                    localeCode: localeCode
                ),
                action: onDelete
            )

            PlumeIconButton(
                systemImage: message.isStarred ? "star.fill" : "star",
                isActive: message.isStarred,
                activeTint: palette.accentStar,
                size: 22,
                iconSize: 11,
                helpText: L10n.string(
                    message.isStarred ? "action.remove_star" : "action.star",
                    localeCode: localeCode
                ),
                action: onToggleStar
            )

            PlumeIconButton(
                systemImage: message.isRead ? "envelope.badge" : "envelope.open",
                size: 22,
                iconSize: 11,
                helpText: L10n.string(
                    message.isRead ? "action.mark_unread" : "action.mark_read",
                    localeCode: localeCode
                ),
                action: onToggleRead
            )
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background {
            ZStack {
                if reduceTransparency {
                    Capsule().fill(palette.surfaceFloating)
                } else {
                    Capsule().fill(.ultraThinMaterial)
                    Capsule().fill(palette.surfaceFloating.opacity(palette.isDark ? 0.78 : 0.82))
                }
            }
        }
        .clipShape(Capsule())
        .overlay {
            if palette.isDark {
                Capsule().strokeBorder(palette.specularRimGradient, lineWidth: 1)
            } else {
                Capsule().strokeBorder(
                    palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                    lineWidth: 1
                )
            }
        }
        .plumeShadow(palette.shadowContact)
    }

    // MARK: - Subtle Category Micro-Badge

    private func categoryMicroBadge(for category: MailCategory) -> some View {
        let fg: Color
        let bg: Color
        switch category {
        case .promotions:
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        case .newsletters:
            fg = palette.accentAi
            bg = palette.accentAiSoft
        case .updates:
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        case .primary:
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        }
        return Text(category.shortBadgeTitle(localeCode: localeCode))
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }

    // MARK: - Inline OTP Pill with Copied Morph

    private func otpPill(code: String) -> some View {
        Button {
            onCopyOtp(code)
            otpResetTask?.cancel()
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                otpCopied = true
            }
            otpResetTask = Task {
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                guard !Task.isCancelled else { return }
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    otpCopied = false
                }
            }
        } label: {
            HStack(spacing: 4) {
                if otpCopied {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(L10n.string("action.copied", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                } else {
                    Image(systemName: "key.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(code)
                        .plumeFont(PlumeTypography.otpPill)
                    Text(L10n.string("action.copy", localeCode: localeCode))
                        .font(.system(size: 10.5, weight: .medium))
                        .opacity(0.82)
                }
            }
            .foregroundStyle(otpCopied ? palette.accentSuccess : palette.accentOtp)
            .padding(.horizontal, 8)
            .padding(.vertical, 2.5)
            .background(
                Capsule().fill(otpCopied ? palette.accentSuccessSoft : palette.accentOtpSoft)
            )
            .overlay(
                Capsule().strokeBorder(
                    (otpCopied ? palette.accentSuccess : palette.accentOtp)
                        .opacity(palette.isDark ? 0.34 : 0.24),
                    lineWidth: 1
                )
            )
            .lineLimit(1)
        }
        .buttonStyle(PlumePressButtonStyle())
    }
}

// MARK: - Bespoke Plume Atelier Empty State

private struct PlumeListEmptyState: View {
    let systemImage: String
    let title: String
    let subtitle: String?
    let actionTitle: String?
    let action: (() -> Void)?

    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusLg + 2)
                    .fill(palette.surfaceCard)
                    .frame(width: 56, height: 56)
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusLg + 2)
                            .strokeBorder(
                                palette.isDark ? palette.specularRimGradient : LinearGradient(
                                    colors: [palette.borderSubtle, palette.borderSubtle],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    )
                    .plumeShadow(palette.shadowContact)

                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(palette.accentPrimarySoft)
                    .frame(width: 36, height: 36)

                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)
            }

            VStack(spacing: 4) {
                Text(title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .multilineTextAlignment(.center)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 240)
                }
            }

            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.24),
                                lineWidth: 1
                            )
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .padding(.top, 2)
            }
        }
        .padding(PlumeMetrics.space6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct SearchFilterChipView: View {
    let chip: SearchFilterChip
    @Bindable var store: AppStore

    @Environment(\.plumePalette) private var palette
    @State private var showEditPopover: Bool = false
    @State private var draftValue: String = ""
    @State private var dateError: Bool = false

    private var chipLabel: String {
        let accountName = chip.kind == .account ? store.accountDisplayName(forSearchToken: chip.value) : nil
        return chip.localizedLabel(localeCode: store.effectiveLocaleCode, accountDisplayName: accountName)
    }

    private var chipAccentColor: Color {
        if chip.kind == .muted {
            return palette.accentWarning
        }
        if chip.kind == .label,
           let matched = store.labels.first(where: {
               $0.name.caseInsensitiveCompare(chip.value) == .orderedSame
                   || $0.id.caseInsensitiveCompare(chip.value) == .orderedSame
           }) {
            return plumeLabelColor(matched.color, palette: palette)
        }
        return palette.accentPrimary
    }

    var body: some View {
        HStack(spacing: 0) {
            Button {
                draftValue = chip.value
                dateError = false
                showEditPopover = true
            } label: {
                HStack(spacing: 4.5) {
                    Image(systemName: chip.systemImage)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(chipAccentColor)
                    Text(chipLabel)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                }
                .padding(.leading, 8)
                .padding(.trailing, 5)
                .padding(.vertical, 3.5)
                .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .popover(isPresented: $showEditPopover, arrowEdge: .bottom) {
                chipEditPopoverContent
            }

            Button {
                store.removeSearchChip(chip)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 18, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(store.l("search.chip.remove"))
            .accessibilityLabel(store.l("search.chip.remove"))
            .padding(.trailing, 3)
        }
        .background(
            Capsule().fill(
                chip.kind == .label
                    ? chipAccentColor.opacity(palette.isDark ? 0.18 : 0.115)
                    : (chip.kind == .muted ? palette.accentWarningSoft : palette.accentPrimarySoft)
            )
        )
        .overlay(
            Capsule().strokeBorder(
                chipAccentColor.opacity(palette.isDark ? 0.36 : 0.25),
                lineWidth: 1
            )
        )
    }

    @ViewBuilder
    private var chipEditPopoverContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: chip.systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(store.l("search.chip.edit.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 4)
            }

            switch chip.kind {
            case .from, .to:
                let placeholderKey = chip.kind == .from
                    ? "search.chip.edit.placeholder.sender"
                    : "search.chip.edit.placeholder.recipient"
                textEditorRow(placeholder: store.l(placeholderKey))

            case .readState:
                HStack(spacing: 6) {
                    readStateOptionButton(value: "unread", labelKey: "search.chip.unread")
                    readStateOptionButton(value: "read", labelKey: "search.chip.read")
                }

            case .category:
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(MailCategory.allCases) { cat in
                        let isSelected = chip.value == cat.rawValue
                        Button {
                            store.updateSearchChip(chip, newValue: cat.rawValue)
                            showEditPopover = false
                        } label: {
                            HStack(spacing: 6) {
                                Text(cat.localizedTitle(localeCode: store.effectiveLocaleCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(isSelected ? .semibold : .medium)
                                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkPrimary)
                                Spacer(minLength: 4)
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(palette.accentPrimary)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                    }
                }

            case .label:
                VStack(alignment: .leading, spacing: 6) {
                    if !store.labels.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(store.labels) { label in
                                let isSelected = chip.value.caseInsensitiveCompare(label.name) == .orderedSame
                                    || chip.value.caseInsensitiveCompare(label.id) == .orderedSame
                                let tint = plumeLabelColor(label.color, palette: palette)
                                Button {
                                    store.updateSearchChip(chip, newValue: label.name)
                                    showEditPopover = false
                                } label: {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(tint)
                                            .frame(width: 7, height: 7)
                                        Text(label.name)
                                            .plumeFont(PlumeTypography.caption)
                                            .fontWeight(isSelected ? .semibold : .medium)
                                            .foregroundStyle(isSelected ? tint : palette.inkPrimary)
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(tint)
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .fill(
                                                isSelected
                                                    ? tint.opacity(palette.isDark ? 0.20 : 0.12)
                                                    : palette.surfaceSubtle
                                            )
                                    )
                                }
                                .buttonStyle(PlumePressButtonStyle())
                                .focusEffectDisabled()
                            }
                        }
                    }
                    textEditorRow(placeholder: store.l("labels.picker.name_placeholder"))
                }

            case .after, .before:
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        TextField(store.l("search.chip.edit.placeholder.date"), text: $draftValue)
                            .textFieldStyle(.roundedBorder)
                            .plumeFont(PlumeTypography.caption)
                            .onSubmit {
                                commitDateEdit()
                            }

                        Button {
                            commitDateEdit()
                        } label: {
                            Text(store.l("search.chip.edit.apply"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.accentPrimarySoft)
                                )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                    }

                    if dateError {
                        Text(store.l("search.chip.edit.invalid_date"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentDanger)
                    }

                    HStack(spacing: 5) {
                        datePresetButton(titleKey: "search.chip.edit.preset.today", daysAgo: 0)
                        datePresetButton(titleKey: "search.chip.edit.preset.7d", daysAgo: 7)
                        datePresetButton(titleKey: "search.chip.edit.preset.30d", daysAgo: 30)
                    }
                }

            case .account:
                VStack(alignment: .leading, spacing: 6) {
                    if !store.accounts.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(store.accounts) { account in
                                let isSelected = chip.value.caseInsensitiveCompare(account.id) == .orderedSame
                                    || chip.value.caseInsensitiveCompare(account.displayName) == .orderedSame
                                    || chip.value.caseInsensitiveCompare(account.email.address) == .orderedSame
                                Button {
                                    store.updateSearchChip(chip, newValue: account.id)
                                    showEditPopover = false
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(account.displayName)
                                            .plumeFont(PlumeTypography.caption)
                                            .fontWeight(isSelected ? .semibold : .medium)
                                            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkPrimary)
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(palette.accentPrimary)
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                                    )
                                }
                                .buttonStyle(PlumePressButtonStyle())
                                .focusEffectDisabled()
                            }
                        }
                    }
                    textEditorRow(placeholder: store.l("search.chip.edit.placeholder.account"))
                }

            case .hasAttachment, .starred, .vip, .pinned, .muted:
                Button(role: .destructive) {
                    store.removeSearchChip(chip)
                    showEditPopover = false
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "xmark.circle")
                            .font(.system(size: 11, weight: .medium))
                        Text(store.l("search.chip.remove"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentDangerSoft)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
        }
        .padding(10)
        .frame(width: 224)
    }

    private func textEditorRow(placeholder: String) -> some View {
        HStack(spacing: 6) {
            TextField(placeholder, text: $draftValue)
                .textFieldStyle(.roundedBorder)
                .plumeFont(PlumeTypography.caption)
                .onSubmit {
                    store.updateSearchChip(chip, newValue: draftValue)
                    showEditPopover = false
                }

            Button {
                store.updateSearchChip(chip, newValue: draftValue)
                showEditPopover = false
            } label: {
                Text(store.l("search.chip.edit.apply"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimarySoft)
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
    }

    private func readStateOptionButton(value: String, labelKey: String) -> some View {
        let isSelected = chip.value == value
        return Button {
            store.updateSearchChip(chip, newValue: value)
            showEditPopover = false
        } label: {
            Text(store.l(labelKey))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(isSelected ? .semibold : .medium)
                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(
                            isSelected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle,
                            lineWidth: 0.75
                        )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    private func datePresetButton(titleKey: String, daysAgo: Int) -> some View {
        Button {
            let dateStr = SearchQueryParser.utcDateString(daysAgo: daysAgo)
            store.updateSearchChip(chip, newValue: dateStr)
            showEditPopover = false
        } label: {
            Text(store.l(titleKey))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    private func commitDateEdit() {
        let trimmed = draftValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            store.removeSearchChip(chip)
            showEditPopover = false
            return
        }
        guard SearchQueryParser.parseUTCDate(trimmed) != nil else {
            dateError = true
            return
        }
        dateError = false
        store.updateSearchChip(chip, newValue: trimmed)
        showEditPopover = false
    }
}

/// Wrapping left-aligned horizontal flow layout for compact filter chips without right-edge clipping.
private struct PlumeFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var maxUsedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += lineHeight + verticalSpacing
                lineHeight = 0
            }
            maxUsedWidth = max(maxUsedWidth, currentX + size.width)
            currentX += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }

        return CGSize(
            width: proposal.width ?? maxUsedWidth,
            height: subviews.isEmpty ? 0 : currentY + lineHeight
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += lineHeight + verticalSpacing
                lineHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height)
            )
            currentX += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
