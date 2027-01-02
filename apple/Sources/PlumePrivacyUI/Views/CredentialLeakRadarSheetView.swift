#if canImport(AppKit)
import AppKit
#endif
import PlumeClient
import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import SwiftUI
import UniformTypeIdentifiers

struct CredentialLeakRadarSheetView: View {
    private enum StatusTab: String, CaseIterable, Identifiable {
        case active, rotated, dismissed, all
        var id: String { rawValue }
        var statusFilter: CredentialLeakStatus? {
            switch self {
            case .active: .active
            case .rotated: .rotated
            case .dismissed: .dismissed
            case .all: nil
            }
        }
    }

    @Bindable var store: AppStore
    var onOpenMessage: ((String) -> Void)? = nil

    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var statusOverrides: [String: CredentialLeakStatus] = [:]
    @State private var bodiesByMessageId: [String: String] = [:]
    @State private var lastScanAtTs: Int64? = nil
    @State private var selectedStatusTab: StatusTab = .active
    @State private var selectedCategory: CredentialLeakCategory? = nil
    @State private var searchQuery: String = ""
    @State private var isDeepScanning: Bool = false
    @State private var deepScanCompleted: Int = 0
    @State private var deepScanTotal: Int = 0
    @State private var deepScanTask: Task<Void, Never>? = nil
    @State private var copiedFingerprint: String? = nil
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError: Bool = false
    @State private var feedbackResetTask: Task<Void, Never>? = nil
    @State var showAiAuditDrawer: Bool = false
    @State var aiAuditReport: CredentialLeakAiAuditReport? = nil
    @State var aiAuditFilter: CredentialLeakAuditFilter = .all
    @State var isRunningAiAudit: Bool = false
    @State var aiAuditError: String? = nil
    @State var aiTargetLanguage: TranslationTargetLanguage = .en
    @State var hasInitializedAiLanguage: Bool = false
    @State var aiAuditTask: Task<Void, Never>? = nil
    @State var activeNoticeFinding: CredentialLeakFinding? = nil

    var localeCode: String { store.effectiveLocaleCode }

    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var leakStore: CredentialLeakStore { CredentialLeakStore.shared(isDemoMode: isDemoActive) }

    private var liveFindings: [CredentialLeakFinding] {
        CredentialLeakEngine.scanMessages(store.messages, bodiesByMessageId: bodiesByMessageId, states: statusOverrides)
    }

    private var isUsingDemoShowcase: Bool { isDemoActive && liveFindings.isEmpty }

    var effectiveFindings: [CredentialLeakFinding] {
        isUsingDemoShowcase
            ? CredentialLeakEngine.demoShowcaseFindings(localeCode: localeCode, states: statusOverrides)
            : liveFindings
    }

    private var summary: CredentialLeakSummary { CredentialLeakSummary.summarize(effectiveFindings) }

