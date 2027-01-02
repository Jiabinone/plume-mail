import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Inline Atelier pre-flight readiness card mounted inside `MessageDetailView` for `--view scheduled`.
package struct ScheduledOutboxAiCardView: View {
    @Bindable package var store: AppStore
    package let item: OutboxItem
    package let onPullBackToCompose: @MainActor (ScheduledOutboxPayloadSnapshot, String, String) async -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var payload: ScheduledOutboxPayloadSnapshot? = nil
    @State private var report: ScheduledPreflightReport? = nil
    @State private var isHydrating: Bool = false
    @State private var showStudioSheet: Bool = false

    package init(
        store: AppStore,
        item: OutboxItem,
        onPullBackToCompose: @escaping @MainActor (ScheduledOutboxPayloadSnapshot, String, String) async -> Void
    ) {
        self.store = store
        self.item = item
        self.onPullBackToCompose = onPullBackToCompose
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var isAiLive: Bool { store.settings.ai.enabled }

    private func t(_ key: String) -> String {
        ScheduledOutboxAiL10n.string(key, localeCode: localeCode)
    }

    private var hydrationKey: String {
        "\(item.id):\(item.updatedAtTs):\(item.status.rawValue):\(localeCode)"
    }

    package var body: some View {
        let verdict = report?.verdict ?? .ready
        let accent = verdictTint(verdict)

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16),
            elevation: .card,
            accentBarColor: accent
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                headerRow

                if isHydrating && report == nil {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.8)
                        Text(t("sched_outbox_ai.card.loading"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.vertical, 4)
                } else if let report {
                    metadataBadgesRow(report: report)
                    findingsPreview(report: report)
                }

                SettingsRowDivider()
                footerActionRow(verdict: verdict, accent: accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: hydrationKey) {
            await hydrateAndAnalyze()
        }
        .sheet(isPresented: $showStudioSheet) {
            if let payload, let report {
                ScheduledOutboxAiStudioSheetView(
                    store: store,
                    item: item,
                    payload: payload,
                    report: report,
                    onPullBackToCompose: onPullBackToCompose
                )
            }
        }
    }

    // MARK: - Subviews

    private var headerRow: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                    .frame(width: 32, height: 32)
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .center, spacing: 6) {
                    Text(t("sched_outbox_ai.card.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    modeBadge
                    Spacer(minLength: 0)
                }

                Text(t("sched_outbox_ai.card.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func footerActionRow(verdict: ScheduledPreflightVerdict, accent: Color) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                if report != nil {
                    verdictBadge(verdict: verdict, accent: accent)
                }

                Spacer(minLength: PlumeMetrics.space2)

                openStudioButton
            }

            VStack(alignment: .leading, spacing: 6) {
                if report != nil {
                    verdictBadge(verdict: verdict, accent: accent)
                }

                HStack {
                    Spacer(minLength: 0)
                    openStudioButton
                }
            }
        }
    }

    private var openStudioButton: some View {
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showStudioSheet = true
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe.badge.chevron.backward")
                    .font(.system(size: 11, weight: .semibold))
                Text(t("sched_outbox_ai.card.open_studio"))
            }
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        .fixedSize(horizontal: true, vertical: false)
        .disabled(payload == nil || report == nil)
    }

    private func verdictBadge(verdict: ScheduledPreflightVerdict, accent: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: verdict.systemImage)
                .font(.system(size: 10.5, weight: .semibold))
            Text(verdict.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .lineLimit(1)
        }
        .foregroundStyle(accent)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(verdictSoftTint(verdict)))
        .overlay(
            Capsule().strokeBorder(accent.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
        )
        .fixedSize()
    }

    private var modeBadge: some View {
        let isDemoBadge = isDemoActive && !isAiLive
        let text = isDemoBadge ? t("sched_outbox_ai.card.badge.demo") : t("sched_outbox_ai.card.badge.live")
        let tint = isDemoBadge ? palette.accentPrimary : palette.accentAi
        let soft = isDemoBadge ? palette.accentPrimarySoft : palette.accentAiSoft
        return Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(soft))
            .fixedSize()
    }

    private func metadataBadgesRow(report: ScheduledPreflightReport) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                detectedLangChip(report: report)
                recipientTzChip(report: report)
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 4) {
                detectedLangChip(report: report)
                recipientTzChip(report: report)
            }
        }
    }

    private func detectedLangChip(report: ScheduledPreflightReport) -> some View {
        infoChip(
            icon: "character.bubble",
            text: String(
                format: t("sched_outbox_ai.card.detected_lang"),
                locale: Locale(identifier: localeCode),
                report.detectedLanguage.nativeName
            )
        )
    }

    private func recipientTzChip(report: ScheduledPreflightReport) -> some View {
        infoChip(
            icon: "clock",
            text: String(
                format: t("sched_outbox_ai.card.recipient_tz"),
                locale: Locale(identifier: localeCode),
                report.inferredRecipientRegionLabel
            )
        )
    }

    private func infoChip(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.inkSecondary)
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
        )
    }

    @ViewBuilder
    private func findingsPreview(report: ScheduledPreflightReport) -> some View {
        if report.findings.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
                Text(t("sched_outbox_ai.card.clean_pass"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentSuccessSoft))
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(report.findings.prefix(2)) { finding in
                    findingRow(finding)
                }
                if report.findings.count > 2 {
                    Text(
                        String(
                            format: t("sched_outbox_ai.card.more_findings"),
                            locale: Locale(identifier: localeCode),
                            Int64(report.findings.count - 2)
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.leading, 4)
                }
            }
        }
    }

    private func findingRow(_ finding: ScheduledRiskFinding) -> some View {
        let tint = severityTint(finding.severity)
        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: finding.kind.systemImage)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.top, 1.5)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(finding.title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(finding.detail)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(tint.opacity(palette.isDark ? 0.28 : 0.18), lineWidth: 0.75)
        )
    }

    // MARK: - Hydration

    private func hydrateAndAnalyze() async {
        isHydrating = true
        defer { isHydrating = false }

        SenderLanguageProfileStore.shared.configureDemoModeIfNeeded(
            isDemo: isDemoActive,
            localeCode: localeCode
        )

        let snapshot: ScheduledOutboxPayloadSnapshot
        if isDemoActive && item.idempotencyKey.hasPrefix("demo-") {
            snapshot = ScheduledOutboxAiEngine.demoPayloadSnapshot(for: item, localeCode: localeCode)
        } else {
            let response = try? await store.client.getOutboxRequest(outboxId: item.id)
            snapshot = ScheduledOutboxAiEngine.buildSnapshot(
                item: item,
                response: response,
                isDemo: isDemoActive,
                localeCode: localeCode
            )
        }

        let recipientProfile = SenderLanguageProfileStore.shared.profile(
            for: snapshot.primaryRecipientAddress
        )
        let computedReport = ScheduledOutboxAiEngine.analyzeLocally(
            item: item,
            payload: snapshot,
            now: Date(),
            preferredRecipientLanguage: recipientProfile.resolvedReplyLanguage,
            localeCode: localeCode
        )

        payload = snapshot
        report = computedReport
    }

    // MARK: - Styling Helpers

    private func verdictTint(_ verdict: ScheduledPreflightVerdict) -> Color {
        switch verdict {
        case .ready: palette.accentSuccess
        case .timingCaution: palette.accentWarning
        case .reviewBeforeSend: palette.accentDanger
        }
    }

    private func verdictSoftTint(_ verdict: ScheduledPreflightVerdict) -> Color {
        switch verdict {
        case .ready: palette.accentSuccessSoft
        case .timingCaution: palette.accentWarningSoft
        case .reviewBeforeSend: palette.accentDangerSoft
        }
    }

    private func severityTint(_ severity: ScheduledRiskSeverity) -> Color {
        switch severity {
        case .danger: palette.accentDanger
        case .warning: palette.accentWarning
        case .info: palette.accentAi
        }
    }
}
