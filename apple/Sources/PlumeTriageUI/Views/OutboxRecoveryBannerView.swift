import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct OutboxFailedSummaryBar: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette
    @State private var isRetryingAll = false
    @State var isRetryingSafeOnly = false

    var failedCount: Int {
        store.outboxItems.filter { $0.status == .failed }.count
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        if failedCount > 0 {
            let localeCode = store.effectiveLocaleCode
            let title = OutboxRecoveryL10n.failureSummary(count: failedCount, localeCode: localeCode)
            let safeIds = safeRetryableIds

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentDanger)

                    Text(title)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        .layoutPriority(1)

                    Spacer(minLength: 4)

                    Button {
                        guard !isRetryingAll, !isRetryingSafeOnly else { return }
                        isRetryingAll = true
                        Task {
                            defer { isRetryingAll = false }
                            _ = await store.retryAllFailedOutbox()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            if isRetryingAll {
                                ProgressView()
                                    .controlSize(.small)
                                    .scaleEffect(0.68)
                                    .frame(width: 11, height: 11)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            Text(
                                OutboxRecoveryL10n.string(
                                    isRetryingAll ? "outbox.recovery.banner.retrying" : "outbox.recovery.banner.retry_all",
                                    localeCode: localeCode
                                )
                            )
                            .plumeFont(PlumeTypography.badgeCount)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(palette.accentDanger)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.accentDangerSoft))
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentDanger.opacity(palette.isDark ? 0.38 : 0.26),
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .disabled(isRetryingAll || isRetryingSafeOnly)
                }

                if hasMixedSafeRetry {
                    HStack(spacing: 6) {
                        Image(systemName: "shield.lefthalf.filled")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)

                        Text(OutboxRecoveryAiL10n.string("outbox_ai.banner.safe_retry_hint", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        Spacer(minLength: 4)

                        Button {
                            Task { await retrySafeOutboxItems(safeIds) }
                        } label: {
                            HStack(spacing: 4) {
                                if isRetryingSafeOnly {
                                    ProgressView()
                                        .controlSize(.small)
                                        .scaleEffect(0.68)
                                        .frame(width: 11, height: 11)
                                } else {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                Text(
                                    isRetryingSafeOnly
                                        ? OutboxRecoveryAiL10n.string("outbox_ai.banner.safe_retry_retrying", localeCode: localeCode)
                                        : OutboxRecoveryAiL10n.format("outbox_ai.banner.safe_retry_badge", localeCode: localeCode, Int64(safeIds.count))
                                )
                                .plumeFont(PlumeTypography.badgeCount)
                                .fontWeight(.semibold)
                                .lineLimit(1)
                            }
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(palette.accentAiSoft))
                            .overlay(
                                Capsule().strokeBorder(
                                    palette.accentAi.opacity(palette.isDark ? 0.38 : 0.25),
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .fixedSize(horizontal: true, vertical: false)
                        .help(OutboxRecoveryAiL10n.string("outbox_ai.banner.safe_retry_help", localeCode: localeCode))
                        .disabled(isRetryingAll || isRetryingSafeOnly)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .fill(palette.accentDangerSoft.opacity(palette.isDark ? 0.55 : 0.45))
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .strokeBorder(
                        palette.accentDanger.opacity(palette.isDark ? 0.32 : 0.22),
                        lineWidth: 1
                    )
            )
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.top, PlumeMetrics.space2)
            .padding(.bottom, 2)
        }
    }
}

package struct OutboxRecoveryDetailCard: View {
    @Bindable package var store: AppStore
    package let item: OutboxItem

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.openSettings) var openSettings
    @State private var showRawError = false
    @State var isRetrying = false
    @State var isRestoring = false
    @State private var isDiscarding = false
    @State private var showDiscardConfirm = false
    @State var showAiDrawer = false
    @State var showAiStudioSheet = false
    @State var aiDiagnosis: OutboxRecoveryAiDiagnosis? = nil
    @State var isRunningAiDoctor = false
    @State var aiErrorMessage: String? = nil
    @State var aiDoctorTask: Task<Void, Never>? = nil

    private var category: OutboxFailureCategory {
        OutboxFailureCategory.classify(item.lastError)
    }

    private var tintColor: Color {
        switch category.severity {
        case .danger:
            return palette.accentDanger
        case .warning:
            return palette.accentWarning
        case .neutral:
            return palette.inkSecondary
        }
    }

    private var tintSoftColor: Color {
        switch category.severity {
        case .danger:
            return palette.accentDangerSoft
        case .warning:
            return palette.accentWarningSoft
        case .neutral:
            return palette.surfaceSubtle
        }
    }

    var isBusy: Bool {
        isRetrying || isRestoring || isDiscarding
    }


    package init(
        store: AppStore,
        item: OutboxItem
    ) {
        self.store = store
        self.item = item
    }
    package var body: some View {
        let localeCode = store.effectiveLocaleCode
        let technicalDetails = OutboxRecoveryL10n.technicalDetails(from: item.lastError)

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(tintSoftColor)
                            .frame(width: 38, height: 38)
                        Image(systemName: category.iconName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(tintColor)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(category.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.cardTitle)
                                .foregroundStyle(palette.inkPrimary)

                            Text(
                                OutboxRecoveryL10n.format(
                                    "outbox.recovery.card.attempts",
                                    localeCode: localeCode,
                                    Int64(item.attempts)
                                )
                            )
                            .plumeFont(PlumeTypography.badgeCount)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.surfaceSubtle))
                        }

                        Text(category.localizedHint(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 4)

                    aiDoctorToggleButton
                }

                Divider()
                    .overlay(palette.borderSubtle)

                if let technicalDetails {
                    VStack(alignment: .leading, spacing: 6) {
                        Button {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
                                showRawError.toggle()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: showRawError ? "chevron.down" : "chevron.right")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(
                                    OutboxRecoveryL10n.string(
                                        showRawError
                                            ? "outbox.recovery.card.hide_raw_error"
                                            : "outbox.recovery.card.show_raw_error",
                                        localeCode: localeCode
                                    )
                                )
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                            }
                            .foregroundStyle(palette.inkSecondary)
                        }
                        .buttonStyle(.plain)

                        if showRawError {
                            ScrollView {
                                Text(technicalDetails)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(tintColor)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(maxHeight: 180)
                            .padding(10)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.surfaceSubtle)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(tintColor.opacity(palette.isDark ? 0.28 : 0.18), lineWidth: 1)
                            )
                        }
                    }
                }

                aiDoctorDrawerSlot

                HStack(spacing: PlumeMetrics.space2 + 2) {
                    Button {
                        guard !isBusy else { return }
                        isRetrying = true
                        Task {
                            defer { isRetrying = false }
                            _ = await store.retryFailedOutbox(id: item.id)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isRetrying {
                                ProgressView()
                                    .controlSize(.small)
                                    .scaleEffect(0.76)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            Text(OutboxRecoveryL10n.string("outbox.recovery.action.retry", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentPrimary)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .disabled(isBusy)

                    Button {
                        guard !isBusy else { return }
                        isRestoring = true
                        Task {
                            defer { isRestoring = false }
                            _ = await store.restoreFailedOutboxToDraft(id: item.id)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isRestoring {
                                ProgressView()
                                    .controlSize(.small)
                                    .scaleEffect(0.76)
                            } else {
                                Image(systemName: "square.and.pencil")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            Text(OutboxRecoveryL10n.string("outbox.recovery.action.restore_draft", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceCardElevated)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderStrong, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .disabled(isBusy)

                    Spacer(minLength: 4)

                    Button(role: .destructive) {
                        showDiscardConfirm = true
                    } label: {
                        HStack(spacing: 5) {
                            if isDiscarding {
                                ProgressView()
                                    .controlSize(.small)
                                    .scaleEffect(0.76)
                            } else {
                                Image(systemName: "trash")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            Text(OutboxRecoveryL10n.string("outbox.recovery.action.discard", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.accentDanger)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentDangerSoft)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.accentDanger.opacity(0.32), lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .disabled(isBusy)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .confirmationDialog(
            OutboxRecoveryL10n.string("outbox.recovery.discard_confirm.title", localeCode: localeCode),
            isPresented: $showDiscardConfirm,
            titleVisibility: .visible
        ) {
            Button(
                OutboxRecoveryL10n.string("outbox.recovery.discard_confirm.confirm", localeCode: localeCode),
                role: .destructive
            ) {
                isDiscarding = true
                Task {
                    defer { isDiscarding = false }
                    _ = await store.discardFailedOutbox(id: item.id)
                }
            }
            Button(
                OutboxRecoveryL10n.string("outbox.recovery.action.cancel", localeCode: localeCode),
                role: .cancel
            ) {}
        } message: {
            Text(OutboxRecoveryL10n.string("outbox.recovery.discard_confirm.message", localeCode: localeCode))
        }
        .sheet(isPresented: $showAiStudioSheet) {
            aiDoctorStudioSheet
        }
        .onChange(of: item.id) { _, _ in
            showRawError = false
            aiDoctorTask?.cancel()
            aiDoctorTask = nil
            aiDiagnosis = nil
            aiErrorMessage = nil
            isRunningAiDoctor = false
            if showAiDrawer {
                scheduleAiDiagnosis(forceRefresh: false)
            }
        }
        .onDisappear {
            aiDoctorTask?.cancel()
            aiDoctorTask = nil
        }
    }
}

package struct ScheduledOutboxRowView: View {
    @Bindable package var store: AppStore
    package let item: OutboxItem
    package let isSelected: Bool

    @Environment(\.plumePalette) private var palette

    private var isFailed: Bool { item.status == .failed }
    private var statusTint: Color {
        isFailed ? palette.accentDanger : palette.accentPrimary
    }
    private var statusSoftBg: Color {
        isFailed ? palette.accentDangerSoft : palette.accentPrimarySoft
    }
    private var statusIcon: String {
        isFailed ? "exclamationmark.triangle.fill" : "calendar.badge.clock"
    }

    private var relativeSendHint: String? {
        guard !isFailed, let sendAt = item.sendAtTs else { return nil }
        let date = Date(timeIntervalSince1970: TimeInterval(sendAt))
        guard date.timeIntervalSinceNow > 60 else { return nil }
        return PlumeRelativeTimeFormatter.string(
            for: date,
            relativeTo: Date(),
            localeCode: store.effectiveLocaleCode,
            unitsStyle: .short
        )
    }

    private var formattedSendAt: String? {
        guard let sendAt = item.sendAtTs else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(sendAt)).formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
        )
    }


    package init(
        store: AppStore,
        item: OutboxItem,
        isSelected: Bool
    ) {
        self.store = store
        self.item = item
        self.isSelected = isSelected
    }
    package var body: some View {
        let localeCode = store.effectiveLocaleCode
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: statusIcon)
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(item.status.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.badgeCount)
                        .fontWeight(.semibold)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(statusSoftBg))
                .foregroundStyle(statusTint)
                .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 4)

                if let relativeSendHint {
                    Text(relativeSendHint)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .monospacedDigit()
                        .fixedSize(horizontal: true, vertical: false)
                } else if isFailed && item.attempts > 0 {
                    Text(OutboxRecoveryL10n.format("outbox.recovery.card.attempts", localeCode: localeCode, Int64(item.attempts)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .monospacedDigit()
                        .fixedSize(horizontal: true, vertical: false)
                }
            }

            Text(item.subject.isEmpty ? store.l("common.no_subject") : item.subject)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Text(store.lf("common.to_prefix", item.to.map(\.address).joined(separator: ", ")))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)

            if isFailed, let err = item.lastError?.trimmingCharacters(in: .whitespacesAndNewlines), !err.isEmpty {
                let category = OutboxFailureCategory.classify(err)
                Label(category.localizedTitle(localeCode: localeCode), systemImage: category.iconName)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(category.severity == .warning ? palette.accentWarning : palette.accentDanger)
                    .lineLimit(1)
            } else if let formattedSendAt {
                Label(store.lf("scheduled.send_at", formattedSendAt), systemImage: "clock")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            if item.status == .scheduled || item.status == .undoWindow {
                let isCanceling = store.cancelingOutboxIds.contains(item.id)
                Button(role: .destructive) {
                    Task { await store.undoSend(outboxId: item.id) }
                } label: {
                    HStack(spacing: 5) {
                        if isCanceling {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.7)
                                .frame(width: 12, height: 12)
                        }
                        Text(store.l("action.cancel_send"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(isSelected ? palette.surfaceCardElevated : palette.accentDangerSoft)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.accentDanger.opacity(isSelected ? 0.42 : 0.28), lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .disabled(isCanceling)
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 3)
                .fill(isSelected ? palette.surfaceSelection : palette.surfaceCard.opacity(palette.isDark ? 0.6 : 0.72))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 3)
                .strokeBorder(
                    isSelected
                        ? (palette.isDark || palette.increasedContrast
                            ? palette.surfaceSelectionBorder
                            : palette.accentPrimary.opacity(0.24))
                        : (isFailed ? palette.accentDanger.opacity(palette.isDark ? 0.24 : 0.16) : palette.borderSubtle),
                    lineWidth: 1
                )
        )
    }
}
