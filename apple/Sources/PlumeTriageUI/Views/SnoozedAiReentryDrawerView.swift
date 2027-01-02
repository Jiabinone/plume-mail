import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact collapsible Atelier drawer card shown inline below `SnoozedQueueBarView`,
/// surfacing Queue Snooze-Drift verdict counts, top urgent items, and quick actions.
package struct SnoozedAiReentryDrawerView: View {
    package let audit: SnoozedAiQueueAuditResult?
    package let isLoading: Bool
    package let localeCode: String
    package let onRefresh: () -> Void
    package let onOpenStudio: (String?) -> Void
    package let onWakeNow: (String) -> Void
    package let onApplySuggestedWake: (String, Date) -> Void
    package let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        audit: SnoozedAiQueueAuditResult?,
        isLoading: Bool,
        localeCode: String,
        onRefresh: @escaping () -> Void,
        onOpenStudio: @escaping (String?) -> Void,
        onWakeNow: @escaping (String) -> Void,
        onApplySuggestedWake: @escaping (String, Date) -> Void,
        onCollapse: @escaping () -> Void
    ) {
        self.audit = audit
        self.isLoading = isLoading
        self.localeCode = localeCode
        self.onRefresh = onRefresh
        self.onOpenStudio = onOpenStudio
        self.onWakeNow = onWakeNow
        self.onApplySuggestedWake = onApplySuggestedWake
        self.onCollapse = onCollapse
    }

    private func l(_ key: String) -> String {
        SnoozedAiReentryL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ arg: Int64) -> String {
        SnoozedAiReentryL10n.format(key, localeCode: localeCode, arg)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)

        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            headerRow

            if isLoading && audit == nil {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(l("snoozed_ai.studio.loading_audit"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, 2)
            } else if let audit {
                summaryAndPillsRow(audit)

                if !audit.items.isEmpty {
                    VStack(spacing: 4) {
                        ForEach(audit.items.prefix(2)) { item in
                            compactAuditRow(item)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.34 : 0.44)))
        .overlay(
            shape.strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
        )
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(l("snoozed_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let audit {
                let modeText = audit.isDemo
                    ? l("snoozed_ai.drawer.demo_badge")
                    : (audit.usedLiveAi ? l("snoozed_ai.drawer.live_badge") : l("snoozed_ai.drawer.local_badge"))
                statusTag(modeText, fg: palette.accentAi, bg: palette.surfaceCardElevated)

                if audit.glossaryAppliedCount > 0 {
                    statusTag(
                        lf("snoozed_ai.drawer.glossary_badge", Int64(audit.glossaryAppliedCount)),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                }
            }

            Spacer(minLength: 4)

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 22,
                iconSize: 10,
                helpText: l("snoozed_ai.drawer.refresh"),
                accessibilityLabelText: l("snoozed_ai.drawer.refresh"),
                action: onRefresh
            )

            PlumeSubtlePillButton(
                title: l("snoozed_ai.drawer.open_studio"),
                systemImage: "sparkles.rectangle.stack",
                prominentTint: palette.accentAi,
                horizontalPadding: 8
            ) {
                onOpenStudio(audit?.items.first?.messageId)
            }

            PlumeIconButton(
                systemImage: "chevron.up",
                size: 22,
                iconSize: 10,
                helpText: l("snoozed_ai.drawer.hide"),
                accessibilityLabelText: l("snoozed_ai.drawer.hide"),
                action: onCollapse
            )
        }
    }

    private func summaryAndPillsRow(_ audit: SnoozedAiQueueAuditResult) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                verdictPill(.wakeEarly, count: audit.count(for: .wakeEarly))
                verdictPill(.onTrack, count: audit.count(for: .onTrack))
                verdictPill(.safeToDefer, count: audit.count(for: .safeToDefer))
                Spacer(minLength: 0)
            }

            Text(audit.executiveSummaryTranslated)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func verdictPill(_ verdict: SnoozedWakeVerdict, count: Int) -> some View {
        let colors = verdictStyle(verdict)
        return HStack(spacing: 4) {
            Image(systemName: verdict.systemImage)
                .font(.system(size: 9.5, weight: .semibold))
            Text("\(verdict.localizedTitle(localeCode: localeCode)) \(count)")
                .font(.system(size: 10, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundStyle(colors.fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(colors.bg))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func compactAuditRow(_ item: SnoozedAiAuditItem) -> some View {
        let colors = verdictStyle(item.verdict)
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(spacing: 6) {
            Circle()
                .fill(colors.fg)
                .frame(width: 6, height: 6)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 4) {
                    Text(SnoozedAiReentryEngine.languageShortTag(item.detectedLanguage))
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(PlumeMetrics.roundedShape(3).fill(palette.surfaceSubtle))

                    Text(item.subject)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if let deadline = item.embeddedDeadlineLabel {
                        Text(deadline)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(colors.fg)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(colors.bg))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                Text(item.rationaleTranslated)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .contentShape(Rectangle())
            .onTapGesture { onOpenStudio(item.messageId) }

            Spacer(minLength: 4)

            if item.verdict == .wakeEarly {
                miniPillButton(l("snoozed_ai.drawer.wake_now"), fg: palette.accentWarning, bg: palette.accentWarningSoft) {
                    onWakeNow(item.messageId)
                }
            }
            if item.hasSuggestedWakeShift {
                miniPillButton(l("snoozed_ai.drawer.apply_wake"), fg: palette.accentAi, bg: palette.surfaceCardElevated) {
                    onApplySuggestedWake(item.messageId, Date(timeIntervalSince1970: TimeInterval(item.suggestedWakeTs)))
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5.5)
        .background(rowShape.fill(palette.surfaceCard))
        .overlay(rowShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func miniPillButton(_ title: String, fg: Color, bg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(fg)
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(bg))
                .overlay(Capsule().strokeBorder(fg.opacity(0.26), lineWidth: 0.75))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    private func statusTag(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private func verdictStyle(_ verdict: SnoozedWakeVerdict) -> (fg: Color, bg: Color) {
        switch verdict {
        case .wakeEarly: (palette.accentWarning, palette.accentWarningSoft)
        case .onTrack: (palette.accentSuccess, palette.accentSuccessSoft)
        case .safeToDefer: (palette.accentPrimary, palette.accentPrimarySoft)
        }
    }
}
