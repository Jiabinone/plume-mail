import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

package extension StarredPinboardBucket {
    func tintColor(in palette: PlumePalette) -> Color {
        switch self {
        case .actionNeeded: palette.accentDanger
        case .awaitingReply: palette.accentWarning
        case .referenceVault: palette.accentPrimary
        case .resolvedUnstar: palette.accentSuccess
        }
    }

    func softFill(in palette: PlumePalette) -> Color {
        switch self {
        case .actionNeeded: palette.accentDangerSoft
        case .awaitingReply: palette.accentWarningSoft
        case .referenceVault: palette.accentPrimarySoft
        case .resolvedUnstar: palette.accentSuccessSoft
        }
    }
}

package extension StarredSourceLanguage {
    func pillTint(in palette: PlumePalette) -> Color {
        switch self {
        case .en: palette.accentOtp
        case .zhHans: palette.accentPrimary
        case .ja: palette.accentAi
        case .ko: palette.accentStar
        case .de: palette.accentWarning
        case .fr: palette.accentSuccess
        case .es: palette.accentDanger
        case .other: palette.inkSecondary
        }
    }
}

/// Executive briefing card + proportional bucket distribution bar for the Starred Pinboard Studio.
package struct StarredPinboardExecutiveCardView: View {
    package let report: StarredPinboardReviewReport
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(report: StarredPinboardReviewReport, localeCode: String) {
        self.report = report
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        StarredPinboardAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = StarredPinboardAiL10n.resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en_US")
        return String(format: l(key), locale: locale, arguments: args)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 13, bottom: 11, trailing: 13),
            elevation: .flat,
            accentBarColor: palette.accentAi,
            borderColor: palette.borderSubtle
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Text(report.headline)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)

                    Spacer(minLength: 6)

                    sourceBadge
                }

                Text(report.executiveSummary)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !report.items.isEmpty {
                    proportionBar
                }
            }
        }
    }

    @ViewBuilder
    private var sourceBadge: some View {
        if report.isDemoFallback {
            badgePill(l("starred.ai.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
        } else if report.fromCache {
            badgePill(l("starred.ai.badge.cached"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        } else if report.latencyMs > 0 {
            badgePill(
                lf("starred.ai.badge.live", Int64(report.latencyMs)),
                fg: palette.accentSuccess,
                bg: palette.accentSuccessSoft
            )
        }
    }

    private var proportionBar: some View {
        let total = max(1, report.items.count)
        let activeBuckets = StarredPinboardBucket.allCases.filter { report.count(for: $0) > 0 }

        return VStack(alignment: .leading, spacing: 5) {
            GeometryReader { geo in
                let spacing: CGFloat = 2
                let usable = max(1, geo.size.width - spacing * CGFloat(max(0, activeBuckets.count - 1)))
                HStack(spacing: spacing) {
                    ForEach(activeBuckets) { bucket in
                        let fraction = CGFloat(report.count(for: bucket)) / CGFloat(total)
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(bucket.tintColor(in: palette))
                            .frame(width: max(6, usable * fraction), height: 6)
                    }
                }
                .frame(width: geo.size.width, height: 6, alignment: .leading)
                .clipShape(Capsule())
            }
            .frame(height: 6)

            HStack(spacing: PlumeMetrics.space3) {
                ForEach(activeBuckets) { bucket in
                    HStack(spacing: 4) {
                        Circle()
                            .fill(bucket.tintColor(in: palette))
                            .frame(width: 6, height: 6)
                        Text("\(bucket.localizedTitle(localeCode: localeCode)) \(report.count(for: bucket))")
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
                Spacer()
            }
        }
        .padding(.top, 2)
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }
}

/// Filter pill bar with bucket counts and quick "Select All Resolved" helpers.
package struct StarredPinboardBucketFilterBar: View {
    package let report: StarredPinboardReviewReport
    @Binding package var selectedBucket: StarredPinboardBucket?
    @Binding package var selectedUnstarIds: Set<String>
    package let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        report: StarredPinboardReviewReport,
        selectedBucket: Binding<StarredPinboardBucket?>,
        selectedUnstarIds: Binding<Set<String>>,
        localeCode: String
    ) {
        self.report = report
        self._selectedBucket = selectedBucket
        self._selectedUnstarIds = selectedUnstarIds
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        StarredPinboardAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = StarredPinboardAiL10n.resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en_US")
        return String(format: l(key), locale: locale, arguments: args)
    }

    package var body: some View {
        let resolvedIds = report.resolvedUnstarIds

        HStack(spacing: PlumeMetrics.space2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    bucketChip(
                        title: l("starred.ai.bucket.all"),
                        count: report.items.count,
                        tint: palette.inkPrimary,
                        isSelected: selectedBucket == nil
                    ) {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            selectedBucket = nil
                        }
                    }

                    ForEach(StarredPinboardBucket.allCases) { bucket in
                        let count = report.count(for: bucket)
                        bucketChip(
                            title: bucket.localizedTitle(localeCode: localeCode),
                            count: count,
                            tint: bucket.tintColor(in: palette),
                            isSelected: selectedBucket == bucket
                        ) {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                selectedBucket = bucket
                            }
                        }
                    }
                }
            }

            if !resolvedIds.isEmpty {
                let allResolvedSelected = Set(resolvedIds).isSubset(of: selectedUnstarIds)
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        if allResolvedSelected {
                            selectedUnstarIds.subtract(resolvedIds)
                        } else {
                            selectedUnstarIds.formUnion(resolvedIds)
                        }
                    }
                } label: {
                    Text(
                        allResolvedSelected
                            ? l("starred.ai.selection.clear")
                            : lf("starred.ai.selection.select_all_resolved", Int64(resolvedIds.count))
                    )
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentSuccess)
                }
                .buttonStyle(.borderless)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private func bucketChip(
        title: String,
        count: Int,
        tint: Color,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                Text("\(count)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? tint : palette.inkTertiary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(isSelected ? tint.opacity(palette.isDark ? 0.16 : 0.10) : palette.surfaceSubtle)
            )
            .overlay(
                Capsule().strokeBorder(
                    isSelected ? tint.opacity(palette.isDark ? 0.42 : 0.28) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// Interactive card for a single starred email inside the Bilingual Review Studio.
package struct StarredPinboardItemCardView: View {
    package let item: StarredPinboardItemReview
    package let isSelectedForUnstar: Bool
    package let localeCode: String
    package let onToggleUnstar: () -> Void
    package let onJumpToMessage: () -> Void
    package let onDraftFollowUp: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        item: StarredPinboardItemReview,
        isSelectedForUnstar: Bool,
        localeCode: String,
        onToggleUnstar: @escaping () -> Void,
        onJumpToMessage: @escaping () -> Void,
        onDraftFollowUp: @escaping () -> Void
    ) {
        self.item = item
        self.isSelectedForUnstar = isSelectedForUnstar
        self.localeCode = localeCode
        self.onToggleUnstar = onToggleUnstar
        self.onJumpToMessage = onJumpToMessage
        self.onDraftFollowUp = onDraftFollowUp
    }

    private func l(_ key: String) -> String {
        StarredPinboardAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = StarredPinboardAiL10n.resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en_US")
        return String(format: l(key), locale: locale, arguments: args)
    }

    package var body: some View {
        let bucketColor = item.bucket.tintColor(in: palette)
        let langColor = item.sourceLanguage.pillTint(in: palette)

        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            // Top metadata row
            HStack(spacing: 6) {
                if item.bucket == .resolvedUnstar {
                    Button(action: onToggleUnstar) {
                        HStack(spacing: 4) {
                            Image(systemName: isSelectedForUnstar ? "checkmark.square.fill" : "square")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(isSelectedForUnstar ? palette.accentSuccess : palette.inkTertiary)
                        }
                    }
                    .buttonStyle(.borderless)
                    .help(l(isSelectedForUnstar ? "starred.ai.card.unstar_selected" : "starred.ai.card.unstar_select"))
                }

                tagPill(
                    item.sourceLanguage.badgeCode,
                    fg: langColor,
                    bg: langColor.opacity(palette.isDark ? 0.20 : 0.12),
                    isMonospaced: true
                )

                tagPill(
                    item.bucket.localizedTitle(localeCode: localeCode),
                    fg: bucketColor,
                    bg: item.bucket.softFill(in: palette)
                )

                stalenessPill

                Spacer(minLength: 4)

                Text(item.counterpartyName)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)

                Text("·")
                    .foregroundStyle(palette.inkTertiary)

                Text(item.ageDays == 0 ? l("starred.ai.card.today") : lf("starred.ai.card.age_days", Int64(item.ageDays)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(item.stalenessTier == .staleOver14d ? palette.accentWarning : palette.inkTertiary)
            }

            // Bilingual subject + takeaway
            VStack(alignment: .leading, spacing: 3) {
                Text(item.translatedSubject)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(2)

                if item.translatedSubject.caseInsensitiveCompare(item.originalSubject) != .orderedSame {
                    Text(lf("starred.ai.card.original_subject", item.originalSubject))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }

                Text(item.takeaway)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }

            // Next step or unstar rationale callout
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: item.bucket == .resolvedUnstar ? "sparkles" : "arrow.turn.down.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(bucketColor)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(l("starred.ai.card.next_step")): \(item.nextStep)")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                    if let reason = item.unstarReason, !reason.isEmpty {
                        Text(reason)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentSuccess)
                    }
                }
                Spacer(minLength: 4)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

            // Real action row
            HStack(spacing: PlumeMetrics.space2) {
                if item.bucket == .resolvedUnstar {
                    Button(action: onToggleUnstar) {
                        Text(l(isSelectedForUnstar ? "starred.ai.card.unstar_selected" : "starred.ai.card.unstar_select"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(isSelectedForUnstar ? palette.accentSuccess : palette.inkSecondary)
                    }
                    .buttonStyle(.borderless)
                }

                Spacer(minLength: 4)

                PlumeSubtlePillButton(
                    title: l("starred.ai.card.jump"),
                    systemImage: "arrow.right.circle",
                    horizontalPadding: 9,
                    action: onJumpToMessage
                )

                PlumeSubtlePillButton(
                    title: lf("starred.ai.card.reply_draft", item.followUpLanguage.nativeName),
                    systemImage: "square.and.pencil",
                    prominentTint: item.bucket == .actionNeeded ? palette.accentPrimary : nil,
                    horizontalPadding: 10,
                    action: onDraftFollowUp
                )
            }
        }
        .padding(PlumeMetrics.space3)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(isSelectedForUnstar && item.bucket == .resolvedUnstar ? palette.surfaceSelection : palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(
                    isSelectedForUnstar && item.bucket == .resolvedUnstar
                        ? palette.accentSuccess.opacity(palette.isDark ? 0.45 : 0.35)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
        )
    }

    private var stalenessPill: some View {
        let fg: Color = switch item.stalenessTier {
        case .fresh: palette.inkSecondary
        case .aging: palette.accentPrimary
        case .staleOver14d: palette.accentWarning
        }
        let bg: Color = switch item.stalenessTier {
        case .fresh: palette.surfaceSubtle
        case .aging: palette.accentPrimarySoft
        case .staleOver14d: palette.accentWarningSoft
        }
        let label = item.stalenessTier == .staleOver14d
            ? "\(item.stalenessTier.localizedTitle(localeCode: localeCode)) · \(item.urgencyLabel)"
            : item.urgencyLabel
        return tagPill(label, fg: fg, bg: bg)
    }

    private func tagPill(_ text: String, fg: Color, bg: Color, isMonospaced: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: isMonospaced ? .monospaced : .default))
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }
}
