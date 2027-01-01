import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import SwiftUI

package struct ServiceFootprintSettingsCardView: View {
    @Bindable package var store: AppStore
    @Binding package var showSheet: Bool

    @Environment(\.plumePalette) private var palette
    @State private var statusOverrides: [String: ServiceMigrationStatus] = [:]

    private var localeCode: String { store.effectiveLocaleCode }

    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var footprintStore: ServiceFootprintStore {
        ServiceFootprintStore.shared(isDemoMode: isDemoActive)
    }

    private var effectiveRecords: [ServiceAccountRecord] {
        ServiceFootprintEngine.effectiveRecords(
            messages: store.messages,
            accounts: store.accounts,
            statusOverrides: statusOverrides,
            isDemoActive: isDemoActive,
            localeCode: localeCode
        ).records
    }

    private var summary: ServiceFootprintSummary {
        ServiceFootprintEngine.summarize(effectiveRecords)
    }

    private var progressPercent: Int {
        Int((summary.completionRatio * 100).rounded())
    }


    package init(
        store: AppStore,
        showSheet: Binding<Bool>
    ) {
        self.store = store
        self._showSheet = showSheet
    }
    package var body: some View {
        SettingsSectionCard(
            title: ServiceFootprintL10n.string("footprint.settings.card_title", localeCode: localeCode)
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(palette.accentPrimarySoft)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
                    Image(systemName: "person.badge.key.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(
                            ServiceFootprintL10n.format(
                                "footprint.settings.card_summary",
                                localeCode: localeCode,
                                Int64(summary.totalServices),
                                Int64(summary.uniqueAliases)
                            )
                        )
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                        if summary.totalServices > 0 {
                            Text(
                                ServiceFootprintL10n.format(
                                    "footprint.settings.progress_pill",
                                    localeCode: localeCode,
                                    Int64(progressPercent)
                                )
                            )
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(progressPercent >= 100 ? palette.accentSuccess : palette.accentPrimary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                Capsule().fill(
                                    progressPercent >= 100 ? palette.accentSuccessSoft : palette.accentPrimarySoft
                                )
                            )
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }

                    Text(ServiceFootprintL10n.string("footprint.settings.card_subtitle", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .layoutPriority(1)

                Spacer(minLength: PlumeMetrics.space2)

                Button(ServiceFootprintL10n.string("footprint.settings.open_button", localeCode: localeCode)) {
                    showSheet = true
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.vertical, 2)
        }
        .task(id: "\(isDemoActive):\(showSheet)") {
            statusOverrides = footprintStore.allStatuses()
        }
        .onReceive(NotificationCenter.default.publisher(for: ServiceFootprintStore.didChangeNotification)) { _ in
            statusOverrides = footprintStore.allStatuses()
        }
    }
}
