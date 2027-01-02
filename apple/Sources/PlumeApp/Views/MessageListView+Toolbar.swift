import PlumeModels
import PlumeAppCore
import PlumeTriageUI
import PlumeProductivityKit
import SwiftUI

// MARK: - Search & Triage Header Toolbar

extension MessageListView {
    var searchAndFilterHeader: some View {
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
                        store.recordCurrentSearchHistory(store.searchText)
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

                SearchHistoryPopoverButton(store: store)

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

            if !store.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                CrossLanguageSearchBarView(store: store)
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                SearchAiAnswerStripView(store: store)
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

            if showTrailingBatchAction {
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    filterTools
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
                }
            } else {
                // 常规浏览时整行使用 ViewThatFits 实测宽度，按优先级逐级收紧左侧按钮与尾计数，确保右侧计数永不裁切。
                ViewThatFits(in: .horizontal) {
                    filterAndCountRow(compactUnread: false, compactFilter: false, compactTranslate: false, fullCount: true)
                    filterAndCountRow(compactUnread: false, compactFilter: false, compactTranslate: true, fullCount: true)
                    filterAndCountRow(compactUnread: false, compactFilter: false, compactTranslate: true, fullCount: false)
                    filterAndCountRow(compactUnread: false, compactFilter: true, compactTranslate: true, fullCount: false)
                    filterAndCountRow(compactUnread: true, compactFilter: true, compactTranslate: true, fullCount: false)
                }
            }

            ListTranslationStatusBannerView(store: store)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.top, PlumeMetrics.space2)
        .padding(.bottom, PlumeMetrics.space2)
    }

    @ViewBuilder
    private func filterAndCountRow(
        compactUnread: Bool,
        compactFilter: Bool,
        compactTranslate: Bool,
        fullCount: Bool
    ) -> some View {
        let count = visibleItemCount
        let fullCountText = count == 1 ? store.l("list.one_item") : store.lf("list.item_count", Int64(count))

        HStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space1) {
                filterTools(
                    compactUnread: compactUnread,
                    compactFilter: compactFilter,
                    compactTranslate: compactTranslate
                )
            }
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 6)

            Text(fullCount ? fullCountText : String(count))
                .plumeFont(PlumeTypography.timestamp)
                .monospacedDigit()
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.trailing, 2)
                .layoutPriority(1)
                .help(fullCountText)
                .accessibilityLabel(fullCountText)
        }
    }

    @ViewBuilder
    private var filterTools: some View {
        filterTools(compactUnread: false, compactFilter: false, compactTranslate: false)
    }

    @ViewBuilder
    private func filterTools(
        compactUnread: Bool,
        compactFilter: Bool,
        compactTranslate: Bool
    ) -> some View {
        unreadFilterPill(compact: compactUnread)
        quickFilterMenuButton(compact: compactFilter)
        inboxInsightsButton
        actionItemsHubButton
        InboxTopicClustersButtonView(store: store)
        InboxStatusReportButtonView(store: store)
        QuickActionMacrosToolbarButton(store: store)
        ListTranslationControlView(store: store, compact: compactTranslate)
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
        ViewThatFits(in: .horizontal) {
            triageTabs(includeOtherCounts: true)
            triageTabs(includeOtherCounts: false)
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

    // 数字挤压分类入口时，保留当前分类的数量，其余数量可通过提示查看。
    private func triageTabs(includeOtherCounts: Bool) -> some View {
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

                        if count > 0 && filter != .all && (isActive || includeOtherCounts) {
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
                    .fixedSize(horizontal: includeOtherCounts, vertical: false)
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
                .accessibilityValue(String(count))
                .accessibilityAddTraits(isActive ? .isSelected : [])
            }
        }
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

    private var inboxInsightsButton: some View {
        let helpText = InboxInsightsL10n.string("insights.toolbar.help", localeCode: store.effectiveLocaleCode)
        return Button {
            showInsightsSheet = true
        } label: {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.inkSecondary)
                .frame(width: 24, height: 22)
                .background(Capsule().fill(palette.surfaceSubtle))
                .overlay(
                    Capsule().strokeBorder(
                        palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(helpText)
        .accessibilityLabel(helpText)
    }

    private var actionItemsHubButton: some View {
        let helpText = ActionItemsHubL10n.string("hub.toolbar.help", localeCode: store.effectiveLocaleCode)
        return Button {
            showActionItemsHub = true
        } label: {
            Image(systemName: "checklist")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.inkSecondary)
                .frame(width: 24, height: 22)
                .background(Capsule().fill(palette.surfaceSubtle))
                .overlay(
                    Capsule().strokeBorder(
                        palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(helpText)
        .accessibilityLabel(helpText)
    }

    private func unreadFilterPill(compact: Bool) -> some View {
        let helpText = UnreadEmptyPresentation.filterHelp(
            isActive: store.unreadOnly,
            localeCode: store.effectiveLocaleCode
        )
        return Button {
            setUnreadOnly(!store.unreadOnly)
        } label: {
            Group {
                if compact {
                    Image(systemName: store.unreadOnly ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                        .font(.system(size: 11, weight: store.unreadOnly ? .semibold : .medium))
                        .frame(width: 24, height: 22)
                } else {
                    HStack(spacing: 4.5) {
                        Image(systemName: store.unreadOnly ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                            .font(.system(size: 11, weight: store.unreadOnly ? .semibold : .medium))
                        Text(store.l("filter.unread"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(store.unreadOnly ? .semibold : .medium)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 3.5)
                }
            }
            .foregroundStyle(store.unreadOnly ? palette.accentPrimary : palette.inkSecondary)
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
        .help(helpText)
        .accessibilityLabel(store.l("filter.unread"))
        .accessibilityHint(helpText)
        .accessibilityAddTraits(store.unreadOnly ? .isSelected : [])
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
}
