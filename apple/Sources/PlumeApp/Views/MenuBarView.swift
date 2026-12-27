import AppKit
import PlumeModels
import SwiftUI

struct MenuBarView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Plume Mail", systemImage: "paperplane.circle.fill")
                    .font(.headline)
                Spacer()
                if store.totalUnread > 0 {
                    Text("\(store.totalUnread) unread")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.blue)
                }
            }

            if !store.otpRecords.isEmpty {
                Divider()
                Text("Recent Verification Codes")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(store.otpRecords.prefix(3)) { rec in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(rec.service ?? rec.from.displayLabel)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            Text(rec.code)
                                .font(.callout.monospaced().weight(.bold))
                                .foregroundStyle(.teal)
                        }
                        Spacer()
                        Button("Copy") {
                            store.copyOtp(rec.code)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            Divider()

            HStack {
                Button("Open Plume") {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                }
                Button("Compose") {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openWindow(id: "compose")
                }
                Spacer()
                Button("Quit") {
                    store.launcher.terminateIfOwned()
                    NSApplication.shared.terminate(nil)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(14)
        .frame(width: 300)
    }
}
