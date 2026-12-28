import AppKit
import PlumeModels
import SwiftUI

struct MenuBarView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var copiedOtpId: String? = nil

    private var recentUnread: [MessageSummary] {
        Array(store.messages.filter { !$0.isRead }.prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack(spacing: 8) {
                Label(
                    store.l("menubar.title"),
                    systemImage: store.totalUnread > 0 ? "envelope.badge.fill" : "envelope.fill"
                )
                .font(.headline)
                .symbolRenderingMode(.hierarchical)

                Spacer()

                if store.totalUnread > 0 {
                    Text(store.lf("menubar.unread_count", Int64(store.totalUnread)))
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.blue.opacity(0.14))
                        .foregroundStyle(.blue)
                        .clipShape(Capsule())
                }

                Button {
                    Task { await store.refreshAll() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.borderless)
                .help(store.l("menubar.sync"))
            }
            .padding(.horizontal, 4)

            // Recent Verification Codes
            if !store.otpRecords.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.l("menubar.recent_otps"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)

                    ForEach(store.otpRecords.prefix(3)) { rec in
                        let isCopied = copiedOtpId == rec.id
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(rec.service ?? rec.from.displayLabel)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(
                                        relativeTimeString(
                                            for: Date(timeIntervalSince1970: TimeInterval(rec.dateTs)),
                                            localeCode: store.effectiveLocaleCode
                                        )
                                    )
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                }
                                Text(rec.code)
                                    .font(.callout.monospaced().weight(.bold))
                                    .foregroundStyle(.teal)
                            }
                            Spacer()
                            Button {
                                store.copyOtp(rec.code)
                                copiedOtpId = rec.id
                                let targetId = rec.id
                                Task {
                                    try? await Task.sleep(nanoseconds: 1_600_000_000)
                                    if copiedOtpId == targetId {
                                        copiedOtpId = nil
                                    }
                                }
                            } label: {
                                if isCopied {
                                    Label(store.l("menubar.copied"), systemImage: "checkmark")
                                        .font(.caption.weight(.medium))
                                } else {
                                    Text(store.l("action.copy"))
                                        .font(.caption.weight(.medium))
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .tint(isCopied ? .green : nil)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.045))
                        )
                    }
                }
            }

            // Recent Unread Preview (or All Caught Up)
            if !recentUnread.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.l("menubar.recent_unread"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 2)

                    ForEach(recentUnread) { msg in
                        MenuBarUnreadRow(
                            sender: msg.from.displayLabel,
                            subject: msg.subject.isEmpty ? store.l("common.no_subject") : msg.subject,
                            time: relativeTimeString(for: msg.date, localeCode: store.effectiveLocaleCode)
                        ) {
                            NSApplication.shared.activate(ignoringOtherApps: true)
                            store.selectedMessageId = msg.id
                            openWindow(id: "main")
                        }
                    }
                }
            } else if store.otpRecords.isEmpty {
                Divider()
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle")
                        .foregroundStyle(.secondary)
                    Text(store.l("menubar.all_caught_up"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
            }

            Divider()

            // Native Menu Action Rows
            VStack(spacing: 2) {
                MenuBarActionRow(
                    title: store.l("menubar.open"),
                    systemImage: "macwindow"
                ) {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                }

                MenuBarActionRow(
                    title: store.l("toolbar.compose"),
                    systemImage: "square.and.pencil",
                    shortcut: "⌘N"
                ) {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openWindow(id: "compose")
                }

                MenuBarActionRow(
                    title: store.l("menubar.settings"),
                    systemImage: "gearshape",
                    shortcut: "⌘,"
                ) {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openSettings()
                }
            }

            Divider()

            MenuBarActionRow(
                title: store.l("menubar.quit"),
                systemImage: "power",
                shortcut: "⌘Q",
                isSubtle: true
            ) {
                store.launcher.terminateIfOwned()
                NSApplication.shared.terminate(nil)
            }
        }
        .padding(12)
        .frame(width: 312)
    }
}

private struct MenuBarUnreadRow: View {
    let sender: String
    let subject: String
    let time: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.blue)
                        .frame(width: 6, height: 6)
                    Text(sender)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer()
                    Text(time)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
                Text(subject)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.leading, 12)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(isHovered ? 0.07 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct MenuBarActionRow: View {
    let title: String
    let systemImage: String
    var shortcut: String? = nil
    var isSubtle: Bool = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(isSubtle ? .secondary : .primary)
                    .frame(width: 16)
                Text(title)
                    .font(.callout)
                    .foregroundStyle(isSubtle ? .secondary : .primary)
                Spacer()
                if let shortcut {
                    Text(shortcut)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(isHovered ? 0.07 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
