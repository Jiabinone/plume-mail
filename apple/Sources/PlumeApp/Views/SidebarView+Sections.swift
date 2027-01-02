import PlumeModels
import PlumeAppCore
import PlumePrivacyUI
import PlumeProductivityUI
import PlumeTriageUI
import PlumePrivacyKit
import PlumeTriageKit
import SwiftUI

extension SidebarView {
    // MARK: - Filter & Rollup Helpers

    var filterResult: SidebarFilterResult {
        SidebarFilterEngine.filter(
            query: sidebarFilterQuery,
            focusFolders: focusFolders,
            toolFolders: toolFolders,
            mailboxFolders: mailboxFolders,
            savedSearches: store.savedSearches,
            labels: store.labels,
            accounts: store.accounts,
            folders: store.folders
        )
    }

    var accountRollupItems: [AccountUnreadRollupItem] {
        SidebarFilterEngine.buildAccountRollup(accounts: store.accounts, folders: store.folders)
    }

    var selectedAccountInboxTarget: (accountId: String?, path: String?) {
        if case .folder(let accountId, let path, _) = store.selection {
            return (accountId, path)
        }
        return (nil, nil)
    }

    @ViewBuilder
    func sidebarSectionsContent(currentFilter: SidebarFilterResult) -> some View {
        let isFiltering = currentFilter.isFiltering

        // Section 1: Focus (flat custom clickable header, zero AppKit Section disclosure triangles)
        if !isFiltering || !currentFilter.focusFolders.isEmpty {
            focusSectionHeader
            if focusExpanded || isFiltering {
                ForEach(currentFilter.focusFolders) { sf in
                    smartFolderRow(sf)
                }
            }
        }

        // Section 1.5: Saved Smart Views
        if !currentFilter.savedSearches.isEmpty {
            collapsibleSectionHeader(
                key: "saved_views",
                title: store.l("sidebar.section.saved_views"),
                isExpanded: $savedViewsExpanded
            )
            if savedViewsExpanded || isFiltering {
                ForEach(currentFilter.savedSearches) { saved in
                    savedViewRow(saved)
                }
            }
        }

        // Section 1.75: Custom Color Labels
        if !isFiltering || !currentFilter.labels.isEmpty {
            labelsSectionHeader
            if labelsExpanded || isFiltering {
                ForEach(currentFilter.labels) { label in
                    labelRow(label)
                }
            }
        }

        // Section 2: Smart Tools
        if !isFiltering || !currentFilter.toolFolders.isEmpty {
            collapsibleSectionHeader(
                key: "tools",
                title: store.l("sidebar.section.tools"),
                isExpanded: $toolsExpanded
            )
            if toolsExpanded || isFiltering {
                ForEach(currentFilter.toolFolders) { sf in
                    smartFolderRow(sf)
                }
            }
        }

        // Section 3: Mailboxes
        if !isFiltering || !currentFilter.mailboxFolders.isEmpty {
            collapsibleSectionHeader(
                key: "mailboxes",
                title: store.l("sidebar.section.mailboxes"),
                isExpanded: $mailboxesExpanded
            )
            if mailboxesExpanded || isFiltering {
                ForEach(currentFilter.mailboxFolders) { sf in
                    smartFolderRow(sf)
                }
            }
        }

        // Section 4: Accounts (with independent Sync All and Add Account buttons)
        if !isFiltering || !currentFilter.accountMatches.isEmpty {
            accountsSectionHeader
            if accountsExpanded || isFiltering {
                ForEach(currentFilter.accountMatches) { match in
                    accountSection(
                        for: match.account,
                        visibleFolders: isFiltering ? match.matchedFolders : nil,
                        forceExpandForFilter: isFiltering && match.shouldAutoExpand
                    )
                }
            }
        }
    }

    // MARK: - Smart Folder Rows

    var hasActiveSavedView: Bool {
        store.activeSavedSearchId != nil && !store.searchText.isEmpty
    }

    @ViewBuilder
    func savedViewRow(_ saved: SavedSearch) -> some View {
        let isSelected = store.activeSavedSearchId == saved.id && !store.searchText.isEmpty
        let isHovered = hoveredSavedViewId == saved.id

        SavedViewSidebarRow(
            saved: saved,
            store: store,
            isSelected: isSelected,
            isHovered: isHovered,
            appearsActive: appearsActive,
            tint: savedViewTint(for: saved.color),
            onHoverChanged: { hovering in
                hoveredSavedViewId = hovering ? saved.id : (hoveredSavedViewId == saved.id ? nil : hoveredSavedViewId)
            }
        )
        .sidebarRevealRow()
    }

