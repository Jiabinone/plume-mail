import PlumeModels
import SwiftUI

struct SidebarView: View {
    @Bindable var store: AppStore
    @Environment(\.openSettings) private var openSettings
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var expandedAccountIds: Set<String> = []
    @State private var focusExpanded: Bool = true
    @State private var savedViewsExpanded: Bool = true
    @State private var labelsExpanded: Bool = true
    @State private var toolsExpanded: Bool = true
    @State private var mailboxesExpanded: Bool = true
    @State private var accountsExpanded: Bool = true
    @State private var hoveredSectionKey: String? = nil
    @State private var hoveredSelection: SidebarSelection? = nil
    @State private var hoveredSavedViewId: String? = nil
    @State private var hoveredLabelId: String? = nil
    @State private var hoveredAccountId: String? = nil
    @State private var showLabelPopover: Bool = false
    @State private var hoveringSyncAll: Bool = false
    @State private var pendingDeleteAccount: AccountInfo? = nil
    @State private var isDeletingAccount: Bool = false

    private let focusFolders: [SmartFolder] = [
        .unifiedInbox, .needsReply, .followUp, .snoozed, .starred
    ]

    private let toolFolders: [SmartFolder] = [
        .verificationCodes, .subscriptions, .attachments, .tempMail
    ]

