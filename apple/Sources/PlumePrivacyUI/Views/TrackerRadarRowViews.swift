import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

enum TrackerRadarStyle {
    static func roundedPill(radius: CGFloat, fill: Color, border: Color) -> some View {
        PlumeMetrics.roundedShape(radius)
            .fill(fill)
            .overlay(PlumeMetrics.roundedShape(radius).strokeBorder(border, lineWidth: 1))
    }

    static func categoryTone(_ category: TrackerVendorCategory, palette: PlumePalette) -> (fg: Color, bg: Color) {
        switch category {
        case .espDelivery: (palette.accentPrimary, palette.accentPrimarySoft)
        case .marketingAutomation: (palette.accentWarning, palette.accentWarningSoft)
        case .salesSpyPixel: (palette.accentDanger, palette.accentDangerSoft)
        case .analyticsAd: (palette.accentAi, palette.accentAiSoft)
        case .unknown: (palette.inkSecondary, palette.surfaceSubtle)
        }
    }

    static func riskTone(_ risk: TrackerVendorRisk, palette: PlumePalette) -> (fg: Color, bg: Color) {
        switch risk {
        case .low: (palette.accentSuccess, palette.accentSuccessSoft)
        case .medium: (palette.accentWarning, palette.accentWarningSoft)
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    static func gradeTone(_ grade: TrackerExposureGrade, palette: PlumePalette) -> (fg: Color, bg: Color) {
        switch grade {
        case .a, .b: (palette.accentSuccess, palette.accentSuccessSoft)
        case .c: (palette.accentWarning, palette.accentWarningSoft)
        case .d, .f: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    static func policyTone(_ level: DomainTrustLevel, palette: PlumePalette) -> (fg: Color, bg: Color) {
        switch level {
        case .trusted: (palette.accentSuccess, palette.accentSuccessSoft)
        case .suspicious: (palette.accentWarning, palette.accentWarningSoft)
        case .blocked: (palette.accentDanger, palette.accentDangerSoft)
        }
    }
}

struct TrackerRadarBadgePill: View {
    let text: String
    let fg: Color
    let bg: Color
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 3) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .semibold))
            }
            Text(text)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
    }
}

struct TrackerRadarHitShareBar: View {
    let fraction: Double
    let color: Color

    @Environment(\.plumePalette) private var palette

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(palette.borderSubtle.opacity(palette.isDark ? 0.85 : 0.65))
                    .frame(height: 3.5)
                Capsule()
                    .fill(color.opacity(palette.isDark ? 0.80 : 0.72))
                    .frame(width: max(6, geo.size.width * fraction), height: 3.5)
            }
        }
        .frame(height: 3.5)
    }
}

/// Two-tier host card separating primary identity/metrics from wrapping attribution badges and non-truncating actions.
struct TrackerRadarHostRowView: View {
    let item: AttributedTrackerHost
    let maxCount: Int
    let isBusy: Bool
    let isCopied: Bool
    let localeCode: String
    let onApplyDomainPolicy: (String, DomainTrustLevel) async -> Void
    let onDeleteDomainPolicy: ((String) async -> Void)?
    let onCopyHost: (String) -> Void
    let onShowFeedback: (String, Bool) -> Void
    let onQuickOptOut: ((AttributedTrackerHost) -> Void)?

    init(
        item: AttributedTrackerHost,
        maxCount: Int,
        isBusy: Bool,
        isCopied: Bool,
        localeCode: String,
        onApplyDomainPolicy: @escaping (String, DomainTrustLevel) async -> Void,
        onDeleteDomainPolicy: ((String) async -> Void)?,
        onCopyHost: @escaping (String) -> Void,
        onShowFeedback: @escaping (String, Bool) -> Void,
        onQuickOptOut: ((AttributedTrackerHost) -> Void)? = nil
    ) {
        self.item = item
        self.maxCount = maxCount
        self.isBusy = isBusy
        self.isCopied = isCopied
        self.localeCode = localeCode
        self.onApplyDomainPolicy = onApplyDomainPolicy
        self.onDeleteDomainPolicy = onDeleteDomainPolicy
        self.onCopyHost = onCopyHost
        self.onShowFeedback = onShowFeedback
        self.onQuickOptOut = onQuickOptOut
    }

    @Environment(\.plumePalette) private var palette

