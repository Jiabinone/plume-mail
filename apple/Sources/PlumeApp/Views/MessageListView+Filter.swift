import PlumeModels
import PlumeAppCore
import SwiftUI

// MARK: - Saved Views & Quick Filter Popovers

extension MessageListView {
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

    var saveViewBookmarkButton: some View {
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

    func activeSearchChipsBar(_ chips: [SearchFilterChip]) -> some View {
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

    func aiSearchExplanationPill(_ explanation: String) -> some View {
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

    var quickFilterMenuButton: some View {
        quickFilterMenuButton(compact: false)
    }

    func quickFilterMenuButton(compact: Bool) -> some View {
        let hasChips = !store.parsedSearchChips.isEmpty
        return Button {
            showQuickFilterPopover.toggle()
        } label: {
            Group {
                if compact {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 10.5, weight: hasChips ? .semibold : .medium))
                        .frame(width: 24, height: 22)
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 10.5, weight: hasChips ? .semibold : .medium))
                        Text(store.l("search.filter.menu_button"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(hasChips ? .semibold : .medium)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                }
            }
            .foregroundStyle(hasChips ? palette.accentPrimary : palette.inkSecondary)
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
        .accessibilityLabel(store.l("search.filter.menu_button"))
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
}
