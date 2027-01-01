import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Atelier OTP Vault Live Command Bar shown at the top of `--view otp`.
/// Surfaces the highest-priority active verification code in a live-updating Hero card,
/// non-truncating freshness filter pills, sort toggle, copy-and-archive automation,
/// and one-click batch cleanup for expired codes.
struct OtpVaultCommandBarView: View {
    let messages: [MessageSummary]
    @Binding var filter: OtpVaultFilter
    @Binding var sort: OtpVaultSort
    let isDemoMode: Bool
    let localeCode: String
    let onCopyHero: (OtpHeroItem, Bool) -> Void
    let onCleanExpired: ([MessageSummary]) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var filterNamespace
    @State private var hoveredFilter: OtpVaultFilter? = nil
    @State private var copiedMessageId: String? = nil
    @State private var copiedResetTask: Task<Void, Never>? = nil
    @State private var autoArchiveAfterCopy: Bool

    init(
        messages: [MessageSummary],
        filter: Binding<OtpVaultFilter>,
        sort: Binding<OtpVaultSort>,
        isDemoMode: Bool,
        localeCode: String,
        onCopyHero: @escaping (OtpHeroItem, Bool) -> Void,
        onCleanExpired: @escaping ([MessageSummary]) -> Void
    ) {
        self.messages = messages
        self._filter = filter
        self._sort = sort
        self.isDemoMode = isDemoMode
        self.localeCode = localeCode
        self.onCopyHero = onCopyHero
        self.onCleanExpired = onCleanExpired
        self._autoArchiveAfterCopy = State(
            initialValue: OtpVaultPreferencesStore(isDemoMode: isDemoMode).autoArchiveAfterCopy
        )
    }

    private var preferencesStore: OtpVaultPreferencesStore {
        OtpVaultPreferencesStore(isDemoMode: isDemoMode)
    }

    var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        TimelineView(.periodic(from: .now, by: 15)) { context in
            let now = context.date
            let counts = OtpVaultEngine.counts(messages, now: now)
            let hero = OtpVaultEngine.heroItem(in: messages, now: now)
            let expiredTargets = OtpVaultEngine.expiredSweepMessages(in: messages, now: now)

            VStack(alignment: .leading, spacing: 7) {
                if let hero {
                    heroCard(for: hero, now: now)
                } else {
                    noActiveHeroBanner
                }

                filterSegmentedBar(counts: counts)
                controlsStrip(expiredTargets: expiredTargets)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.top, PlumeMetrics.space2)
        .padding(.bottom, 2)
        .onChange(of: isDemoMode) { _, newValue in
            autoArchiveAfterCopy = OtpVaultPreferencesStore(isDemoMode: newValue).autoArchiveAfterCopy
        }
        .onDisappear {
            copiedResetTask?.cancel()
            copiedResetTask = nil
        }
    }

    // MARK: - Hero Card

    private func heroCard(for hero: OtpHeroItem, now: Date) -> some View {
        let heroShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let isCopied = copiedMessageId == hero.message.id
        let isFresh = hero.bucket == .fresh
        let badgeLabel = OtpVaultEngine.freshnessBadgeLabel(
            for: hero.message,
            now: now,
            localeCode: localeCode
        )
        let badgeTint = isFresh ? palette.accentOtp : palette.accentWarning
        let badgeFill = isFresh ? palette.accentOtpSoft : palette.accentWarningSoft

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                HStack(spacing: 5) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(palette.accentOtpSoft)
                            .frame(width: 20, height: 20)
                        Image(systemName: "key.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentOtp)
                    }

                    VStack(alignment: .leading, spacing: 0) {
                        Text(OtpVaultL10n.string("otp.vault.hero.eyebrow", localeCode: localeCode))
                            .font(.system(size: 9, weight: .bold))
                            .tracking(0.4)
                            .foregroundStyle(palette.accentOtp)
                            .lineLimit(1)

                        Text(hero.serviceName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }

                Spacer(minLength: 4)

                HStack(spacing: 3.5) {
                    Circle()
                        .fill(badgeTint)
                        .frame(width: 5, height: 5)
                    Text(badgeLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .foregroundStyle(badgeTint)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 3)
                .background(Capsule().fill(badgeFill))
                .fixedSize(horizontal: true, vertical: false)
            }

            HStack(alignment: .center, spacing: 8) {
                Text(hero.formattedCode)
                    .plumeFont(PlumeTypography.otpCode)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.76)
                    .textSelection(.enabled)

                Spacer(minLength: 4)

                Button {
                    triggerCopiedFeedback(for: hero.message.id)
                    onCopyHero(hero, autoArchiveAfterCopy)
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(
                            OtpVaultL10n.string(
                                isCopied ? "otp.vault.hero.copied" : "otp.vault.hero.copy",
                                localeCode: localeCode
                            )
                        )
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(
                                isCopied
                                    ? palette.accentSuccess
                                    : (palette.isDark ? Color(red: 0.055, green: 0.580, blue: 0.518) : palette.accentOtp)
                            )
                    )
                    .animation(
                        PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                        value: isCopied
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
                .help(
                    OtpVaultL10n.string(
                        autoArchiveAfterCopy
                            ? "otp.vault.hero.copy_and_archive_help"
                            : "otp.vault.hero.copy_help",
                        localeCode: localeCode
                    )
                )
            }

            if isFresh {
                GeometryReader { proxy in
                    let clamped = min(1.0, max(0.0, hero.freshnessProgress))
                    let fillWidth = max(4, proxy.size.width * clamped)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.surfaceSubtle)
                            .frame(height: 2.5)
                        Capsule()
                            .fill(palette.accentOtp)
                            .frame(width: fillWidth, height: 2.5)
                    }
                }
                .frame(height: 2.5)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(
            heroShape
                .fill(palette.surfaceCardElevated)
                .overlay(
                    heroShape.fill(palette.accentOtp.opacity(palette.isDark ? 0.08 : 0.045))
                )
        )
        .overlay(
            heroShape.strokeBorder(
                palette.accentOtp.opacity(palette.isDark ? 0.30 : 0.20),
                lineWidth: 1
            )
        )
    }

