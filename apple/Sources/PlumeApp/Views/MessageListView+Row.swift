import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import PlumeTriageUI
import SwiftUI

// MARK: - Editorial Message Row

struct MessageRowView: View {
    let message: MessageSummary
    let isSelected: Bool
    let isBulkSelecting: Bool
    let isLastInSection: Bool
    let density: ListDensity
    let accountColor: Color
    let showAccountBar: Bool
    let isInTrashOrArchive: Bool
    let isInTrash: Bool
    let localeCode: String
    let isOtpView: Bool
    let isOutgoingView: Bool
    let onCopyOtp: (String) -> Void
    let onArchiveOrRestore: () -> Void
    let onDelete: () -> Void
    let onToggleStar: () -> Void
    let onToggleRead: () -> Void

    @Environment(\.otpListClock) private var otpListClock
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var isHovered: Bool = false
    @State private var otpCopied: Bool = false
    @State private var otpResetTask: Task<Void, Never>? = nil

    private var verticalPadding: CGFloat {
        density == .compact
            ? PlumeMetrics.rowVerticalPaddingCompact
            : PlumeMetrics.rowVerticalPaddingComfortable
    }

    private var snippetLineLimit: Int {
        density == .compact ? 1 : 2
    }

    private var contentSpacing: CGFloat {
        density == .compact ? 2.5 : 4
    }

    private var showHoverRail: Bool {
        isHovered && !isBulkSelecting
    }

    private var hasBadges: Bool {
        message.otpCode != nil
            || message.needsReply
            || message.snoozeUntilTs != nil
            || message.followUpAtTs != nil
            || message.category != .primary
    }

    private var hoverRailReservedWidth: CGFloat {
        110
    }

