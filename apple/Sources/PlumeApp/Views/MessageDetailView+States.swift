import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import PlumeTriageUI
import SwiftUI

extension MessageDetailView {
    // MARK: - Bespoke Empty, Scheduled & Multi-Selection States

    @ViewBuilder
    var emptyDetailView: some View {
        let state = SearchEmptyPresentation.resolve(
            query: store.searchText,
            isLoading: store.isLoadingMessages,
            messageCount: store.messages.count,
            remote: store.remoteSearch
        )
        switch state {
        case .loading:
            ProgressView(SearchEmptyL10n.searching(localeCode: store.effectiveLocaleCode))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .noMatches(let remote):
            searchContextDetailView(remote: remote)
        case .results, .browsing:
            ordinaryEmptyDetailView
        }
    }

    private func searchContextDetailView(remote: Bool) -> some View {
        let locale = store.effectiveLocaleCode
        return VStack(spacing: PlumeMetrics.space4) {
            Image(systemName: remote ? "internaldrive" : "icloud")
                .font(.system(size: 25, weight: .regular))
                .foregroundStyle(palette.accentPrimary)
                .frame(width: 58, height: 58)
                .background(Circle().fill(palette.accentPrimarySoft))
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text(verbatim: SearchEmptyPresentation.title(query: store.searchText, localeCode: locale))
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(3)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                Text(SearchEmptyL10n.hint(remote: remote, localeCode: locale))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 380)
            Button(SearchEmptyL10n.action(remote: remote, localeCode: locale)) {
                // 只有用户主动选择后才改变本地或服务器范围，查询内容保持原样。
                store.remoteSearch = !remote
                Task { await store.loadMessages() }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
        }
        .padding(PlumeMetrics.space6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvasDetail)
    }

