import PlumeModels
import SwiftUI

struct SidebarView: View {
    @Bindable var store: AppStore
    @Environment(\.openSettings) private var openSettings

    private let primarySmartFolders: [SmartFolder] = [
        .unifiedInbox, .needsReply, .followUp, .verificationCodes, .snoozed, .starred, .scheduled, .drafts, .sent, .tempMail
    ]

    var body: some View {
        List(selection: $store.selection) {
            Section(store.l("sidebar.section.smart_views")) {
                ForEach(primarySmartFolders) { sf in
                    HStack(spacing: 8) {
                        Image(systemName: sf.systemImage)
                            .foregroundStyle(smartColor(sf))
                            .frame(width: 18)
                        Text(sf.localizedTitle(localeCode: store.effectiveLocaleCode))
                            .lineLimit(1)
                        Spacer()
                        if let badge = count(for: sf), badge > 0 {
                            Text("\(badge)")
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(sf == .verificationCodes ? Color.blue.opacity(0.18) : Color.secondary.opacity(0.15))
                                .foregroundStyle(sf == .verificationCodes ? .blue : .secondary)
                                .clipShape(Capsule())
                        }
                    }
                    .tag(SidebarSelection.smart(sf))
                }
            }

            Section(store.l("sidebar.section.accounts")) {
                ForEach(store.accounts) { acct in
                    DisclosureGroup {
                        let acctFolders = store.folders.filter { $0.accountId == acct.id }
                        ForEach(acctFolders) { folder in
                            let folderLabel = folder.specialUse.localizedTitle(localeCode: store.effectiveLocaleCode) ?? folder.displayName
                            HStack(spacing: 8) {
                                Image(systemName: folderIcon(folder.specialUse))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 16)
                                Text(folderLabel)
                                    .lineLimit(1)
                                Spacer()
                                if folder.unreadCount > 0 {
                                    Text("\(folder.unreadCount)")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .tag(SidebarSelection.folder(accountId: acct.id, path: folder.path, displayName: folder.displayName))
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(acct.color.swiftUIColor)
                                .frame(width: 9, height: 9)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(acct.displayName)
                                    .font(.callout.weight(.medium))
                                    .lineLimit(1)
                                Text(acct.email.address)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if acct.unreadCount > 0 {
                                Text("\(acct.unreadCount)")
                                    .font(.caption2.monospacedDigit().weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 8) {
                Circle()
                    .fill(store.isConnected ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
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
                    store.selectedSettingsTab = .accounts
                    openSettings()
                } label: {
                    Image(systemName: "plus.circle")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(store.l("sidebar.settings_help"))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)
        }
        .onChange(of: store.selection) { _, _ in
            Task { await store.loadMessages() }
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
        case .tempMail: store.smartCounts.tempMail
        default: nil
        }
    }

    private func smartColor(_ sf: SmartFolder) -> Color {
        switch sf {
        case .unifiedInbox: .blue
        case .needsReply: .indigo
        case .followUp: .orange
        case .verificationCodes: .teal
        case .snoozed: .purple
        case .starred: .yellow
        case .scheduled: .mint
        case .drafts: .secondary
        case .sent: .green
        case .tempMail: .pink
        case .archive, .trash: .secondary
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
