import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Collapsible Atelier AI Renewal Spend Coach drawer embedded inside `RenewalRadarSheetView`.
struct RenewalAiAuditDrawerView: View {
    let report: RenewalAiAuditReport?
    let isLoading: Bool
    let errorMessage: String?
    let hasActiveItems: Bool
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let localeCode: String
    @Binding var outputLanguage: RenewalAiLanguage
    let didCopyBrief: Bool
    let onRunAudit: (_ forceRefresh: Bool) -> Void
    let onCopyBrief: () -> Void
    let onDraftAction: (_ action: RenewalAiActionRecommendation) -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette

    private func s(_ key: String) -> String {
        RenewalAiStudioL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        VStack(spacing: 0) {
            drawerHeader
            Divider().overlay(palette.borderSubtle)
            drawerBody
                .frame(maxWidth: .infinity)
                .frame(maxHeight: 248)
        }
        .background(palette.surfaceCard.opacity(0.65))
    }

    // MARK: - Header

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(s("renewal_ai.drawer.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let report {
                        if report.isDemoFallback {
                            badgePill(s("renewal_ai.drawer.badge_demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                        } else if report.fromCache {
                            badgePill(s("renewal_ai.drawer.badge_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        }
                    }
                }
                Text(s("renewal_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let report {
                HStack(spacing: 5) {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 10, weight: .semibold))
                    Text("\(s("renewal_ai.drawer.savings_label")): \(report.estimatedAnnualSavings)")
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentSuccess)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(palette.accentSuccessSoft))
                .fixedSize(horizontal: true, vertical: false)
            }

            languageMenu

            Button { onRunAudit(true) } label: {
                Label(
                    s(report == nil ? "renewal_ai.drawer.run" : "renewal_ai.drawer.refresh"),
                    systemImage: report == nil ? "sparkles" : "arrow.clockwise"
                )
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isLoading || !hasActiveItems || (!isAiEnabled && !isDemoActive))
            .help(s("renewal_ai.drawer.refresh.help"))

            Button { onCopyBrief() } label: {
                Label(
                    s(didCopyBrief ? "renewal_ai.drawer.copied_brief" : "renewal_ai.drawer.copy_brief"),
                    systemImage: didCopyBrief ? "checkmark" : "doc.on.clipboard"
                )
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(report == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 9)
        .background(palette.surfaceCard)
    }

    private var languageMenu: some View {
        Menu {
            ForEach(RenewalAiLanguage.allCases) { lang in
                Button {
                    outputLanguage = lang
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == outputLanguage {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                    .font(.system(size: 10.5, weight: .medium))
                Text(outputLanguage.nativeName)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(s("renewal_ai.drawer.lang_label"))
    }

    // MARK: - Body

    @ViewBuilder
    private var drawerBody: some View {
        if !hasActiveItems {
            emptyState(
                icon: "checkmark.seal",
                title: s("renewal_ai.drawer.no_items_title"),
                subtitle: s("renewal_ai.drawer.no_items_subtitle")
            )
        } else if !isAiEnabled && !isDemoActive {
            emptyState(
                icon: "sparkles",
                title: s("renewal_ai.drawer.ai_disabled_title"),
                subtitle: s("renewal_ai.drawer.ai_disabled_subtitle"),
                ctaTitle: s("renewal_ai.drawer.open_ai_settings"),
                ctaAction: onOpenAiSettings
            )
        } else if isLoading && report == nil {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.small)
                Text(s("renewal_ai.drawer.loading"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 130)
        } else if let errorMessage, report == nil {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                Button(s("renewal_ai.drawer.error_retry")) { onRunAudit(true) }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, minHeight: 130)
        } else if let report {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    executiveSummaryBanner(report)

                    if !report.topActions.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(s("renewal_ai.drawer.actions_title"))
                                .plumeFont(PlumeTypography.sectionHeader)
                                .foregroundStyle(palette.inkTertiary)

                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(), spacing: PlumeMetrics.space2),
                                    GridItem(.flexible(), spacing: PlumeMetrics.space2),
                                ],
                                spacing: PlumeMetrics.space2
                            ) {
                                ForEach(report.topActions.prefix(4)) { action in
                                    actionCard(action)
                                }
                            }
                        }
                    }

                    if !report.riskAlerts.isEmpty {
                        riskAlertsCard(report.riskAlerts)
                    }
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, PlumeMetrics.space3)
            }
        } else {
            emptyState(
                icon: "sparkles",
                title: s("renewal_ai.drawer.empty_title"),
                subtitle: s("renewal_ai.drawer.empty_subtitle"),
                ctaTitle: s("renewal_ai.drawer.run"),
                ctaAction: { onRunAudit(false) }
            )
        }
    }

    private func executiveSummaryBanner(_ report: RenewalAiAuditReport) -> some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Image(systemName: "quote.opening")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .padding(.top, 2)
            Text(report.executiveSummary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            Spacer(minLength: 4)
            if isLoading {
                ProgressView().controlSize(.mini)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private func actionCard(_ action: RenewalAiActionRecommendation) -> some View {
        let tint = urgencyColor(action.urgency)
        let softBg = urgencySoftColor(action.urgency)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                HStack(spacing: 3) {
                    Image(systemName: action.urgency.systemImage)
                        .font(.system(size: 9, weight: .semibold))
                    Text(action.urgency.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(tint)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(softBg))

                Label(action.kind.localizedTitle(localeCode: localeCode), systemImage: action.kind.systemImage)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(action.estimatedSavingsLabel)
                    .font(.system(size: 10, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(palette.accentSuccess)
                    .lineLimit(1)
            }

            HStack(alignment: .center, spacing: 6) {
                Text(action.vendorName)
                    .plumeFont(PlumeTypography.cardTitle)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    onDraftAction(action)
                } label: {
                    Label(s("renewal_ai.drawer.draft_email"), systemImage: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }

            if !action.rationale.isEmpty {
                Text(action.rationale)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func riskAlertsCard(_ alerts: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(s("renewal_ai.drawer.alerts_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
            ForEach(alerts, id: \.self) { alert in
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.accentWarning)
                        .padding(.top, 2)
                    Text(alert)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft.opacity(0.35)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentWarning.opacity(0.24), lineWidth: 0.75))
    }

    private func emptyState(
        icon: String,
        title: String,
        subtitle: String,
        ctaTitle: String? = nil,
        ctaAction: (() -> Void)? = nil
    ) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(palette.accentAi)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(subtitle)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: PlumeMetrics.space2)
            if let ctaTitle, let ctaAction {
                Button(ctaTitle, action: ctaAction)
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .fixedSize()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    private func urgencyColor(_ urgency: RenewalAiUrgencyTier) -> Color {
        switch urgency {
        case .critical: palette.accentDanger
        case .high: palette.accentWarning
        case .normal: palette.accentPrimary
        }
    }

    private func urgencySoftColor(_ urgency: RenewalAiUrgencyTier) -> Color {
        switch urgency {
        case .critical: palette.accentDangerSoft
        case .high: palette.accentWarningSoft
        case .normal: palette.accentPrimarySoft
        }
    }
}
