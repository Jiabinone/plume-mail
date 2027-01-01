import PlumeModels
import PlumeAppCore
import PlumeTriageUI
import PlumeTriageKit
import SwiftUI

struct SidebarView: View {
    @Bindable var store: AppStore
    @Environment(\.openSettings) var openSettings
    @Environment(\.appearsActive) var appearsActive
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State var expandedAccountIds: Set<String> = []
    @State var focusExpanded: Bool = true
    @State var savedViewsExpanded: Bool = true
    @State var labelsExpanded: Bool = true
    @State var toolsExpanded: Bool = true
    @State var mailboxesExpanded: Bool = true
    @State var accountsExpanded: Bool = true
    @State var hoveredSectionKey: String? = nil
    @State var hoveredSelection: SidebarSelection? = nil
    @State var hoveredSavedViewId: String? = nil
    @State var hoveredLabelId: String? = nil
    @State var hoveredAccountId: String? = nil
    @State private var showLabelPopover: Bool = false
    @State private var hoveringSyncAll: Bool = false
    @State private var hoveringSprintLaunch: Bool = false
    @State var pendingDeleteAccount: AccountInfo? = nil
    @State var isDeletingAccount: Bool = false
    @State var sidebarFilterQuery: String = ""
    @State private var showWorkspaceSpacesStudio: Bool = false

    private var workspaceSpaceStore: WorkspaceSpaceStore { .shared }
    private var isDemoSessionActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    let focusFolders: [SmartFolder] = [
        .unifiedInbox, .needsReply, .followUp, .snoozed, .starred
    ]

    let toolFolders: [SmartFolder] = [
        .verificationCodes, .subscriptions, .attachments, .tempMail
    ]

    let mailboxFolders: [SmartFolder] = [
        .drafts, .scheduled, .sent, .archive, .trash
    ]

