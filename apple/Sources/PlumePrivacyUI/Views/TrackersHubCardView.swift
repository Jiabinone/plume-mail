import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

package struct TrackersHubCardView: View {
    package let item: TrackerHubItem
    package let localeCode: String
    package let formattedTimestamp: String
    package let copiedTokenId: String?
    package let aiAnnotation: TrackersAiCardAnnotation?
    package let onCopy: (_ value: String, _ tokenId: String) -> Void
    package let onOpenEmail: () -> Void
    package let onToggleDismissal: () -> Void
    package let onOpenAiSupport: (() -> Void)?

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        item: TrackerHubItem,
        localeCode: String,
        formattedTimestamp: String,
        copiedTokenId: String?,
        aiAnnotation: TrackersAiCardAnnotation? = nil,
        onCopy: @escaping (_ value: String, _ tokenId: String) -> Void,
        onOpenEmail: @escaping () -> Void,
        onToggleDismissal: @escaping () -> Void,
        onOpenAiSupport: (() -> Void)? = nil
    ) {
        self.item = item
        self.localeCode = localeCode
        self.formattedTimestamp = formattedTimestamp
        self.copiedTokenId = copiedTokenId
        self.aiAnnotation = aiAnnotation
        self.onCopy = onCopy
        self.onOpenEmail = onOpenEmail
        self.onToggleDismissal = onToggleDismissal
        self.onOpenAiSupport = onOpenAiSupport
    }

    private var presentation: TrackersHubCardPresentation {
        TrackersHubCardPresentation(item: item, localeCode: localeCode)
    }

    private var accent: Color {
        switch item.entity {
        case .bill(let bill):
            bill.status == .paid
                ? palette.accentSuccess
                : (bill.status == .due ? palette.accentWarning : palette.accentPrimary)
        case .parcel(let parcel):
            parcel.status == .delivered ? palette.accentSuccess : palette.accentOtp
        case .travel:
            palette.accentPrimary
        }
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
            elevation: .card,
            accentBarColor: accent,
            tint: item.isDismissed ? nil : accent
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow
                mainDetails
                if let aiAnnotation {
                    aiAnnotationStrip(aiAnnotation)
                }
                footerRow
            }
            .opacity(item.isDismissed ? 0.68 : 1.0)
        }
    }

    // MARK: - Header Row

    private var headerRow: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
                ForEach(presentation.badges) { badge in
                    badgePill(badge)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(formattedTimestamp)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.top, 1)
        }
    }

    private func badgePill(_ badge: TrackersHubBadgeDescriptor) -> some View {
        let style = badgeStyle(for: badge)
        return HStack(spacing: 4.5) {
            if let systemImage = badge.systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(badge.title)
                .font(.system(size: 10.5, weight: badge.tone == .neutral ? .medium : .semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(style.foreground)
        .padding(.horizontal, 7.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(style.background))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func badgeStyle(for badge: TrackersHubBadgeDescriptor) -> (foreground: Color, background: Color) {
        switch badge.tone {
        case .entityAccent:
            return (accent, accent.opacity(palette.isDark ? 0.20 : 0.12))
        case .success:
            return (palette.accentSuccess, palette.accentSuccessSoft)
        case .warning:
            return (palette.accentWarning, palette.accentWarningSoft)
        case .otp:
            return (palette.accentOtp, palette.accentOtpSoft)
        case .neutral:
            let fg = (item.isDismissed && badge.id == "hidden") ? palette.inkSecondary : palette.inkTertiary
            return (fg, palette.surfaceSubtle)
        }
    }

    // MARK: - Main Details

    @ViewBuilder
    private var mainDetails: some View {
        switch item.entity {
        case .parcel(let parcel):
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    let carrierTitle = StructuredEntityL10n.carrierName(parcel.carrier, localeCode: localeCode)
                    Text(carrierTitle)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(carrierTitle)

                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
                        Text(StructuredEntityL10n.string(.parcelTrackingNumber, localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)

                        Text(parcel.trackingNumber)
                            .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                            .help(parcel.trackingNumber)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let eta = parcel.etaText {
                    let etaText = "\(StructuredEntityL10n.string(.parcelEta, localeCode: localeCode)): \(eta)"
                    Text(etaText)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }

        case .travel(let travel):
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(travel.code)
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .textSelection(.enabled)

                        if let route = travel.route {
                            Text(route)
                                .plumeFont(PlumeTypography.cardTitle)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .help(route)
                        }
                    }

                    if let pnr = travel.pnr {
                        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
                            Text(StructuredEntityL10n.string(.travelPnr, localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)

                            Text(pnr)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .textSelection(.enabled)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let departure = travel.departureText {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.inkTertiary)
                        Text(departure)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
            }

        case .bill(let bill):
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bill.merchant)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(bill.merchant)

                    if bill.invoiceNumber != nil || bill.dateText != nil {
                        PlumeFlowLayout(horizontalSpacing: 10, verticalSpacing: 4) {
                            if let invoice = bill.invoiceNumber {
                                let invoiceLabel = "\(StructuredEntityL10n.string(.billInvoiceNumber, localeCode: localeCode)) \(invoice)"
                                Text(invoiceLabel)
                                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .textSelection(.enabled)
                            }

                            if let dateText = bill.dateText {
                                Text(dateText)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkTertiary)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(bill.formattedAmount)
                    .font(.system(size: 16, weight: .bold).monospacedDigit())
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .textSelection(.enabled)
            }
        }
    }

    // MARK: - Responsive Footer Row

    private var footerRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PlumeMetrics.space2) {
                sourceSummaryView(allowTruncation: false)
                Spacer(minLength: PlumeMetrics.space2)
                actionCluster
            }

            VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
                sourceSummaryView(allowTruncation: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: PlumeMetrics.space2) {
                    Spacer(minLength: 0)
                    actionCluster
                }
            }
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private func sourceSummaryView(allowTruncation: Bool) -> some View {
        let summary = presentation.sourceSummary
        HStack(spacing: 5) {
            Image(systemName: "envelope")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.inkTertiary)

            if !summary.senderName.isEmpty && !summary.subject.isEmpty {
                Text(summary.senderName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: !allowTruncation, vertical: false)
                Text("·")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: true, vertical: false)
                Text(summary.subject)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: !allowTruncation, vertical: false)
            } else {
                Text(summary.inlineText)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: !allowTruncation, vertical: false)
            }
        }
        .help(summary.tooltipText)
        .accessibilityLabel(summary.tooltipText)
    }

    private var actionCluster: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(presentation.copyActions) { action in
                copyButton(action)
            }

            if let onOpenAiSupport {
                Button(action: onOpenAiSupport) {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10, weight: .semibold))
                        Text(TrackersAiConciergeL10n.string("trackers_ai.card.ai_support", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 4)
                    .background(
                        trackersHubRoundedPill(
                            fill: palette.accentAiSoft,
                            border: palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24)
                        )
                    )
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .help(TrackersAiConciergeL10n.string("trackers_ai.card.ai_support_help", localeCode: localeCode))
            }

            Button(action: onOpenEmail) {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.right.square")
                        .font(.system(size: 10.5, weight: .medium))
                    Text(presentation.openEmailLabel)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 8.5)
                .padding(.vertical, 4)
                .background(trackersHubRoundedPill(fill: palette.surfaceSubtle, border: palette.borderSubtle))
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()

            PlumeIconButton(
                systemImage: item.isDismissed ? "arrow.uturn.backward" : "eye.slash",
                size: 24,
                iconSize: 10.5,
                helpText: presentation.toggleVisibilityLabel,
                accessibilityLabelText: presentation.toggleVisibilityLabel,
                action: onToggleDismissal
            )
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private func aiAnnotationStrip(_ annotation: TrackersAiCardAnnotation) -> some View {
        let tint: Color = switch annotation.severity {
        case .urgent: palette.accentDanger
        case .attention: palette.accentWarning
        case .ok: palette.accentAi
        }
        let softBg: Color = switch annotation.severity {
        case .urgent: palette.accentDangerSoft
        case .attention: palette.accentWarningSoft
        case .ok: palette.accentAiSoft
        }

        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if !annotation.sourceLanguageLabel.isEmpty {
                        Text(annotation.sourceLanguageLabel)
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(tint)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(palette.surfaceCard))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    Text(annotation.translatedSummary)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let hint = annotation.actionHint, !hint.isEmpty {
                    Text(hint)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5.5)
        .background(
            trackersHubRoundedPill(
                radius: PlumeMetrics.radiusSm,
                fill: softBg.opacity(palette.isDark ? 0.85 : 0.72),
                border: tint.opacity(palette.isDark ? 0.28 : 0.18)
            )
        )
    }

    private func copyButton(_ action: TrackersHubCopyActionDescriptor) -> some View {
        let isCopied = copiedTokenId == action.tokenId
        let displayLabel = isCopied
            ? TrackersHubL10n.string("trackers.action.copied", localeCode: localeCode)
            : action.label

        return Button {
            onCopy(action.value, action.tokenId)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10, weight: .semibold))
                Text(displayLabel)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(isCopied ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 4)
            .background(
                trackersHubRoundedPill(
                    fill: isCopied ? palette.accentSuccess : palette.surfaceSubtle,
                    border: isCopied ? palette.accentSuccess : palette.borderSubtle
                )
            )
            .fixedSize(horizontal: true, vertical: false)
            .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: isCopied)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .help("\(displayLabel): \(action.value)")
    }
}
