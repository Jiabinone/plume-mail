import AppKit
import PlumeModels
import SwiftUI

struct MenuBarView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(store.l("menubar.title"), systemImage: "paperplane.circle.fill")
                    .font(.headline)
                Spacer()
                if store.totalUnread > 0 {
                    Text(store.lf("menubar.unread_count", Int64(store.totalUnread)))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.blue)
                }
            }

            if !store.otpRecords.isEmpty {
                Divider()
                Text(store.l("menubar.recent_otps"))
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
                        Button(store.l("action.copy")) {
                            store.copyOtp(rec.code)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            Divider()

            HStack {
                Button(store.l("menubar.open")) {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                }
                Button(store.l("toolbar.compose")) {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openWindow(id: "compose")
                }
                Spacer()
                Button(store.l("menubar.quit")) {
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