    private let mailboxFolders: [SmartFolder] = [
        .drafts, .scheduled, .sent, .archive, .trash
    ]

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 2) {
                // Section 1: Focus (flat custom clickable header, zero AppKit Section disclosure triangles)
                collapsibleSectionHeader(
                    key: "focus",
                    title: store.l("sidebar.section.focus"),
                    isExpanded: $focusExpanded,
                    topPadding: 0
                )
                if focusExpanded {
                    ForEach(focusFolders) { sf in
                        smartFolderRow(sf)
                    }
                }

                // Section 1.5: Saved Smart Views
                if !store.savedSearches.isEmpty {
                    collapsibleSectionHeader(
                        key: "saved_views",
                        title: store.l("sidebar.section.saved_views"),
                        isExpanded: $savedViewsExpanded
                    )
                    if savedViewsExpanded {
                        ForEach(store.savedSearches) { saved in
                            savedViewRow(saved)
                        }
                    }
                }

                // Section 1.75: Custom Color Labels
                labelsSectionHeader
                if labelsExpanded {
                    ForEach(store.labels) { label in
                        labelRow(label)
                    }
                }

                // Section 2: Smart Tools
                collapsibleSectionHeader(
                    key: "tools",
                    title: store.l("sidebar.section.tools"),
                    isExpanded: $toolsExpanded
                )
                if toolsExpanded {
                    ForEach(toolFolders) { sf in
                        smartFolderRow(sf)
                    }
                }

                // Section 3: Mailboxes
                collapsibleSectionHeader(
                    key: "mailboxes",
                    title: store.l("sidebar.section.mailboxes"),
                    isExpanded: $mailboxesExpanded
                )
                if mailboxesExpanded {
                    ForEach(mailboxFolders) { sf in
                        smartFolderRow(sf)
                    }
                }

                // Section 4: Accounts (with independent Sync All and Add Account buttons)
                accountsSectionHeader

                if accountsExpanded {
                    ForEach(store.accounts) { acct in
                        accountSection(for: acct)
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space2)
            // Single exact titlebar clearance (52pt toolbar + 4pt breathing room)
            // matching the middle column's search bar alignment without double inset.
            .padding(.top, 56)
            .padding(.bottom, PlumeMetrics.space3)
        }
        .ignoresSafeArea(.container, edges: .top)
        .scrollIndicators(.automatic)
        .scrollContentBackground(.hidden)
        .background {
            if reduceTransparency {
                palette.canvasSidebar.ignoresSafeArea()
            } else {
                Color.clear
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            sidebarFooter
        }
        .onChange(of: store.selection) { _, _ in
            if store.consumeSuppressedSelectionReload() {
                return
            }
            store.clearSearch(reload: false)
            Task { await store.loadMessages() }
        }
        .onChange(of: store.labelPopoverTriggerNonce) { _, _ in
            labelsExpanded = true
            showLabelPopover = true
        }
        .alert(
            store.l("settings.accounts.delete_confirm.title"),
            isPresented: Binding(
                get: { pendingDeleteAccount != nil },
                set: { if !$0 { pendingDeleteAccount = nil } }
            ),
            presenting: pendingDeleteAccount
        ) { acct in
            Button(store.l("action.cancel"), role: .cancel) {
                pendingDeleteAccount = nil
            }
            Button(store.l("settings.accounts.delete_confirm.confirm"), role: .destructive) {
                let targetId = acct.id
                pendingDeleteAccount = nil
                isDeletingAccount = true
                Task {
                    _ = await store.deleteAccount(id: targetId)
                    isDeletingAccount = false
                }
            }
        } message: { acct in
            Text(store.lf("settings.accounts.delete_confirm.message", acct.email.address))
        }
    }

    // MARK: - Section Headers

    @ViewBuilder
    private func collapsibleSectionHeader(
        key: String,
        title: String,
        isExpanded: Binding<Bool>,
        topPadding: CGFloat = PlumeMetrics.space3
    ) -> some View {
        let hovering = hoveredSectionKey == key
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isExpanded.wrappedValue.toggle()
            }
        } label: {
            HStack(spacing: PlumeMetrics.space1) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(hovering ? palette.inkPrimary : palette.inkTertiary)
                    .rotationEffect(.degrees(isExpanded.wrappedValue ? 90 : 0))
                    .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: isExpanded.wrappedValue)
                    .frame(width: 10)
                Text(title)
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(hovering ? palette.inkPrimary : palette.inkTertiary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, PlumeMetrics.space2)
            .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { isHovering in
            hoveredSectionKey = isHovering ? key : (hoveredSectionKey == key ? nil : hoveredSectionKey)
        }
        .padding(.top, topPadding)
        .padding(.bottom, 2)
        .accessibilityLabel(title)
    }

    private var labelsSectionHeader: some View {
        HStack(spacing: 2) {
            collapsibleSectionHeader(
                key: "labels",
                title: store.l("sidebar.section.labels"),
                isExpanded: $labelsExpanded,
                topPadding: 0
            )

            PlumeIconButton(
                systemImage: "plus",
                size: 22,
                iconSize: 11,
                helpText: store.l("labels.picker.new"),
                accessibilityLabelText: store.l("labels.picker.new")
            ) {
                showLabelPopover.toggle()
            }
            .padding(.trailing, 2)
            .popover(isPresented: $showLabelPopover, arrowEdge: .trailing) {
                LabelPickerPopover(
                    store: store,
                    messageIds: [],
                    currentLabelIds: [],
                    isBulkMode: false,
                    onDismiss: { showLabelPopover = false }
                )
            }
        }
        .padding(.top, PlumeMetrics.space3)
        .padding(.bottom, 2)
    }

    private var accountsSectionHeader: some View {
        let hovering = hoveredSectionKey == "accounts"
        return HStack(spacing: 2) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    accountsExpanded.toggle()
                }
            } label: {
                HStack(spacing: PlumeMetrics.space1) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(hovering ? palette.inkPrimary : palette.inkTertiary)
                        .rotationEffect(.degrees(accountsExpanded ? 90 : 0))
                        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: accountsExpanded)
                        .frame(width: 10)
                    Text(store.l("sidebar.section.accounts"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(hovering ? palette.inkPrimary : palette.inkTertiary)
                    Spacer(minLength: PlumeMetrics.space1)
                }
                .padding(.leading, PlumeMetrics.space2)
                .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .onHover { isHovering in
                hoveredSectionKey = isHovering ? "accounts" : (hoveredSectionKey == "accounts" ? nil : hoveredSectionKey)
            }
            .accessibilityLabel(store.l("sidebar.section.accounts"))

            if !store.accounts.isEmpty {
                Button {
                    Task { await store.syncAllAccounts() }
                } label: {
                    SyncSpinningIcon(isSpinning: store.isSyncing, size: 11, weight: .semibold)
                        .foregroundStyle(
                            store.isSyncing
                                ? palette.accentPrimary
                                : (hoveringSyncAll ? palette.inkPrimary : palette.inkSecondary)
                        )
                        .frame(width: 22, height: 22)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(hoveringSyncAll && !store.isSyncing ? palette.surfaceHover : .clear)
                        )
                        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: hoveringSyncAll)
                }
                .buttonStyle(PlumePressButtonStyle())
                .disabled(store.isSyncing)
                .onHover { hoveringSyncAll = $0 }
                .accessibilityLabel(store.l("menu.sync_all"))
                .help(
                    store.isSyncing && (store.syncActivity?.totalSteps ?? 0) > 0
                        ? store.lf(
                            "toolbar.syncing_help",
                            Int64(min(store.syncActivity?.completedSteps ?? 0, store.syncActivity?.totalSteps ?? 0)),
                            Int64(store.syncActivity?.totalSteps ?? 0)
                        )
                        : (store.isSyncing ? store.l("sidebar.account.syncing") : store.l("toolbar.sync_help"))
                )
            }

            PlumeIconButton(
                systemImage: "plus",
                size: 22,
                iconSize: 11,
                helpText: store.l("settings.accounts.add"),
                accessibilityLabelText: store.l("settings.accounts.add")
            ) {
                store.selectedSettingsTab = .accounts
                openSettings()
            }
            .padding(.trailing, 2)
        }
        .padding(.top, PlumeMetrics.space3)
        .padding(.bottom, 2)
    }

    // MARK: - Smart Folder Rows

    private var hasActiveSavedView: Bool {
        store.activeSavedSearchId != nil && !store.searchText.isEmpty
    }

    @ViewBuilder
    private func savedViewRow(_ saved: SavedSearch) -> some View {
        let isSelected = store.activeSavedSearchId == saved.id && !store.searchText.isEmpty
        let isHovered = hoveredSavedViewId == saved.id
        let tint = savedViewTint(for: saved.color)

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
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(sidebarRowBackground(isSelected: isSelected, isHovered: isHovered))
            .overlay(sidebarRowBorder(isSelected: isSelected))
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.sidebarRowRadius))
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985, pressedOpacity: 0.94))
        .focusEffectDisabled()
        .help(saved.query)
        .onHover { hovering in
            hoveredSavedViewId = hovering ? saved.id : (hoveredSavedViewId == saved.id ? nil : hoveredSavedViewId)
        }
        .contextMenu {
            Button(role: .destructive) {
                Task { await store.deleteSavedSearch(id: saved.id) }
            } label: {
                Label(store.l("saved_views.action.delete"), systemImage: "trash")
            }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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

    @ViewBuilder
    private func labelRow(_ label: MailLabel) -> some View {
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
            .padding(.vertical, 6)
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
    }

    @ViewBuilder
    private func smartFolderRow(_ sf: SmartFolder) -> some View {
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
            .padding(.vertical, 6)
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
    }

    // MARK: - Account Rows & Subfolders

    @ViewBuilder
    private func accountSection(for acct: AccountInfo) -> some View {
        let isExpanded = expandedAccountIds.contains(acct.id)
        let isHovered = hoveredAccountId == acct.id
        let acctFolders = store.folders
            .filter { f in
                guard f.accountId == acct.id else { return false }
                let lowerPath = f.path.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if f.specialUse == .custom && (lowerPath == "[gmail]" || lowerPath == "[google mail]") {
                    return false
                }
                return true
            }
            .sorted { lhs, rhs in
                let lo = folderSortOrder(lhs.specialUse)
                let ro = folderSortOrder(rhs.specialUse)
                if lo != ro { return lo < ro }
                return cleanedFolderDisplayName(lhs.displayName)
                    .localizedCaseInsensitiveCompare(cleanedFolderDisplayName(rhs.displayName)) == .orderedAscending
            }

        let initial = acct.displayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .first
            .map { String($0).uppercased() } ?? "@"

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
                PlumeAvatarBadge(
                    monogram: initial,
                    color: acct.color.swiftUIColor,
                    size: 22,
                    shape: .squircle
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
                    if acct.unreadCount > 0 {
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

    // MARK: - Sidebar Footer Strip

    private var sidebarFooter: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            SidebarSyncActivityBar(store: store)

            HStack(spacing: PlumeMetrics.space2) {
                Circle()
                    .fill(store.isConnected ? palette.accentSuccess : palette.accentWarning)
                    .frame(width: 7, height: 7)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                (store.isConnected ? palette.accentSuccess : palette.accentWarning).opacity(0.35),
                                lineWidth: 2
                            )
                            .scaleEffect(1.5)
                    )

                Text(
                    store.isConnected
                        ? (store.isDemoMode
                            ? store.l("status.demo_engine")
                            : (store.connectionMode == "remote" ? store.l("status.remote_node") : store.l("status.local_daemon")))
                        : store.l("status.offline")
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)

                Spacer(minLength: PlumeMetrics.space1)

                HStack(spacing: 2) {
                    PlumeIconButton(
                        systemImage: colorScheme == .dark ? "sun.max" : "moon",
                        size: 26,
                        iconSize: 12.5,
                        helpText: colorScheme == .dark ? store.l("appearance.toggle_light") : store.l("appearance.toggle_dark")
                    ) {
                        store.toggleDarkMode(currentColorScheme: colorScheme)
                    }
                    .contextMenu {
                        ForEach(AppAppearance.allCases) { mode in
                            Button {
                                store.setAppearance(mode)
                            } label: {
                                if store.effectiveAppearance == mode {
                                    Label(mode.localizedTitle(localeCode: store.effectiveLocaleCode), systemImage: "checkmark")
                                } else {
                                    Text(mode.localizedTitle(localeCode: store.effectiveLocaleCode))
                                }
                            }
                        }
                    }

                    PlumeIconButton(
                        systemImage: "gearshape",
                        size: 26,
                        iconSize: 12.5,
                        helpText: store.l("palette.settings.title")
                    ) {
                        store.selectedSettingsTab = .general
                        openSettings()
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, PlumeMetrics.space2)
        }
        .background {
            if reduceTransparency {
                palette.canvasSidebar
            } else {
                Rectangle().fill(.ultraThinMaterial)
            }
        }
        .clipShape(Rectangle())
    }

    // MARK: - Helpers

    private func badgeStyle(for sf: SmartFolder) -> SidebarBadge.Style {
        switch sf {
        case .verificationCodes:
            return .otpPill
        case .unifiedInbox, .needsReply:
            return .accentPill
        default:
            return .plain
        }
    }

    private func count(for sf: SmartFolder) -> UInt64? {
        switch sf {
        case .unifiedInbox: store.smartCounts.unifiedInbox
        case .needsReply: store.smartCounts.needsReply
        case .followUp: store.smartCounts.followUp
        case .snoozed: store.smartCounts.snoozed
        case .verificationCodes: store.smartCounts.verificationCodes
        case .starred: store.smartCounts.starred
        case .scheduled: store.smartCounts.scheduled
        case .drafts: store.smartCounts.drafts
        case .subscriptions: UInt64(max(0, store.smartCounts.subscriptions))
        case .attachments: store.smartCounts.attachments
        case .tempMail: store.smartCounts.tempMail
        default: nil
        }
    }

    private func smartColor(_ sf: SmartFolder) -> Color {
        switch sf {
        case .unifiedInbox: palette.accentPrimary
        case .needsReply: palette.accentAi
        case .verificationCodes: palette.accentOtp
        case .starred: palette.accentStar
        case .followUp, .snoozed, .scheduled, .drafts, .sent, .subscriptions, .attachments, .tempMail, .archive, .trash:
            palette.inkSecondary
        }
    }

    private func smartSelectedIconColor(_ sf: SmartFolder) -> Color {
        switch sf {
        case .unifiedInbox: palette.accentPrimary
        case .needsReply: palette.accentAi
        case .verificationCodes: palette.accentOtp
        case .starred: palette.accentStar
        case .followUp, .snoozed, .scheduled, .drafts, .sent, .subscriptions, .attachments, .tempMail, .archive, .trash:
            palette.accentPrimary
        }
    }

    private func folderSortOrder(_ use: SpecialUse) -> Int {
        switch use {
        case .inbox: 0
        case .flagged: 1
        case .drafts: 2
        case .sent: 3
        case .archive: 4
        case .junk: 5
        case .trash: 6
        case .all: 7
        case .custom: 8
        }
    }

    private func folderBadgeCount(_ folder: FolderInfo) -> UInt64 {
        switch folder.specialUse {
        case .inbox, .all:
            return folder.unreadCount
        case .flagged, .drafts, .junk, .trash, .archive, .sent:
            return folder.totalCount
        case .custom:
            return folder.unreadCount > 0 ? folder.unreadCount : folder.totalCount
        }
    }

    private func cleanedFolderDisplayName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["[Gmail]/", "[gmail]/", "[Google Mail]/", "[google mail]/"] {
            if trimmed.hasPrefix(prefix) {
                let rest = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !rest.isEmpty { return rest }
            }
        }
        return trimmed
    }

    private func folderIcon(_ folder: FolderInfo) -> String {
        switch folder.specialUse {
        case .inbox: return "tray"
        case .sent: return "paperplane"
        case .drafts: return "doc.text"
        case .archive: return "archivebox"
        case .trash: return "trash"
        case .junk: return "xmark.bin"
        case .all: return "mail.stack"
        case .flagged: return "star"
        case .custom:
            let lower = cleanedFolderDisplayName(folder.displayName).lowercased()
            if lower == "important" || lower == "重要" {
                return "bookmark"
            }
            return "folder"
        }
    }
}

private struct SidebarBadge: View {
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
