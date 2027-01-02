import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import SwiftUI

struct DuplicateCleanerCardView: View {
    @Bindable var store: AppStore
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var report: DuplicateScanReport?
    @State var isScanning = false
    @State private var loadError: String?
    @State var isCleaning = false
    @State private var cleaningGroupKeys: Set<String> = []
    @State private var expandedGroupKeys: Set<String> = []
    @State private var showCleanAllConfirm = false
    @State var feedbackMessage: String?
    @State var feedbackIsError = false

    @State var showAiDrawer = false
    @State var showAiStudio = false
    @State var aiAuditReport: DuplicateAiAuditReport?
    @State var isRunningAiAudit = false
    @State var aiAuditError: String?
    @State var showSafeCleanConfirm = false
    @State var aiAuditTask: Task<Void, Never>?

    var localeCode: String { store.effectiveLocaleCode }

    var body: some View {
        SettingsSectionCard(
            title: DuplicateCleanerL10n.string("duplicates.title", localeCode: localeCode),
            headerAccessory: {
                HStack(spacing: PlumeMetrics.space2) {
                    aiAuditHeaderButton

                    if let report, !report.allRedundantMessageIds.isEmpty {
                        Button {
                            showCleanAllConfirm = true
                        } label: {
                            HStack(spacing: 4) {
                                if isCleaning {
                                    ProgressView()
                                        .controlSize(.mini)
                                }
                                Text(
                                    DuplicateCleanerL10n.string(
                                        isCleaning ? "duplicates.action.cleaning" : "duplicates.action.clean_all",
                                        localeCode: localeCode
                                    )
                                )
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary))
                        .disabled(isCleaning || !cleaningGroupKeys.isEmpty || isScanning)
                    }

                    Button {
                        Task { await scanDuplicates() }
                    } label: {
                        HStack(spacing: 4) {
                            if isScanning {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            Text(DuplicateCleanerL10n.string("duplicates.action.scan", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                        }
                        .foregroundStyle(palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                    .disabled(isScanning || isCleaning)
                }
            }
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                aiSummaryStrip
                aiAuditDrawerSlot
                contentBody

                if let feedbackMessage {
                    HStack(spacing: 6) {
                        Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.accentSuccess)
                        Text(feedbackMessage)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.inkPrimary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: PlumeMetrics.radiusSm, style: .continuous)
                            .fill(feedbackIsError ? palette.accentDangerSoft : palette.accentSuccessSoft)
                    )
                    .transition(.opacity)
                }

                Text(DuplicateCleanerL10n.string("duplicates.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }
            .animation(
                PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                value: feedbackMessage
            )
        }
        .task {
            await scanDuplicates()
        }
        .onChange(of: store.isConnected) { _, connected in
            if connected, report == nil {
                Task { await scanDuplicates() }
            }
        }
        .onDisappear {
            aiAuditTask?.cancel()
            aiAuditTask = nil
        }
        .sheet(isPresented: $showAiStudio) {
            aiStudioSheetContent
        }
        .confirmationDialog(
            DuplicateCleanerAiL10n.string("dup_ai.confirm.safe_title", localeCode: localeCode),
            isPresented: $showSafeCleanConfirm,
            titleVisibility: .visible
        ) {
            Button(
                DuplicateCleanerAiL10n.string("dup_ai.confirm.safe_action", localeCode: localeCode),
                role: .destructive
            ) {
                Task { await cleanSafeVerifiedGroups() }
            }
            Button(
                DuplicateCleanerL10n.string("duplicates.action.cancel", localeCode: localeCode),
                role: .cancel
            ) {}
        } message: {
            if let aiAuditReport {
                let count = Int64(aiAuditReport.safeRedundantMessageIds.count)
                let sizeStr = DuplicateScanReport.formattedBytes(
                    aiAuditReport.safeReclaimableBytes,
                    localeCode: localeCode
                )
                Text(
                    DuplicateCleanerAiL10n.format(
                        "dup_ai.confirm.safe_message",
                        localeCode: localeCode,
                        count,
                        sizeStr
                    )
                )
            }
        }
        .confirmationDialog(
            DuplicateCleanerL10n.string("duplicates.confirm.title", localeCode: localeCode),
            isPresented: $showCleanAllConfirm,
            titleVisibility: .visible
        ) {
            Button(
                DuplicateCleanerL10n.string("duplicates.confirm.action", localeCode: localeCode),
                role: .destructive
            ) {
                Task { await cleanAllRedundant() }
            }
            Button(
                DuplicateCleanerL10n.string("duplicates.action.cancel", localeCode: localeCode),
                role: .cancel
            ) {}
        } message: {
            if let report {
                let count = Int64(report.allRedundantMessageIds.count)
                let sizeStr = DuplicateScanReport.formattedBytes(
                    report.totalReclaimableBytes,
                    localeCode: localeCode
                )
                Text(
                    DuplicateCleanerL10n.format(
                        "duplicates.confirm.message",
                        localeCode: localeCode,
                        count,
                        sizeStr
                    )
                )
            }
        }
    }

    @ViewBuilder
    private var contentBody: some View {
        if isScanning && report == nil {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(DuplicateCleanerL10n.string("duplicates.loading", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        } else if let loadError, report == nil {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentDanger)
                Text(loadError)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .lineLimit(2)
                Spacer(minLength: PlumeMetrics.space2)
                Button {
                    Task { await scanDuplicates() }
                } label: {
                    Text(DuplicateCleanerL10n.string("duplicates.action.retry", localeCode: localeCode))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
            }
            .padding(.vertical, 4)
        } else if let report {
            kpiSummaryStrip(for: report)

            if report.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentSuccess)
                    Text(DuplicateCleanerL10n.string("duplicates.empty", localeCode: localeCode))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            } else {
                SettingsRowDivider()
                VStack(spacing: 0) {
                    ForEach(Array(report.groups.enumerated()), id: \.element.id) { index, group in
                        if index > 0 {
                            SettingsRowDivider()
                        }
                        duplicateGroupRow(group)
                    }
                }
            }
        } else {
            Text(DuplicateCleanerL10n.string("duplicates.empty", localeCode: localeCode))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
        }
    }

    private func kpiSummaryStrip(for report: DuplicateScanReport) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            kpiTile(
                label: DuplicateCleanerL10n.string("duplicates.kpi.groups", localeCode: localeCode),
                value: "\(report.totalGroups)",
                tint: report.totalGroups > 0 ? palette.accentWarning : palette.accentSuccess
            )
            kpiTile(
                label: DuplicateCleanerL10n.string("duplicates.kpi.redundant", localeCode: localeCode),
                value: "\(report.totalRedundantCopies)",
                tint: report.totalRedundantCopies > 0 ? palette.accentDanger : palette.accentSuccess
            )
            kpiTile(
                label: DuplicateCleanerL10n.string("duplicates.kpi.reclaimable", localeCode: localeCode),
                value: DuplicateScanReport.formattedBytes(report.totalReclaimableBytes, localeCode: localeCode),
                tint: palette.accentPrimary
            )
        }
    }

    private func kpiTile(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            Text(value)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
                .monospacedDigit()
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: PlumeMetrics.radiusSm, style: .continuous)
                .fill(palette.surfaceSubtle)
        )
    }

