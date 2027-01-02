import AppKit
import PlumeClient
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

struct SyncActivityLogSheetView: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var report: SyncActivityReport?
    @State var selectedAccountId: String = ""
    @State var selectedLevel: SyncActivityLevel? = nil
    @State private var isLoading = false
    @State private var isClearing = false
    @State private var loadError: String?
    @State private var feedbackMessage: String?
    @State private var feedbackIsError = false
    @State private var showClearConfirm = false
    @State private var copiedMarkdown = false
    @State var knownAccounts: [(id: String, name: String)] = []

    @State var isAiForensicsExpanded = false
    @State var showAiForensicsStudio = false
    @State var aiForensicsReport: SyncActivityAiReport?
    @State var isRunningAiForensics = false
    @State var aiForensicsError: String?
    @State var aiTargetLanguage: SyncActivityAiLanguage = .zhHans
    @State var showAiBilingualSecondary = true
    @State var aiTicketDraft: SyncActivityAiTicketDraft?
    @State var selectedTicketAudience: SyncActivityTicketAudience = .providerSupport
    @State var isGeneratingAiTicket = false
    @State var aiTicketError: String?
    @State var copiedAiMarkdown = false
    @State var aiForensicsTask: Task<Void, Never>?
    @State var aiTicketTask: Task<Void, Never>?

    var locale: String { store.effectiveLocaleCode }
    private var isBusy: Bool { isLoading || isClearing }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                kpiStrip
                filterToolbar
                aiToolbarStrip
                aiForensicsDrawerSlot

                if let feedbackMessage {
                    feedbackBanner(message: feedbackMessage, isError: feedbackIsError)
                        .transition(.opacity)
                }

                timelineContainer
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(palette.canvasDetail)
            .animation(
                PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                value: feedbackMessage
            )

            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 780, height: 560)
        .background(palette.canvasDetail)
        .task {
            aiTargetLanguage = SyncActivityAiLanguage.from(code: locale)
            seedKnownAccounts()
            await refreshLog()
        }
        .onChange(of: aiTargetLanguage) { _, _ in
            if isAiForensicsExpanded || showAiForensicsStudio {
                scheduleAiForensics(forceRefresh: false)
            }
        }
        .onChange(of: selectedTicketAudience) { _, _ in
            if showAiForensicsStudio {
                scheduleAiTicketGeneration(forceRefresh: false)
            }
        }
        .onDisappear {
            aiForensicsTask?.cancel()
            aiTicketTask?.cancel()
        }
        .sheet(isPresented: $showAiForensicsStudio) {
            aiForensicsStudioSheet
        }
        .confirmationDialog(
            SyncActivityL10n.string("sync_activity.confirm.clear_title", localeCode: locale),
            isPresented: $showClearConfirm,
            titleVisibility: .visible
        ) {
            Button(
                SyncActivityL10n.string("sync_activity.confirm.clear_action", localeCode: locale),
                role: .destructive
            ) {
                Task { await clearLog() }
            }
            Button(
                SyncActivityL10n.string("sync_activity.action.cancel", localeCode: locale),
                role: .cancel
            ) {}
        } message: {
            Text(clearConfirmationMessage)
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
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(SyncActivityL10n.string("sync_activity.sheet.title", localeCode: locale))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(SyncActivityL10n.string("sync_activity.sheet.subtitle", localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                Task { await refreshLog() }
            } label: {
                Group {
                    if isLoading {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
                .frame(width: 26, height: 26)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .disabled(isBusy)
            .help(SyncActivityL10n.string("sync_activity.sheet.refresh", localeCode: locale))

            Button(SyncActivityL10n.string("sync_activity.sheet.close", localeCode: locale)) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - KPI Strip & Filters

    private var kpiStrip: some View {
        let summary = report?.summary ?? SyncActivitySummary(totalCount: 0, successCount: 0, warnCount: 0, errorCount: 0, avgDurationMs: nil)
        return HStack(spacing: PlumeMetrics.space2) {
            kpiTile(
                title: SyncActivityL10n.string("sync_activity.kpi.events", localeCode: locale),
                value: "\(summary.totalCount)",
                accent: palette.inkPrimary
            )
            kpiTile(
                title: SyncActivityL10n.string("sync_activity.kpi.succeeded", localeCode: locale),
                value: "\(summary.successCount)",
                accent: summary.successCount > 0 ? palette.accentSuccess : palette.inkSecondary
            )
            kpiTile(
                title: SyncActivityL10n.string("sync_activity.kpi.warnings", localeCode: locale),
                value: "\(summary.warnCount)",
                accent: summary.warnCount > 0 ? palette.accentWarning : palette.inkSecondary
            )
            kpiTile(
                title: SyncActivityL10n.string("sync_activity.kpi.errors", localeCode: locale),
                value: "\(summary.errorCount)",
                accent: summary.errorCount > 0 ? palette.accentDanger : palette.inkSecondary
            )
            kpiTile(
                title: SyncActivityL10n.string("sync_activity.kpi.avg_duration", localeCode: locale),
                value: SyncActivityFormatter.duration(summary.avgDurationMs),
                accent: palette.accentPrimary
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
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var filterToolbar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                Text(SyncActivityL10n.string("sync_activity.filter.account", localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                Picker(
                    SyncActivityL10n.string("sync_activity.filter.account", localeCode: locale),
                    selection: $selectedAccountId
                ) {
                    Text(SyncActivityL10n.string("sync_activity.filter.all_accounts", localeCode: locale))
                        .tag("")
                    ForEach(knownAccounts, id: \.id) { acct in
                        Text(acct.name).tag(acct.id)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 210)
                .onChange(of: selectedAccountId) { _, _ in
                    Task { await refreshLog() }
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Picker(
                SyncActivityL10n.string("sync_activity.filter.severity", localeCode: locale),
                selection: $selectedLevel
            ) {
                Text(SyncActivityL10n.string("sync_activity.filter.all_levels", localeCode: locale))
                    .tag(Optional<SyncActivityLevel>.none)
                ForEach(SyncActivityLevel.allCases) { level in
                    Text(level.label(localeCode: locale))
                        .tag(Optional(level))
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(maxWidth: 260)
            .onChange(of: selectedLevel) { _, _ in
                Task { await refreshLog() }
            }
        }
    }

    private func feedbackBanner(message: String, isError: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(isError ? palette.accentDanger : palette.inkPrimary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(isError ? palette.accentDangerSoft : palette.accentSuccessSoft)
        )
    }

    // MARK: - Timeline Container

    private var timelineContainer: some View {
        Group {
            if let report {
                if report.entries.isEmpty {
                    emptyStateView
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(report.entries.enumerated()), id: \.element.id) { idx, entry in
                                if idx > 0 {
                                    Divider()
                                        .overlay(palette.borderSubtle)
                                        .padding(.leading, 42)
                                }
                                activityRow(entry)
                            }
                        }
                    }
                }
            } else if isLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(SyncActivityL10n.string("sync_activity.sheet.loading", localeCode: locale))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkTertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                errorStateView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
    }

    private func activityRow(_ entry: SyncActivityEntry) -> some View {
        let (tint, softFill) = levelColors(entry.level)
        let relTime = PlumeRelativeTimeFormatter.string(
            for: Date(timeIntervalSince1970: TimeInterval(entry.ts)),
            localeCode: locale
        )

        return HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            ZStack {
                Circle()
                    .fill(softFill)
                Image(systemName: entry.kind.symbolName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 24, height: 24)
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.kind.label(localeCode: locale))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                    Text(entry.displayName)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)

                    badgePill(entry.protocolBadge, foreground: palette.accentPrimary, background: palette.accentPrimarySoft)

                    if let ms = entry.durationMs {
                        badgePill(SyncActivityFormatter.duration(ms), foreground: palette.inkSecondary, background: palette.surfaceSubtle)
                    }

                    if let backoff = entry.backoffSecs {
                        badgePill(
                            SyncActivityL10n.format("sync_activity.row.backoff_pill", localeCode: locale, Int64(backoff)),
                            foreground: palette.accentWarning,
                            background: palette.accentWarningSoft
                        )
                    }

                    if entry.consecutiveErrors > 0 {
                        badgePill(
                            SyncActivityL10n.format("sync_activity.row.consecutive_errors", localeCode: locale, Int64(entry.consecutiveErrors)),
                            foreground: tint,
                            background: softFill
                        )
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    Text("\(SyncActivityFormatter.clockTime(ts: entry.ts)) · \(relTime)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .monospacedDigit()
                        .fixedSize(horizontal: true, vertical: false)
                }

                if let msg = entry.message, !msg.isEmpty {
                    HStack(spacing: 6) {
                        Text(msg)
                            .font(.system(size: 11, weight: .regular, design: .monospaced))
                            .foregroundStyle(entry.level == .info ? palette.inkSecondary : tint)
                            .textSelection(.enabled)
                            .lineLimit(3)

                        if msg.contains("[REDACTED]") {
                            badgePill(
                                SyncActivityL10n.string("sync_activity.row.scrubbed_badge", localeCode: locale),
                                foreground: palette.inkTertiary,
                                background: palette.surfaceSubtle
                            )
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm - 1).fill(palette.surfaceSubtle.opacity(palette.isDark ? 0.65 : 0.85)))
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 9)
    }

    private func badgePill(_ text: String, foreground: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.badgeCount)
            .foregroundStyle(foreground)
            .monospacedDigit()
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule(style: .continuous).fill(background))
            .fixedSize(horizontal: true, vertical: false)
    }

    private var emptyStateView: some View {
        VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(SyncActivityL10n.string("sync_activity.sheet.empty_title", localeCode: locale))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(SyncActivityL10n.string("sync_activity.sheet.empty_desc", localeCode: locale))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var errorStateView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 22))
                .foregroundStyle(palette.accentDanger)
            Text(loadError ?? SyncActivityL10n.string("sync_activity.entry.error", localeCode: locale))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
            Button(SyncActivityL10n.string("sync_activity.sheet.retry", localeCode: locale)) {
                Task { await refreshLog() }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(role: .destructive) {
                showClearConfirm = true
            } label: {
                HStack(spacing: 5) {
                    if isClearing {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "trash")
                            .font(.system(size: 11, weight: .medium))
                    }
                    Text(SyncActivityL10n.string("sync_activity.action.clear", localeCode: locale))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
            .disabled(isBusy || (report?.entries.isEmpty ?? true))

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                copyMarkdown()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: copiedMarkdown ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .semibold))
                    Text(
                        SyncActivityL10n.string(
                            copiedMarkdown ? "sync_activity.action.copied" : "sync_activity.action.copy_markdown",
                            localeCode: locale
                        )
                    )
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(report == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Helpers & Actions

    private func levelColors(_ level: SyncActivityLevel) -> (Color, Color) {
        switch level {
        case .info: return (palette.accentSuccess, palette.accentSuccessSoft)
        case .warn: return (palette.accentWarning, palette.accentWarningSoft)
        case .error: return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private var clearConfirmationMessage: String {
        if !selectedAccountId.isEmpty,
           let match = knownAccounts.first(where: { $0.id == selectedAccountId }) {
            return SyncActivityL10n.format(
                "sync_activity.confirm.clear_account_message",
                localeCode: locale,
                match.name
            )
        }
        return SyncActivityL10n.string("sync_activity.confirm.clear_all_message", localeCode: locale)
    }

    private func seedKnownAccounts() {
        var seen = Set<String>()
        var list: [(id: String, name: String)] = []
        for acct in store.accounts where seen.insert(acct.id).inserted {
            list.append((id: acct.id, name: acct.displayName))
        }
        knownAccounts = list
    }

    func mergeAccountsFromEntries(_ entries: [SyncActivityEntry]) {
        mergeAccounts(from: entries)
    }

    private func mergeAccounts(from entries: [SyncActivityEntry]) {
        var seen = Set(knownAccounts.map(\.id))
        var updated = knownAccounts
        for entry in entries where seen.insert(entry.accountId).inserted {
            updated.append((id: entry.accountId, name: entry.displayName))
        }
        knownAccounts = updated
    }

    private func refreshLog() async {
        guard !isLoading else { return }
        isLoading = true
        loadError = nil
        defer { isLoading = false }

        let acctFilter = selectedAccountId.isEmpty ? nil : selectedAccountId
        do {
            let fetched = try await store.client.getSyncActivityLog(
                accountId: acctFilter,
                level: selectedLevel,
                limit: 100
            )
            report = fetched
            mergeAccounts(from: fetched.entries)
            if isAiForensicsExpanded {
                scheduleAiForensics(forceRefresh: false)
            }
        } catch {
            if store.isDemoMode || store.launchDemoMode {
                let sample = SyncActivityReport.demoSample()
                let filtered = sample.entries.filter { entry in
                    (acctFilter == nil || entry.accountId == acctFilter)
                        && (selectedLevel == nil || entry.level == selectedLevel)
                }
                let fallback = SyncActivityReport(
                    generatedAtTs: sample.generatedAtTs,
                    summary: .from(entries: filtered),
                    entries: filtered
                )
                report = fallback
                mergeAccounts(from: sample.entries)
                if isAiForensicsExpanded {
                    scheduleAiForensics(forceRefresh: false)
                }
            } else {
                loadError = error.localizedDescription
            }
        }
    }

    private func clearLog() async {
        guard !isClearing else { return }
        isClearing = true
        defer { isClearing = false }

        let acctFilter = selectedAccountId.isEmpty ? nil : selectedAccountId
        do {
            let result = try await store.client.clearSyncActivityLog(accountId: acctFilter)
            feedbackMessage = SyncActivityL10n.format(
                "sync_activity.result.cleared",
                localeCode: locale,
                Int64(result.clearedCount)
            )
            feedbackIsError = false
            await refreshLog()
        } catch {
            feedbackMessage = SyncActivityL10n.format(
                "sync_activity.result.error",
                localeCode: locale,
                error.localizedDescription
            )
            feedbackIsError = true
        }
    }

    private func copyMarkdown() {
        guard let report else { return }
        let markdown = SyncActivityMarkdownExporter.format(report: report, localeCode: locale)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        copiedMarkdown = true
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            copiedMarkdown = false
        }
    }
}
