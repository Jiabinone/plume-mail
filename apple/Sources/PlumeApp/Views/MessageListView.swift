import PlumeModels
import SwiftUI

struct MessageListView: View {
    @Bindable var store: AppStore

    var body: some View {
        VStack(spacing: 0) {
            if case .smart(.scheduled) = store.selection {
                HStack {
                    Image(systemName: "calendar.badge.clock")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(store.lf("scheduled.count", Int64(store.outboxItems.count)))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            } else {
                // Search & Filter Bar
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField(store.l("search.placeholder"), text: $store.searchText)
                            .textFieldStyle(.plain)
                            .onSubmit {
                                Task { await store.loadMessages() }
                            }
                        if !store.searchText.isEmpty {
                            Button {
                                store.searchText = ""
                                Task { await store.loadMessages() }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.primary.opacity(0.055))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    HStack(spacing: 8) {
                        Button {
                            store.unreadOnly.toggle()
                            Task { await store.loadMessages() }
                        } label: {
                            Label(store.l("filter.unread"), systemImage: store.unreadOnly ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                                .font(.caption.weight(.medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(store.unreadOnly ? .blue : .secondary)

                        if !store.searchText.isEmpty {
                            Picker("", selection: $store.remoteSearch) {
                                Text(store.l("search.scope.local")).tag(false)
                                Text(store.l("search.scope.remote")).tag(true)
                            }
                            .pickerStyle(.segmented)
                            .controlSize(.small)
                            .frame(maxWidth: 130)
                            .onChange(of: store.remoteSearch) { _, _ in
                                Task { await store.loadMessages() }
                            }
                        }

                        Spacer()
                        Text(store.lf("list.item_count", Int64(visibleItemCount)))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }

            Divider()

            if case .smart(.scheduled) = store.selection {
                scheduledOutboxList
            } else if store.messages.isEmpty && !store.isLoadingMessages {
                ContentUnavailableView(
                    store.searchText.isEmpty ? store.l("list.empty.title") : store.l("list.search_empty.title"),
                    systemImage: store.searchText.isEmpty ? "checkmark.circle" : "magnifyingglass",
                    description: Text(store.searchText.isEmpty ? store.l("list.empty.description") : store.l("list.search_empty.description"))
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(selection: $store.selectedMessageId) {
                    ForEach(store.messages) { msg in
                        MessageRowView(
                            message: msg,
                            accountColor: accountColor(for: msg.accountId),
                            localeCode: store.effectiveLocaleCode,
                            onCopyOtp: { code in store.copyOtp(code) }
                        )
                        .tag(msg.id)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button {
                                Task { await store.archiveMessage(msg) }
                            } label: {
                                Label(store.l("action.archive"), systemImage: "archivebox")
                            }
                            .tint(.indigo)

                            Button(role: .destructive) {
                                Task { await store.deleteMessage(msg) }
                            } label: {
                                Label(store.l("action.delete"), systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                Task { await store.toggleRead(msg) }
                            } label: {
                                Label(msg.isRead ? store.l("action.unread") : store.l("action.read"), systemImage: msg.isRead ? "envelope.badge" : "envelope.open")
                            }
                            .tint(.blue)
                        }
                        .contextMenu {
                            Button { Task { await store.toggleRead(msg) } } label: {
                                Label(msg.isRead ? store.l("action.mark_unread") : store.l("action.mark_read"), systemImage: "envelope")
                            }
                            Button { Task { await store.toggleStar(msg) } } label: {
                                Label(msg.isStarred ? store.l("action.remove_star") : store.l("action.star"), systemImage: "star")
                            }
                            Menu {
                                Button(store.l("snooze.1h")) { Task { await store.snoozeMessage(msg, hours: 1) } }
                                Button(store.l("snooze.4h")) { Task { await store.snoozeMessage(msg, hours: 4) } }
                                Button(store.l("snooze.tomorrow")) { Task { await store.snoozeMessage(msg, hours: 18) } }
                                Button(store.l("snooze.next_week")) { Task { await store.snoozeMessage(msg, hours: 168) } }
                            } label: {
                                Label(store.l("action.snooze"), systemImage: "clock")
                            }
                            Divider()
                            Button { Task { await store.archiveMessage(msg) } } label: {
                                Label(store.l("action.archive"), systemImage: "archivebox")
                            }
                            Button(role: .destructive) { Task { await store.deleteMessage(msg) } } label: {
                                Label(store.l("action.delete"), systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.inset)
                .onChange(of: store.selectedMessageId) { _, newId in
                    if let newId {
                        Task { await store.loadMessageDetail(id: newId, allowRemote: false) }
                    }
                }
            }
        }
        .navigationTitle(headerTitle)
    }

    private var visibleItemCount: Int {
        if case .smart(.scheduled) = store.selection {
            return store.outboxItems.count
        }
        return store.messages.count
    }

    private var scheduledOutboxList: some View {
        Group {
            if store.outboxItems.isEmpty {
                ContentUnavailableView(store.l("scheduled.empty"), systemImage: "calendar.badge.clock")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(selection: $store.selectedOutboxId) {
                    ForEach(store.outboxItems) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(item.subject.isEmpty ? store.l("common.no_subject") : item.subject)
                                    .font(.headline)
                                    .lineLimit(1)
                                Spacer()
                                Text(item.status.localizedTitle(localeCode: store.effectiveLocaleCode))
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.blue.opacity(0.15))
                                    .foregroundStyle(.blue)
                                    .clipShape(Capsule())
                            }
                            Text(store.lf("common.to_prefix", item.to.map(\.address).joined(separator: ", ")))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            if let sendAt = item.sendAtTs {
                                let formatted = Date(timeIntervalSince1970: TimeInterval(sendAt)).formatted(
                                    Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
                                )
                                Text(store.lf("scheduled.send_at", formatted))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            if item.status == .scheduled || item.status == .undoWindow {
                                Button(store.l("action.cancel_send"), role: .destructive) {
                                    Task { await store.undoSend(outboxId: item.id) }
                                }
                                .buttonStyle(.bordered)
                                .tint(.red)
                                .controlSize(.small)
                            }
                        }
                        .padding(.vertical, 4)
                        .tag(item.id)
                    }
                }
                .listStyle(.inset)
            }
        }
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
        }
    }

    private func accountColor(for accountId: String) -> Color {
        store.accounts.first(where: { $0.id == accountId })?.color.swiftUIColor ?? .blue
    }
}

private struct MessageRowView: View {
    let message: MessageSummary
    let accountColor: Color
    let localeCode: String
    let onCopyOtp: (String) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 6) {
                Circle()
                    .fill(message.isRead ? Color.clear : Color.blue)
                    .frame(width: 8, height: 8)
                    .padding(.top, 5)
                RoundedRectangle(cornerRadius: 2)
                    .fill(accountColor.opacity(0.75))
                    .frame(width: 3, height: 28)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(message.from.displayLabel)
                        .font(.subheadline.weight(message.isRead ? .medium : .semibold))
                        .lineLimit(1)
                    Spacer()
                    if message.hasAttachments {
                        Image(systemName: "paperclip")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if message.isStarred {
                        Image(systemName: "star.fill")
                            .font(.caption2)
                            .foregroundStyle(.yellow)
                    }
                    Text(relativeTimeString(for: message.date, localeCode: localeCode))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Text(message.subject)
                    .font(.subheadline.weight(message.isRead ? .regular : .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(message.snippet)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                HStack(spacing: 6) {
                    if let code = message.otpCode {
                        Button {
                            onCopyOtp(code)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "key.fill")
                                    .font(.caption2)
                                Text(code)
                                    .font(.caption.monospaced().weight(.semibold))
                                Text(L10n.string("action.copy", localeCode: localeCode))
                                    .font(.caption2)
                                    .opacity(0.8)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.teal.opacity(0.16))
                            .foregroundStyle(.teal)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    if message.needsReply {
                        Text(L10n.string("badge.needs_reply", localeCode: localeCode))
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.indigo.opacity(0.14))
                            .foregroundStyle(.indigo)
                            .clipShape(Capsule())
                    }

                    if message.snoozeUntilTs != nil {
                        Label(L10n.string("badge.snoozed", localeCode: localeCode), systemImage: "clock")
                            .font(.caption2)
                            .foregroundStyle(.purple)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.vertical, 5)
    }
}