    private func duplicateGroupRow(_ group: DuplicateMessageGroup) -> some View {
        let isExpanded = expandedGroupKeys.contains(group.dedupKey)
        let isCleaningGroup = cleaningGroupKeys.contains(group.dedupKey) || isCleaning
        let subjectText = group.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? DuplicateCleanerL10n.string("duplicates.no_subject", localeCode: localeCode)
            : group.subject
        let dateText = PlumeRelativeTimeFormatter.string(
            for: Date(timeIntervalSince1970: TimeInterval(group.dateTs)),
            localeCode: localeCode
        )

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                Button {
                    withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                        if isExpanded {
                            expandedGroupKeys.remove(group.dedupKey)
                        } else {
                            expandedGroupKeys.insert(group.dedupKey)
                        }
                    }
                } label: {
                    HStack(alignment: .center, spacing: 6) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                            .frame(width: 12)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(subjectText)
                                    .plumeFont(PlumeTypography.callout)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)

                                Text(
                                    DuplicateCleanerL10n.format(
                                        "duplicates.badge.copies",
                                        localeCode: localeCode,
                                        Int64(group.totalCopyCount)
                                    )
                                )
                                .plumeFont(PlumeTypography.badgeCount)
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(palette.surfaceSubtle)
                                )
                                .fixedSize(horizontal: true, vertical: false)
                            }

                            Text("\(group.fromAddr) · \(dateText)")
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: PlumeMetrics.space2)

                Text(DuplicateScanReport.formattedBytes(group.reclaimableBytes, localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .monospacedDigit()
                    .fixedSize(horizontal: true, vertical: false)

                Button {
                    Task { await cleanGroup(group) }
                } label: {
                    if isCleaningGroup {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Text(DuplicateCleanerL10n.string("duplicates.action.clean_group", localeCode: localeCode))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                .disabled(isCleaningGroup)
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: 4) {
                    copyBadgeRow(group.keepCopy, isKeep: true)
                    ForEach(group.redundantCopies) { redundant in
                        copyBadgeRow(redundant, isKeep: false)
                    }
                }
                .padding(.leading, 18)
                .padding(.top, 2)
                .transition(.opacity)
            }
        }
        .padding(.vertical, 6)
    }

    private func copyBadgeRow(_ copy: DuplicateCopyInfo, isKeep: Bool) -> some View {
        let badgeKey = isKeep ? "duplicates.badge.keep" : "duplicates.badge.remove"
        let badgeColor = isKeep ? palette.accentSuccess : palette.accentDanger
        let badgeBg = isKeep ? palette.accentSuccessSoft : palette.accentDangerSoft

        return HStack(spacing: 6) {
            Text(DuplicateCleanerL10n.string(badgeKey, localeCode: localeCode))
                .plumeFont(PlumeTypography.badgeCount)
                .foregroundStyle(badgeColor)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                    Capsule(style: .continuous)
                        .fill(badgeBg)
                )
                .fixedSize(horizontal: true, vertical: false)

            Text("\(copy.accountId) / \(copy.folderPath)")
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.middle)

            if copy.isStarred {
                Image(systemName: "star.fill")
                    .font(.system(size: 9.5))
                    .foregroundStyle(palette.accentStar)
            }

            Spacer(minLength: 8)

            Text(DuplicateScanReport.formattedBytes(copy.rawSize, localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .monospacedDigit()
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: PlumeMetrics.radiusSm, style: .continuous)
                .fill(palette.surfaceSubtle.opacity(0.65))
        )
    }

    // MARK: - Actions

    func scanDuplicates() async {
        guard !isScanning else { return }
        isScanning = true
        loadError = nil
        defer { isScanning = false }

        do {
            let scanned = try await store.client.scanDuplicateMessages(limit: 50)
            let resolved = DuplicateCleanerAiEngine.effectiveDemoScanReport(from: scanned, isDemo: isDemoActive)
            report = resolved
            if expandedGroupKeys.isEmpty, let first = resolved?.groups.first {
                expandedGroupKeys.insert(first.dedupKey)
            }
            if let resolved, !resolved.isEmpty {
                aiAuditReport = DuplicateCleanerAiEngine.analyzeLocally(
                    report: resolved,
                    localeCode: localeCode,
                    isDemo: isDemoActive
                )
            } else {
                aiAuditReport = nil
            }
        } catch {
            if isDemoActive, let demo = DuplicateCleanerAiEngine.effectiveDemoScanReport(from: nil, isDemo: true) {
                report = demo
                if expandedGroupKeys.isEmpty, let first = demo.groups.first {
                    expandedGroupKeys.insert(first.dedupKey)
                }
                aiAuditReport = DuplicateCleanerAiEngine.analyzeLocally(
                    report: demo,
                    localeCode: localeCode,
                    isDemo: true
                )
            } else {
                loadError = DuplicateCleanerL10n.string("duplicates.error.load_failed", localeCode: localeCode)
            }
        }
    }

    private func cleanGroup(_ group: DuplicateMessageGroup) async {
        guard !group.redundantMessageIds.isEmpty else { return }
        cleaningGroupKeys.insert(group.dedupKey)
        defer { cleaningGroupKeys.remove(group.dedupKey) }
        await performCleanup(messageIds: group.redundantMessageIds)
        await runAiDuplicateAudit(forceRefresh: false)
    }

    private func cleanAllRedundant() async {
        guard let ids = report?.allRedundantMessageIds, !ids.isEmpty else { return }
        isCleaning = true
        defer { isCleaning = false }
        await performCleanup(messageIds: ids)
        await runAiDuplicateAudit(forceRefresh: false)
    }

    func performCleanup(messageIds: [String]) async {
        if applyDemoCleanupIfNeeded(messageIds: messageIds) {
            return
        }
        do {
            let res = try await store.client.cleanupDuplicateMessages(messageIds: messageIds)
            let bytesText = DuplicateScanReport.formattedBytes(res.reclaimedBytes, localeCode: localeCode)
            if res.removedCount > 0 && res.skippedLastCopyCount > 0 {
                feedbackMessage = DuplicateCleanerL10n.format(
                    "duplicates.feedback.cleaned_with_skipped",
                    localeCode: localeCode,
                    Int64(res.removedCount),
                    bytesText,
                    Int64(res.skippedLastCopyCount)
                )
                feedbackIsError = false
            } else if res.removedCount > 0 {
                feedbackMessage = DuplicateCleanerL10n.format(
                    "duplicates.feedback.cleaned",
                    localeCode: localeCode,
                    Int64(res.removedCount),
                    bytesText
                )
                feedbackIsError = false
            } else {
                feedbackMessage = DuplicateCleanerL10n.string(
                    "duplicates.feedback.nothing_removed",
                    localeCode: localeCode
                )
                feedbackIsError = false
            }
            await scanDuplicates()
            await store.refreshDiagnostics(force: true)
        } catch {
            feedbackMessage = DuplicateCleanerL10n.format(
                "duplicates.feedback.error",
                localeCode: localeCode,
                error.localizedDescription
            )
            feedbackIsError = true
        }
    }
}
