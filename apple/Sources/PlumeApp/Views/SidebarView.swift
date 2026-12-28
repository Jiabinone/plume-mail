import PlumeModels
import SwiftUI

struct SidebarView: View {
    @Bindable var store: AppStore
    @Environment(\.openSettings) private var openSettings
    @Environment(\.appearsActive) private var appearsActive
    @State private var expandedAccountIds: Set<String> = []
    @State private var hoveredAccountId: String? = nil
    @State private var hoveringAddAccount: Bool = false
    @State private var hoveringSettings: Bool = false

    private let focusFolders: [SmartFolder] = [
        .unifiedInbox, .needsReply, .followUp, .snoozed, .starred
    ]

    private let toolFolders: [SmartFolder] = [
        .verificationCodes, .tempMail
    ]

    private let mailboxFolders: [SmartFolder] = [
        .drafts, .scheduled, .sent
    ]

    var body: some View {
        List(selection: $store.selection) {
            Section(store.l("sidebar.section.focus")) {
                ForEach(focusFolders) { sf in
                    smartFolderRow(sf)
                }
            }

            Section(store.l("sidebar.section.tools")) {
                ForEach(toolFolders) { sf in
                    smartFolderRow(sf)
                }
            }

            Section(store.l("sidebar.section.mailboxes")) {
                ForEach(mailboxFolders) { sf in
                    smartFolderRow(sf)
                }
            }

            Section {
                ForEach(store.accounts) { acct in
                    let isExpanded = expandedAccountIds.contains(acct.id)
                    let acctFolders = store.folders
                        .filter { $0.accountId == acct.id }
                        .sorted { lhs, rhs in
                            let lo = folderSortOrder(lhs.specialUse)
                            let ro = folderSortOrder(rhs.specialUse)
                            if lo != ro { return lo < ro }
                            return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
                        }

                    Button {
                        withAnimation(.easeOut(duration: 0.18)) {
                            if isExpanded {
                                expandedAccountIds.remove(acct.id)
                            } else {
                                expandedAccountIds.insert(acct.id)
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            accountMonogramBadge(for: acct)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(acct.displayName)
                                    .font(.callout.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(acct.email.address)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }

                            Spacer(minLength: 4)

                            HStack(spacing: 6) {
                                if acct.unreadCount > 0 {
                                    SidebarBadge(count: acct.unreadCount, style: .plain)
                                }
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                                    .animation(.easeOut(duration: 0.18), value: isExpanded)
                                    .frame(width: 12)
                            }
                        }
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.primary.opacity(hoveredAccountId == acct.id ? 0.06 : 0))
                                .padding(.horizontal, -6)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(acct.email.address)
                    .onHover { hovering in
                        hoveredAccountId = hovering ? acct.id : (hoveredAccountId == acct.id ? nil : hoveredAccountId)
                    }
                    .contextMenu {
                        Button {
                            if let inbox = acctFolders.first(where: { $0.specialUse == .inbox }) ?? acctFolders.first {
                                expandedAccountIds.insert(acct.id)
                                store.selection = .folder(accountId: acct.id, path: inbox.path, displayName: inbox.displayName)
                            }
                        } label: {
                            Label(store.l("sidebar.account.open_inbox"), systemImage: "tray")
                        }
                        Button {
                            Task { await store.syncAccount(acct.id) }
                        } label: {
                            Label(store.l("sidebar.account.sync_now"), systemImage: "arrow.clockwise")
                        }
                        Divider()
                        Button {
                            store.selectedSettingsTab = .accounts
                            openSettings()
                        } label: {
                            Label(store.l("sidebar.account.manage"), systemImage: "gearshape")
                        }
                    }

                    if isExpanded {
                        ForEach(acctFolders) { folder in
                            let folderLabel = folder.specialUse.localizedTitle(localeCode: store.effectiveLocaleCode) ?? folder.displayName
                            let folderSelection = SidebarSelection.folder(accountId: acct.id, path: folder.path, displayName: folder.displayName)
                            let onAccent = store.selection == folderSelection && appearsActive
                            HStack(spacing: 8) {
                                Image(systemName: folderIcon(folder.specialUse))
                                    .font(.system(size: 13))
                                    .foregroundStyle(onAccent ? Color.white : .secondary)
                                    .frame(width: 16)
                                Text(folderLabel)
                                    .font(.callout)
                                    .lineLimit(1)
                                Spacer()
                                if folder.unreadCount > 0 {
                                    SidebarBadge(count: folder.unreadCount, style: .plain, onAccent: onAccent)
                                }
                            }
                            .padding(.leading, 30)
                            .tag(folderSelection)
                        }
                    }
                }
            } header: {
                HStack {
                    Text(store.l("sidebar.section.accounts"))
                    Spacer()
                    Button {
                        store.selectedSettingsTab = .accounts
                        openSettings()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(hoveringAddAccount ? .primary : .secondary)
                            .frame(width: 20, height: 20)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.primary.opacity(hoveringAddAccount ? 0.08 : 0))
                            )
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 4)
                    .onHover { hoveringAddAccount = $0 }
                    .help(store.l("settings.accounts.add"))
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                Divider()
                HStack(spacing: 8) {
                    Circle()
                        .fill(store.isConnected ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(
                        store.isConnected
                            ? (store.isDemoMode
                                ? store.l("status.demo_engine")
                                : (store.connectionMode == "remote" ? store.l("status.remote_node") : store.l("status.local_daemon")))
                            : store.l("status.offline")
                    )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        store.selectedSettingsTab = .general
                        openSettings()
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 13))
                            .foregroundStyle(hoveringSettings ? .primary : .secondary)
                            .frame(width: 24, height: 24)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.primary.opacity(hoveringSettings ? 0.08 : 0))
                            )
                    }
                    .buttonStyle(.plain)
                    .onHover { hoveringSettings = $0 }
                    .help(store.l("palette.settings.title"))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial)
            }
        }
        .onChange(of: store.selection) { _, _ in
            Task { await store.loadMessages() }
        }
    }

    @ViewBuilder
    private func smartFolderRow(_ sf: SmartFolder) -> some View {
        let isSelected = store.selection == .smart(sf)
        let onAccent = isSelected && appearsActive
        HStack(spacing: 8) {
            Image(systemName: sf.systemImage)
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(onAccent ? Color.white : smartColor(sf))
                .frame(width: 22)
            Text(sf.localizedTitle(localeCode: store.effectiveLocaleCode))
                .lineLimit(1)
            Spacer()
            if let badge = count(for: sf), badge > 0 {
                SidebarBadge(
                    count: badge,
                    style: badgeStyle(for: sf),
                    onAccent: onAccent
                )
            }
        }
        .tag(SidebarSelection.smart(sf))
    }

    private func badgeStyle(for sf: SmartFolder) -> SidebarBadge.Style {
        switch sf {
        case .verificationCodes:
            return .accentPill
        case .unifiedInbox, .needsReply:
            return .pill
        default:
            return .plain
        }
    }

    private func accountMonogramBadge(for acct: AccountInfo) -> some View {
        let initial = acct.displayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .first
            .map { String($0).uppercased() } ?? "@"
        let tint = acct.color.swiftUIColor
        return ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(tint.opacity(0.18))
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(tint.opacity(0.45), lineWidth: 0.75)
            Text(initial)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
        }
        .frame(width: 22, height: 22)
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
        case .tempMail: store.smartCounts.tempMail
        default: nil
        }
    }

    private func smartColor(_ sf: SmartFolder) -> Color {
        switch sf {
        case .unifiedInbox: .blue
        case .needsReply: .indigo
        case .verificationCodes: .teal
        case .starred: .orange
        case .followUp, .snoozed, .scheduled, .drafts, .sent, .tempMail, .archive, .trash:
            .secondary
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

    private func folderIcon(_ use: SpecialUse) -> String {
        switch use {
        case .inbox: "tray"
        case .sent: "paperplane"
        case .drafts: "doc.text"
        case .archive: "archivebox"
        case .trash: "trash"
        case .junk: "xmark.bin"
        case .all: "mail.stack"
        case .flagged: "star"
        case .custom: "folder"
        }
    }
}

private struct SidebarBadge: View {
    enum Style {
        case pill
        case accentPill
        case plain
    }

    let count: UInt64
    var style: Style = .plain
    var onAccent: Bool = false

    var body: some View {
        switch style {
        case .plain:
            Text("\(count)")
                .font(.caption.monospacedDigit().weight(.medium))
                .foregroundStyle(onAccent ? Color.white.opacity(0.88) : .secondary)
                .padding(.trailing, 2)
        case .pill:
            Text("\(count)")
                .font(.caption2.monospacedDigit().weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(onAccent ? Color.white.opacity(0.22) : Color.primary.opacity(0.08))
                .foregroundStyle(onAccent ? Color.white : Color.primary.opacity(0.8))
                .clipShape(Capsule())
        case .accentPill:
            Text("\(count)")
                .font(.caption2.monospacedDigit().weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(onAccent ? Color.white.opacity(0.22) : Color.teal.opacity(0.16))
                .foregroundStyle(onAccent ? Color.white : Color.teal)
                .clipShape(Capsule())
        }
    }
}