    private var noActiveHeroBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return HStack(spacing: 7) {
            Image(systemName: "clock.badge.exclamationmark")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)

            VStack(alignment: .leading, spacing: 1) {
                Text(OtpVaultL10n.string("otp.vault.hero.no_active_title", localeCode: localeCode))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                Text(OtpVaultL10n.string("otp.vault.hero.no_active_subtitle", localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .regular))
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Non-Truncating Horizontal Filter Pills

    private func filterSegmentedBar(counts: OtpBucketCounts) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 3) {
                ForEach(OtpVaultFilter.allCases) { item in
                    filterPillButton(for: item, counts: counts)
                }
            }
            .padding(2.5)
        }
        .background(Capsule().fill(palette.surfaceSubtle))
        .overlay(
            Capsule().strokeBorder(
                palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .clipShape(Capsule())
        .animation(
            PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
            value: filter
        )
    }

    private func filterPillButton(for item: OtpVaultFilter, counts: OtpBucketCounts) -> some View {
        let isActive = filter == item
        let isHovered = hoveredFilter == item
        let count = counts.count(for: item)
        let tint = filterAccent(for: item, count: count)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                filter = item
            }
        } label: {
            HStack(spacing: 4) {
                Text(item.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(
                        isActive
                            ? palette.inkPrimary
                            : (isHovered ? palette.inkPrimary : palette.inkSecondary)
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if count > 0 || item == .all {
                    Text(count > 99 ? "99+" : "\(count)")
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isActive || (item == .active && count > 0) ? tint : palette.inkTertiary)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 0.5)
                        .background {
                            if isActive || (item == .active && count > 0) {
                                Capsule().fill(tint.opacity(palette.isDark ? 0.18 : 0.12))
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .frame(minHeight: 22)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background {
                if isActive {
                    Capsule()
                        .fill(palette.surfaceCardElevated)
                        .overlay(
                            Capsule().fill(tint.opacity(palette.isDark ? 0.10 : 0.06))
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                tint.opacity(palette.isDark ? 0.34 : 0.22),
                                lineWidth: 0.75
                            )
                        )
                        .matchedGeometryEffect(id: "otpFilterPill", in: filterNamespace)
                } else if isHovered {
                    Capsule().fill(palette.surfaceHover)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .onHover { hovering in
            hoveredFilter = hovering ? item : (hoveredFilter == item ? nil : hoveredFilter)
        }
        .accessibilityLabel(item.localizedTitle(localeCode: localeCode))
    }

    // MARK: - Hygiene & Sort Controls Strip

    private func controlsStrip(expiredTargets: [MessageSummary]) -> some View {
        ViewThatFits(in: .horizontal) {
            controlsRow(expiredTargets: expiredTargets, compactSort: false)
            controlsRow(expiredTargets: expiredTargets, compactSort: true)
            ScrollView(.horizontal, showsIndicators: false) {
                controlsRow(expiredTargets: expiredTargets, compactSort: true)
            }
        }
    }

    private func controlsRow(expiredTargets: [MessageSummary], compactSort: Bool) -> some View {
        HStack(spacing: 5) {
            autoArchiveChip

            if !expiredTargets.isEmpty {
                cleanExpiredButton(expiredTargets: expiredTargets)
            }

            Spacer(minLength: 2)

            sortToggleButton(compact: compactSort)
        }
    }

    private var autoArchiveChip: some View {
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                let next = !autoArchiveAfterCopy
                autoArchiveAfterCopy = next
                preferencesStore.autoArchiveAfterCopy = next
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: autoArchiveAfterCopy ? "checkmark.circle.fill" : "archivebox")
                    .font(.system(size: 10, weight: .semibold))
                Text(OtpVaultL10n.string("otp.vault.auto_archive", localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(autoArchiveAfterCopy ? palette.accentOtp : palette.inkSecondary)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(autoArchiveAfterCopy ? palette.accentOtpSoft : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    autoArchiveAfterCopy
                        ? palette.accentOtp.opacity(palette.isDark ? 0.36 : 0.24)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(OtpVaultL10n.string("otp.vault.auto_archive_help", localeCode: localeCode))
        .accessibilityLabel(OtpVaultL10n.string("otp.vault.auto_archive", localeCode: localeCode))
    }

    private func cleanExpiredButton(expiredTargets: [MessageSummary]) -> some View {
        let label = OtpVaultL10n.format(
            "otp.vault.clean_expired",
            localeCode: localeCode,
            Int64(expiredTargets.count)
        )
        return Button {
            onCleanExpired(expiredTargets)
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(palette.accentWarning)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(palette.accentWarningSoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentWarning.opacity(palette.isDark ? 0.34 : 0.24),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(OtpVaultL10n.string("otp.vault.clean_expired_help", localeCode: localeCode))
        .accessibilityLabel(label)
    }

    private func sortToggleButton(compact: Bool) -> some View {
        let isActiveFirst = sort == .activeFirst
        let title = sort.localizedTitle(localeCode: localeCode)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                sort = isActiveFirst ? .newest : .activeFirst
            }
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 9.5, weight: .semibold))
                if !compact {
                    Text(title)
                        .font(.system(size: 10.5, weight: .medium))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .foregroundStyle(isActiveFirst ? palette.accentOtp : palette.inkSecondary)
            .padding(.horizontal, compact ? 6.5 : 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(isActiveFirst ? palette.accentOtpSoft : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    isActiveFirst ? palette.accentOtp.opacity(palette.isDark ? 0.34 : 0.22) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help("\(OtpVaultL10n.string("otp.vault.sort.tooltip", localeCode: localeCode)): \(title)")
        .accessibilityLabel("\(OtpVaultL10n.string("otp.vault.sort.tooltip", localeCode: localeCode)): \(title)")
    }

    private func filterAccent(for item: OtpVaultFilter, count: Int) -> Color {
        switch item {
        case .all: palette.inkPrimary
        case .active: count > 0 ? palette.accentOtp : palette.inkSecondary
        case .expired: count > 0 ? palette.accentWarning : palette.inkSecondary
        }
    }

    private func triggerCopiedFeedback(for messageId: String) {
        copiedResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedMessageId = messageId
        }
        copiedResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if copiedMessageId == messageId {
                    copiedMessageId = nil
                }
            }
        }
    }
}

// MARK: - MessageListView OTP Vault Command Bar Wiring

extension MessageListView {
    var otpVaultCommandBar: some View {
        OtpVaultCommandBarView(
            messages: store.messages,
            filter: $otpFilter,
            sort: $otpSort,
            isDemoMode: store.isDemoMode || store.launchDemoMode,
            localeCode: store.effectiveLocaleCode,
            onCopyHero: { hero, shouldAutoArchive in
                store.copyOtp(hero.code)
                if shouldAutoArchive {
                    Task {
                        if !hero.message.isRead {
                            await store.setMessagesRead([hero.message], isRead: true)
                        }
                        await store.archiveMessage(hero.message)
                    }
                }
            },
            onCleanExpired: { expiredMessages in
                guard !expiredMessages.isEmpty else { return }
                Task {
                    let unread = expiredMessages.filter { !$0.isRead }
                    if !unread.isEmpty {
                        await store.setMessagesRead(unread, isRead: true)
                    }
                    let archived = await store.archiveMessages(expiredMessages)
                    if archived && otpFilter == .expired {
                        otpFilter = .all
                    }
                }
            }
        )
    }

    @ViewBuilder
    func otpVaultEmptyStateView() -> some View {
        if !store.messages.isEmpty && otpFilter != .all {
            let filterTitle = otpFilter.localizedTitle(localeCode: store.effectiveLocaleCode)
            PlumeListEmptyState(
                systemImage: otpFilter.systemImage,
                title: OtpVaultL10n.format(
                    "otp.vault.filtered_empty.title",
                    localeCode: store.effectiveLocaleCode,
                    filterTitle
                ),
                subtitle: OtpVaultL10n.string("otp.vault.filtered_empty.subtitle", localeCode: store.effectiveLocaleCode),
                actionTitle: OtpVaultL10n.string("otp.vault.filtered_empty.show_all", localeCode: store.effectiveLocaleCode),
                action: { otpFilter = .all }
            )
        } else {
            PlumeListEmptyState(
                systemImage: "key",
                title: OtpVaultL10n.string("otp.vault.empty.title", localeCode: store.effectiveLocaleCode),
                subtitle: OtpVaultL10n.string("otp.vault.empty.subtitle", localeCode: store.effectiveLocaleCode),
                actionTitle: nil,
                action: nil
            )
        }
    }
}
