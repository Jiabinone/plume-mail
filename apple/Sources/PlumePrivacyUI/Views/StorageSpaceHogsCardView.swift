import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import SwiftUI

struct StorageSpaceHogsCardView: View {
    @Bindable var store: AppStore
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var selectedTab: StorageSpaceHogsTab = .largestEmails
    @State var report: StorageSpaceHogsReport?
    @State var isLoading = false
    @State private var loadError: String?
    @State var evictingIds: Set<String> = []
    @State var isBulkEvicting = false
    @State private var showBulkConfirm = false
    @State var feedbackMessage: String?
    @State var feedbackIsError = false

    @State var showAiDrawer = false
    @State var showAiStudio = false
    @State var aiReport: StorageSpaceHogsAiReport?
    @State var isRunningAiEvaluation = false
    @State var aiEvaluationError: String?
    @State var showSafeEvictConfirm = false
    @State var aiEvaluationTask: Task<Void, Never>?

    var localeCode: String { store.effectiveLocaleCode }

    var body: some View {
        SettingsSectionCard(
            title: StorageSpaceHogsL10n.string("storage_hogs.title", localeCode: localeCode),
            headerAccessory: {
                HStack(spacing: PlumeMetrics.space2) {
                    aiStrategistHeaderButton

                    if let report, !report.topMessages.isEmpty {
                        Button {
                            showBulkConfirm = true
                        } label: {
                            HStack(spacing: 4) {
                                if isBulkEvicting {
                                    ProgressView()
                                        .controlSize(.mini)
                                }
                                Text(StorageSpaceHogsL10n.string("storage_hogs.reclaim_top", localeCode: localeCode))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                        .disabled(isBulkEvicting || !evictingIds.isEmpty || isLoading)
                    }

                    Button {
                        Task { await loadReport() }
                    } label: {
                        HStack(spacing: 4) {
                            if isLoading {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            Text(StorageSpaceHogsL10n.string("storage_hogs.refresh", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                        }
                        .foregroundStyle(palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoading)
                }
            }
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                aiSummaryStrip
                aiStrategistDrawerSlot

                Picker("", selection: $selectedTab) {
                    ForEach(StorageSpaceHogsTab.allCases) { tab in
                        Text(tab.label(localeCode: localeCode)).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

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

                Text(StorageSpaceHogsL10n.string("storage_hogs.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }
            .animation(
                PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                value: feedbackMessage
            )
        }
        .task {
            await loadReport()
        }
        .onChange(of: store.isConnected) { _, connected in
            if connected, report == nil {
                Task { await loadReport() }
            }
        }
        .onDisappear {
            aiEvaluationTask?.cancel()
            aiEvaluationTask = nil
        }
        .sheet(isPresented: $showAiStudio) {
            aiStudioSheetContent
        }
        .confirmationDialog(
            StorageSpaceHogsAiL10n.string("hog_ai.confirm.safe_title", localeCode: localeCode),
            isPresented: $showSafeEvictConfirm,
            titleVisibility: .visible
        ) {
            Button(
                StorageSpaceHogsAiL10n.string("hog_ai.confirm.safe_action", localeCode: localeCode),
                role: .destructive
            ) {
                Task { await evictAiSafeOnly() }
            }
            Button(
                StorageSpaceHogsL10n.string("storage_hogs.cancel", localeCode: localeCode),
                role: .cancel
            ) {}
        } message: {
            if let aiReport {
                let count = Int64(aiReport.safeToEvictMessageIds.count)
                let sizeStr = StorageSpaceHogsReport.formattedBytes(
                    aiReport.safeReclaimableBytes,
                    localeCode: localeCode
                )
                Text(
                    StorageSpaceHogsAiL10n.format(
                        "hog_ai.confirm.safe_message",
                        localeCode: localeCode,
                        count,
                        sizeStr
                    )
                )
            }
        }
        .confirmationDialog(
            StorageSpaceHogsL10n.string("storage_hogs.reclaim_top.confirm_title", localeCode: localeCode),
            isPresented: $showBulkConfirm,
            titleVisibility: .visible
        ) {
            Button(
                StorageSpaceHogsL10n.string("storage_hogs.reclaim_top.confirm_action", localeCode: localeCode),
                role: .destructive
            ) {
                Task { await evictTopListed() }
            }
            Button(
                StorageSpaceHogsL10n.string("storage_hogs.cancel", localeCode: localeCode),
                role: .cancel
            ) {}
        } message: {
            if let report {
                let count = Int64(report.topMessages.count)
                let sizeStr = StorageSpaceHogsReport.formattedBytes(
                    report.totalReclaimableBytes,
                    localeCode: localeCode
                )
                Text(
                    StorageSpaceHogsL10n.format(
                        "storage_hogs.reclaim_top.confirm_message",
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
        if isLoading && report == nil {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(StorageSpaceHogsL10n.string("storage_hogs.loading", localeCode: localeCode))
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
                    Task { await loadReport() }
                } label: {
                    Text(StorageSpaceHogsL10n.string("storage_hogs.error.retry", localeCode: localeCode))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
            }
            .padding(.vertical, 4)
        } else if let report {
            switch selectedTab {
            case .largestEmails:
                if report.topMessages.isEmpty {
                    emptyRow
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(report.topMessages.enumerated()), id: \.element.id) { index, item in
                            if index > 0 {
                                SettingsRowDivider()
                            }
                            heavyMessageRow(item, maxBytes: report.maxMessageBytes)
                        }
                    }
                }
            case .heaviestSenders:
                if report.topSenders.isEmpty {
                    emptyRow
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(report.topSenders.enumerated()), id: \.element.id) { index, item in
                            if index > 0 {
                                SettingsRowDivider()
                            }
                            heavySenderRow(item, maxBytes: report.maxSenderBytes)
                        }
                    }
                }
            }
        } else {
            emptyRow
        }
    }

    private var emptyRow: some View {
        Text(StorageSpaceHogsL10n.string("storage_hogs.empty", localeCode: localeCode))
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
    }

    private func heavyMessageRow(_ item: StorageHeavyMessage, maxBytes: UInt64) -> some View {
        let isEvicting = evictingIds.contains(item.messageId) || isBulkEvicting
        let ratio = StorageSpaceHogsReport.ratio(for: item.totalBytes, maxBytes: maxBytes)
        let subjectText = item.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? StorageSpaceHogsL10n.string("storage_hogs.no_subject", localeCode: localeCode)
            : item.subject
        let dateText = PlumeRelativeTimeFormatter.string(
            for: Date(timeIntervalSince1970: TimeInterval(item.dateTs)),
            localeCode: localeCode
        )

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(subjectText)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        if item.hasAttachments {
                            Text(
                                StorageSpaceHogsL10n.attachmentBadge(
                                    count: item.attachmentCount,
                                    localeCode: localeCode
                                )
                            )
                            .plumeFont(PlumeTypography.badgeCount)
                            .foregroundStyle(palette.accentOtp)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(palette.surfaceSubtle)
                            )
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }

                    Text("\(item.displaySender) · \(dateText)")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Text(StorageSpaceHogsReport.formattedBytes(item.totalBytes, localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .monospacedDigit()
                    .fixedSize(horizontal: true, vertical: false)

                Button {
                    Task { await evictSingle(item.messageId) }
                } label: {
                    if isEvicting {
                        HStack(spacing: 4) {
                            ProgressView()
                                .controlSize(.mini)
                            Text(StorageSpaceHogsL10n.string("storage_hogs.action.evicting", localeCode: localeCode))
                        }
                    } else {
                        Text(StorageSpaceHogsL10n.string("storage_hogs.action.evict", localeCode: localeCode))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                .disabled(isEvicting)
            }

            proportionalBar(ratio: ratio, tint: palette.accentPrimary)
        }
        .padding(.vertical, 6)
    }

    private func heavySenderRow(_ item: StorageHeavySender, maxBytes: UInt64) -> some View {
        let ratio = StorageSpaceHogsReport.ratio(for: item.totalBytes, maxBytes: maxBytes)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.displayName)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        if item.displayName != item.senderAddress {
                            Text(item.senderAddress)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text("·")
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkTertiary)
                        }
                        Text(
                            StorageSpaceHogsL10n.senderMeta(
                                messageCount: item.messageCount,
                                attachmentCount: item.attachmentCount,
                                localeCode: localeCode
                            )
                        )
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                Text(StorageSpaceHogsReport.formattedBytes(item.totalBytes, localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .monospacedDigit()
                    .fixedSize(horizontal: true, vertical: false)
            }

            proportionalBar(ratio: ratio, tint: palette.accentOtp)
        }
        .padding(.vertical, 6)
    }

    private func proportionalBar(ratio: Double, tint: Color) -> some View {
        GeometryReader { geo in
            let width = max(geo.size.width * CGFloat(ratio), ratio > 0 ? 4 : 0)
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(palette.surfaceSubtle)
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.85))
                    .frame(width: min(width, geo.size.width))
            }
        }
        .frame(height: 5)
    }

    // MARK: - Actions

    func loadReport() async {
        guard !isLoading else { return }
        isLoading = true
        loadError = nil
        defer { isLoading = false }

        do {
            let fetched = try await store.client.storageSpaceHogs(limit: 10)
            report = StorageSpaceHogsAiEngine.effectiveDemoReport(from: fetched, isDemo: isDemoActive)
        } catch {
            if isDemoActive {
                report = StorageSpaceHogsAiEngine.effectiveDemoReport(from: nil, isDemo: true)
            } else {
                loadError = StorageSpaceHogsL10n.string("storage_hogs.error.load_failed", localeCode: localeCode)
            }
        }
    }

    private func evictSingle(_ messageId: String) async {
        evictingIds.insert(messageId)
        defer { evictingIds.remove(messageId) }
        await performEviction(messageIds: [messageId])
    }

    private func evictTopListed() async {
        guard let ids = report?.topMessages.map(\.messageId), !ids.isEmpty else { return }
        isBulkEvicting = true
        defer { isBulkEvicting = false }
        await performEviction(messageIds: ids)
    }

    func performEviction(messageIds: [String]) async {
        if applyDemoEvictionIfNeeded(messageIds: messageIds) {
            return
        }
        do {
            let res = try await store.client.evictMessageCache(messageIds: messageIds)
            if res.evictedMessages > 0 {
                let bytesText = StorageSpaceHogsReport.formattedBytes(
                    res.totalReclaimedBytes,
                    localeCode: localeCode
                )
                feedbackMessage = StorageSpaceHogsL10n.format(
                    "storage_hogs.feedback.evicted",
                    localeCode: localeCode,
                    bytesText,
                    Int64(res.evictedMessages)
                )
                feedbackIsError = false
            } else {
                feedbackMessage = StorageSpaceHogsL10n.string(
                    "storage_hogs.feedback.nothing_evicted",
                    localeCode: localeCode
                )
                feedbackIsError = false
            }
            await loadReport()
            await store.refreshDiagnostics(force: true)
        } catch {
            feedbackMessage = StorageSpaceHogsL10n.format(
                "storage_hogs.feedback.error",
                localeCode: localeCode,
                error.localizedDescription
            )
            feedbackIsError = true
        }
    }
}