    var body: some View {
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let readingContext = MessageRowReadingContext(message: message, localeCode: localeCode)
        let translationController = InboxListTranslationController.shared
        let rowTranslation = translationController.displayTranslation(for: message)
        let translationDisplayMode = translationController.displayMode
        let translatedSubject = rowTranslation?.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let translatedSnippet = rowTranslation?.translatedSnippet.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasActiveTranslation = rowTranslation != nil && (!translatedSubject.isEmpty || !translatedSnippet.isEmpty)
        let displaySubject = (hasActiveTranslation && !translatedSubject.isEmpty) ? translatedSubject : readingContext.subject
        let displaySnippet = (hasActiveTranslation && !translatedSnippet.isEmpty) ? translatedSnippet : message.snippet
        let hasDistinctOriginalSubject = hasActiveTranslation
            && !translatedSubject.isEmpty
            && translatedSubject.caseInsensitiveCompare(readingContext.subject) != .orderedSame
        let subjectTooltip = hasDistinctOriginalSubject
            ? readingContext.absoluteTime + "\n" + displaySubject + "\n"
                + ListTranslationL10n.format("list_translation.row.original_label", localeCode: localeCode, readingContext.subject)
            : readingContext.tooltip
        let subjectAccessibilityText = hasDistinctOriginalSubject
            ? displaySubject + " · " + readingContext.subject + " · " + readingContext.absoluteTime
            : readingContext.accessibilityText
        let metadataPresentation = MessageRowMetadataPresentation.make(labels: message.labels)
        let correspondent = MessageRowCorrespondent.presentation(
            for: message,
            isOutgoingView: isOutgoingView,
            localeCode: localeCode
        )

        HStack(alignment: .top, spacing: 8) {
            // Unread indicator dot
            Circle()
                .fill(message.isRead ? Color.clear : palette.accentPrimary)
                .frame(width: 7, height: 7)
                .padding(.top, 5)

            // 3-step editorial typography stack
            VStack(alignment: .leading, spacing: contentSpacing) {
                HStack(alignment: .center, spacing: 5) {
                    if message.isVip && !correspondent.isRecipient {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.accentStar)
                    }
                    HStack(spacing: 4) {
                        Text(correspondent.primaryLabel)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        if let overflowLabel = correspondent.overflowLabel {
                            Text(overflowLabel)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .plumeFont(message.isRead ? PlumeTypography.rowSenderRead : PlumeTypography.rowSenderUnread)
                    .foregroundStyle(message.isRead ? palette.inkSecondary : palette.inkPrimary)
                    .accessibilityRepresentation {
                        Text(verbatim: correspondent.accessibilityLabel)
                    }
                    .help(Text(verbatim: correspondent.accessibilityLabel))

                    Spacer(minLength: 6)

                    if showHoverRail {
                        Color.clear
                            .frame(width: hoverRailReservedWidth, height: 1)
                    } else {
                        HStack(spacing: 5) {
                            if message.isMuted {
                                Image(systemName: "bell.slash.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(palette.inkTertiary)
                            }
                            if message.isPinned {
                                Image(systemName: "pin.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(palette.accentPrimary)
                            }
                            if message.hasAttachments {
                                Image(systemName: "paperclip")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(palette.inkTertiary)
                            }
                            if message.isStarred {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(palette.accentStar)
                            }
                            Text(relativeTimeString(for: message.date, localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                                .fixedSize(horizontal: true, vertical: false)
                                .accessibilityHidden(true)
                        }
                    }
                }

                HStack(alignment: .center, spacing: 5) {
                    Text(verbatim: displaySubject)
                        .plumeFont(message.isRead ? PlumeTypography.rowSubjectRead : PlumeTypography.rowSubjectUnread)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if hasActiveTranslation {
                        Text(ListTranslationL10n.string("list_translation.badge.short", localeCode: localeCode))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                            .fixedSize(horizontal: true, vertical: false)
                            .accessibilityHidden(true)
                    }
                }
                // 主题左侧始终可悬停，动作栏替换相对时间时仍能核对日期。
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                // macOS 的合并元素会丢失单独设置的值，用原生文本同时读出完整主题和时间。
                .accessibilityRepresentation {
                    Text(verbatim: subjectAccessibilityText)
                }
                .help(Text(verbatim: subjectTooltip))
                .padding(.trailing, showHoverRail ? hoverRailReservedWidth : 0)

                if translationDisplayMode == .bilingual && hasDistinctOriginalSubject {
                    Text(verbatim: readingContext.subject)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.trailing, showHoverRail && density == .compact ? hoverRailReservedWidth : 0)
                }

                if OtpListPreview.shouldShow(
                    snippet: message.snippet,
                    otpCode: message.otpCode,
                    isOtpView: isOtpView
                ) {
                    Text(displaySnippet)
                        .plumeFont(PlumeTypography.rowSnippet)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(snippetLineLimit)
                        .truncationMode(.tail)
                }

                if hasBadges || !message.labels.isEmpty {
                    PlumeFlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                        if let code = message.otpCode {
                            otpPill(code: code)
                        }

                        if message.category != .primary {
                            categoryMicroBadge(for: message.category)
                        }

                        if message.needsReply {
                            Text(L10n.string("badge.needs_reply", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.accentPrimarySoft))
                                .lineLimit(1)
                        }

                        if let snoozeTs = message.snoozeUntilTs {
                            let label = ReminderTimeFormatter.compactLabel(
                                until: Date(timeIntervalSince1970: TimeInterval(snoozeTs)),
                                localeCode: localeCode
                            )
                            HStack(spacing: 3) {
                                Image(systemName: "clock")
                                    .font(.system(size: 9.5, weight: .medium))
                                Text(label)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                            }
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentAiSoft))
                            .lineLimit(1)
                            .help(L10n.string("badge.snoozed", localeCode: localeCode))
                        }

                        if let followUpTs = message.followUpAtTs {
                            let label = ReminderTimeFormatter.compactLabel(
                                until: Date(timeIntervalSince1970: TimeInterval(followUpTs)),
                                localeCode: localeCode
                            )
                            HStack(spacing: 3) {
                                Image(systemName: "bell.badge")
                                    .font(.system(size: 9.5, weight: .medium))
                                Text(label)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                            }
                            .foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentWarningSoft))
                            .lineLimit(1)
                            .help(L10n.string("badge.follow_up", localeCode: localeCode))
                        }

                        ForEach(metadataPresentation.visibleLabels) { label in
                            MailLabelPillView(label: label, compact: true)
                        }
                        if metadataPresentation.overflowCount > 0 {
                            Text(
                                L10n.format(
                                    "labels.overflow_count",
                                    localeCode: localeCode,
                                    Int64(metadataPresentation.overflowCount)
                                )
                            )
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.surfaceSubtle))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .padding(.top, density == .compact ? 1 : 2.5)
                }
            }
        }
        .padding(.leading, showAccountBar ? 11 : 8)
        .padding(.trailing, 10)
        .padding(.vertical, verticalPadding)
        .overlay(alignment: .leading) {
            if showAccountBar {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(accountColor.opacity(palette.isDark ? 0.88 : 0.80))
                    .frame(width: 2.5)
                    .padding(.vertical, max(5, verticalPadding - 1))
                    .padding(.leading, 4)
            }
        }
        .background {
            if isSelected {
                rowShape.fill(palette.surfaceSelection)
            } else {
                rowShape
                    .fill(isHovered ? palette.surfaceHover : Color.clear)
                    .animation(
                        PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion),
                        value: isHovered
                    )
            }
        }
        .overlay {
            if isSelected {
                rowShape.strokeBorder(
                    palette.isDark || palette.increasedContrast
                        ? palette.surfaceSelectionBorder
                        : palette.accentPrimary.opacity(0.18),
                    lineWidth: 1
                )
            }
        }
        .overlay(alignment: .bottom) {
            if !isSelected && !isHovered && !isLastInSection {
                Rectangle()
                    .fill(palette.borderSubtle.opacity(0.75))
                    .frame(height: 1)
                    .padding(.leading, showAccountBar ? 26 : 23)
                    .padding(.trailing, 10)
            }
        }
        .overlay(alignment: .topTrailing) {
            hoverActionRail
                .padding(.top, max(4, verticalPadding - 3))
                .padding(.trailing, 7)
                .opacity(showHoverRail ? 1 : 0)
                .allowsHitTesting(showHoverRail)
                .animation(
                    PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion),
                    value: showHoverRail
                )
        }
        .contentShape(rowShape)
        .onHover { hovering in
            isHovered = hovering
        }
        .onDisappear {
            otpResetTask?.cancel()
            otpResetTask = nil
        }
    }

    // MARK: - Frosted Hover Quick-Action Rail

    private var hoverActionRail: some View {
        HStack(spacing: 2) {
            PlumeIconButton(
                systemImage: isInTrashOrArchive ? "tray.and.arrow.down" : "archivebox",
                size: 22,
                iconSize: 11,
                helpText: L10n.string(
                    isInTrashOrArchive ? "action.move_to_inbox" : "action.archive",
                    localeCode: localeCode
                ),
                action: onArchiveOrRestore
            )

            PlumeIconButton(
                systemImage: "trash",
                isDestructive: true,
                size: 22,
                iconSize: 11,
                helpText: L10n.string(
                    isInTrash ? "action.delete_permanently" : "action.delete",
                    localeCode: localeCode
                ),
                action: onDelete
            )

            PlumeIconButton(
                systemImage: message.isStarred ? "star.fill" : "star",
                isActive: message.isStarred,
                activeTint: palette.accentStar,
                size: 22,
                iconSize: 11,
                helpText: L10n.string(
                    message.isStarred ? "action.remove_star" : "action.star",
                    localeCode: localeCode
                ),
                action: onToggleStar
            )

            PlumeIconButton(
                systemImage: message.isRead ? "envelope.badge" : "envelope.open",
                size: 22,
                iconSize: 11,
                helpText: L10n.string(
                    message.isRead ? "action.mark_unread" : "action.mark_read",
                    localeCode: localeCode
                ),
                action: onToggleRead
            )
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background {
            ZStack {
                if reduceTransparency {
                    Capsule().fill(palette.surfaceFloating)
                } else {
                    Capsule().fill(.ultraThinMaterial)
                    Capsule().fill(palette.surfaceFloating.opacity(palette.isDark ? 0.78 : 0.82))
                }
            }
        }
        .clipShape(Capsule())
        .overlay {
            if palette.isDark {
                Capsule().strokeBorder(palette.specularRimGradient, lineWidth: 1)
            } else {
                Capsule().strokeBorder(
                    palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                    lineWidth: 1
                )
            }
        }
        .plumeShadow(palette.shadowContact)
    }

    // MARK: - Subtle Category Micro-Badge

    private func categoryMicroBadge(for category: MailCategory) -> some View {
        let fg: Color
        let bg: Color
        switch category {
        case .promotions:
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        case .newsletters:
            fg = palette.accentAi
            bg = palette.accentAiSoft
        case .updates:
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        case .primary:
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        }
        return Text(category.shortBadgeTitle(localeCode: localeCode))
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }

    // MARK: - Inline OTP Pill with Copied Morph

    private func otpPill(code: String) -> some View {
        let presentation = (otpListClock ?? OtpListClock(now: .now)).presentation(
            for: message,
            localeCode: localeCode
        )

        return HStack(spacing: 6) {
            otpCopyButton(code: code, presentation: presentation)
            Text(presentation.label)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(presentation.isEmphasized ? palette.accentOtp : palette.inkSecondary)
                .lineLimit(1)
                .accessibilityHidden(true)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func otpCopyButton(code: String, presentation: OtpRowPresentation) -> some View {
        let foreground = presentation.isEmphasized ? palette.accentOtp : palette.inkSecondary
        let background = presentation.isEmphasized ? palette.accentOtpSoft : palette.surfaceSubtle
        let accentBorderOpacity = palette.isDark ? 0.34 : 0.24
        let border = presentation.isEmphasized
            ? palette.accentOtp.opacity(accentBorderOpacity)
            : palette.borderSubtle

        return Button {
            onCopyOtp(code)
            otpResetTask?.cancel()
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                otpCopied = true
            }
            otpResetTask = Task {
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                guard !Task.isCancelled else { return }
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    otpCopied = false
                }
            }
        } label: {
            HStack(spacing: 4) {
                if otpCopied {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(L10n.string("action.copied", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                } else {
                    Image(systemName: "key.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(code)
                        .plumeFont(PlumeTypography.otpPill)
                    Text(L10n.string("action.copy", localeCode: localeCode))
                        .font(.system(size: 10.5, weight: .medium))
                        .opacity(0.82)
                }
            }
            .foregroundStyle(otpCopied ? palette.accentSuccess : foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 2.5)
            .background(
                Capsule().fill(otpCopied ? palette.accentSuccessSoft : background)
            )
            .overlay(
                Capsule().strokeBorder(
                    otpCopied ? palette.accentSuccess.opacity(accentBorderOpacity) : border,
                    lineWidth: 1
                )
            )
            .lineLimit(1)
        }
        .buttonStyle(PlumePressButtonStyle())
        .accessibilityValue(presentation.accessibilityValue)
    }
}
