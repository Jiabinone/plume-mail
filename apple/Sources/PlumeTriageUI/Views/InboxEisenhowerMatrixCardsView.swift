import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Quadrant container card inside the 2x2 Eisenhower Matrix Studio.
struct InboxEisenhowerMatrixQuadrantCard: View {
    let quadrant: EisenhowerQuadrant
    let items: [EisenhowerMatrixItem]
    let estimatedMinutes: Int
    let localeCode: String
    let isBatchBusy: Bool
    let onBatchAction: (() -> Void)?
    let onOpenEmail: (EisenhowerMatrixItem) -> Void
    let onDraftReply: (EisenhowerMatrixItem) -> Void
    let onCopyStarter: (EisenhowerMatrixItem) -> Void
    let onMoveQuadrant: (EisenhowerMatrixItem, EisenhowerQuadrant) -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        InboxEisenhowerMatrixL10n.string(key, localeCode: localeCode)
    }

    private var accentColor: Color {
        switch quadrant {
        case .doNow: palette.accentDanger
        case .schedule: palette.accentPrimary
        case .quickDelegate: palette.accentWarning
        case .lowPrioritySweep: palette.inkTertiary
        }
    }

    private var softColor: Color {
        switch quadrant {
        case .doNow: palette.accentDangerSoft
        case .schedule: palette.accentPrimarySoft
        case .quickDelegate: palette.accentWarningSoft
        case .lowPrioritySweep: palette.surfaceSubtle
        }
    }

    private var batchActionMeta: (title: String, icon: String, tint: Color?)? {
        guard !items.isEmpty else { return nil }
        switch quadrant {
        case .doNow:
            return (t("matrix.batch.copy_q1"), "doc.on.doc", nil)
        case .schedule:
            return (t("matrix.batch.snooze_q2"), "moon.zzz.fill", palette.accentPrimary)
        case .quickDelegate:
            return nil
        case .lowPrioritySweep:
            return (t("matrix.batch.archive_q4"), "archivebox.fill", palette.accentDanger)
        }
    }

    var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: quadrant == .doNow ? .card : .flat,
            accentBarColor: accentColor
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                quadrantHeader
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                quadrantContent
            }
        }
    }

    private var quadrantHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: quadrant.sfSymbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text(quadrant.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Spacer(minLength: 6)

                Text(
                    InboxEisenhowerMatrixL10n.format(
                        "matrix.quadrant.stats",
                        localeCode: localeCode,
                        Int64(items.count),
                        Int64(estimatedMinutes)
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(accentColor)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(softColor))
                .fixedSize()
            }

            HStack(spacing: 8) {
                Text(quadrant.localizedSubtitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let meta = batchActionMeta, let onBatchAction {
                    PlumeSubtlePillButton(
                        title: meta.title,
                        systemImage: meta.icon,
                        prominentTint: meta.tint,
                        horizontalPadding: 8,
                        isLoading: isBatchBusy,
                        isDisabled: isBatchBusy,
                        action: onBatchAction
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var quadrantContent: some View {
        if items.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: quadrant.sfSymbol)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(palette.inkTertiary.opacity(0.65))
                Text(t("matrix.quadrant.empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }
            .frame(maxWidth: .infinity, minHeight: 140)
        } else {
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    ForEach(items) { item in
                        InboxEisenhowerMatrixItemCard(
                            item: item,
                            localeCode: localeCode,
                            accentColor: accentColor,
                            onOpenEmail: { onOpenEmail(item) },
                            onDraftReply: { onDraftReply(item) },
                            onCopyStarter: { onCopyStarter(item) },
                            onMoveQuadrant: { target in onMoveQuadrant(item, target) }
                        )
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(minHeight: 180, maxHeight: 245)
        }
    }
}

/// Compact bilingual decision card representing one triaged email inside a quadrant.
struct InboxEisenhowerMatrixItemCard: View {
    let item: EisenhowerMatrixItem
    let localeCode: String
    let accentColor: Color
    let onOpenEmail: () -> Void
    let onDraftReply: () -> Void
    let onCopyStarter: () -> Void
    let onMoveQuadrant: (EisenhowerQuadrant) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    private func t(_ key: String) -> String {
        InboxEisenhowerMatrixL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            badgesRow
            subjectAndSenderSection
            Text(item.reason(for: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            actionBar
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(isHovered ? palette.surfaceHover : palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(
                    isHovered ? accentColor.opacity(0.35) : palette.borderSubtle,
                    lineWidth: 1
                )
        )
        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
    }

    private var badgesRow: some View {
        HStack(spacing: 5) {
            badgePill(item.detectedLanguage, fg: palette.accentAi, bg: palette.accentAiSoft)

            if item.isVip {
                badgePill(t("matrix.card.vip"), fg: palette.accentStar, bg: palette.accentStarSoft)
            }

            if item.hasDeadlineSignal {
                badgePill(t("matrix.card.deadline"), fg: palette.accentDanger, bg: palette.accentDangerSoft)
            } else if item.isUnread {
                badgePill(t("matrix.card.unread"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }

            Spacer(minLength: 4)

            HStack(spacing: 3) {
                Image(systemName: item.effort.sfSymbol)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(item.effort.localizedLabel(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(palette.surfaceCard))

            Text(
                "\(InboxEisenhowerMatrixL10n.format("matrix.card.urgency_label", localeCode: localeCode, Int64(item.urgencyScore))) · \(InboxEisenhowerMatrixL10n.format("matrix.card.importance_label", localeCode: localeCode, Int64(item.importanceScore)))"
            )
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkTertiary)
        }
    }

    private var subjectAndSenderSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.senderName)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)

            Text(item.originalSubject)
                .plumeFont(item.isUnread ? PlumeTypography.rowSubjectUnread : PlumeTypography.rowSubjectRead)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)

            if let translated = item.translatedSubject, !translated.isEmpty {
                Text(translated)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentAi)
                    .lineLimit(2)
            }
        }
    }

    private var actionBar: some View {
        HStack(spacing: 6) {
            Button(action: onOpenEmail) {
                Label(t("matrix.card.open_email"), systemImage: "arrow.up.right.square")
            }
            .buttonStyle(CompactCardActionButtonStyle())

            if item.quadrant != .lowPrioritySweep {
                Button(action: onDraftReply) {
                    Label(t("matrix.card.draft_reply"), systemImage: "square.and.pencil")
                }
                .buttonStyle(CompactCardActionButtonStyle(tinted: palette.accentPrimary))
            }

            if item.suggestedReplyStarter != nil {
                Button(action: onCopyStarter) {
                    Label(t("matrix.card.copy_starter"), systemImage: "doc.on.doc")
                }
                .buttonStyle(CompactCardActionButtonStyle())
            }

            Spacer(minLength: 4)

            Menu {
                ForEach(EisenhowerQuadrant.allCases) { target in
                    if target != item.quadrant {
                        Button {
                            onMoveQuadrant(target)
                        } label: {
                            Label(target.localizedTitle(localeCode: localeCode), systemImage: target.sfSymbol)
                        }
                    }
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10, weight: .medium))
                    Text(t("matrix.card.move_to"))
                        .plumeFont(PlumeTypography.timestamp)
                }
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 1.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg))
            .fixedSize()
    }
}

private struct CompactCardActionButtonStyle: ButtonStyle {
    var tinted: Color? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let fg = tinted ?? palette.inkPrimary
        let bg = tinted != nil ? palette.accentPrimarySoft : palette.surfaceCard
        let border = tinted?.opacity(0.28) ?? palette.borderSubtle

        configuration.label
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(border, lineWidth: 1))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .lineLimit(1)
            .fixedSize()
    }
}