    private func savedViewTint(for color: String) -> Color {
        plumeSavedViewTintColor(for: color, palette: palette)
    }

    @ViewBuilder
    func labelRow(_ label: MailLabel) -> some View {
        let selection = SidebarSelection.label(label.id)
        let isSelected = store.selection == selection && !hasActiveSavedView
        let isHovered = hoveredLabelId == label.id
        let tint = plumeLabelColor(label.color, palette: palette)

        Button {
            let wasSavedView = store.activeSavedSearchId != nil
            store.activeSavedSearchId = nil
            if wasSavedView && store.selection == selection {
                store.clearSearch(reload: true)
            } else {
                store.selectSidebar(selection)
            }
        } label: {
            HStack(spacing: PlumeMetrics.space2) {
                Circle()
                    .fill(tint)
                    .frame(width: 8.5, height: 8.5)
                    .frame(width: 20)

                Text(label.name)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkPrimary.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: PlumeMetrics.space1)

                if label.messageCount > 0 {
                    SidebarBadge(
                        count: label.messageCount,
                        style: .plain,
                        isSelected: isSelected
                    )
                }
            }
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 4.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(sidebarRowBackground(isSelected: isSelected, isHovered: isHovered))
            .overlay(sidebarRowBorder(isSelected: isSelected))
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius))
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985, pressedOpacity: 0.94))
        .focusEffectDisabled()
        .onHover { hovering in
            hoveredLabelId = hovering ? label.id : (hoveredLabelId == label.id ? nil : hoveredLabelId)
        }
        .contextMenu {
            Button(role: .destructive) {
                Task { await store.deleteLabel(id: label.id) }
            } label: {
                Label(store.l("action.delete"), systemImage: "trash")
            }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sidebarDropTarget(.label(id: label.id, name: label.name), store: store)
        .sidebarRevealRow(selection, isSelected: isSelected)
    }

    @ViewBuilder
    func smartFolderRow(_ sf: SmartFolder) -> some View {
        let selection = SidebarSelection.smart(sf)
        let isSelected = store.selection == selection && !hasActiveSavedView
        let isHovered = hoveredSelection == selection

        Button {
            let wasSavedView = store.activeSavedSearchId != nil
            store.activeSavedSearchId = nil
            if wasSavedView && store.selection == selection {
                store.clearSearch(reload: true)
            } else {
                store.selectSidebar(selection)
            }
        } label: {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: sf.systemImage)
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? smartSelectedIconColor(sf) : smartColor(sf))
                    .frame(width: 20)

                Text(sf.localizedTitle(localeCode: store.effectiveLocaleCode))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkPrimary.opacity(0.9))
                    .lineLimit(1)

                Spacer(minLength: PlumeMetrics.space1)

                if let badge = count(for: sf), badge > 0 {
                    SidebarBadge(
                        count: badge,
                        style: badgeStyle(for: sf),
                        isSelected: isSelected
                    )
                }
            }
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 4.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(sidebarRowBackground(isSelected: isSelected, isHovered: isHovered))
            .overlay(sidebarRowBorder(isSelected: isSelected))
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius))
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985, pressedOpacity: 0.94))
        .focusEffectDisabled()
        .onHover { hovering in
            hoveredSelection = hovering ? selection : (hoveredSelection == selection ? nil : hoveredSelection)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sidebarDropTarget(.smart(sf), store: store)
        .sidebarRevealRow(selection, isSelected: isSelected)

        if sf == .tempMail {
            TrackersHubSidebarRow(store: store)
            MeetingsAgendaSidebarRow(store: store)
            RecurringEmailsSidebarRow(store: store)
            UnifiedScheduleCalendarSidebarRow(store: store)
            InboxEisenhowerMatrixSidebarRow(store: store)
        }
    }

    // MARK: - Account Rows & Subfolders

    @ViewBuilder
    func accountSection(
        for acct: AccountInfo,
        visibleFolders: [FolderInfo]? = nil,
        forceExpandForFilter: Bool = false
    ) -> some View {
        let isExpanded = forceExpandForFilter || expandedAccountIds.contains(acct.id)
        let isHovered = hoveredAccountId == acct.id
        let acctFolders = visibleFolders
            ?? SidebarFilterEngine.sortedAccountFolders(for: acct.id, from: store.folders)

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if isExpanded {
                    expandedAccountIds.remove(acct.id)
                } else {
                    expandedAccountIds.insert(acct.id)
                }
            }
        } label: {
            HStack(spacing: PlumeMetrics.space2) {
                PlumeAccountIconBadge(
                    account: acct,
                    presets: store.presets,
                    size: 22,
                    quiet: true
                )

                VStack(alignment: .leading, spacing: 1) {
                    Text(acct.displayName)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(acct.email.address)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                Spacer(minLength: PlumeMetrics.space1)

                HStack(spacing: 6) {
                    if store.syncingAccountIds.contains(acct.id) {
                        SyncSpinningIcon(isSpinning: true, size: 11, weight: .semibold)
                            .foregroundStyle(palette.accentPrimary)
                            .transition(.opacity)
                    }
                    if acct.unreadCount > 0 && !FocusModeController.shared.shouldHideUnreadBadges {
                        SidebarBadge(count: acct.unreadCount, style: .plain, isSelected: false)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: isExpanded)
                        .frame(width: 11)
                }
            }
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 5)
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
        .help(acct.email.address)
        .sidebarRevealRow()
        .onHover { hovering in
            hoveredAccountId = hovering ? acct.id : (hoveredAccountId == acct.id ? nil : hoveredAccountId)
        }
        .contextMenu {
            Button {
                if let inbox = acctFolders.first(where: { $0.specialUse == .inbox }) ?? acctFolders.first {
                    expandedAccountIds.insert(acct.id)
                    let cleanedName = cleanedFolderDisplayName(inbox.displayName)
                    let folderLabel = inbox.specialUse.localizedTitle(localeCode: store.effectiveLocaleCode) ?? cleanedName
                    store.activeSavedSearchId = nil
                    store.selectSidebar(.folder(accountId: acct.id, path: inbox.path, displayName: folderLabel))
                }
            } label: {
                Label(store.l("sidebar.account.open_inbox"), systemImage: "tray")
            }
            Button {
                Task { await store.syncAccount(acct.id) }
            } label: {
                Label(
                    store.syncingAccountIds.contains(acct.id)
                        ? store.l("sidebar.account.syncing")
                        : store.l("sidebar.account.sync_now"),
                    systemImage: "arrow.clockwise"
                )
            }
            .disabled(store.syncingAccountIds.contains(acct.id))
            Divider()
            Button {
                store.selectedSettingsTab = .accounts
                openSettings()
            } label: {
                Label(store.l("action.edit_account"), systemImage: "pencil")
            }
            Button(role: .destructive) {
                pendingDeleteAccount = acct
            } label: {
                Label(store.l("action.remove_account"), systemImage: "trash")
            }
            .disabled(isDeletingAccount)
        }

        if isExpanded {
            ForEach(acctFolders) { folder in
                accountFolderRow(accountId: acct.id, folder: folder)
            }
        }
    }

    @ViewBuilder
    private func accountFolderRow(accountId: String, folder: FolderInfo) -> some View {
        let cleanedName = cleanedFolderDisplayName(folder.displayName)
        let folderLabel = folder.specialUse.localizedTitle(localeCode: store.effectiveLocaleCode) ?? cleanedName
        let folderSelection = SidebarSelection.folder(accountId: accountId, path: folder.path, displayName: folderLabel)
        let isSelected = store.selection == folderSelection && !hasActiveSavedView
        let isHovered = hoveredSelection == folderSelection

        Button {
            store.activeSavedSearchId = nil
            store.selectSidebar(folderSelection)
        } label: {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: folderIcon(folder))
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                    .frame(width: 16)
                Text(folderLabel)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkPrimary.opacity(0.88))
                    .lineLimit(1)
                Spacer(minLength: PlumeMetrics.space1)
                let badge = folderBadgeCount(folder)
                if badge > 0 {
                    SidebarBadge(count: badge, style: .plain, isSelected: isSelected)
                }
            }
            .padding(.leading, 28)
            .padding(.trailing, PlumeMetrics.space2)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(sidebarRowBackground(isSelected: isSelected, isHovered: isHovered))
            .overlay(sidebarRowBorder(isSelected: isSelected))
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius))
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985, pressedOpacity: 0.94))
        .focusEffectDisabled()
        .onHover { hovering in
            hoveredSelection = hovering ? folderSelection : (hoveredSelection == folderSelection ? nil : hoveredSelection)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sidebarDropTarget(
            .folder(accountId: accountId, path: folder.path, displayName: folderLabel),
            store: store
        )
        .sidebarRevealRow(folderSelection, isSelected: isSelected)
    }

    // MARK: - Selection Pill Styling

    private func sidebarRowBackground(isSelected: Bool, isHovered: Bool) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius)
        let fill: Color = {
            if isSelected {
                return appearsActive ? palette.surfaceSelection : palette.surfaceSelection.opacity(0.65)
            }
            if isHovered {
                return palette.surfaceHover
            }
            return .clear
        }()
        return shape.fill(fill)
    }

    private func sidebarRowBorder(isSelected: Bool) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius)
        let stroke: Color = {
            guard isSelected else { return .clear }
            if !appearsActive {
                return palette.borderSubtle
            }
            if palette.isDark || palette.increasedContrast {
                return palette.surfaceSelectionBorder
            }
            return palette.surfaceSelectionBorder.opacity(0.55)
        }()
        return shape.strokeBorder(stroke, lineWidth: 1)
    }
}

