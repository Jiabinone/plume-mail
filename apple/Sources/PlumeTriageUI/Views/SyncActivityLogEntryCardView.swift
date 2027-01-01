import PlumeModels
import PlumeAppCore
import SwiftUI

package struct SyncActivityLogEntryCardView: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette

    @State private var report: SyncActivityReport?
    @State private var isLoading = false
    @State private var failedToLoad = false
    @State private var showSheet = false
    @State private var refreshToken = 0

    private var locale: String { store.effectiveLocaleCode }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        SettingsSectionCard(
            title: SyncActivityL10n.string("sync_activity.entry.card_title", localeCode: locale)
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                let (tint, softFill) = iconColors
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(softFill)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(tint.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(tint)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(SyncActivityL10n.string("sync_activity.entry.title", localeCode: locale))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)

                        if let summary = report?.summary, summary.totalCount > 0 {
                            countPill(
                                text: SyncActivityL10n.format("sync_activity.entry.pill_ok", localeCode: locale, Int64(summary.successCount)),
                                foreground: palette.accentSuccess,
                                background: palette.accentSuccessSoft
                            )
                            if summary.warnCount > 0 {
                                countPill(
                                    text: SyncActivityL10n.format("sync_activity.entry.pill_warn", localeCode: locale, Int64(summary.warnCount)),
                                    foreground: palette.accentWarning,
                                    background: palette.accentWarningSoft
                                )
                            }
                            if summary.errorCount > 0 {
                                countPill(
                                    text: SyncActivityL10n.format("sync_activity.entry.pill_err", localeCode: locale, Int64(summary.errorCount)),
                                    foreground: palette.accentDanger,
                                    background: palette.accentDangerSoft
                                )
                            }
                        }
                    }

                    summaryText
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(failedToLoad ? palette.accentDanger : palette.inkSecondary)
                        .lineLimit(1)
                }
                .layoutPriority(1)

                Spacer(minLength: PlumeMetrics.space2)

                Button(SyncActivityL10n.string("sync_activity.entry.open_button", localeCode: locale)) {
                    showSheet = true
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .padding(.vertical, 2)
        }
        .sheet(
            isPresented: $showSheet,
            onDismiss: { refreshToken &+= 1 }
        ) {
            SyncActivityLogSheetView(store: store)
        }
        .task(id: "\(store.isConnected)-\(refreshToken)") {
            await loadSummary()
        }
    }

    private var iconColors: (Color, Color) {
        guard let summary = report?.summary else {
            return (palette.accentPrimary, palette.accentPrimarySoft)
        }
        if summary.errorCount > 0 {
            return (palette.accentDanger, palette.accentDangerSoft)
        }
        if summary.warnCount > 0 {
            return (palette.accentWarning, palette.accentWarningSoft)
        }
        if summary.totalCount > 0 {
            return (palette.accentSuccess, palette.accentSuccessSoft)
        }
        return (palette.accentPrimary, palette.accentPrimarySoft)
    }

    @ViewBuilder
    private var summaryText: some View {
        if let report {
            if let latest = report.entries.first {
                let rel = PlumeRelativeTimeFormatter.string(
                    for: Date(timeIntervalSince1970: TimeInterval(latest.ts)),
                    localeCode: locale
                )
                Text(
                    SyncActivityL10n.format(
                        "sync_activity.entry.summary",
                        localeCode: locale,
                        Int64(report.summary.totalCount),
                        "\(latest.displayName) · \(latest.kind.label(localeCode: locale))",
                        rel
                    )
                )
                .monospacedDigit()
            } else {
                Text(SyncActivityL10n.string("sync_activity.entry.empty", localeCode: locale))
            }
        } else if isLoading {
            Text(SyncActivityL10n.string("sync_activity.entry.loading", localeCode: locale))
        } else if failedToLoad {
            Text(SyncActivityL10n.string("sync_activity.entry.error", localeCode: locale))
        } else {
            Text(SyncActivityL10n.string("sync_activity.entry.loading", localeCode: locale))
        }
    }

    private func countPill(text: String, foreground: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.badgeCount)
            .foregroundStyle(foreground)
            .monospacedDigit()
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(background))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func loadSummary() async {
        guard !isLoading else { return }
        isLoading = true
        failedToLoad = false
        defer { isLoading = false }

        do {
            report = try await store.client.getSyncActivityLog(limit: 100)
        } catch {
            if store.isDemoMode || store.launchDemoMode {
                report = .demoSample()
            } else {
                failedToLoad = true
            }
        }
    }
}
