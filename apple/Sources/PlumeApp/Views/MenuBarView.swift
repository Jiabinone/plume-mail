import AppKit
import PlumeModels
import SwiftUI

struct MenuBarView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var copiedOtpId: String? = nil
    @State private var syncHovered: Bool = false

    private var recentUnread: [MessageSummary] {
        Array(store.recentUnreadMessages.prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            // Header
            HStack(spacing: PlumeMetrics.space2) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(palette.accentPrimarySoft)
                    Image(systemName: store.totalUnread > 0 ? "envelope.badge.fill" : "envelope.fill")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .symbolRenderingMode(.hierarchical)
                }
                .frame(width: 26, height: 26)
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(palette.accentPrimary.opacity(0.24), lineWidth: 1)
                )

                Text(store.l("menubar.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                Spacer()

                if store.totalUnread > 0 {
                    Text(store.lf("menubar.unread_count", Int64(store.totalUnread)))
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(palette.accentPrimarySoft)
                        .clipShape(Capsule())
                }

                Button {
                    Task { await store.syncAllAccounts() }
                } label: {
                    SyncSpinningIcon(isSpinning: store.isSyncing, size: 12, weight: .semibold)
                        .foregroundStyle(
                            store.isSyncing
                                ? palette.accentPrimary
                                : (syncHovered ? palette.inkPrimary : palette.inkSecondary)
                        )
                        .frame(width: 26, height: 26)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(
                                    store.isSyncing
                                        ? palette.accentPrimarySoft
                                        : (syncHovered ? palette.surfaceHover : Color.clear)
                                )
                        )
                        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: syncHovered)
                }
                .buttonStyle(PlumePressButtonStyle())
                .disabled(store.isSyncing)
                .onHover { syncHovered = $0 }
                .help(store.isSyncing ? store.l("sidebar.account.syncing") : store.l("menubar.sync"))
                .accessibilityLabel(store.isSyncing ? store.l("sidebar.account.syncing") : store.l("menubar.sync"))
            }
            .padding(.horizontal, 2)

            // Recent Verification Codes
            if !store.otpRecords.isEmpty {
                hairlineDivider
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 - 2) {
                    Text(store.l("menubar.recent_otps"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 2)

                    ForEach(store.otpRecords.prefix(3)) { rec in
                        otpCard(rec)
                    }
                }
            }

            // Recent Unread Preview (or All Caught Up)
            if !recentUnread.isEmpty {
                hairlineDivider
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("menubar.recent_unread"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 2)
                        .padding(.bottom, 2)

                    ForEach(recentUnread) { msg in
                        MenuBarUnreadRow(
                            sender: msg.from.displayLabel,
                            subject: msg.subject.isEmpty ? store.l("common.no_subject") : msg.subject,
                            time: relativeTimeString(for: msg.date, localeCode: store.effectiveLocaleCode)
                        ) {
                            store.openMessageInInbox(id: msg.id)
                            NSApplication.shared.activate(ignoringOtherApps: true)
                            openWindow(id: "main")
                            dismiss()
                        }
                    }
                }
            } else if store.otpRecords.isEmpty {
                hairlineDivider
                PlumeGlassCard(
                    cornerRadius: PlumeMetrics.radiusMd,
                    padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
                    elevation: .flat
                ) {
                    HStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(palette.accentSuccess)
                        Text(store.l("menubar.all_caught_up"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                    }
                }
            }

            hairlineDivider

            // Translucent Footer Bar & Quick Actions
            VStack(spacing: 2) {
                MenuBarActionRow(
                    title: store.l("menubar.open"),
                    systemImage: "macwindow"
                ) {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                    dismiss()
                }

                MenuBarActionRow(
                    title: store.l("toolbar.compose"),
                    systemImage: "square.and.pencil",
                    shortcut: "⌘N"
                ) {
                    store.prepareNewCompose()
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openWindow(id: "compose")
                    dismiss()
                }

                MenuBarActionRow(
                    title: store.l("menubar.sync"),
                    systemImage: "arrow.clockwise",
                    shortcut: "⇧⌘N",
                    isDisabled: store.isSyncing
                ) {
                    Task { await store.syncAllAccounts() }
                }

                MenuBarActionRow(
                    title: store.l("menubar.settings"),
                    systemImage: "gearshape",
                    shortcut: "⌘,"
                ) {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openSettings()
                    dismiss()
                }
            }

            hairlineDivider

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
        .padding(PlumeMetrics.space3)
        .frame(width: 324)
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(palette.borderSubtle)
            .frame(height: 1)
    }

    @ViewBuilder
    private func otpCard(_ rec: OtpRecord) -> some View {
        let isCopied = copiedOtpId == rec.id

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10),
            elevation: .card,
            accentBarColor: isCopied ? palette.accentSuccess : palette.accentOtp,
            tint: isCopied ? palette.accentSuccess : palette.accentOtp
        ) {
            HStack(spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(rec.service ?? rec.from.displayLabel)
                            .plumeFont(PlumeTypography.rowSubjectUnread)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Text(
                            relativeTimeString(
                                for: Date(timeIntervalSince1970: TimeInterval(rec.dateTs)),
                                localeCode: store.effectiveLocaleCode
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    }
                    Text(rec.code)
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .tracking(1.6)
                        .foregroundStyle(isCopied ? palette.accentSuccess : palette.accentOtp)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button {
                    store.copyOtp(rec.code)
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        copiedOtpId = rec.id
                    }
                    let targetId = rec.id
                    Task {
                        try? await Task.sleep(nanoseconds: 1_600_000_000)
                        if copiedOtpId == targetId {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                copiedOtpId = nil
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10, weight: .bold))
                        Text(isCopied ? store.l("action.copied") : store.l("action.copy"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(isCopied ? palette.accentSuccessSoft : palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(
                                isCopied ? palette.accentSuccess.opacity(0.34) : palette.borderSubtle,
                                lineWidth: 1
                            )
                    )
                    .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: isCopied)
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
    }
}

private struct MenuBarUnreadRow: View {
    let sender: String
    let subject: String
    let time: String
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(palette.accentPrimary)
                        .frame(width: 6, height: 6)
                    Text(sender)
                        .plumeFont(PlumeTypography.rowSenderUnread)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Spacer(minLength: PlumeMetrics.space2)
                    Text(time)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
                Text(subject)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .padding(.leading, 12)
            }
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 6)
            .background(
                rowShape.fill(isHovered ? palette.surfaceHover : Color.clear)
            )
            .contentShape(rowShape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
        .onHover { isHovered = $0 }
    }
}

private struct MenuBarActionRow: View {
    let title: String
    let systemImage: String
    var shortcut: String? = nil
    var isSubtle: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        Button(action: action) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isSubtle ? palette.inkSecondary : palette.inkPrimary)
                    .frame(width: 16)
                Text(title)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(isSubtle ? palette.inkSecondary : palette.inkPrimary)
                Spacer()
                if let shortcut {
                    PlumeKeycapBadge(text: shortcut)
                }
            }
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 6)
            .background(
                rowShape.fill(isHovered && !isDisabled ? palette.surfaceHover : Color.clear)
            )
            .contentShape(rowShape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.5 : 1)
        .onHover { isHovered = $0 }
    }
}