struct SidebarBadge: View {
    enum Style {
        case accentPill
        case otpPill
        case plain
    }

    let count: UInt64
    var style: Style = .plain
    var isSelected: Bool = false

    @Environment(\.plumePalette) private var palette

    var body: some View {
        switch style {
        case .plain:
            Text("\(count)")
                .plumeFont(PlumeTypography.badgeCount)
                .foregroundStyle(isSelected ? palette.inkSecondary : palette.inkTertiary)
                .padding(.trailing, 2)

        case .accentPill:
            Text("\(count)")
                .plumeFont(PlumeTypography.badgeCount)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(
                    Capsule().fill(
                        isSelected
                            ? palette.accentPrimary.opacity(palette.isDark ? 0.30 : 0.18)
                            : palette.accentPrimarySoft
                    )
                )
                .foregroundStyle(palette.accentPrimary)

        case .otpPill:
            Text("\(count)")
                .plumeFont(PlumeTypography.badgeCount)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(
                    Capsule().fill(
                        isSelected
                            ? palette.accentOtp.opacity(palette.isDark ? 0.30 : 0.18)
                            : palette.accentOtpSoft
                    )
                )
                .foregroundStyle(palette.accentOtp)
        }
    }
}

private struct SavedViewSidebarRow: View {
    let saved: SavedSearch
    @Bindable var store: AppStore
    let isSelected: Bool
    let isHovered: Bool
    let appearsActive: Bool
    let tint: Color
    let onHoverChanged: (Bool) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var editingSavedView: SavedSearch? = nil

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    var body: some View {
        Button {
            store.applySavedSearch(saved)
        } label: {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: saved.icon)
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(tint)
                    .frame(width: 20)

                Text(saved.name)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkPrimary.opacity(0.9))
                    .lineLimit(1)

