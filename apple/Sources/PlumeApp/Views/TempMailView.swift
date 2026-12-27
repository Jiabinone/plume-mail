import AppKit
import PlumeModels
import SwiftUI

struct TempMailView: View {
    @Bindable var store: AppStore
    @State private var note: String = ""
    @State private var ttlSecs: UInt64 = 3600

    var body: some View {
        VStack(spacing: 0) {
            // Creator bar
            HStack(spacing: 10) {
                Image(systemName: "theatermask.and.paintbrush.fill")
                    .foregroundStyle(.pink)
                TextField("Alias note (e.g. Trial signup)...", text: $note)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 240)
                Picker("Expires", selection: $ttlSecs) {
                    Text("15 min").tag(UInt64(900))
                    Text("1 hour").tag(UInt64(3600))
                    Text("24 hours").tag(UInt64(86400))
                }
                .frame(width: 110)
                Button("Generate Alias") {
                    Task {
                        await store.createTempAlias(note: note, ttlSecs: ttlSecs)
                        note = ""
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.pink)
                Spacer()
            }
            .padding(16)
            .background(.ultraThinMaterial)

            Divider()

            HSplitView {
                // Active Aliases List
                List(selection: $store.selectedTempAliasId) {
                    ForEach(store.tempAliases) { alias in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(alias.address)
                                    .font(.callout.monospaced().weight(.medium))
                                    .lineLimit(1)
                                Spacer()
                                Button {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(alias.address, forType: .string)
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                }
                                .buttonStyle(.plain)
                            }
                            HStack {
                                if let n = alias.note {
                                    Text(n).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(alias.messageCount) msgs")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .padding(.vertical, 4)
                        .tag(alias.id)
                        .contextMenu {
                            Button("Copy Address") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(alias.address, forType: .string)
                            }
                            Button("Delete Alias", role: .destructive) {
                                Task { await store.deleteTempAlias(alias.id) }
                            }
                        }
                    }
                }
                .frame(minWidth: 240, maxWidth: 320)
                .onChange(of: store.selectedTempAliasId) { _, newId in
                    if let newId {
                        Task { await store.selectTempAlias(newId) }
                    }
                }

                // Incoming temp messages
                List(store.tempMessages) { msg in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(msg.subject).font(.headline)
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
                        Text("From: \(msg.fromAddr)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(msg.textBody)
                            .font(.body)
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 6)
                }
            }
        }
    }
}
