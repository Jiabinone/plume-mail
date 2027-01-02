import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact inline Reader AI card displaying live Responses API streaming progress,
/// collapsible reasoning trace, extracted structured fact counts, executive brief,
/// top high-priority items, and 1-click entry into the full Extraction Studio sheet.
package struct AiStructuredFactsCardView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    @Bindable package var controller: AiStructuredFactsController
    package let onAddActionTask: (String, String?, Date?) -> Void
    package let onSnoozeDeadline: (Date) -> Void
    package let onCopy: (String, String) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        store: AppStore,
        detail: MessageDetail,
        controller: AiStructuredFactsController,
        onAddActionTask: @escaping (String, String?, Date?) -> Void,
        onSnoozeDeadline: @escaping (Date) -> Void,
        onCopy: @escaping (String, String) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.controller = controller
        self.onAddActionTask = onAddActionTask
        self.onSnoozeDeadline = onSnoozeDeadline
        self.onCopy = onCopy
    }

    private var messageId: String { detail.summary.id }
    private var localeCode: String { store.effectiveLocaleCode }
    private var report: AiStructuredFactsReport? { controller.report(for: messageId) }
    private var isLoading: Bool { controller.isLoading(for: messageId) }
    private var errorMessage: String? { controller.error(for: messageId) }
    private var liveState: AiStructuredFactsLiveState? { controller.liveState(for: messageId) }
    private var isCollapsed: Bool { controller.isCollapsed(for: messageId) }
    private var isAiDisabledError: Bool {
        let isDemoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        return !store.settings.ai.enabled && !isDemoActive && errorMessage != nil
    }

    private func s(_ key: String) -> String {
        AiStructuredFactsL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            headerRow

            if isLoading {
                streamBanner(liveState ?? AiStructuredFactsLiveState(isStreaming: true))
            } else if let errorMessage {
                if let liveState, liveState.hasVisibleTraceOrTelemetry {
                    streamBanner(liveState)
                }
                errorRow(errorMessage)
            } else if let report, !isCollapsed {
                if let liveState, liveState.hasVisibleTraceOrTelemetry {
                    streamBanner(liveState)
                }
                if report.isEmpty {
                    Text(s("facts.card.no_facts"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                } else {
                    categoryPillsRow(report)

                    if !report.executiveBrief.isEmpty {
                        Text(report.executiveBrief)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(3)
                            .textSelection(.enabled)
                    }

                    topSignalsList(report)
                }
            } else if let liveState, liveState.wasCanceled && !isCollapsed {
                streamBanner(liveState)
            }
        }
        .task(id: messageId) {
            await controller.loadCachedIfAvailable(for: detail, store: store)
        }
        .sheet(item: Binding(
            get: { controller.sheetDetail },
            set: { controller.sheetDetail = $0 }
        )) { sheetDetail in
            AiStructuredFactsSheetView(
                store: store,
                detail: sheetDetail,
                controller: controller,
                onAddActionTask: onAddActionTask,
                onSnoozeDeadline: onSnoozeDeadline,
                onCopy: onCopy
            )
        }
    }

    // MARK: - Subviews

    private func streamBanner(_ state: AiStructuredFactsLiveState) -> some View {
        AiStructuredFactsStreamBannerView(
            liveState: state,
            localeCode: localeCode,
            compact: true
        ) {
            controller.cancelExtraction(for: messageId, using: store.client)
        }
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("facts.card.title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)

            if let report, report.isDemoFallback {
                badgeCapsule(text: s("facts.card.demo_badge"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
            }

            if let report, report.highRiskCount > 0 {
                badgeCapsule(
                    text: AiStructuredFactsL10n.formatted("facts.card.high_risk_badge", localeCode: localeCode, Int64(report.highRiskCount)),
                    fg: palette.accentDanger,
                    bg: palette.accentDangerSoft
                )
            }

            Spacer(minLength: PlumeMetrics.space2)

            if report != nil || isLoading || (liveState?.wasCanceled == true) {
                PlumeSubtlePillButton(
                    title: s("facts.card.open_studio_short"),
                    systemImage: "arrow.up.left.and.arrow.down.right",
                    horizontalPadding: 8
                ) {
                    controller.openStudio(for: detail, category: .all)
                }

                PlumeIconButton(
                    systemImage: "arrow.clockwise",
                    isDisabled: isLoading,
                    size: 20,
                    iconSize: 10,
                    helpText: s("facts.card.refresh"),
                    accessibilityLabelText: s("facts.card.refresh")
                ) {
                    Task { await controller.extract(detail: detail, store: store, forceRefresh: true) }
                }

                PlumeIconButton(
                    systemImage: isCollapsed ? "chevron.down" : "chevron.up",
                    size: 20,
                    iconSize: 10,
                    helpText: s(isCollapsed ? "facts.card.expand" : "facts.card.collapse"),
                    accessibilityLabelText: s(isCollapsed ? "facts.card.expand" : "facts.card.collapse")
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        controller.toggleCollapsed(for: messageId)
                    }
                }
            }
        }
    }

    private func errorRow(_ message: String) -> some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Image(systemName: isAiDisabledError ? "sparkles" : "exclamationmark.triangle.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(isAiDisabledError ? palette.accentAi : palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(isAiDisabledError ? palette.inkSecondary : palette.accentDanger)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            if isAiDisabledError {
                PlumeSubtlePillButton(title: s("facts.action.open_ai_settings"), prominentTint: palette.accentPrimary) {
                    store.selectedSettingsTab = .ai
                    openSettings()
                }
            } else {
                PlumeSubtlePillButton(title: s("facts.action.retry")) {
                    Task { await controller.extract(detail: detail, store: store, forceRefresh: true) }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(isAiDisabledError ? palette.surfaceSubtle : palette.accentDangerSoft)
        )
    }

    private func categoryPillsRow(_ report: AiStructuredFactsReport) -> some View {
        let categories: [AiFactCategory] = [.commitments, .deadlines, .costs, .clauses, .tracking]
        return PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(categories) { category in
                let count = report.count(for: category)
                let tint = tintColor(for: category)
                Button {
                    controller.openStudio(for: detail, category: category)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: category.systemImage)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(count > 0 ? tint : palette.inkTertiary)
                        Text(category.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                        Text("\(count)")
                            .plumeFont(PlumeTypography.badgeCount)
                            .foregroundStyle(count > 0 ? tint : palette.inkTertiary)
                    }
                    .foregroundStyle(count > 0 ? palette.inkPrimary : palette.inkTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(
                        Capsule().fill(count > 0 ? softTintColor(for: category) : palette.surfaceSubtle)
                    )
                    .overlay(
                        Capsule().strokeBorder(count > 0 ? tint.opacity(0.25) : palette.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
    }

    @ViewBuilder
    private func topSignalsList(_ report: AiStructuredFactsReport) -> some View {
        let signals = buildTopSignals(report)
        if !signals.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(signals) { signal in
                    HStack(alignment: .center, spacing: 7) {
                        Image(systemName: signal.icon)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(signal.tint)
                            .frame(width: 14)

                        Text(signal.title)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        if let badge = signal.badge, !badge.isEmpty {
                            Text(badge)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(signal.tint)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                        .fill(signal.softTint)
                                )
                                .fixedSize()
                        }

                        Spacer(minLength: 4)

                        HStack(spacing: 2) {
                            if let taskTitle = signal.taskTitle {
                                PlumeIconButton(
                                    systemImage: "plus.circle",
                                    size: 20,
                                    iconSize: 10.5,
                                    helpText: s("facts.sheet.add_task"),
                                    accessibilityLabelText: s("facts.sheet.add_task")
                                ) {
                                    onAddActionTask(taskTitle, signal.dueHint, signal.dueDate)
                                }
                            }
                            PlumeIconButton(
                                systemImage: "doc.on.doc",
                                size: 20,
                                iconSize: 10,
                                helpText: s("facts.sheet.copy_value"),
                                accessibilityLabelText: s("facts.sheet.copy_value")
                            ) {
                                onCopy(signal.copyValue, s("facts.toast.copied_value"))
                            }
                        }
                    }
                }
            }
            .padding(.top, 2)
        }
    }

    // MARK: - Helpers

    private struct TopSignal: Identifiable {
        let id: String
        let icon: String
        let title: String
        let badge: String?
        let copyValue: String
        let taskTitle: String?
        let dueHint: String?
        let dueDate: Date?
        let tint: Color
        let softTint: Color
    }

    private func buildTopSignals(_ report: AiStructuredFactsReport) -> [TopSignal] {
        var result: [TopSignal] = []

        if let clause = report.contractClauses.first(where: { $0.severity == .high }) ?? report.contractClauses.first {
            result.append(TopSignal(
                id: "sig-clause-\(clause.id)",
                icon: "exclamationmark.shield",
                title: "\(clause.title): \(clause.plainExplanation)",
                badge: clause.severity.localizedTitle(localeCode: localeCode),
                copyValue: "\(clause.title): \(clause.plainExplanation)",
                taskTitle: "[\(clause.clauseType.localizedTitle(localeCode: localeCode))] \(clause.title)",
                dueHint: nil,
                dueDate: nil,
                tint: clause.severity == .high ? palette.accentDanger : palette.accentWarning,
                softTint: clause.severity == .high ? palette.accentDangerSoft : palette.accentWarningSoft
            ))
        }
        if let deadline = report.deadlines.first(where: { $0.urgency == .high }) ?? report.deadlines.first {
            let parsedDate = AiStructuredFactsEngine.parseDeadlineDate(isoHint: deadline.isoDateHint, dateText: deadline.dateText)
            result.append(TopSignal(
                id: "sig-dl-\(deadline.id)",
                icon: "calendar.badge.clock",
                title: deadline.title,
                badge: deadline.dateText,
                copyValue: "\(deadline.title) (\(deadline.dateText))",
                taskTitle: deadline.title,
                dueHint: deadline.dateText,
                dueDate: parsedDate,
                tint: deadline.urgency == .high ? palette.accentDanger : palette.accentPrimary,
                softTint: deadline.urgency == .high ? palette.accentDangerSoft : palette.accentPrimarySoft
            ))
        }
        if let cost = report.costs.first {
            result.append(TopSignal(
                id: "sig-cost-\(cost.id)",
                icon: "dollarsign.circle",
                title: cost.label,
                badge: cost.amountDisplay,
                copyValue: cost.amountDisplay,
                taskTitle: "\(cost.label) (\(cost.amountDisplay))",
                dueHint: cost.dueHint,
                dueDate: cost.dueHint.map { AiStructuredFactsEngine.parseDeadlineDate(isoHint: nil, dateText: $0) },
                tint: palette.accentSuccess,
                softTint: palette.accentSuccessSoft
            ))
        }
        if result.count < 3, let commitment = report.commitments.first {
            result.append(TopSignal(
                id: "sig-cmt-\(commitment.id)",
                icon: "handshake",
                title: "\(commitment.owner): \(commitment.summary)",
                badge: commitment.dueHint,
                copyValue: commitment.summary,
                taskTitle: commitment.summary,
                dueHint: commitment.dueHint,
                dueDate: commitment.dueHint.map { AiStructuredFactsEngine.parseDeadlineDate(isoHint: nil, dateText: $0) },
                tint: palette.accentAi,
                softTint: palette.accentAiSoft
            ))
        }
        if result.count < 3, let trk = report.trackingIdentifiers.first {
            result.append(TopSignal(
                id: "sig-trk-\(trk.id)",
                icon: "shippingbox",
                title: trk.kind.localizedTitle(localeCode: localeCode),
                badge: trk.code,
                copyValue: trk.code,
                taskTitle: nil,
                dueHint: nil,
                dueDate: nil,
                tint: palette.accentOtp,
                softTint: palette.accentOtpSoft
            ))
        }
        return Array(result.prefix(3))
    }

    private func badgeCapsule(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    private func tintColor(for category: AiFactCategory) -> Color {
        switch category {
        case .all: return palette.accentPrimary
        case .commitments: return palette.accentAi
        case .deadlines: return palette.accentWarning
        case .costs: return palette.accentSuccess
        case .clauses: return palette.accentDanger
        case .tracking: return palette.accentOtp
        }
    }

    private func softTintColor(for category: AiFactCategory) -> Color {
        switch category {
        case .all: return palette.accentPrimarySoft
        case .commitments: return palette.accentAiSoft
        case .deadlines: return palette.accentWarningSoft
        case .costs: return palette.accentSuccessSoft
        case .clauses: return palette.accentDangerSoft
        case .tracking: return palette.accentOtpSoft
        }
    }
}