                Spacer(minLength: PlumeMetrics.space1)
            }
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 4.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(rowBackground)
            .overlay(rowBorder)
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius))
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985, pressedOpacity: 0.94))
        .focusEffectDisabled()
        .help(saved.query)
        .onHover(perform: onHoverChanged)
        .contextMenu {
            Button {
                editingSavedView = saved
            } label: {
                Label(
                    SearchHistoryL10n.string("saved_views.action.edit", localeCode: localeCode),
                    systemImage: "pencil"
                )
            }

            Button {
                Task { await store.duplicateSavedSearchView(saved) }
            } label: {
                Label(
                    SearchHistoryL10n.string("saved_views.action.duplicate", localeCode: localeCode),
                    systemImage: "plus.square.on.square"
                )
            }

            Divider()

            Button(role: .destructive) {
                Task { await store.deleteSavedSearch(id: saved.id) }
            } label: {
                Label(store.l("saved_views.action.delete"), systemImage: "trash")
            }
        }
        .sheet(item: $editingSavedView) { target in
            SavedViewEditorSheet(store: store, savedSearch: target)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var rowBackground: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius)
        let fill: Color = {
            if isSelected {
                return appearsActive ? palette.surfaceSelection : palette.surfaceSelection.opacity(0.65)
            }
            if isHovered {
                return palette.surfaceHover
            }
            return .clear
        }()
        return shape.fill(fill)
    }

    private var rowBorder: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius)
        let stroke: Color = {
            guard isSelected else { return .clear }
            if !appearsActive {
                return palette.borderSubtle
            }
            if palette.isDark || palette.increasedContrast {
                return palette.surfaceSelectionBorder
            }
            return palette.surfaceSelectionBorder.opacity(0.55)
        }()
        return shape.strokeBorder(stroke, lineWidth: 1)
    }
}

private struct TrackersHubSidebarRow: View {
    @Bindable var store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var showTrackersHub: Bool = false

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    var body: some View {
        Button {
            showTrackersHub = true
        } label: {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "shippingbox")
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 20)

                Text(TrackersHubL10n.string("trackers.sidebar.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary.opacity(0.9))
                    .lineLimit(1)

                Spacer(minLength: PlumeMetrics.space1)
            }
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 4.5)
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
        .help(TrackersHubL10n.string("trackers.sidebar.help", localeCode: localeCode))
        .onHover { hovering in
            isHovered = hovering
        }
        .sheet(isPresented: $showTrackersHub) {
            TrackersHubSheetView(store: store)
        }
    }
}
