import AppKit
import PlumeModels
import SwiftUI

struct TempMailAliasListView: View {
    @Bindable var store: AppStore
    @State private var note: String = ""
    @State private var ttlSecs: UInt64 = 3600

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "theatermask.and.paintbrush.fill")
                        .foregroundStyle(.pink)
                    TextField(store.l("tempmail.note_placeholder"), text: $note)
                        .textFieldStyle(.roundedBorder)
                }

                HStack(spacing: 8) {
                    Picker(store.l("tempmail.expires"), selection: $ttlSecs) {
                        Text(store.l("tempmail.ttl_15m")).tag(UInt64(900))
                        Text(store.l("tempmail.ttl_1h")).tag(UInt64(3600))
                        Text(store.l("tempmail.ttl_24h")).tag(UInt64(86400))
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(maxWidth: 120)

                    Spacer()

                    Button(store.l("tempmail.generate")) {
                        Task {
                            await store.createTempAlias(note: note, ttlSecs: ttlSecs)
                            note = ""
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.pink)
                    .controlSize(.small)
                    .fixedSize()
                }
            }
            .padding(12)
            .background(.ultraThinMaterial)

            Divider()

            if store.tempAliases.isEmpty {
                ContentUnavailableView(
                    store.l("tempmail.empty_detail.title"),
                    systemImage: "theatermask.and.paintbrush",
                    description: Text(store.l("tempmail.empty_detail.description"))
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(selection: $store.selectedTempAliasId) {
                    ForEach(store.tempAliases) { alias in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(alias.address)
                                    .font(.callout.monospaced().weight(.medium))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Button {
                                    store.copyTempAlias(alias.address)
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help(store.l("tempmail.copy_address"))
                            }
                            HStack {
                                if let n = alias.note, !n.isEmpty {
                                    Text(n)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text(store.lf("tempmail.msg_count", Int64(alias.messageCount)))
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .padding(.vertical, 4)
                        .tag(alias.id)
                        .contextMenu {
                            Button(store.l("tempmail.copy_address")) {
                                store.copyTempAlias(alias.address)
                            }
                            Button(store.l("tempmail.delete_alias"), role: .destructive) {
                                Task { await store.deleteTempAlias(alias.id) }
                            }
                        }
                    }
                }
                .listStyle(.inset)
                .onChange(of: store.selectedTempAliasId) { _, newId in
                    if let newId {
                        Task { await store.selectTempAlias(newId) }
                    }
                }
            }
        }
        .navigationTitle(SmartFolder.tempMail.localizedTitle(localeCode: store.effectiveLocaleCode))
    }
}

struct TempMailMessagesDetailView: View {
    @Bindable var store: AppStore

    private var selectedAlias: TempAlias? {
        guard let id = store.selectedTempAliasId else { return nil }
        return store.tempAliases.first(where: { $0.id == id })
    }

    var body: some View {
        if let alias = selectedAlias {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "theatermask.and.paintbrush.fill")
                        .font(.title3)
                        .foregroundStyle(.pink)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(alias.address)
                            .font(.headline.monospaced())
                            .textSelection(.enabled)
                        if let n = alias.note, !n.isEmpty {
                            Text(n)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button {
                        store.copyTempAlias(alias.address)
                    } label: {
                        Label(store.l("tempmail.copy_address"), systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button(role: .destructive) {
                        Task { await store.deleteTempAlias(alias.id) }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(store.l("tempmail.delete_alias"))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)

                Divider()

                if store.tempMessages.isEmpty {
                    ContentUnavailableView(
                        store.l("tempmail.no_messages"),
                        systemImage: "tray",
                        description: Text(alias.address)
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(store.tempMessages) { msg in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(msg.subject)
                                    .font(.headline)
                                Spacer()
                                if let otp = msg.otpCode {
                                    Button {
                                        store.copyOtp(otp)
                                    } label: {
                                        Label(otp, systemImage: "key.fill")
                                            .font(.caption.monospaced().weight(.bold))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Color.teal.opacity(0.16))
                                            .foregroundStyle(.teal)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            Text(store.lf("tempmail.from_prefix", msg.fromAddr))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(msg.textBody)
                                .font(.body)
                                .textSelection(.enabled)
                        }
                        .padding(.vertical, 6)
                    }
                    .listStyle(.inset)
                }
            }
        } else {
            ContentUnavailableView(
                store.l("tempmail.empty_detail.title"),
                systemImage: "theatermask.and.paintbrush",
                description: Text(store.l("tempmail.empty_detail.description"))
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