    var body: some View {
        let fraction = DomainTrustPolicyHelper.barWidthFraction(count: item.blockedCount, maxCount: maxCount)
        let catTone = TrackerRadarStyle.categoryTone(item.category, palette: palette)
        let riskTone = TrackerRadarStyle.riskTone(item.risk, palette: palette)
        let presentation = TrackerRadarRowPresentation(
            item: item,
            isBusy: isBusy,
            hasDeleteHandler: onDeleteDomainPolicy != nil,
            localeCode: localeCode
        )

        VStack(alignment: .leading, spacing: 7) {
            // Tier 1: Host identity + hit metrics + copy button
            HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                Text(item.host)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .layoutPriority(1)
                    .help(item.host)

                Spacer(minLength: PlumeMetrics.space2)

                Text(
                    TrackerRadarL10n.format(
                        "tracker_radar.row.hits_summary",
                        localeCode: localeCode,
                        Int64(item.blockedCount),
                        Int64(item.messageCount),
                        item.sharePercentText
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .monospacedDigit()
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

                copyHostButton
            }

            // Tier 2: Attribution/policy badges + non-truncating trust-policy actions
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                    HStack(spacing: 5) {
                        attributionBadges(presentation: presentation, catTone: catTone, riskTone: riskTone)
                    }
                    Spacer(minLength: PlumeMetrics.space2)
                    policyActionControls(presentation: presentation)
                }

                VStack(alignment: .leading, spacing: 6) {
                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                        attributionBadges(presentation: presentation, catTone: catTone, riskTone: riskTone)
                    }
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        policyActionControls(presentation: presentation)
                    }
                }
            }

            // Tier 3: Proportional share bar
            TrackerRadarHitShareBar(fraction: fraction, color: catTone.fg)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            TrackerRadarStyle.roundedPill(
                radius: PlumeMetrics.radiusMd,
                fill: palette.surfaceCard,
                border: palette.borderSubtle
            )
        )
    }

    private var copyHostButton: some View {
        let labelKey = isCopied ? "tracker_radar.action.copied" : "tracker_radar.action.copy_host"
        let labelText = TrackerRadarL10n.string(labelKey, localeCode: localeCode)
        return Button {
            onCopyHost(item.host)
        } label: {
            Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                .frame(width: 24, height: 22)
                .background(
                    TrackerRadarStyle.roundedPill(
                        radius: PlumeMetrics.radiusXs,
                        fill: palette.surfaceSubtle,
                        border: palette.borderSubtle
                    )
                )
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help(labelText)
        .accessibilityLabel(labelText)
    }

    @ViewBuilder
    private func attributionBadges(
        presentation: TrackerRadarRowPresentation,
        catTone: (fg: Color, bg: Color),
        riskTone: (fg: Color, bg: Color)
    ) -> some View {
        TrackerRadarBadgePill(
            text: item.displayVendorName(localeCode: localeCode),
            fg: catTone.fg,
            bg: catTone.bg
        )
        TrackerRadarBadgePill(
            text: item.risk.localizedTitle(localeCode: localeCode),
            fg: riskTone.fg,
            bg: riskTone.bg
        )

        if let policyText = presentation.policyBadgeText, let policyLevel = presentation.policyLevel {
            let polTone = TrackerRadarStyle.policyTone(policyLevel, palette: palette)
            let pill = TrackerRadarBadgePill(
                text: policyText,
                fg: polTone.fg,
                bg: polTone.bg,
                icon: policyLevel.symbolName
            )
            if let tooltip = presentation.policyTooltip {
                pill
                    .help(tooltip)
                    .accessibilityLabel(tooltip)
            } else {
                pill
            }
        }
    }

    private func policyActionControls(presentation: TrackerRadarRowPresentation) -> some View {
        HStack(spacing: 4) {
            ForEach(presentation.actions) { spec in
                let tone = TrackerRadarStyle.policyTone(spec.level, palette: palette)
                let bg = spec.isActiveExact ? tone.bg : palette.surfaceSubtle
                let border = spec.isActiveExact ? tone.fg.opacity(0.45) : palette.borderSubtle

                Button {
                    Task {
                        await onApplyDomainPolicy(item.host, spec.level)
                        let msg = TrackerRadarL10n.format(
                            "tracker_radar.feedback.policy_updated",
                            localeCode: localeCode,
                            spec.level.localizedTitle(localeCode: localeCode),
                            item.host
                        )
                        onShowFeedback(msg, false)
                    }
                } label: {
                    Text(spec.title)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(spec.isActiveExact ? .semibold : .medium)
                        .foregroundStyle(spec.isActiveExact ? tone.fg : palette.inkPrimary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(
                            TrackerRadarStyle.roundedPill(
                                radius: PlumeMetrics.radiusXs,
                                fill: bg,
                                border: border
                            )
                        )
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
                .disabled(!spec.isEnabled)
            }

            if presentation.canRemoveExactPolicy, let onDeleteDomainPolicy {
                let removeHelp = TrackerRadarL10n.string("tracker_radar.action.remove_policy", localeCode: localeCode)
                Button {
                    Task {
                        await onDeleteDomainPolicy(item.host)
                        let msg = TrackerRadarL10n.format(
                            "tracker_radar.feedback.policy_removed",
                            localeCode: localeCode,
                            item.host
                        )
                        onShowFeedback(msg, false)
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)
                        .frame(width: 24, height: 22)
                        .background(
                            TrackerRadarStyle.roundedPill(
                                radius: PlumeMetrics.radiusXs,
                                fill: palette.surfaceSubtle,
                                border: palette.borderSubtle
                            )
                        )
                }
                .buttonStyle(.plain)
                .fixedSize()
                .disabled(isBusy)
                .help(removeHelp)
                .accessibilityLabel(removeHelp)
            }

            if let onQuickOptOut {
                let optOutTitle = TrackerRadarAiL10n.string("tracker_ai.row.quick_optout", localeCode: localeCode)
                let optOutHelp = TrackerRadarAiL10n.string("tracker_ai.row.quick_optout_help", localeCode: localeCode)
                Button {
                    onQuickOptOut(item)
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "envelope.badge.shield.half.filled")
                            .font(.system(size: 10, weight: .semibold))
                        Text(optOutTitle)
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(
                        TrackerRadarStyle.roundedPill(
                            radius: PlumeMetrics.radiusXs,
                            fill: palette.accentAiSoft,
                            border: palette.accentAi.opacity(0.32)
                        )
                    )
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
                .help(optOutHelp)
                .accessibilityLabel(optOutHelp)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// Two-tier vendor rollup card separating primary identity/stats from wrapping category/risk badges
/// and an optional quick AI Opt-Out shortcut matching `TrackerRadarHostRowView`.
struct TrackerRadarVendorRowView: View {
    let vendor: TrackerVendorRollup
    let maxCount: Int
    let localeCode: String
    let onQuickOptOut: ((TrackerVendorRollup) -> Void)?
    let onSelect: () -> Void

    init(
        vendor: TrackerVendorRollup,
        maxCount: Int,
        localeCode: String,
        onQuickOptOut: ((TrackerVendorRollup) -> Void)? = nil,
        onSelect: @escaping () -> Void
    ) {
        self.vendor = vendor
        self.maxCount = maxCount
        self.localeCode = localeCode
        self.onQuickOptOut = onQuickOptOut
        self.onSelect = onSelect
    }

    @Environment(\.plumePalette) private var palette

    var body: some View {
        let fraction = DomainTrustPolicyHelper.barWidthFraction(count: vendor.blockedCount, maxCount: maxCount)
        let catTone = TrackerRadarStyle.categoryTone(vendor.category, palette: palette)
        let riskTone = TrackerRadarStyle.riskTone(vendor.risk, palette: palette)

        VStack(alignment: .leading, spacing: 7) {
            Button(action: onSelect) {
                HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                    Image(systemName: vendor.category.systemImage)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(catTone.fg)
                        .frame(width: 20)

                    Text(vendor.displayVendorName(localeCode: localeCode))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(1)

                    Spacer(minLength: PlumeMetrics.space2)

                    Text(
                        TrackerRadarL10n.format(
                            "tracker_radar.row.vendor_summary",
                            localeCode: localeCode,
                            Int64(vendor.hostCount),
                            Int64(vendor.blockedCount),
                            Int64(vendor.messageCount),
                            vendor.sharePercentText
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .monospacedDigit()
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    TrackerRadarBadgePill(
                        text: vendor.category.localizedTitle(localeCode: localeCode),
                        fg: catTone.fg,
                        bg: catTone.bg
                    )
                    TrackerRadarBadgePill(
                        text: vendor.risk.localizedTitle(localeCode: localeCode),
                        fg: riskTone.fg,
                        bg: riskTone.bg
                    )
                }

                Spacer(minLength: PlumeMetrics.space2)

                if let onQuickOptOut {
                    let optOutTitle = TrackerRadarAiL10n.string("tracker_ai.row.quick_optout", localeCode: localeCode)
                    let optOutHelp = TrackerRadarAiL10n.string("tracker_ai.row.quick_optout_help", localeCode: localeCode)
                    Button {
                        onQuickOptOut(vendor)
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: "envelope.badge.shield.half.filled")
                                .font(.system(size: 10, weight: .semibold))
                            Text(optOutTitle)
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(
                            TrackerRadarStyle.roundedPill(
                                radius: PlumeMetrics.radiusXs,
                                fill: palette.accentAiSoft,
                                border: palette.accentAi.opacity(0.32)
                            )
                        )
                    }
                    .buttonStyle(.plain)
                    .fixedSize(horizontal: true, vertical: false)
                    .help(optOutHelp)
                    .accessibilityLabel(optOutHelp)
                }
            }

            TrackerRadarHitShareBar(fraction: fraction, color: catTone.fg)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            TrackerRadarStyle.roundedPill(
                radius: PlumeMetrics.radiusMd,
                fill: palette.surfaceCard,
                border: palette.borderSubtle
            )
        )
        .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
        .onTapGesture(perform: onSelect)
    }
}