    private var ordinaryEmptyDetailView: some View {
        VStack(spacing: PlumeMetrics.space5) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                palette.accentPrimary.opacity(palette.isDark ? 0.22 : 0.13),
                                palette.accentPrimary.opacity(0.02),
                            ],
                            center: .center,
                            startRadius: 6,
                            endRadius: 42
                        )
                    )
                    .frame(width: 76, height: 76)

                Circle()
                    .strokeBorder(
                        palette.isDark ? palette.specularRimGradient : LinearGradient(
                            colors: [palette.borderSubtle, palette.borderSubtle],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                    .frame(width: 64, height: 64)

                Image(systemName: "envelope.open")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(palette.accentPrimary)
            }

            VStack(spacing: 6) {
                Text(store.l("detail.empty.title"))
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)

            }

            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16),
                elevation: .flat
            ) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    Text(store.l("detail.empty.shortcuts_title"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    let bindings = KeyboardShortcutStore.shared.resolvedBindings
                    VStack(spacing: PlumeMetrics.space2) {
                        if let combo = bindings[.commandPalette] {
                            emptyShortcutRow(label: store.l("toolbar.command_palette"), keycap: combo.displayString)
                        }
                        if let combo = bindings[.compose] {
                            emptyShortcutRow(label: store.l("toolbar.compose"), keycap: combo.displayString)
                        }
                        if let combo = bindings[.syncAll] {
                            emptyShortcutRow(label: store.l("toolbar.sync"), keycap: combo.displayString)
                        }
                    }
                }
                .frame(maxWidth: 244)
            }
        }
        .padding(PlumeMetrics.space8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvasDetail)
    }

    func emptyShortcutRow(label: String, keycap: String) -> some View {
        HStack {
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
            PlumeKeycapBadge(text: keycap)
        }
    }

    var emptyScheduledDetailView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(palette.inkTertiary)
            Text(store.l("scheduled.empty_detail.title"))
                .plumeFont(PlumeTypography.windowTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(store.l("scheduled.empty_detail.description"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
        }
        .padding(PlumeMetrics.space6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvasDetail)
    }

    func scheduledDetailView(_ item: OutboxItem) -> some View {
        let senderDisplay: String = {
            if let acc = store.accounts.first(where: { $0.id == item.accountId }) {
                let addr = acc.email.address
                if !acc.displayName.isEmpty && acc.displayName != addr {
                    return "\(acc.displayName) <\(addr)>"
                }
                return addr
            }
            return item.accountId
        }()
        let recipientsDisplay: String = item.to.map { addr in
            if let name = addr.name, !name.isEmpty {
                return "\(name) <\(addr.address)>"
            }
            return addr.address
        }.joined(separator: ", ")
        let sendAtDate: Date? = item.sendAtTs.map { Date(timeIntervalSince1970: TimeInterval($0)) }
        let formattedSendAt: String? = sendAtDate.map { date in
            date.formatted(
                Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
            )
        }
        let relativeSendAt: String? = sendAtDate.flatMap { date in
            guard date.timeIntervalSinceNow > 60 else { return nil }
            return PlumeRelativeTimeFormatter.string(
                for: date,
                relativeTo: Date(),
                localeCode: store.effectiveLocaleCode,
                unitsStyle: .short
            )
        }
        let formattedCreatedAt = Date(timeIntervalSince1970: TimeInterval(item.createdAtTs)).formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
        )

        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                            .fill(item.status == .failed ? palette.accentDangerSoft : palette.accentPrimarySoft)
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                            .strokeBorder(
                                (item.status == .failed ? palette.accentDanger : palette.accentPrimary)
                                    .opacity(palette.isDark ? 0.34 : 0.22),
                                lineWidth: 1
                            )
                        Image(systemName: item.status == .failed ? "exclamationmark.triangle.fill" : "calendar.badge.clock")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(item.status == .failed ? palette.accentDanger : palette.accentPrimary)
                    }
                    .frame(width: 38, height: 38)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.subject.isEmpty ? store.l("common.no_subject") : item.subject)
                            .plumeFont(PlumeTypography.detailSubject)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 8) {
                            Text(item.status.localizedTitle(localeCode: store.effectiveLocaleCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(item.status == .failed ? palette.accentDangerSoft : palette.accentPrimarySoft))
                                .overlay(Capsule().strokeBorder((item.status == .failed ? palette.accentDanger : palette.accentPrimary).opacity(0.24), lineWidth: 1))
                                .foregroundStyle(item.status == .failed ? palette.accentDanger : palette.accentPrimary)
                                .fixedSize(horizontal: true, vertical: false)

                            if let relativeSendAt {
                                Text(relativeSendAt)
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkSecondary)
                                    .monospacedDigit()
                            }
                        }
                    }

                    Spacer(minLength: 0)
                }

                PlumeGlassCard(
                    cornerRadius: PlumeMetrics.radiusMd,
                    padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16),
                    elevation: .card
                ) {
                    VStack(alignment: .leading, spacing: 11) {
                        scheduledMetaRow(label: store.l("scheduled.meta.from")) {
                            HStack(spacing: 7) {
                                if let acc = store.accounts.first(where: { $0.id == item.accountId }) {
                                    Circle()
                                        .fill(acc.color.swiftUIColor)
                                        .frame(width: 8, height: 8)
                                }
                                Text(senderDisplay)
                                    .plumeFont(PlumeTypography.callout)
                                    .foregroundStyle(palette.inkPrimary)
                                    .textSelection(.enabled)
                            }
                        }

                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(height: 1)

                        scheduledMetaRow(label: store.l("scheduled.meta.to")) {
                            Text(recipientsDisplay)
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                        }

                        if let formattedSendAt {
                            Rectangle()
                                .fill(palette.borderSubtle)
                                .frame(height: 1)

                            scheduledMetaRow(label: store.l("scheduled.meta.send_at")) {
                                HStack(spacing: 8) {
                                    Label(formattedSendAt, systemImage: "calendar.badge.clock")
                                        .plumeFont(PlumeTypography.callout)
                                        .fontWeight(.medium)
                                        .foregroundStyle(palette.inkPrimary)
                                    if let relativeSendAt {
                                        Text(relativeSendAt)
                                            .plumeFont(PlumeTypography.timestamp)
                                            .fontWeight(.medium)
                                            .foregroundStyle(palette.accentPrimary)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(palette.accentPrimarySoft))
                                    }
                                }
                            }
                        }

                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(height: 1)

                        scheduledMetaRow(label: store.l("scheduled.meta.created_at")) {
                            Text(formattedCreatedAt)
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkSecondary)
                        }

                        if item.status != .failed,
                           let err = OutboxRecoveryL10n.technicalDetails(from: item.lastError) {
                            Rectangle()
                                .fill(palette.borderSubtle)
                                .frame(height: 1)

                            Label(err, systemImage: "exclamationmark.triangle.fill")
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.accentDanger)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if item.status == .failed {
                    OutboxRecoveryDetailCard(store: store, item: item)
                } else {
                    PlumeGlassCard(
                        cornerRadius: PlumeMetrics.radiusMd,
                        padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16),
                        elevation: .flat
                    ) {
                        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                            ZStack {
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.accentPrimarySoft)
                                    .frame(width: 36, height: 36)
                                Image(systemName: "clock.badge.checkmark")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(palette.accentPrimary)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text(store.l("scheduled.delivery_card.title"))
                                    .plumeFont(PlumeTypography.cardTitle)
                                    .foregroundStyle(palette.inkPrimary)
                                Text(store.l("scheduled.delivery_card.desc"))
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Spacer(minLength: PlumeMetrics.space3)

                            if item.status == .scheduled || item.status == .undoWindow {
                                let isCanceling = store.cancelingOutboxIds.contains(item.id)
                                Button(role: .destructive) {
                                    Task { await store.undoSend(outboxId: item.id) }
                                } label: {
                                    HStack(spacing: 6) {
                                        if isCanceling {
                                            ProgressView()
                                                .controlSize(.small)
                                                .scaleEffect(0.8)
                                        } else {
                                            Image(systemName: "xmark.circle")
                                                .font(.system(size: 12.5, weight: .semibold))
                                        }
                                        Text(store.l("action.cancel_send"))
                                            .plumeFont(PlumeTypography.caption)
                                            .fontWeight(.semibold)
                                    }
                                    .foregroundStyle(palette.accentDanger)
                                    .padding(.horizontal, PlumeMetrics.space3 + 2)
                                    .padding(.vertical, 7)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .fill(palette.surfaceCardElevated)
                                    )
                                    .overlay(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .strokeBorder(palette.accentDanger.opacity(0.45), lineWidth: 1)
                                    )
                                }
                                .buttonStyle(PlumePressButtonStyle())
                                .disabled(isCanceling)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(maxWidth: 680, alignment: .leading)
            .padding(PlumeMetrics.space6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.canvasDetail)
    }

    @ViewBuilder
    func scheduledMetaRow<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space3) {
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)
                .frame(width: 96, alignment: .leading)
            content()
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    func multiSelectionDetailView(_ targets: [MessageSummary]) -> some View {
        MultiSelectBatchWorkbenchView(store: store, targets: targets)
    }
}
