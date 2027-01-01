import AppKit
import PlumeClient
import PlumeModels
import PlumeAppCore
import SwiftUI

private func ftsStatusColor(_ status: SearchIndexStatus, palette: PlumePalette) -> Color {
    switch status {
    case .healthy: return palette.accentSuccess
    case .drift: return palette.accentWarning
    case .corrupt: return palette.accentDanger
    }
}

private func ftsStatusSoftFill(_ status: SearchIndexStatus, palette: PlumePalette) -> Color {
    switch status {
    case .healthy: return palette.accentSuccessSoft
    case .drift: return palette.accentWarningSoft
    case .corrupt: return palette.accentDangerSoft
    }
}

// MARK: - Compact Entry Card inside Settings → Connection

struct SearchIndexHealthEntryCardView: View {
    @Bindable var store: AppStore
    let refreshToken: Int
    let onOpenStudio: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var report: SearchIndexHealthReport?
    @State private var isLoading = false
    @State private var failedToLoad = false

    private var locale: String { store.effectiveLocaleCode }

    var body: some View {
        SettingsSectionCard(
            title: SearchIndexHealthL10n.string("fts_health.entry.card_title", localeCode: locale)
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                let tint = report.map { ftsStatusColor($0.status, palette: palette) } ?? palette.accentPrimary
                let softFill = report.map { ftsStatusSoftFill($0.status, palette: palette) } ?? palette.accentPrimarySoft
                let iconName = report?.status.symbolName ?? "magnifyingglass.circle.fill"

                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(softFill)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(tint.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
                    Image(systemName: iconName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(tint)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(SearchIndexHealthL10n.string("fts_health.entry.title", localeCode: locale))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)

                        if let report {
                            Text(report.status.label(localeCode: locale))
                                .plumeFont(PlumeTypography.badgeCount)
                                .foregroundStyle(tint)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule(style: .continuous).fill(softFill))
                        }
                    }

                    summaryText
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(failedToLoad ? palette.accentDanger : palette.inkSecondary)
                        .lineLimit(1)
                }
                .layoutPriority(1)

                Spacer(minLength: PlumeMetrics.space2)

                Button(SearchIndexHealthL10n.string("fts_health.entry.open_button", localeCode: locale)) {
                    onOpenStudio()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .padding(.vertical, 2)
        }
        .task(id: "\(store.isConnected)-\(refreshToken)") {
            await loadSummary()
        }
    }

    @ViewBuilder
    private var summaryText: some View {
        if let report {
            Text(
                SearchIndexHealthL10n.format(
                    "fts_health.entry.summary",
                    localeCode: locale,
                    Int64(report.messageCount > report.missingFtsCount ? report.messageCount - report.missingFtsCount : 0),
                    Int64(report.messageCount),
                    SearchIndexHealthReport.formattedCoveragePct(report.coveragePct),
                    report.tokenizer
                )
            )
            .monospacedDigit()
        } else if isLoading {
            Text(SearchIndexHealthL10n.string("fts_health.entry.loading", localeCode: locale))
        } else if failedToLoad {
            Text(SearchIndexHealthL10n.string("fts_health.entry.error", localeCode: locale))
        } else {
            Text(SearchIndexHealthL10n.string("fts_health.entry.loading", localeCode: locale))
        }
    }

    private func loadSummary() async {
        guard !isLoading else { return }
        isLoading = true
        failedToLoad = false
        defer { isLoading = false }

        do {
            report = try await store.client.getSearchIndexHealth(runIntegrityCheck: false)
        } catch {
            if store.isDemoMode || store.launchDemoMode {
                report = .demoSample()
            } else {
                failedToLoad = true
            }
        }
    }
}

// MARK: - Search Index Health Studio Sheet (720×540)

