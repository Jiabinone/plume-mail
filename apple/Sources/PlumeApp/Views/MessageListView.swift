import PlumeModels
import SwiftUI

struct MessageListView: View {
    @Bindable var store: AppStore

    var body: some View {
        VStack(spacing: 0) {
            // Search & Filter Bar
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search mail (FTS5 / Chinese)...", text: $store.searchText)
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
                        Label("Unread", systemImage: store.unreadOnly ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(store.unreadOnly ? .blue : .secondary)

                    if !store.searchText.isEmpty {
                        Picker("", selection: $store.remoteSearch) {
                            Text("Local").tag(false)
                            Text("Remote").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.small)
                        .frame(maxWidth: 130)
                        .onChange(of: store.remoteSearch) { _, _ in
                            Task { await store.loadMessages() }
                        }
                    }

                    Spacer()
                    Text("\(store.messages.count) items")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider()

            if case .smart(.scheduled) = store.selection {
                scheduledOutboxList
            } else if store.messages.isEmpty && !store.isLoadingMessages {
                ContentUnavailableView(
                    store.searchText.isEmpty ? "All Caught Up" : "No Matching Emails",
                    systemImage: store.searchText.isEmpty ? "checkmark.circle" : "magnifyingglass",
                    description: Text(store.searchText.isEmpty ? "Nothing waiting in this view." : "Try another keyword or switch to Remote search.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(selection: $store.selectedMessageId) {
                    ForEach(store.messages) { msg in
                        MessageRowView(
                            message: msg,
                            accountColor: accountColor(for: msg.accountId),
                            onCopyOtp: { code in store.copyOtp(code) }
                        )
                        .tag(msg.id)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button {
                                Task { await store.archiveMessage(msg) }
                            } label: {
                                Label("Archive", systemImage: "archivebox")
                            }
                            .tint(.indigo)

                            Button(role: .destructive) {
                                Task { await store.deleteMessage(msg) }
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                Task { await store.toggleRead(msg) }
                            } label: {
                                Label(msg.isRead ? "Unread" : "Read", systemImage: msg.isRead ? "envelope.badge" : "envelope.open")
                            }
                            .tint(.blue)
                        }
                        .contextMenu {
                            Button { Task { await store.toggleRead(msg) } } label: {
                                Label(msg.isRead ? "Mark as Unread" : "Mark as Read", systemImage: "envelope")
                            }
                            Button { Task { await store.toggleStar(msg) } } label: {
                                Label(msg.isStarred ? "Remove Star" : "Star", systemImage: "star")
                            }
                            Menu("Snooze") {
                                Button("In 1 Hour") { Task { await store.snoozeMessage(msg, hours: 1) } }
                                Button("Later Today (4h)") { Task { await store.snoozeMessage(msg, hours: 4) } }
                                Button("Tomorrow Morning (18h)") { Task { await store.snoozeMessage(msg, hours: 18) } }
                                Button("Next Week (7d)") { Task { await store.snoozeMessage(msg, hours: 168) } }
                            }
                            Divider()
                            Button { Task { await store.archiveMessage(msg) } } label: {
                                Label("Archive", systemImage: "archivebox")
                            }
                            Button(role: .destructive) { Task { await store.deleteMessage(msg) } } label: {
                                Label("Delete", systemImage: "trash")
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

    private var scheduledOutboxList: some View {
        List {
            if store.outboxItems.isEmpty {
                ContentUnavailableView("No Scheduled Mail", systemImage: "calendar.badge.clock")
            } else {
                ForEach(store.outboxItems) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(item.subject.isEmpty ? "(No Subject)" : item.subject)
                                .font(.headline)
                            Spacer()
                            Text(item.status.rawValue.replacingOccurrences(of: "_", with: " ").capitalized)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.blue.opacity(0.15))
                                .foregroundStyle(.blue)
                                .clipShape(Capsule())
                        }
                        Text("To: \(item.to.map(\.address).joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if let sendAt = item.sendAtTs {
                            Text("Scheduled for \(Date(timeIntervalSince1970: TimeInterval(sendAt)).formatted())")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        if item.status == .scheduled || item.status == .undoWindow {
                            Button("Cancel Send", role: .destructive) {
                                Task { await store.undoSend(outboxId: item.id) }
                            }
                            .controlSize(.small)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .listStyle(.inset)
    }

    private var headerTitle: String {
        switch store.selection {
        case .smart(let sf): sf.title
        case .folder(_, _, let name): name
        }
    }

    private func accountColor(for accountId: String) -> Color {
        store.accounts.first(where: { $0.id == accountId })?.color.swiftUIColor ?? .blue
    }
}

private struct MessageRowView: View {
    let message: MessageSummary
    let accountColor: Color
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
                    Text(relativeTimeString(for: message.date))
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
                                Text("Copy")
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
                        Text("Needs Reply")
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.indigo.opacity(0.14))
                            .foregroundStyle(.indigo)
                            .clipShape(Capsule())
                    }

                    if message.snoozeUntilTs != nil {
                        Label("Snoozed", systemImage: "clock")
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
