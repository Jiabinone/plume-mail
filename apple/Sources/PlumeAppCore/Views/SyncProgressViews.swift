import PlumeModels
import SwiftUI

package struct SyncSpinningIcon: View {
    package let isSpinning: Bool
    package var size: CGFloat = 13
    package var weight: Font.Weight = .regular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    package init(
        isSpinning: Bool,
        size: CGFloat = 13,
        weight: Font.Weight = .regular
    ) {
        self.isSpinning = isSpinning
        self.size = size
        self.weight = weight
    }
    package var body: some View {
        Image(systemName: "arrow.clockwise")
            .font(.system(size: size, weight: weight))
            .symbolEffect(.rotate.clockwise, options: .repeating, isActive: isSpinning && !reduceMotion)
    }
}

package struct SidebarSyncActivityBar: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openSettings) private var openSettings


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        let hasContent = store.offlineQueue.totalCount > 0 || store.syncActivity != nil

        VStack(spacing: 6) {
            if store.offlineQueue.totalCount > 0 {
                offlineQueueIndicator(for: store.offlineQueue)
            }

            if let activity = store.syncActivity {
                PlumeGlassCard(
                    cornerRadius: PlumeMetrics.radiusMd,
                    padding: EdgeInsets(top: 7, leading: 10, bottom: 7, trailing: 10),
                    elevation: .card,
                    tint: tintColor(for: activity.phase),
                    borderColor: borderColor(for: activity.phase)
                ) {
                    VStack(alignment: .leading, spacing: 6) {
                        switch activity.phase {
                        case .syncing:
                            HStack(spacing: 6) {
                                SyncSpinningIcon(isSpinning: true, size: 11, weight: .semibold)
                                    .foregroundStyle(palette.accentPrimary)
                                    .frame(width: 14, height: 14)

                                Text(syncingTitle(for: activity))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)

                                Spacer(minLength: PlumeMetrics.space1)

                                if activity.totalSteps > 0 {
                                    Text("\(min(activity.completedSteps, activity.totalSteps))/\(activity.totalSteps)")
                                        .plumeFont(PlumeTypography.timestamp)
                                        .foregroundStyle(palette.inkSecondary)
                                        .contentTransition(.numericText())
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                            }

                            SyncProgressTrack(
                                fraction: activity.totalSteps > 0 ? activity.progressFraction : nil,
                                height: 3
                            )

                        case .completed(let newCount):
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.accentSuccess)
                                    .frame(width: 14, height: 14)

                                Text(
                                    newCount > 0
                                        ? store.lf("sync.status.done_new", Int64(newCount))
                                        : store.l("sync.status.done_up_to_date")
                                )
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)

                                Spacer(minLength: PlumeMetrics.space1)
                            }

                        case .partialFailure(let newCount, let failedCount, let totalCount, let summary):
                            let partialText = newCount > 0
                                ? store.lf("sync.status.partial_failed_new", Int64(newCount), Int64(failedCount))
                                : store.lf("sync.status.partial_failed", Int64(failedCount), Int64(totalCount))
                            let retryAction: () -> Void = {
                                if !activity.failedAccountIds.isEmpty {
                                    Task { await store.retryFailedAccounts(activity.failedAccountIds) }
                                } else {
                                    Task { await store.syncAllAccounts() }
                                }
                            }

                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 6) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(palette.accentWarning)
                                        .frame(width: 14, height: 14)

                                    Text(partialText)
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(.medium)
                                        .foregroundStyle(palette.inkPrimary)
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)

                                    Spacer(minLength: PlumeMetrics.space1)

                                    retryButton(action: retryAction)
                                }

                                VStack(alignment: .leading, spacing: 5) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "exclamationmark.triangle.fill")
                                            .font(.system(size: 11))
                                            .foregroundStyle(palette.accentWarning)
                                            .frame(width: 14, height: 14)

                                        Text(partialText)
                                            .plumeFont(PlumeTypography.caption)
                                            .fontWeight(.medium)
                                            .foregroundStyle(palette.inkPrimary)
                                            .lineLimit(2)
                                            .fixedSize(horizontal: false, vertical: true)

                                        Spacer(minLength: 0)
                                    }

                                    HStack {
                                        Spacer(minLength: 0)
                                        retryButton(action: retryAction)
                                    }
                                }
                            }
                            .help(summary)

                        case .failed(let message):
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.accentDanger)
                                    .frame(width: 14, height: 14)

                                Text(store.l("sync.status.failed"))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                    .help(message)

                                Spacer(minLength: PlumeMetrics.space1)

                                retryButton {
                                    if let aid = activity.accountId {
                                        Task { await store.syncAccount(aid) }
                                    } else if !activity.failedAccountIds.isEmpty {
                                        Task { await store.retryFailedAccounts(activity.failedAccountIds) }
                                    } else {
                                        Task { await store.syncAllAccounts() }
                                    }
                                }
                            }
                        }
                    }
                }
                .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
            }
        }
        .padding(.horizontal, hasContent ? PlumeMetrics.space2 : 0)
        .padding(.top, hasContent ? 8 : 0)
        .padding(.bottom, hasContent ? 4 : 0)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: store.syncActivity)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: store.offlineQueue.totalCount)
    }

    @ViewBuilder
    private func offlineQueueIndicator(for snapshot: OfflineQueueSnapshot) -> some View {
        if let presentation = OfflineQueueSidebarPresentation.make(
            from: snapshot,
            localeCode: store.effectiveLocaleCode
        ) {
            let accent = presentation.hasFailed ? palette.accentDanger : palette.accentWarning
            let iconName = presentation.hasFailed ? "exclamationmark.icloud.fill" : "icloud.and.arrow.up"

            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10),
                elevation: .card,
                tint: accent,
                borderColor: accent.opacity(palette.isDark ? 0.42 : 0.30)
            ) {
                if presentation.isMixed {
                    // Prefer single-row compact pill when width fits (saves ~22pt above sidebar footer);
                    // gracefully fall back to two-row layout when sidebar is narrowed.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 5) {
                            Image(systemName: iconName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(accent)
                                .frame(width: 13, height: 13)

                            Text(presentation.fullSummary)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                                .monospacedDigit()
                                .fixedSize(horizontal: true, vertical: false)

                            Spacer(minLength: 4)

                            offlineQueueInspectButton(
                                presentation: presentation,
                                accent: accent
                            )
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Image(systemName: iconName)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(accent)
                                    .frame(width: 14, height: 14)

                                Text(presentation.primaryText)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                    .monospacedDigit()
                                    .fixedSize(horizontal: true, vertical: false)

                                Spacer(minLength: PlumeMetrics.space1)

                                offlineQueueInspectButton(
                                    presentation: presentation,
                                    accent: accent
                                )
                            }

                            if let secondaryText = presentation.secondaryText {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(palette.accentDanger)
                                        .frame(width: 5, height: 5)

                                    Text(secondaryText)
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(palette.accentDanger)
                                        .lineLimit(1)
                                        .monospacedDigit()
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                                .padding(.leading, 20)
                            }
                        }
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            Image(systemName: iconName)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(accent)
                                .frame(width: 14, height: 14)

                            Text(presentation.primaryText)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                                .monospacedDigit()
                                .fixedSize(horizontal: true, vertical: false)

                            Spacer(minLength: PlumeMetrics.space1)

                            offlineQueueInspectButton(
                                presentation: presentation,
                                accent: accent
                            )
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                Image(systemName: iconName)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(accent)
                                    .frame(width: 14, height: 14)

                                Text(presentation.primaryText)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .monospacedDigit()

                                Spacer(minLength: 0)
                            }

                            HStack {
                                Spacer(minLength: 0)
                                offlineQueueInspectButton(
                                    presentation: presentation,
                                    accent: accent
                                )
                            }
                        }
                    }
                }
            }
            .help(presentation.fullSummary)
            .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
        }
    }

    private func offlineQueueInspectButton(
        presentation: OfflineQueueSidebarPresentation,
        accent: Color
    ) -> some View {
        Button {
            store.selectedSettingsTab = .connection
            openSettings()
        } label: {
            Text(presentation.inspectLabel)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(accent)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill(presentation.hasFailed ? palette.accentDangerSoft : palette.accentWarningSoft)
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .fixedSize(horizontal: true, vertical: false)
        .help(presentation.fullSummary)
        .accessibilityLabel(presentation.accessibilityLabel)
    }

    private func retryButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(store.l("sync.status.retry"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill(palette.accentPrimarySoft)
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .fixedSize(horizontal: true, vertical: false)
    }

    private func tintColor(for phase: SyncActivityState.Phase) -> Color? {
        switch phase {
        case .syncing: return palette.accentPrimary
        case .completed: return palette.accentSuccess
        case .partialFailure: return palette.accentWarning
        case .failed: return palette.accentDanger
        }
    }

    private func borderColor(for phase: SyncActivityState.Phase) -> Color? {
        switch phase {
        case .syncing, .completed:
            return nil
        case .partialFailure:
            return palette.accentWarning.opacity(palette.isDark ? 0.42 : 0.30)
        case .failed:
            return palette.accentDanger.opacity(palette.isDark ? 0.45 : 0.32)
        }
    }

    private func syncingTitle(for activity: SyncActivityState) -> String {
        if let folder = activity.currentFolderLabel, !folder.isEmpty {
            return store.lf("sync.status.syncing_folder", folder)
        }
        if let acct = activity.accountLabel, !acct.isEmpty {
            if activity.accountId == nil {
                return acct
            }
            return store.lf("sync.status.syncing_account", acct)
        }
        return store.l("sync.status.connecting")
    }
}

package struct HairlineSyncProgressBar: View {
    package let activity: SyncActivityState?
    package let isSyncing: Bool


    package init(
        activity: SyncActivityState?,
        isSyncing: Bool
    ) {
        self.activity = activity
        self.isSyncing = isSyncing
    }
    package var body: some View {
        if isSyncing {
            SyncProgressTrack(
                fraction: (activity?.totalSteps ?? 0) > 0 ? activity?.progressFraction : nil,
                height: 2,
                showTrackBackground: false
            )
            .transition(.opacity)
        }
    }
}

private struct SyncProgressTrack: View {
    let fraction: Double?
    var height: CGFloat = 3
    var showTrackBackground: Bool = true
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulseActive: Bool = false

    var body: some View {
        ZStack(alignment: .leading) {
            if showTrackBackground {
                Capsule()
                    .fill(palette.surfaceSubtle)
            }

            if let fraction {
                let clamped = min(1.0, max(0.06, fraction))
                Capsule()
                    .fill(palette.accentPrimary)
                    .scaleEffect(x: clamped, y: 1.0, anchor: .leading)
                    .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: clamped)
            } else if reduceMotion {
                Capsule()
                    .fill(palette.accentPrimary.opacity(0.65))
                    .scaleEffect(x: 0.35, y: 1.0, anchor: .leading)
            } else {
                GeometryReader { geo in
                    let barWidth = max(24, geo.size.width * 0.34)
                    Capsule()
                        .fill(palette.accentPrimary.opacity(0.88))
                        .frame(width: barWidth)
                        .offset(x: pulseActive ? geo.size.width - barWidth : 0)
                        .onAppear {
                            startPulseIfAllowed()
                        }
                        .onDisappear {
                            stopPulseImmediately()
                        }
                }
            }
        }
        .frame(height: height)
        .clipShape(Capsule())
        .onChange(of: reduceMotion) { _, isReduced in
            if isReduced {
                stopPulseImmediately()
            } else if fraction == nil {
                startPulseIfAllowed()
            }
        }
        .onChange(of: fraction == nil) { _, isIndeterminate in
            if !isIndeterminate {
                stopPulseImmediately()
            } else if !reduceMotion {
                startPulseIfAllowed()
            }
        }
    }

    private func startPulseIfAllowed() {
        guard !reduceMotion, fraction == nil else {
            stopPulseImmediately()
            return
        }
        guard !pulseActive else { return }
        withAnimation(.easeInOut(duration: 1.05).repeatForever(autoreverses: true)) {
            pulseActive = true
        }
    }

    private func stopPulseImmediately() {
        PlumeMotion.perform(PlumeMotion.keyboard) {
            pulseActive = false
        }
    }
}