    var body: some View {
        let currentFilter = filterResult
        let isFiltering = currentFilter.isFiltering
        VStack(spacing: 0) {
            SidebarQuickFilterBarView(
                query: $sidebarFilterQuery,
                matchCount: currentFilter.totalMatchCount,
                localeCode: store.effectiveLocaleCode
            )
            .padding(.horizontal, PlumeMetrics.space2)
            // 与邮件列表搜索框对齐，让筛选入口留在滚动区域上方。
            .padding(.top, 56)
            .padding(.bottom, 6)

            SidebarSelectionScrollView(
                selection: hasActiveSavedView ? nil : store.selection,
                filterQuery: sidebarFilterQuery
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    if store.accounts.count >= 2 && !isFiltering {
                        let allRollups = accountRollupItems
                        let visibleRollups = WorkspaceSpaceEngine.filterRollupItems(
                            allRollups,
                            for: workspaceSpaceStore.activeSpace
                        )
                        let target = selectedAccountInboxTarget

                        WorkspaceSpaceSwitcherView(
                            spaces: workspaceSpaceStore.pinnedSpaces,
                            activeSpaceId: workspaceSpaceStore.activeSpaceId,
                            allRollupItems: allRollups,
                            hideUnreadBadges: FocusModeController.shared.shouldHideUnreadBadges,
                            localeCode: store.effectiveLocaleCode,
                            onSelectSpace: selectWorkspaceSpace,
                            onOpenStudio: { showWorkspaceSpacesStudio = true }
                        )
                        .sidebarRevealRow()
                        .padding(.bottom, 3)

                        SidebarAccountRollupStripView(
                            items: visibleRollups,
                            selectedAccountId: target.accountId,
                            selectedFolderPath: target.path,
                            hideUnreadBadges: FocusModeController.shared.shouldHideUnreadBadges,
                            localeCode: store.effectiveLocaleCode,
                            onSelectAccount: selectAccountInbox
                        )
                        .sidebarRevealRow()
                        .padding(.bottom, 4)
                    }

                    if isFiltering && currentFilter.isEmpty {
                        SidebarFilterEmptyStateView(localeCode: store.effectiveLocaleCode) {
                            sidebarFilterQuery = ""
                        }
                    } else {
                        sidebarSectionsContent(currentFilter: currentFilter)
                    }
                }
                .padding(.horizontal, PlumeMetrics.space2)
                .padding(.bottom, PlumeMetrics.space4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .mask(
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(
                        colors: [.black, .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: SidebarSelectionReveal.bottomFadeHeight)
                }
            )
            .clipped()
            .scrollIndicators(.automatic)
            .scrollContentBackground(.hidden)

            sidebarFooter
        }
        .ignoresSafeArea(.container, edges: .top)
        .background {
            if reduceTransparency {
                palette.canvasSidebar.ignoresSafeArea()
            } else {
                Color.clear
            }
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
        .onChange(of: FocusModeController.shared.shouldHideUnreadBadges) { _, _ in
            store.updateDockBadge(store.totalUnread)
        }
        .task(id: "\(isDemoSessionActive):\(store.accounts.count):\(store.effectiveLocaleCode)") {
            workspaceSpaceStore.syncDemoSession(
                isDemo: isDemoSessionActive,
                accountIds: store.accounts.map(\.id),
                localeCode: store.effectiveLocaleCode
            )
        }
        .sheet(isPresented: $showWorkspaceSpacesStudio) {
            WorkspaceSpaceStudioSheetView(
                store: store,
                onSelectSpace: selectWorkspaceSpace
            )
            .plumeThemeScope()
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
    func collapsibleSectionHeader(
        key: String,
        title: String,
        isExpanded: Binding<Bool>,
        topPadding: CGFloat = PlumeMetrics.space2 + 1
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
        .sidebarRevealRow()
        .padding(.top, topPadding)
        .padding(.bottom, 2)
        .accessibilityLabel(title)
    }

    var focusSectionHeader: some View {
        let localeCode = store.effectiveLocaleCode
        let sprintLabel = TriageSprintL10n.string("sprint.sidebar_button", localeCode: localeCode)
        return HStack(spacing: 2) {
            collapsibleSectionHeader(
                key: "focus",
                title: store.l("sidebar.section.focus"),
                isExpanded: $focusExpanded,
                topPadding: 0
            )

            Button {
                NotificationCenter.default.post(name: .plumeOpenTriageSprint, object: nil)
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(sprintLabel)
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(hoveringSprintLaunch ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(hoveringSprintLaunch ? palette.accentPrimarySoft : palette.surfaceSubtle)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            hoveringSprintLaunch
                                ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24)
                                : palette.borderSubtle,
                            lineWidth: 1
                        )
                )
                .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: hoveringSprintLaunch)
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .onHover { hoveringSprintLaunch = $0 }
            .help(TriageSprintL10n.string("sprint.sidebar_button_help", localeCode: localeCode))
            .accessibilityLabel(TriageSprintL10n.string("sprint.command.title", localeCode: localeCode))
            .padding(.trailing, 2)
        }
        .padding(.top, PlumeMetrics.space1)
        .padding(.bottom, 2)
    }

    var labelsSectionHeader: some View {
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
        .padding(.top, PlumeMetrics.space2 + 1)
        .padding(.bottom, 1)
    }

    var accountsSectionHeader: some View {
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
            .padding(.vertical, 6)
        }
        .background(palette.canvasSidebar)
        .clipShape(Rectangle())
    }

    // MARK: - Helpers

    private func selectWorkspaceSpace(_ spaceId: String?) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            workspaceSpaceStore.selectSpace(spaceId)
            let currentFolderAccountId: String? = {
                if case .folder(let accountId, _, _) = store.selection {
                    return accountId
                }
                return nil
            }()
            if let fallback = WorkspaceSpaceEngine.preferredTargetAfterSpaceSwitch(
                currentAccountId: currentFolderAccountId,
                activeSpace: workspaceSpaceStore.activeSpace,
                rollupItems: accountRollupItems,
                folders: store.folders,
                localeCode: store.effectiveLocaleCode
            ) {
                store.activeSavedSearchId = nil
                switch fallback {
                case .accountInbox(let accountId, let path, let displayName):
                    expandedAccountIds.insert(accountId)
                    store.selectSidebar(.folder(accountId: accountId, path: path, displayName: displayName))
                case .unifiedInbox:
                    store.selectSidebar(.smart(.unifiedInbox))
                }
            }
        }
    }

    private func selectAccountInbox(_ item: AccountUnreadRollupItem) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            expandedAccountIds.insert(item.accountId)
        }
        let acctFolders = SidebarFilterEngine.sortedAccountFolders(for: item.accountId, from: store.folders)
        let matchedInbox = acctFolders.first(where: { $0.path == item.inboxFolderPath })
            ?? acctFolders.first(where: { $0.specialUse == .inbox })
            ?? acctFolders.first
        let targetPath = matchedInbox?.path ?? item.inboxFolderPath ?? "INBOX"
        let folderLabel: String
        if let matchedInbox {
            let cleanedName = cleanedFolderDisplayName(matchedInbox.displayName)
            folderLabel = matchedInbox.specialUse.localizedTitle(localeCode: store.effectiveLocaleCode) ?? cleanedName
        } else {
            folderLabel = SpecialUse.inbox.localizedTitle(localeCode: store.effectiveLocaleCode) ?? "Inbox"
        }
        store.activeSavedSearchId = nil
        store.selectSidebar(.folder(accountId: item.accountId, path: targetPath, displayName: folderLabel))
    }

    func badgeStyle(for sf: SmartFolder) -> SidebarBadge.Style {
        switch sf {
        case .verificationCodes:
            return .otpPill
        case .unifiedInbox, .needsReply:
            return .accentPill
        default:
            return .plain
        }
    }

    func count(for sf: SmartFolder) -> UInt64? {
        let hideUnread = FocusModeController.shared.shouldHideUnreadBadges
        switch sf {
        case .unifiedInbox: return hideUnread ? nil : store.smartCounts.unifiedInbox
        case .needsReply: return store.smartCounts.needsReply
        case .followUp: return store.smartCounts.followUp
        case .snoozed: return store.smartCounts.snoozed
        case .verificationCodes: return store.smartCounts.verificationCodes
        case .starred: return store.smartCounts.starred
        case .scheduled: return store.smartCounts.scheduled
        case .drafts: return store.smartCounts.drafts
        case .subscriptions: return UInt64(max(0, store.smartCounts.subscriptions))
        case .attachments: return store.smartCounts.attachments
        case .tempMail: return store.smartCounts.tempMail
        default: return nil
        }
    }

    func smartColor(_ sf: SmartFolder) -> Color {
        switch sf {
        case .unifiedInbox: palette.accentPrimary
        case .needsReply: palette.accentAi
        case .verificationCodes: palette.accentOtp
        case .starred: palette.accentStar
        case .followUp, .snoozed, .scheduled, .drafts, .sent, .subscriptions, .attachments, .tempMail, .archive, .trash:
            palette.inkSecondary
        }
    }

    func smartSelectedIconColor(_ sf: SmartFolder) -> Color {
        switch sf {
        case .unifiedInbox: palette.accentPrimary
        case .needsReply: palette.accentAi
        case .verificationCodes: palette.accentOtp
        case .starred: palette.accentStar
        case .followUp, .snoozed, .scheduled, .drafts, .sent, .subscriptions, .attachments, .tempMail, .archive, .trash:
            palette.accentPrimary
        }
    }

    func folderSortOrder(_ use: SpecialUse) -> Int {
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

    func folderBadgeCount(_ folder: FolderInfo) -> UInt64 {
        let hideUnread = FocusModeController.shared.shouldHideUnreadBadges
        switch folder.specialUse {
        case .inbox, .all:
            return hideUnread ? 0 : folder.unreadCount
        case .flagged, .drafts, .junk, .trash, .archive, .sent:
            return folder.totalCount
        case .custom:
            if hideUnread {
                return 0
            }
            return folder.unreadCount > 0 ? folder.unreadCount : folder.totalCount
        }
    }

    func cleanedFolderDisplayName(_ name: String) -> String {
        SidebarFilterEngine.cleanedFolderDisplayName(name)
    }

    func folderIcon(_ folder: FolderInfo) -> String {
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