    var filteredFindings: [CredentialLeakFinding] {
        applyAiAuditFilter(
            CredentialLeakEngine.filterFindings(
                effectiveFindings,
                status: selectedStatusTab.statusFilter,
                category: selectedCategory,
                query: searchQuery
            )
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            VStack(alignment: .leading, spacing: 10) {
                securityNoticeBanner
                kpiStrip
                controlsSection
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, 12)
            hairlineDivider
            aiAuditDrawerSlot
            contentBody.frame(maxWidth: .infinity, maxHeight: .infinity)
            hairlineDivider
            footerBar
        }
        .frame(width: 780, height: 560)
        .background(palette.canvasDetail)
        .task {
            syncFromStore()
            initializeAiAuditIfNeeded()
        }
        .onDisappear {
            deepScanTask?.cancel()
            deepScanTask = nil
            aiAuditTask?.cancel()
            aiAuditTask = nil
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
        }
        .sheet(item: $activeNoticeFinding) { aiNoticeSheet(for: $0) }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentDangerSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentDanger.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "key.viewfinder")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("cred_leak.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    if isUsingDemoShowcase {
                        badgePill(text: l("cred_leak.sheet.demo_badge"), fg: palette.accentOtp, bg: palette.accentOtpSoft)
                    }
                }
                Text(l("cred_leak.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiAuditHeaderButton

            if isDeepScanning {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(lf("cred_leak.sheet.deep_scanning", Int64(deepScanCompleted), Int64(deepScanTotal)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .monospacedDigit()
                    Button(l("cred_leak.sheet.cancel_scan")) { cancelDeepScan() }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            } else {
                Button { startDeepScan() } label: {
                    Label(l("cred_leak.sheet.deep_scan"), systemImage: "sparkle.magnifyingglass")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(store.messages.isEmpty)
            }

            Button { dismiss() } label: {
                Text(l("cred_leak.sheet.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
            }
            .buttonStyle(PlumePressButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    // MARK: - Banner & KPI Strip

    private var securityNoticeBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentSuccess)
            Text(l("cred_leak.banner.zero_plaintext"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(lastScanLabel)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.accentSuccessSoft.opacity(palette.isDark ? 0.55 : 0.7))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentSuccess.opacity(0.22), lineWidth: 1))
        )
    }

    private var lastScanLabel: String {
        guard let ts = lastScanAtTs else { return l("cred_leak.banner.never_scanned") }
        return lf("cred_leak.banner.last_scan", relativeTimeString(for: Date(timeIntervalSince1970: TimeInterval(ts)), localeCode: localeCode))
    }

    private var kpiStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            kpiCard(l("cred_leak.kpi.critical"), "\(summary.criticalCount)", "exclamationmark.octagon.fill", summary.criticalCount > 0 ? palette.accentDanger : palette.inkSecondary)
            kpiCard(l("cred_leak.kpi.high"), "\(summary.highCount)", "exclamationmark.triangle.fill", summary.highCount > 0 ? palette.accentWarning : palette.inkSecondary)
            kpiCard(l("cred_leak.kpi.active"), "\(summary.activeCount)", "clock.badge.exclamationmark.fill", summary.activeCount > 0 ? palette.accentPrimary : palette.inkSecondary)
            kpiCard(l("cred_leak.kpi.rotated"), "\(summary.rotatedCount)", "checkmark.seal.fill", palette.accentSuccess)
            kpiCard(l("cred_leak.kpi.affected_messages"), "\(summary.affectedMessageCount)", "envelope.fill", palette.accentAi)
        }
    }

    private func kpiCard(_ title: String, _ value: String, _ icon: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(tint)
                Text(title).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.inkPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
    }

    // MARK: - Controls

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                statusSegmentedControl
                searchField
            }
            categoryCapsulesRow
        }
    }

    private var statusSegmentedControl: some View {
        HStack(spacing: 3) {
            ForEach(StatusTab.allCases) { tab in
                let isSelected = selectedStatusTab == tab
                let count: Int = switch tab {
                case .active: summary.activeCount
                case .rotated: summary.rotatedCount
                case .dismissed: summary.dismissedCount
                case .all: summary.totalCount
                }
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedStatusTab = tab }
                } label: {
                    Text("\(l("cred_leak.status.\(tab.rawValue)")) (\(count))")
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(isSelected ? palette.surfaceCardElevated : Color.clear))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
            TextField(l("cred_leak.search.placeholder"), text: $searchQuery)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
            if !searchQuery.isEmpty {
                Button { searchQuery = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .help(l("cred_leak.search.clear"))
                .accessibilityLabel(l("cred_leak.search.clear"))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
    }

    private var categoryCapsulesRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                categoryCapsule(l("cred_leak.category.all"), "square.grid.2x2", effectiveFindings.count, selectedCategory == nil) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedCategory = nil }
                }
                ForEach(CredentialLeakCategory.allCases) { category in
                    let count = effectiveFindings.filter { $0.category == category }.count
                    categoryCapsule(category.localizedTitle(localeCode: localeCode), category.systemImage, count, selectedCategory == category) {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            selectedCategory = (selectedCategory == category) ? nil : category
                        }
                    }
                }
            }
        }
    }

    private func categoryCapsule(_ title: String, _ icon: String, _ count: Int, _ isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold))
                Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(isSelected ? .semibold : .medium)
                Text("\(count)").plumeFont(PlumeTypography.timestamp).monospacedDigit()
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
            }
            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(isSelected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Findings List

    @ViewBuilder
    private var contentBody: some View {
        if effectiveFindings.isEmpty {
            emptyStateView("checkmark.shield.fill", palette.accentSuccess, palette.accentSuccessSoft, l("cred_leak.empty.clean_title"), l("cred_leak.empty.clean_desc"))
        } else if filteredFindings.isEmpty {
            emptyStateView("line.3.horizontal.decrease.circle", palette.inkSecondary, palette.surfaceSubtle, l("cred_leak.empty.filter_title"), l("cred_leak.empty.filter_desc"))
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(filteredFindings) { findingCard($0) }
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, 12)
            }
        }
    }

    private func findingCard(_ finding: CredentialLeakFinding) -> some View {
        let (sevFg, sevBg) = severityTone(finding.severity)
        let isCopied = copiedFingerprint == finding.fingerprint
        let displaySubject = finding.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? l("cred_leak.row.no_subject")
            : finding.subject

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                badgePill(text: finding.severity.localizedTitle(localeCode: localeCode), fg: sevFg, bg: sevBg)
                HStack(spacing: 5) {
                    Image(systemName: finding.category.systemImage).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkSecondary)
                    Text(finding.providerLabel).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                }
                badgePill(text: finding.matchLocation.localizedTitle(localeCode: localeCode), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                if finding.status != .active {
                    let (stFg, stBg) = statusTone(finding.status)
                    badgePill(text: finding.status.localizedTitle(localeCode: localeCode), fg: stFg, bg: stBg)
                }
                aiAssessmentPills(for: finding)
                Spacer(minLength: 6)
                Text(relativeTimeString(for: Date(timeIntervalSince1970: TimeInterval(finding.receivedAtTs)), localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }

            HStack(spacing: 8) {
                Text(finding.maskedPreview)
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                Spacer(minLength: 6)
                Text(lf("cred_leak.row.fingerprint", String(finding.fingerprint.prefix(12))))
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
            }

            aiBlastRadiusRow(for: finding)

            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(displaySubject).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    HStack(spacing: 6) {
                        Text(finding.senderAddr).font(.system(size: 11, design: .monospaced)).foregroundStyle(palette.inkSecondary).lineLimit(1)
                        Text("·").foregroundStyle(palette.inkTertiary)
                        Text(finding.folderPath).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                findingActionButtons(finding, isCopied: isCopied)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
    }

    private func findingActionButtons(_ finding: CredentialLeakFinding, isCopied: Bool) -> some View {
        HStack(spacing: 6) {
            if finding.status == .active {
                Button { updateFindingStatus(.rotated, for: finding.fingerprint) } label: {
                    Label(l("cred_leak.action.mark_rotated"), systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))

                Button(l("cred_leak.action.dismiss")) { updateFindingStatus(.dismissed, for: finding.fingerprint) }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            } else {
                Button { updateFindingStatus(.active, for: finding.fingerprint) } label: {
                    Label(l("cred_leak.action.restore"), systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Button { copyFindingSummary(finding) } label: {
                Label(
                    isCopied ? l("cred_leak.action.copied_summary") : l("cred_leak.action.copy_summary"),
                    systemImage: isCopied ? "checkmark" : "doc.on.doc"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            aiRotationNoticeButton(for: finding)

            if let onOpenMessage, !finding.messageId.isEmpty {
                Button {
                    onOpenMessage(finding.messageId)
                    dismiss()
                } label: {
                    Image(systemName: "arrow.up.right.square").font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .help(l("cred_leak.action.open_message"))
                .accessibilityLabel(l("cred_leak.action.open_message"))
            }
        }
    }

    private func emptyStateView(_ icon: String, _ tint: Color, _ softBg: Color, _ title: String, _ subtitle: String) -> some View {
        VStack(spacing: 10) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(softBg).frame(width: 44, height: 44)
                Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(tint)
            }
            Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 440)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            Text(lf("cred_leak.footer.showing_count", Int64(filteredFindings.count), Int64(effectiveFindings.count)))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .monospacedDigit()

            if let feedbackMessage {
                badgePill(
                    text: feedbackMessage,
                    fg: feedbackIsError ? palette.accentDanger : palette.accentSuccess,
                    bg: feedbackIsError ? palette.accentDangerSoft : palette.accentSuccessSoft
                )
            }

            Spacer(minLength: 8)

            Button { copyMarkdownReport() } label: {
                Label(l("cred_leak.action.copy_markdown"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button { exportCSVReport() } label: {
                Label(l("cred_leak.action.export_csv"), systemImage: "tablecells")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 10)
        .background(palette.canvasList)
    }

    // MARK: - Actions

    private func syncFromStore() {
        statusOverrides = leakStore.allStatuses()
        lastScanAtTs = leakStore.lastScanAtTs()
    }

    func updateFindingStatus(_ newStatus: CredentialLeakStatus, for fingerprint: String) {
        leakStore.setStatus(newStatus, for: fingerprint)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { statusOverrides = leakStore.allStatuses() }
    }

    private func startDeepScan() {
        guard !isDeepScanning else { return }
        let candidates = Array(
            store.messages.filter { msg in
                let folder = msg.folderPath.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                return !msg.id.isEmpty && folder != "trash" && folder != "spam" && folder != "junk"
            }.prefix(30)
        )
        guard !candidates.isEmpty else { return }

        isDeepScanning = true
        deepScanCompleted = 0
        deepScanTotal = candidates.count

        deepScanTask = Task { @MainActor in
            var loadedBodies = bodiesByMessageId
            var inspected = 0
            for msg in candidates {
                if Task.isCancelled { break }
                if let detail = try? await store.client.readMessage(id: msg.id, allowRemote: false) {
                    loadedBodies[msg.id] = detail.textBody
                }
                inspected += 1
                deepScanCompleted = inspected
            }

            let cancelled = Task.isCancelled
            bodiesByMessageId = loadedBodies
            isDeepScanning = false
            deepScanTask = nil

            if !cancelled {
                leakStore.recordScan()
                lastScanAtTs = leakStore.lastScanAtTs()
                showFeedback(lf("cred_leak.feedback.deep_scan_done", Int64(inspected)), isError: false)
            } else {
                showFeedback(lf("cred_leak.feedback.deep_scan_cancelled", Int64(inspected)), isError: false)
            }
        }
    }

    private func cancelDeepScan() { deepScanTask?.cancel() }

    private func copyFindingSummary(_ finding: CredentialLeakFinding) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(finding.redactedSummaryLine(localeCode: localeCode), forType: .string)
        #endif
        copiedFingerprint = finding.fingerprint
        showFeedback(lf("cred_leak.feedback.copied_summary", String(finding.fingerprint.prefix(12))), isError: false)
    }

    private func copyMarkdownReport() {
        let target = filteredFindings
        guard !target.isEmpty else {
            showFeedback(l("cred_leak.feedback.empty_export"), isError: true)
            return
        }
        let md = CredentialLeakEngine.exportMarkdown(findings: target, localeCode: localeCode)
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        #endif
        showFeedback(lf("cred_leak.feedback.copied_markdown", Int64(target.count)), isError: false)
    }

    private func exportCSVReport() {
        let target = filteredFindings
        guard !target.isEmpty else {
            showFeedback(l("cred_leak.feedback.empty_export"), isError: true)
            return
        }
        #if canImport(AppKit)
        let panel = NSSavePanel()
        panel.title = l("cred_leak.export.csv_title")
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = l("cred_leak.export.csv_filename")
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        do {
            let csv = CredentialLeakEngine.exportCSV(findings: target, includeUTF8BOM: true)
            try Data(csv.utf8).write(to: destURL, options: .atomic)
            showFeedback(lf("cred_leak.feedback.exported_csv", Int64(target.count), destURL.lastPathComponent), isError: false)
        } catch {
            showFeedback(lf("cred_leak.feedback.export_failed", error.localizedDescription), isError: true)
        }
        #endif
    }

    func showFeedback(_ message: String, isError: Bool) {
        feedbackMessage = message
        feedbackIsError = isError
        feedbackResetTask?.cancel()
        feedbackResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            feedbackMessage = nil
            copiedFingerprint = nil
        }
    }

    // MARK: - Visual Helpers

    private var hairlineDivider: some View { Rectangle().fill(palette.borderSubtle).frame(height: 1) }

    func badgePill(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
    }

    private func roundedPill(radius: CGFloat, fill: Color, border: Color) -> some View {
        PlumeMetrics.roundedShape(radius).fill(fill)
            .overlay(PlumeMetrics.roundedShape(radius).strokeBorder(border, lineWidth: 1))
    }

    private func severityTone(_ severity: CredentialLeakSeverity) -> (fg: Color, bg: Color) {
        switch severity {
        case .critical: (palette.accentDanger, palette.accentDangerSoft)
        case .high: (palette.accentWarning, palette.accentWarningSoft)
        case .medium: (palette.accentPrimary, palette.accentPrimarySoft)
        }
    }

    private func statusTone(_ status: CredentialLeakStatus) -> (fg: Color, bg: Color) {
        switch status {
        case .active: (palette.accentPrimary, palette.accentPrimarySoft)
        case .rotated: (palette.accentSuccess, palette.accentSuccessSoft)
        case .dismissed: (palette.inkSecondary, palette.surfaceSubtle)
        }
    }

    private func l(_ key: String) -> String { CredentialLeakL10n.string(key, localeCode: localeCode) }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: CredentialLeakL10n.string(key, localeCode: localeCode), locale: store.effectiveLocale, arguments: args)
    }
}
