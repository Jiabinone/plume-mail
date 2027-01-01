import PlumeModels
import PlumeAppCore
import SwiftUI

extension MessageDetailView {
    // MARK: - Cohesive Atelier Cards

    func triageSourceLabel(for source: String?) -> String {
        switch source {
        case "ai":
            return store.l("triage.source.ai")
        case "sender_pref":
            return store.l("triage.source.sender_pref")
        case "manual":
            return store.l("triage.source.manual")
        default:
            return store.l("triage.source.rule")
        }
    }

    func triageBanner(_ detail: MessageDetail) -> some View {
        let isPromo = detail.summary.category == .promotions
        let tint = isPromo ? palette.accentWarning : palette.accentAi
        let iconName = isPromo ? "tag.fill" : "newspaper.fill"
        let categoryTitle = detail.summary.category.localizedTitle(localeCode: store.effectiveLocaleCode)
        let sourceLabel = triageSourceLabel(for: detail.summary.categorySource)
        let normalizedSender = SenderPreference.normalizedAddress(detail.summary.from.address)
        let isAlreadyUnsubscribed = store.senderPreference(for: detail.summary.from.address)?.unsubscribedAtTs != nil
        let isUnsubscribingThisSender = store.isUnsubscribingSender.map(SenderPreference.normalizedAddress) == normalizedSender

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .flat,
            accentBarColor: tint,
            tint: tint
        ) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                Image(systemName: iconName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)