struct SearchIndexHealthSheetView: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var report: SearchIndexHealthReport?
    @State private var isLoading = false
    @State private var loadError: String?
    @State private var activeAction: SearchIndexAction?
    @State private var showRebuildConfirm = false
    @State private var feedbackMessage: String?
    @State private var feedbackIsError = false
    @State private var copiedReport = false

    private var locale: String { store.effectiveLocaleCode }
    private var isBusy: Bool { isLoading || activeAction != nil }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    if let report {
                        statusBanner(for: report)
                        kpiStrip(for: report)

                        if let feedbackMessage {
                            maintenanceFeedbackBanner(message: feedbackMessage, isError: feedbackIsError)
                                .transition(.opacity)
                        }

                        accountCoverageCard(for: report)
                        shadowTablesCard(for: report)
                    } else if isLoading {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text(SearchIndexHealthL10n.string("fts_health.sheet.loading", localeCode: locale))
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 260, alignment: .center)
                    } else {
                        errorStateView
                    }
                }
                .padding(PlumeMetrics.space4)
                .animation(
                    PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                    value: feedbackMessage
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)

            Divider().overlay(palette.borderSubtle)
            footerActionBar
        }
        .frame(width: 720, height: 540)
        .background(palette.canvasDetail)
        .task {
            await refreshReport(runIntegrityCheck: false)
        }
        .confirmationDialog(
            SearchIndexHealthL10n.string("fts_health.confirm.rebuild_title", localeCode: locale),
            isPresented: $showRebuildConfirm,
            titleVisibility: .visible
        ) {
            Button(
                SearchIndexHealthL10n.string("fts_health.confirm.rebuild_action", localeCode: locale),
                role: .destructive
            ) {
                Task { await runMaintenance(.rebuild) }
            }
            Button(
                SearchIndexHealthL10n.string("fts_health.action.cancel", localeCode: locale),
                role: .cancel
            ) {}
        } message: {
            Text(SearchIndexHealthL10n.string("fts_health.confirm.rebuild_message", localeCode: locale))
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "magnifyingglass.circle.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(SearchIndexHealthL10n.string("fts_health.sheet.title", localeCode: locale))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(SearchIndexHealthL10n.string("fts_health.sheet.subtitle", localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                Task { await refreshReport(runIntegrityCheck: false) }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 26, height: 26)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .disabled(isBusy)
            .help(SearchIndexHealthL10n.string("fts_health.sheet.refresh", localeCode: locale))

            Button(SearchIndexHealthL10n.string("fts_health.sheet.close", localeCode: locale)) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Status Banner & KPI Strip

    private func statusBanner(for report: SearchIndexHealthReport) -> some View {
        let tint = ftsStatusColor(report.status, palette: palette)
        let softFill = ftsStatusSoftFill(report.status, palette: palette)
        let checkedStr = PlumeRelativeTimeFormatter.string(
            for: Date(timeIntervalSince1970: TimeInterval(report.checkedAtTs)),
            localeCode: locale
        )

        return HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            Image(systemName: report.status.symbolName)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(tint)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(report.status.label(localeCode: locale))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    Text(
                        SearchIndexHealthL10n.format(
                            "fts_health.status.tokenizer_badge",
                            localeCode: locale,
                            report.tokenizer
                        )
                    )
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule(style: .continuous).fill(palette.surfaceCard))
                    .overlay(Capsule(style: .continuous).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                Text(report.status.summary(localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                integrityLine(for: report)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Text(SearchIndexHealthL10n.format("fts_health.status.checked_at", localeCode: locale, checkedStr))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(softFill)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(tint.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func integrityLine(for report: SearchIndexHealthReport) -> some View {
        if let ok = report.integrityOk {
            let text = ok
                ? SearchIndexHealthL10n.string("fts_health.status.integrity_pass", localeCode: locale)
                : SearchIndexHealthL10n.format(
                    "fts_health.status.integrity_fail",
                    localeCode: locale,
                    report.integrityDetail ?? SearchIndexHealthL10n.string("fts_health.result.no_detail", localeCode: locale)
                )
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(ok ? palette.accentSuccess : palette.accentDanger)
        } else {
            Text(SearchIndexHealthL10n.string("fts_health.status.integrity_not_run", localeCode: locale))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
        }
    }

    private func kpiStrip(for report: SearchIndexHealthReport) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            kpiTile(
                title: SearchIndexHealthL10n.string("fts_health.kpi.messages", localeCode: locale),
                value: "\(report.messageCount)",
                accent: palette.inkPrimary
            )
            kpiTile(
                title: SearchIndexHealthL10n.string("fts_health.kpi.indexed", localeCode: locale),
                value: "\(report.ftsRowCount)",
                accent: palette.accentPrimary
            )
            kpiTile(
                title: SearchIndexHealthL10n.string("fts_health.kpi.missing", localeCode: locale),
                value: "\(report.missingFtsCount)",
                accent: report.missingFtsCount > 0 ? palette.accentWarning : palette.accentSuccess
            )
            kpiTile(
                title: SearchIndexHealthL10n.string("fts_health.kpi.orphans", localeCode: locale),
                value: "\(report.orphanFtsCount)",
                accent: report.orphanFtsCount > 0 ? palette.accentWarning : palette.accentSuccess
            )
            kpiTile(
                title: SearchIndexHealthL10n.string("fts_health.kpi.size", localeCode: locale),
                value: report.formattedTotalBytes(localeCode: locale),
                accent: palette.inkPrimary
            )
        }
    }

    private func kpiTile(title: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            Text(value)
                .plumeFont(PlumeTypography.cardTitle)
                .fontWeight(.semibold)
                .foregroundStyle(accent)
                .monospacedDigit()
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private func maintenanceFeedbackBanner(message: String, isError: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(isError ? palette.accentDanger : palette.inkPrimary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(isError ? palette.accentDangerSoft : palette.accentSuccessSoft)
        )
    }

    // MARK: - Accounts Coverage

    private func accountCoverageCard(for report: SearchIndexHealthReport) -> some View {
        SettingsSectionCard(
            title: SearchIndexHealthL10n.string("fts_health.accounts.title", localeCode: locale),
            headerAccessory: {
                Text(SearchIndexHealthReport.formattedCoveragePct(report.coveragePct))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(report.missingFtsCount > 0 ? palette.accentWarning : palette.accentSuccess)
                    .monospacedDigit()
            }
        ) {
            if report.accounts.isEmpty {
                Text(SearchIndexHealthL10n.string("fts_health.accounts.empty", localeCode: locale))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkTertiary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(report.accounts.enumerated()), id: \.element.id) { index, acct in
                        if index > 0 {
                            SettingsRowDivider()
                        }
                        accountCoverageRow(acct)
                    }
                }
            }
        }
    }

    private func accountCoverageRow(_ acct: AccountIndexCoverage) -> some View {
        let barTint = acct.hasMissing ? palette.accentWarning : palette.accentSuccess
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(acct.displayName)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                if acct.hasMissing {
                    Text(
                        SearchIndexHealthL10n.format(
                            "fts_health.accounts.missing_badge",
                            localeCode: locale,
                            Int64(acct.missingCount)
                        )
                    )
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule(style: .continuous).fill(palette.accentWarningSoft))
                }

                Spacer(minLength: PlumeMetrics.space2)

                Text(
                    SearchIndexHealthL10n.format(
                        "fts_health.accounts.meta",
                        localeCode: locale,
                        Int64(acct.indexedCount),
                        Int64(acct.messageCount),
                        Int64(acct.bodyCachedCount)
                    )
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .monospacedDigit()

                Text(SearchIndexHealthReport.formattedCoveragePct(acct.coveragePct))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(barTint)
                    .monospacedDigit()
                    .frame(width: 44, alignment: .trailing)
            }

            GeometryReader { geo in
                let fillWidth = max(geo.size.width * CGFloat(acct.coverageRatio), acct.coverageRatio > 0 ? 4 : 0)
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(palette.surfaceSubtle)
                    Capsule(style: .continuous)
                        .fill(barTint.opacity(0.85))
                        .frame(width: min(fillWidth, geo.size.width))
                }
            }
            .frame(height: 5)
        }
        .padding(.vertical, 6)
    }

    // MARK: - Shadow Tables

    private func shadowTablesCard(for report: SearchIndexHealthReport) -> some View {
        SettingsSectionCard(
            title: SearchIndexHealthL10n.string("fts_health.shadow.title", localeCode: locale)
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                if report.shadowTables.isEmpty {
                    Text(SearchIndexHealthL10n.string("fts_health.shadow.empty", localeCode: locale))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkTertiary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(report.shadowTables.enumerated()), id: \.element.id) { index, st in
                            if index > 0 {
                                SettingsRowDivider()
                            }
                            HStack(spacing: PlumeMetrics.space2) {
                                Text(st.tableName)
                                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                                    .foregroundStyle(palette.inkPrimary)
                                Spacer(minLength: PlumeMetrics.space2)
                                Text(
                                    st.sizeAvailable
                                        ? PlumeByteFormatter.format(st.estimatedBytes, localeCode: locale)
                                        : "—"
                                )
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .monospacedDigit()
                            }
                            .padding(.vertical, 5)
                        }
                    }
                }

                if !report.dbstatAvailable {
                    Text(SearchIndexHealthL10n.string("fts_health.shadow.dbstat_notice", localeCode: locale))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.top, 2)
                }
            }
        }
    }

    // MARK: - Error State & Footer Bar

    private var errorStateView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 24))
                .foregroundStyle(palette.accentDanger)
            Text(loadError ?? SearchIndexHealthL10n.string("fts_health.entry.error", localeCode: locale))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
            Button(SearchIndexHealthL10n.string("fts_health.sheet.retry", localeCode: locale)) {
                Task { await refreshReport(runIntegrityCheck: false) }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
        }
        .frame(maxWidth: .infinity, minHeight: 260)
    }

    private var footerActionBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                Task { await runMaintenance(.integrityCheck) }
            } label: {
                actionButtonLabel(action: .integrityCheck)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isBusy)

            Button {
                Task { await runMaintenance(.optimize) }
            } label: {
                actionButtonLabel(action: .optimize)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isBusy)

            Button {
                showRebuildConfirm = true
            } label: {
                actionButtonLabel(action: .rebuild)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isBusy)

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                copyMarkdownReport()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: copiedReport ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .semibold))
                    Text(
                        SearchIndexHealthL10n.string(
                            copiedReport ? "fts_health.action.copied" : "fts_health.action.copy_report",
                            localeCode: locale
                        )
                    )
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(report == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    @ViewBuilder
    private func actionButtonLabel(action: SearchIndexAction) -> some View {
        HStack(spacing: 5) {
            if activeAction == action {
                ProgressView()
                    .controlSize(.mini)
                Text(SearchIndexHealthL10n.string("fts_health.action.running", localeCode: locale))
            } else {
                Text(action.label(localeCode: locale))
            }
        }
    }

    // MARK: - Actions

    private func refreshReport(runIntegrityCheck: Bool) async {
        guard !isLoading else { return }
        isLoading = true
        loadError = nil
        defer { isLoading = false }

        do {
            report = try await store.client.getSearchIndexHealth(runIntegrityCheck: runIntegrityCheck)
        } catch {
            if store.isDemoMode || store.launchDemoMode {
                report = .demoSample()
            } else {
                loadError = error.localizedDescription
            }
        }
    }

    private func runMaintenance(_ action: SearchIndexAction) async {
        guard activeAction == nil else { return }
        activeAction = action
        defer { activeAction = nil }

        do {
            let result = try await store.client.maintainSearchIndex(action: action)
            report = result.after
            if result.succeeded {
                feedbackMessage = SearchIndexHealthL10n.format(
                    "fts_health.result.success",
                    localeCode: locale,
                    action.label(localeCode: locale),
                    Int64(result.durationMs),
                    Int64(result.before.driftCount),
                    Int64(result.after.driftCount)
                )
                feedbackIsError = false
            } else {
                feedbackMessage = SearchIndexHealthL10n.format(
                    "fts_health.result.failure",
                    localeCode: locale,
                    action.label(localeCode: locale),
                    Int64(result.durationMs),
                    result.message ?? SearchIndexHealthL10n.string("fts_health.result.no_detail", localeCode: locale)
                )
                feedbackIsError = true
            }
        } catch {
            feedbackMessage = SearchIndexHealthL10n.format(
                "fts_health.result.generic_error",
                localeCode: locale,
                error.localizedDescription
            )
            feedbackIsError = true
        }
    }

    private func copyMarkdownReport() {
        guard let report else { return }
        let markdown = report.exportMarkdownReport(localeCode: locale)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        copiedReport = true
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            copiedReport = false
        }
    }
}
