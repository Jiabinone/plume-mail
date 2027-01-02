import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Compact Plume Atelier card embedded under `Settings -> AI -> Translation Engine`
/// summarizing cached SQLite translation memory, active policies, and launching the Hub.
package struct TranslationMemorySettingsCardView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @State private var summary: TranslationMemorySummaryResult = .empty
    @State private var isLoading: Bool = false
    @State private var showHubSheet: Bool = false
    @State private var initialTab: TranslationMemoryStudioTab = .memory

    package init(store: AppStore) {
        self.store = store
    }

    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var locale: String { store.effectiveLocaleCode }

    private func t(_ key: String) -> String {
        TranslationMemoryAiL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = TranslationMemoryAiL10n.resolvedLocaleCode(from: locale)
        return String(format: t(key), locale: Locale(identifier: resolved), arguments: args)
    }

    private var readerCount: Int64 {
        Int64(summary.byKind.first(where: { $0.kind == "reader" })?.count ?? 0)
    }

    private var streamCount: Int64 {
        Int64(summary.byKind.first(where: { $0.kind == "stream" })?.count ?? 0)
    }

    private var listRowCount: Int64 {
        Int64(summary.byKind.first(where: { $0.kind == "list_row" })?.count ?? 0)
    }

    private var domainPolicyCount: Int64 {
        Int64(TranslationPolicyStore.shared.activeCount)
    }

    private var senderOverrideCount: Int64 {
        Int64(summary.senderOverrides.count)
    }

    private var totalActivePolicies: Int64 {
        domainPolicyCount + senderOverrideCount
    }

    package var body: some View {
        SettingsSectionCard(
            title: t("card.title"),
            footer: t("card.footer"),
            headerAccessory: {
                headerBadges
            }
        ) {
            kpiRow

            SettingsRowDivider()

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    initialTab = .memory
                    showHubSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "character.book.closed.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(t("card.action.open_hub"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()

                Button {
                    initialTab = .audit
                    showHubSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.shield")
                            .font(.system(size: 11, weight: .semibold))
                        Text(t("card.action.open_audit"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                Spacer(minLength: 0)

                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 26, height: 26)
                } else {
                    PlumeIconButton(
                        systemImage: "arrow.clockwise",
                        size: 26,
                        iconSize: 12,
                        helpText: t("card.action.refresh")
                    ) {
                        Task { await loadSummary() }
                    }
                }
            }
        }
        .task {
            TranslationPolicyStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)
            await loadSummary()
        }
        .sheet(isPresented: $showHubSheet, onDismiss: {
            Task { await loadSummary() }
        }) {
            TranslationMemoryHubSheetView(
                store: store,
                initialTab: initialTab,
                initialSummary: summary,
                onSummaryUpdated: { updated in
                    summary = updated
                }
            )
        }
    }

    private var headerBadges: some View {
        HStack(spacing: 6) {
            if summary.isDemoSeeded {
                Text(t("card.badge.demo"))
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.accentWarningSoft))
            }

            HStack(spacing: 4) {
                Circle()
                    .fill(summary.totalEntries > 0 ? palette.accentPrimary : palette.inkTertiary)
                    .frame(width: 6, height: 6)
                Text(tf("card.badge.languages", Int64(summary.byTargetLanguage.count)))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
            }
            .foregroundStyle(summary.totalEntries > 0 ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(summary.totalEntries > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle))
        }
    }

    private var kpiRow: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            kpiTile(
                title: t("card.kpi.entries"),
                value: "\(summary.totalEntries)",
                subtitle: tf("card.kpi.entries_sub", readerCount, streamCount, listRowCount),
                accent: palette.accentPrimary,
                shape: shape
            )

            kpiTile(
                title: t("card.kpi.footprint"),
                value: TranslationMemoryAiEngine.formatBytes(summary.totalBytes),
                subtitle: tf("card.kpi.footprint_sub", Int64(summary.byTargetLanguage.count)),
                accent: palette.accentAi,
                shape: shape
            )

            kpiTile(
                title: t("card.kpi.policies"),
                value: "\(totalActivePolicies)",
                subtitle: tf("card.kpi.policies_sub", domainPolicyCount, senderOverrideCount),
                accent: totalActivePolicies > 0 ? palette.accentSuccess : palette.inkSecondary,
                shape: shape
            )
        }
    }

    private func kpiTile(
        title: String,
        value: String,
        subtitle: String,
        accent: Color,
        shape: RoundedRectangle
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)

            Text(value)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Text(subtitle)
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(accent)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func loadSummary() async {
        isLoading = true
        defer { isLoading = false }
        if let fetched = try? await store.client.aiTranslationMemorySummary() {
            summary = fetched
        }
    }
}
