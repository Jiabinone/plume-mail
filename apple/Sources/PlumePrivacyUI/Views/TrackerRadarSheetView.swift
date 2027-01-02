#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI
import UniformTypeIdentifiers

struct TrackerRadarSheetView: View {
    @Bindable var store: AppStore
    let stats: PrivacyShieldStats
    let policies: [DomainTrustPolicy]
    let busyDomains: Set<String>
    let isDemoSample: Bool
    let isRefreshing: Bool
    let onApplyDomainPolicy: (String, DomainTrustLevel) async -> Void
    let onDeleteDomainPolicy: ((String) async -> Void)?
    let onRefresh: () async -> Void

    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.openWindow) var openWindow
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var viewMode: TrackerRadarViewMode = .hosts
    @State private var selectedCategory: TrackerVendorCategory? = nil
    @State private var searchQuery: String = ""
    @State private var copiedHost: String? = nil
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError: Bool = false
    @State private var feedbackResetTask: Task<Void, Never>? = nil

    @State var showAiAuditorDrawer: Bool = false
    @State var aiAuditReport: TrackerAiAuditReport? = nil
    @State var isRunningAiAudit: Bool = false
    @State var aiAuditError: String? = nil
    @State var aiTargetLanguage: TranslationTargetLanguage = .en
    @State var showBilingualSummary: Bool = true
    @State var hasInitializedAiAuditor: Bool = false
    @State var aiAuditTask: Task<Void, Never>? = nil
    @State var activeOptOutTarget: TrackerRadarOptOutTarget? = nil

    var localeCode: String { store.effectiveLocaleCode }

    var report: TrackerRadarReport {
        TrackerRadarEngine.buildReport(stats: stats, policies: policies, isDemoSample: isDemoSample)
    }

    var filteredHosts: [AttributedTrackerHost] {
        TrackerRadarEngine.filterHosts(report.hosts, category: selectedCategory, query: searchQuery)
    }

    private var filteredVendors: [TrackerVendorRollup] {
        TrackerRadarEngine.filterVendors(report.vendorRollups, category: selectedCategory, query: searchQuery)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            VStack(alignment: .leading, spacing: 10) {
                TrackerRadarKPIStripView(report: report, localeCode: localeCode)
                if report.totalTrackersBlocked > 0 && !report.categoryCounts.isEmpty {
                    TrackerRadarDistributionStripView(
                        report: report,
                        selectedCategory: $selectedCategory,
                        localeCode: localeCode
                    )
                }
                TrackerRadarControlsView(
                    viewMode: $viewMode,
                    selectedCategory: $selectedCategory,
                    searchQuery: $searchQuery,
                    hostsCount: filteredHosts.count,
                    vendorsCount: filteredVendors.count,
                    localeCode: localeCode
                )
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, 12)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            aiAuditorDrawerSlot
            contentBody.frame(maxWidth: .infinity, maxHeight: .infinity)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .task { initializeAiAuditor() }
        .sheet(item: $activeOptOutTarget) { target in
            optOutSheetContent(for: target)
        }
        .onDisappear {
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
            aiAuditTask?.cancel()
            aiAuditTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentDangerSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentDanger.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("tracker_radar.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if report.isDemoSample {
                        Text(l("tracker_radar.sheet.demo_badge"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentOtp)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentOtpSoft))
                    }
                }
                Text(l("tracker_radar.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiHeaderButtons

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isRefreshing,
                size: 28,
                iconSize: 12,
                helpText: l("tracker_radar.sheet.refresh"),
                accessibilityLabelText: l("tracker_radar.sheet.refresh")
            ) {
                Task { await onRefresh() }
            }

            Button {
                dismiss()
            } label: {
                Text(l("tracker_radar.sheet.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        TrackerRadarStyle.roundedPill(
                            radius: PlumeMetrics.radiusSm,
                            fill: palette.surfaceCard,
                            border: palette.borderSubtle
                        )
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
            .accessibilityLabel(l("tracker_radar.a11y.close"))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    // MARK: - Content

    @ViewBuilder
    private var contentBody: some View {
        if report.hosts.isEmpty {
            emptyState(
                icon: "checkmark.shield",
                title: l("tracker_radar.empty.title"),
                subtitle: l("tracker_radar.empty.subtitle"),
                showReset: false
            )
        } else if (viewMode == .hosts && filteredHosts.isEmpty) || (viewMode == .vendors && filteredVendors.isEmpty) {
            emptyState(
                icon: "magnifyingglass",
                title: l("tracker_radar.empty.filtered_title"),
                subtitle: l("tracker_radar.empty.filtered_subtitle"),
                showReset: true
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    if viewMode == .hosts {
                        let maxHits = filteredHosts.map(\.blockedCount).max() ?? 1
                        ForEach(filteredHosts) { item in
                            TrackerRadarHostRowView(
                                item: item,
                                maxCount: maxHits,
                                isBusy: busyDomains.contains(item.host),
                                isCopied: copiedHost == item.host,
                                localeCode: localeCode,
                                onApplyDomainPolicy: onApplyDomainPolicy,
                                onDeleteDomainPolicy: onDeleteDomainPolicy,
                                onCopyHost: copyHost,
                                onShowFeedback: showFeedback,
                                onQuickOptOut: { hostItem in
                                    openOptOutStudio(for: TrackerRadarOptOutTarget(hostItem: hostItem))
                                }
                            )
                        }
                    } else {
                        let maxHits = filteredVendors.map(\.blockedCount).max() ?? 1
                        ForEach(filteredVendors) { vendor in
                            TrackerRadarVendorRowView(
                                vendor: vendor,
                                maxCount: maxHits,
                                localeCode: localeCode,
                                onQuickOptOut: { selectedVendor in
                                    openOptOutStudio(for: optOutTarget(for: selectedVendor))
                                }
                            ) {
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    selectedCategory = vendor.category
                                    searchQuery = vendor.category == .unknown ? "" : vendor.vendorName
                                    viewMode = .hosts
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.top, PlumeMetrics.space3)
                .padding(.bottom, PlumeMetrics.space4)
            }
        }
    }

    private func emptyState(icon: String, title: String, subtitle: String, showReset: Bool) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(palette.surfaceSubtle)
                    .frame(width: 40, height: 40)
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
            }
            Text(title)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(subtitle)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            if showReset {
                Button(l("tracker_radar.empty.reset_filters")) {
                    selectedCategory = nil
                    searchQuery = ""
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space5)
    }

    // MARK: - Footer Export Bar

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let feedbackMessage {
                HStack(spacing: 5) {
                    Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 11))
                    Text(feedbackMessage)
                        .plumeFont(PlumeTypography.timestamp)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.accentSuccess)
            }

            Spacer(minLength: 8)

            Button { copyMarkdown() } label: {
                Label(l("tracker_radar.action.copy_markdown"), systemImage: "doc.on.doc")
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)

            Button { exportCSV() } label: {
                Label(l("tracker_radar.action.export_csv"), systemImage: "tablecells")
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 10)
        .background(palette.canvasList)
    }

    // MARK: - Actions & Helpers

    private func copyHost(_ host: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(host, forType: .string)
        #endif
        copiedHost = host
        showFeedback(lf("tracker_radar.feedback.copied_host", host), isError: false)
    }

    private func copyMarkdown() {
        let filteredReport = filteredExportReport()
        guard !filteredReport.hosts.isEmpty else {
            showFeedback(l("tracker_radar.feedback.empty_export"), isError: true)
            return
        }
        let md = TrackerRadarEngine.exportMarkdown(report: filteredReport, localeCode: localeCode)
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        #endif
        showFeedback(lf("tracker_radar.feedback.copied_markdown", Int64(filteredReport.hosts.count)), isError: false)
    }

    private func exportCSV() {
        let filteredReport = filteredExportReport()
        guard !filteredReport.hosts.isEmpty else {
            showFeedback(l("tracker_radar.feedback.empty_export"), isError: true)
            return
        }
        #if canImport(AppKit)
        let panel = NSSavePanel()
        panel.title = l("tracker_radar.export.csv_title")
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = l("tracker_radar.export.csv_filename")
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        do {
            let csv = TrackerRadarEngine.exportCSV(report: filteredReport, includeUTF8BOM: true)
            try Data(csv.utf8).write(to: destURL, options: .atomic)
            showFeedback(lf("tracker_radar.feedback.exported_csv", Int64(filteredReport.hosts.count), destURL.lastPathComponent), isError: false)
        } catch {
            showFeedback(lf("tracker_radar.feedback.export_failed", error.localizedDescription), isError: true)
        }
        #endif
    }

    private func optOutTarget(for vendor: TrackerVendorRollup) -> TrackerRadarOptOutTarget {
        let primaryHost = report.hosts
            .filter {
                $0.category == vendor.category
                    && $0.vendorName.caseInsensitiveCompare(vendor.vendorName) == .orderedSame
            }
            .max(by: { $0.blockedCount < $1.blockedCount })
        let resolvedHost = primaryHost?.host
            ?? vendor.vendorName
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
                .replacingOccurrences(of: " ", with: "")
        return TrackerRadarOptOutTarget(
            host: resolvedHost,
            vendorName: vendor.vendorName,
            category: vendor.category,
            risk: vendor.risk,
            blockedCount: vendor.blockedCount,
            messageCount: vendor.messageCount
        )
    }

    private func filteredExportReport() -> TrackerRadarReport {
        if selectedCategory == nil && searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return report
        }
        let matchingStats = PrivacyShieldStats(
            totalTrackersBlocked: filteredHosts.reduce(0) { $0 + $1.blockedCount },
            messagesScanned: report.messagesScanned,
            messagesWithTrackers: report.messagesWithTrackers,
            topTrackerHosts: filteredHosts.map { TrackerHostStat(host: $0.host, blockedCount: $0.blockedCount, messageCount: $0.messageCount) },
            trustedPolicyCount: stats.trustedPolicyCount,
            suspiciousPolicyCount: stats.suspiciousPolicyCount,
            blockedPolicyCount: stats.blockedPolicyCount
        )
        return TrackerRadarEngine.buildReport(stats: matchingStats, policies: policies, isDemoSample: report.isDemoSample)
    }

    func showFeedback(_ message: String, isError: Bool) {
        feedbackMessage = message
        feedbackIsError = isError
        feedbackResetTask?.cancel()
        feedbackResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            feedbackMessage = nil
            copiedHost = nil
        }
    }

    private func l(_ key: String) -> String { TrackerRadarL10n.string(key, localeCode: localeCode) }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: TrackerRadarL10n.string(key, localeCode: localeCode), locale: store.effectiveLocale, arguments: args)
    }
}
