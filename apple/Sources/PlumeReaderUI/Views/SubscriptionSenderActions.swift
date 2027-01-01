import Foundation
import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

package struct SubscriptionSenderActionAvailability {
    package let latestMessageID: String?
    package let showsUnsubscribe: Bool
    package let canManage: Bool
    package let isWorkingOnSender: Bool
    package let isCreatingRule: Bool
    package let canUseRuleAction: Bool

    package init(sender: SubscriptionSenderSummary, busySender: String?, creatingRuleFor: String?) {
        latestMessageID = sender.latestMessageId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? nil : sender.latestMessageId
        showsUnsubscribe = !sender.isUnsubscribed
        canManage = busySender == nil
        isWorkingOnSender = busySender?.lowercased() == sender.senderAddr.lowercased()
        isCreatingRule = creatingRuleFor?.lowercased() == sender.senderAddr.lowercased()
        canUseRuleAction = canManage && creatingRuleFor == nil
    }
}

package struct SubscriptionSenderActions: View {
    package let sender: SubscriptionSenderSummary
    package let availability: SubscriptionSenderActionAvailability
    package let hasRule: Bool
    package let localeCode: String
    package let unsubscribe: (Bool) -> Void
    package let archive: () -> Void
    package let autoArchive: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        sender: SubscriptionSenderSummary,
        availability: SubscriptionSenderActionAvailability,
        hasRule: Bool,
        localeCode: String,
        unsubscribe: @escaping (Bool) -> Void,
        archive: @escaping () -> Void,
        autoArchive: @escaping () -> Void
    ) {
        self.sender = sender
        self.availability = availability
        self.hasRule = hasRule
        self.localeCode = localeCode
        self.unsubscribe = unsubscribe
        self.archive = archive
        self.autoArchive = autoArchive
    }

    package var body: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .card) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                Text(bulkText("subs_bulk.detail.manage"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                    .accessibilityAddTraits(.isHeader)

                PlumeFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: PlumeMetrics.space2) {
                    if availability.showsUnsubscribe {
                        unsubscribeButton
                        Button { unsubscribe(true) } label: {
                            SubscriptionActionLabel(
                                title: text("subscriptions.action.unsubscribe_and_archive"),
                                icon: "archivebox"
                            )
                        }
                        .disabled(!availability.canManage)
                    }

                    Button(action: archive) {
                        SubscriptionActionLabel(
                            title: text("subscriptions.action.archive_history"),
                            icon: "tray.and.arrow.down"
                        )
                    }
                    .disabled(!availability.canManage)

                    Button(action: autoArchive) {
                        SubscriptionActionLabel(
                            title: ruleTitle,
                            icon: hasRule ? "checkmark.shield.fill" : "tray.full",
                            isBusy: availability.isCreatingRule,
                            isActive: hasRule
                        )
                    }
                    .disabled(!availability.canUseRuleAction)
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
    }

    private var unsubscribeButton: some View {
        Button { unsubscribe(false) } label: {
            SubscriptionActionLabel(
                title: text(availability.isWorkingOnSender ? "subscriptions.action.unsubscribing"
                    : sender.unsubscribeOneClick ? "subscriptions.action.one_click_unsubscribe"
                    : "subscriptions.action.unsubscribe"),
                icon: sender.unsubscribeOneClick ? "bolt.fill" : "hand.raised.fill",
                isBusy: availability.isWorkingOnSender
            )
        }
        .disabled(!availability.canManage)
    }

    private var ruleTitle: String {
        if availability.isCreatingRule { return bulkText("subs_bulk.rule.creating") }
        return bulkText(hasRule ? "subs_bulk.rule.exists_badge" : "subs_bulk.rule.button")
    }

    private func text(_ key: String) -> String {
        L10n.string(key, localeCode: localeCode)
    }

    private func bulkText(_ key: String) -> String {
        SubscriptionBulkCleanupL10n.string(key, localeCode: localeCode)
    }
}

struct SubscriptionLatestEmailCard: View {
    let sender: SubscriptionSenderSummary
    let messageID: String?
    let localeCode: String
    let openMessage: (String) -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .card) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: PlumeMetrics.space2) {
                        heading
                        Spacer(minLength: PlumeMetrics.space2)
                        date
                    }
                    VStack(alignment: .leading, spacing: PlumeMetrics.space1) {
                        heading
                        date
                    }
                }

                if let messageID {
                    Text(sender.latestSubject.isEmpty ? text("common.no_subject") : sender.latestSubject)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)

                    Button { openMessage(messageID) } label: {
                        SubscriptionActionLabel(
                            title: text("subscriptions.latest_email.open"),
                            icon: "envelope",
                            isPrimary: true
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                } else {
                    Text(SubscriptionBulkCleanupL10n.string("subs_bulk.detail.no_latest", localeCode: localeCode))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var heading: some View {
        Text(text("subscriptions.latest_email.section"))
            .plumeFont(PlumeTypography.sectionHeader)
            .foregroundStyle(palette.inkSecondary)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var date: some View {
        if messageID != nil {
            Text(sender.latestDate.formatted(
                Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: localeCode))
            ))
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkTertiary)
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private func text(_ key: String) -> String {
        L10n.string(key, localeCode: localeCode)
    }
}

private struct SubscriptionActionLabel: View {
    let title: String
    let icon: String
    var isPrimary = false
    var isBusy = false
    var isActive = false

    @Environment(\.plumePalette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: PlumeMetrics.space1) {
            if isBusy {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.75)
                    .frame(width: 12, height: 12)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .accessibilityHidden(true)
            }
            Text(title)
                .fixedSize(horizontal: false, vertical: true)
        }
        .plumeFont(PlumeTypography.callout)
        .fontWeight(isPrimary ? .semibold : .medium)
        .foregroundStyle(foreground)
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(shape.fill(background))
        .overlay(shape.strokeBorder(isPrimary ? Color.clear : palette.borderSubtle, lineWidth: 1))
        .opacity(isEnabled || isBusy ? 1 : 0.55)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PlumeMetrics.radiusSm + 2, style: .continuous)
    }

    private var foreground: Color {
        if isPrimary { return palette.inkOnAccent }
        return isActive ? palette.accentSuccess : palette.inkSecondary
    }

    private var background: Color {
        if isPrimary { return palette.accentPrimary }
        return isActive ? palette.accentSuccessSoft : palette.surfaceSubtle
    }
}