                Text(store.lf("triage.banner.classified_by", categoryTitle, sourceLabel))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 6) {
                    if detail.summary.hasUnsubscribeAction {
                        if isAlreadyUnsubscribed {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(store.l("subscriptions.badge.unsubscribed"))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.semibold)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(palette.accentSuccess)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.accentSuccessSoft)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(palette.accentSuccess.opacity(0.24), lineWidth: 1)
                            )
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(1)
                        } else {
                            PlumeSubtlePillButton(
                                title: store.l("subscriptions.action.unsubscribe"),
                                systemImage: detail.summary.unsubscribeOneClick ? "bolt.fill" : "hand.raised.fill",
                                horizontalPadding: 8,
                                isLoading: isUnsubscribingThisSender,
                                isDisabled: store.isUnsubscribingSender != nil
                            ) {
                                Task {
                                    await store.unsubscribeSender(
                                        senderAddr: detail.summary.from.address,
                                        messageId: detail.summary.id,
                                        archiveExisting: false
                                    )
                                }
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(1)
                        }
                    }

                    PlumeSubtlePillButton(
                        title: store.l(
                            store.isClassifyingMessage ? "triage.action.ai_classifying" : "triage.action.ai_reclassify"
                        ),
                        systemImage: "sparkles",
                        horizontalPadding: 8,
                        isDisabled: store.isClassifyingMessage
                    ) {
                        Task { await store.runAiClassify(messageId: detail.summary.id) }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)

                    PlumeSubtlePillButton(
                        title: store.l("triage.banner.rescue_button"),
                        prominentTint: tint,
                        horizontalPadding: 8,
                        isDisabled: store.isClassifyingMessage
                    ) {
                        Task {
                            await store.setMessageCategory(
                                messageId: detail.summary.id,
                                category: .primary,
                                applyToSender: true
                            )
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
                }
            }
        }
    }

    func snoozeStatusBanner(_ detail: MessageDetail, untilTs: Int64) -> some View {
        let formatted = ReminderTimeFormatter.compactLabel(
            until: Date(timeIntervalSince1970: TimeInterval(untilTs)),
            localeCode: store.effectiveLocaleCode
        )
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .flat,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            ReminderBannerContents(
                icon: "clock.fill", tint: palette.accentAi,
                text: store.lf("snooze.banner_until", formatted)
            ) {
                HStack(spacing: 6) {
                    PlumeSubtlePillButton(title: store.l("action.reschedule")) {
                        showCustomSnoozePicker = true
                        customSnoozeDate = Date(timeIntervalSince1970: TimeInterval(untilTs))
                        showSnoozePopover = true
                    }
                    PlumeSubtlePillButton(
                        title: store.l("action.unsnooze"),
                        prominentTint: palette.accentAi
                    ) {
                        Task { await store.unsnoozeMessage(detail.summary) }
                    }
                }
            }
        }
    }

    func followUpStatusBanner(_ detail: MessageDetail, remindAtTs: Int64) -> some View {
        let formatted = ReminderTimeFormatter.compactLabel(
            until: Date(timeIntervalSince1970: TimeInterval(remindAtTs)),
            localeCode: store.effectiveLocaleCode
        )
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .flat,
            accentBarColor: palette.accentWarning,
            tint: palette.accentWarning
        ) {
            ReminderBannerContents(
                icon: "bell.badge.fill", tint: palette.accentWarning,
                text: store.lf("followup.banner_until", formatted)
            ) {
                HStack(spacing: 6) {
                    PlumeSubtlePillButton(title: store.l("action.reschedule")) {
                        showCustomFollowUpPicker = true
                        customFollowUpDate = Date(timeIntervalSince1970: TimeInterval(remindAtTs))
                        showFollowUpPopover = true
                    }
                    PlumeSubtlePillButton(title: store.l("action.cancel_follow_up")) {
                        Task { await store.dismissFollowUp(detail.summary) }
                    }
                }
            }
        }
    }

    func snoozePickerPopover(_ detail: MessageDetail) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 6) {
                Image(systemName: "clock.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(store.l("action.snooze"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                PlumeKeycapBadge(text: "H")
            }

            VStack(spacing: 4) {
                reminderPresetRow(icon: "hourglass", title: store.l("snooze.1h"), accent: palette.accentAi) {
                    showSnoozePopover = false
                    Task { await store.snoozeMessage(detail.summary, hours: 1) }
                }
                reminderPresetRow(icon: "sun.max", title: store.l("snooze.4h"), accent: palette.accentAi) {
                    showSnoozePopover = false
                    Task { await store.snoozeMessage(detail.summary, hours: 4) }
                }
                reminderPresetRow(icon: "sunrise", title: store.l("snooze.tomorrow_9am"), accent: palette.accentAi) {
                    showSnoozePopover = false
                    Task { await store.snoozeMessage(detail.summary, until: tomorrowNineAm()) }
                }
                reminderPresetRow(icon: "calendar", title: store.l("snooze.next_week_short"), accent: palette.accentAi) {
                    showSnoozePopover = false
                    Task { await store.snoozeMessage(detail.summary, hours: 168) }
                }
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            Button {
                showCustomSnoozePicker.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.accentAi)
                    Text(store.l("snooze.custom_time"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Image(systemName: showCustomSnoozePicker ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showCustomSnoozePicker {
                VStack(alignment: .trailing, spacing: PlumeMetrics.space2) {
                    DatePicker(
                        "",
                        selection: $customSnoozeDate,
                        in: Date().addingTimeInterval(300)...,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    PlumeSubtlePillButton(
                        title: store.l("snooze.confirm_custom"),
                        prominentTint: palette.accentAi
                    ) {
                        showSnoozePopover = false
                        Task { await store.snoozeMessage(detail.summary, until: customSnoozeDate) }
                    }
                }
                .padding(.horizontal, 6)
            }

            if detail.summary.snoozeUntilTs != nil {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                reminderPresetRow(
                    icon: "bell.slash",
                    title: store.l("action.unsnooze"),
                    accent: palette.accentDanger
                ) {
                    showSnoozePopover = false
                    Task { await store.unsnoozeMessage(detail.summary) }
                }
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 268)
        .presentationBackground(palette.surfaceCard)
    }

    func followUpPickerPopover(_ detail: MessageDetail) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 6) {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
                Text(store.l("action.follow_up"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
            }

            VStack(spacing: 4) {
                reminderPresetRow(icon: "1.circle", title: store.l("followup.1d"), accent: palette.accentWarning) {
                    showFollowUpPopover = false
                    Task { await store.setFollowUp(detail.summary, days: 1) }
                }
                reminderPresetRow(icon: "3.circle", title: store.l("followup.3d"), accent: palette.accentWarning) {
                    showFollowUpPopover = false
                    Task { await store.setFollowUp(detail.summary, days: 3) }
                }
                reminderPresetRow(icon: "7.circle", title: store.l("followup.7d"), accent: palette.accentWarning) {
                    showFollowUpPopover = false
                    Task { await store.setFollowUp(detail.summary, days: 7) }
                }
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            Button {
                showCustomFollowUpPicker.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.accentWarning)
                    Text(store.l("followup.custom_time"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Image(systemName: showCustomFollowUpPicker ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showCustomFollowUpPicker {
                VStack(alignment: .trailing, spacing: PlumeMetrics.space2) {
                    DatePicker(
                        "",
                        selection: $customFollowUpDate,
                        in: Date().addingTimeInterval(300)...,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    PlumeSubtlePillButton(
                        title: store.l("followup.confirm_custom"),
                        prominentTint: palette.accentWarning
                    ) {
                        showFollowUpPopover = false
                        Task { await store.setFollowUp(detail.summary, until: customFollowUpDate) }
                    }
                }
                .padding(.horizontal, 6)
            }

            if detail.summary.followUpAtTs != nil {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                reminderPresetRow(
                    icon: "bell.slash",
                    title: store.l("action.cancel_follow_up"),
                    accent: palette.accentDanger
                ) {
                    showFollowUpPopover = false
                    Task { await store.dismissFollowUp(detail.summary) }
                }
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 268)
        .presentationBackground(palette.surfaceCard)
    }

    func reminderPresetRow(
        icon: String,
        title: String,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 14)
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
    }

    func otpBanner(code: String, service: String?) -> some View {
        let isCopied = copiedOtpCode == code

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
            elevation: .card,
            accentBarColor: palette.accentOtp,
            tint: palette.accentOtp
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .fill(palette.accentOtpSoft)
                        .frame(width: 34, height: 34)
                    Image(systemName: "key.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.accentOtp)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(service.map { store.lf("otp.banner_service", $0) } ?? store.l("otp.banner_detected"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)

                    Text(code)
                        .plumeFont(PlumeTypography.otpCode)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button {
                    store.copyOtp(code)
                    triggerOtpCopiedFeedback(for: code)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(store.l(isCopied ? "action.copied" : "action.copy_code"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.vertical, 6)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(
                                isCopied
                                    ? palette.accentSuccess
                                    : (palette.isDark ? Color(red: 0.055, green: 0.580, blue: 0.518) : palette.accentOtp)
                            )
                    )
                    .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: isCopied)
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
    }

    func triggerOtpCopiedFeedback(for code: String) {
        copiedOtpResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedOtpCode = code
        }
        copiedOtpResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if copiedOtpCode == code {
                    copiedOtpCode = nil
                }
            }
        }
    }
}

/// 提醒说明和操作区按实际宽度分行，避免破坏取消跟进等操作的含义。
struct ReminderBannerContents<Actions: View>: View {
    @Environment(\.plumePalette) private var palette
    let icon: String
    let tint: Color
    let text: String
    @ViewBuilder let actions: Actions

    var body: some View {
        let summary = HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                summary.fixedSize()
                Spacer(minLength: 0)
                actions.fixedSize()
            }
            VStack(alignment: .leading, spacing: 7) {
                summary
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    actions.fixedSize()
                }
            }
        }
    }
}
