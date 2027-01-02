import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI

/// HEY "The Feed"-inspired calm single-column editorial Newsletter Reading Feed.
struct SubscriptionFeedView: View {
    @Bindable var store: AppStore
    @Bindable var controller: SubscriptionFeedController

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var showCrossIssueDigest: Bool = false

    private var localeCode: String { store.effectiveLocaleCode }

    var body: some View {
        let scope = controller.feedScope
        VStack(spacing: 0) {
            stickyFeedTopBar(scope: scope)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            feedContentArea(scope: scope)
        }
        .background(palette.canvasDetail)
        .task { await controller.loadFeed(store: store) }
        .onChange(of: store.subscriptions) { _, updated in
            controller.syncSubscriptions(updated)
        }
        .sheet(isPresented: $showCrossIssueDigest) {
            NewsletterCrossIssueDigestSheetView(store: store, controller: controller)
        }
    }

    // MARK: - Sticky Top Bar

    private func stickyFeedTopBar(scope: SubscriptionFeedScope) -> some View {
        let progress = scope.progress
        let bulkRead = FeedActionContext.BulkRead(
            items: controller.items,
            sourceName: scope.sourceName,
            sourceAddress: controller.selectedSenderFilter,
            isMarking: controller.isMarkingAllRead,
            localeCode: localeCode
        )
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2 + 2) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentPrimarySoft)
                        Image(systemName: "text.book.closed.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                    }
                    .frame(width: 30, height: 30)

                    Text(scope.sourceName ?? SubscriptionFeedL10n.string("subs_feed.header.title", localeCode: localeCode))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: PlumeMetrics.space2)
                progressPill(progress)
            }

            GeometryReader { geo in
                let width = max(0, geo.size.width)
                let fillColor = progress.isAllCaughtUp ? palette.accentSuccess : palette.accentPrimary
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.surfaceSubtle)
                    Capsule()
                        .fill(fillColor)
                        .frame(width: width * progress.ratio)
                        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: progress.ratio)
                }
            }
            .frame(height: 3.5)
            .accessibilityHidden(true)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: PlumeMetrics.space2) {
                    unreadOnlyToggleChip(unreadCount: progress.unreadCount)
                    senderFilterMenu(selectedSenderLabel: bulkRead.scope)
                    sortMenu
                    Spacer(minLength: PlumeMetrics.space2)
                    crossIssueDigestButton
                    refreshButton
                    markAllReadButton(bulkRead)
                }
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: PlumeMetrics.space2) {
                        unreadOnlyToggleChip(unreadCount: progress.unreadCount)
                        senderFilterMenu(selectedSenderLabel: bulkRead.scope)
                        sortMenu
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: PlumeMetrics.space2) {
                        crossIssueDigestButton
                        refreshButton
                        markAllReadButton(bulkRead)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3 + 2)
        .background(reduceTransparency ? palette.canvasDetail : palette.canvasDetail.opacity(0.94))
    }

    private func progressPill(_ progress: SubscriptionFeedProgress) -> some View {
        let caughtUp = progress.isAllCaughtUp
        return HStack(spacing: 5) {
            Image(systemName: caughtUp ? "checkmark.seal.fill" : "book.pages")
                .font(.system(size: 11, weight: .semibold))
            Text(SubscriptionFeedL10n.formatted(
                "subs_feed.progress.summary", localeCode: localeCode,
                Int64(progress.readCount), Int64(progress.totalCount)
            ))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .monospacedDigit()
        }
        .foregroundStyle(caughtUp ? palette.accentSuccess : palette.inkSecondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(caughtUp ? palette.accentSuccessSoft : palette.surfaceSubtle))
        .overlay(
            Capsule().strokeBorder(
                caughtUp ? palette.accentSuccess.opacity(palette.isDark ? 0.35 : 0.22) : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(SubscriptionFeedL10n.formatted(
            "subs_feed.a11y.progress", localeCode: localeCode,
            Int64(progress.readCount), Int64(progress.totalCount)
        )))
    }

    private func unreadOnlyToggleChip(unreadCount: Int) -> some View {
        let isActive = controller.unreadOnly
        let title = SubscriptionFeedL10n.string("subs_feed.filter.unread_only", localeCode: localeCode)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                controller.setUnreadOnly(!isActive, subscriptions: store.subscriptions)
            }
        } label: {
            pillLabel(isActive: isActive) {
                Circle()
                    .fill(isActive ? palette.accentPrimary : palette.inkTertiary)
                    .frame(width: 6, height: 6)
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isActive ? .semibold : .medium)
            }
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(SubscriptionFeedL10n.formatted(
            "subs_feed.count.unread", localeCode: localeCode, Int64(unreadCount)
        )))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private func senderFilterMenu(selectedSenderLabel: String) -> some View {
        let isFiltered = controller.selectedSenderFilter != nil
        return Menu {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    controller.setSenderFilter(nil, subscriptions: store.subscriptions)
                }
            } label: {
                menuItemLabel(SubscriptionFeedL10n.string("subs_feed.filter.all_senders", localeCode: localeCode), checked: !isFiltered)
            }
            if !controller.senderOptions.isEmpty {
                Divider()
                ForEach(controller.senderOptions) { opt in
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            controller.setSenderFilter(opt.normalizedAddr, subscriptions: store.subscriptions)
                        }
                    } label: {
                        let labelText = opt.unreadCount > 0 ? "\(opt.displayName) (\(opt.unreadCount))" : opt.displayName
                        menuItemLabel(labelText, checked: controller.selectedSenderFilter == opt.normalizedAddr)
                    }
                }
            }
        } label: {
            pillLabel(isActive: isFiltered) {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 10, weight: .semibold))
                Text(selectedSenderLabel)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isFiltered ? .semibold : .medium)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    private var sortMenu: some View {
        Menu {
            ForEach(SubscriptionFeedSort.allCases) { option in
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        controller.setSort(option, subscriptions: store.subscriptions)
                    }
                } label: {
                    menuItemLabel(option.localizedTitle(localeCode: localeCode), checked: controller.sort == option)
                }
            }
        } label: {
            pillLabel(isActive: false) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(controller.sort.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    private var crossIssueDigestButton: some View {
        let isDisabled = controller.items.isEmpty
        return Button {
            showCrossIssueDigest = true
        } label: {
            HStack(spacing: 4.5) {
                Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold))
                Text(NewsletterAiL10n.string("nl_ai.action.cross_digest", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(isDisabled ? palette.inkTertiary : palette.accentAi)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(isDisabled ? palette.surfaceSubtle : palette.accentAiSoft))
            .overlay(
                Capsule().strokeBorder(
                    isDisabled ? palette.borderSubtle : palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .disabled(isDisabled)
    }

    private var refreshButton: some View {
        Button {
            Task { await controller.loadFeed(store: store) }
        } label: {
            pillLabel(isActive: false) {
                if controller.isLoading {
                    ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 11, height: 11)
                } else {
                    Image(systemName: "arrow.clockwise").font(.system(size: 10.5, weight: .semibold))
                }
                Text(SubscriptionFeedL10n.string("subs_feed.action.refresh", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
            }
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .disabled(controller.isLoading)
    }

    private func markAllReadButton(_ context: FeedActionContext.BulkRead) -> some View {
        let isDisabled = context.isDisabled
        return Button {
            Task { await controller.markAllVisibleRead(store: store) }
        } label: {
            HStack(spacing: 5) {
                if controller.isMarkingAllRead {
                    ProgressView().controlSize(.small).scaleEffect(0.72).frame(width: 12, height: 12)
                } else {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11, weight: .semibold))
                }
                Text(context.title)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.semibold)
            .foregroundStyle(isDisabled ? palette.inkSecondary : palette.inkOnAccent)
            .padding(.horizontal, 11)
            .padding(.vertical, 5.5)
            .background(Capsule().fill(isDisabled ? palette.surfaceSubtle : palette.accentPrimary))
            .overlay(Capsule().strokeBorder(isDisabled ? palette.borderSubtle : Color.clear, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(isDisabled)
        .help(Text(SubscriptionFeedL10n.formatted(
            "subs_feed.action.source_target", localeCode: localeCode, context.title, context.scopeIdentity
        )))
        .accessibilityLabel(Text(context.title))
        .accessibilityValue(Text(context.scopeIdentity))
    }

    private func pillLabel<Content: View>(isActive: Bool, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 4.5) {
            content()
        }
        .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(isActive ? palette.surfaceSelection : palette.surfaceSubtle))
        .overlay(Capsule().strokeBorder(isActive ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1))
    }

    @ViewBuilder
    private func menuItemLabel(_ title: String, checked: Bool) -> some View {
        if checked {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }

    // MARK: - Editorial Feed Content

    @ViewBuilder
    private func feedContentArea(scope: SubscriptionFeedScope) -> some View {
        if controller.isLoading && controller.items.isEmpty {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(SubscriptionFeedL10n.string("subs_feed.empty.loading", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if controller.items.isEmpty && controller.unreadOnly && scope.progress.isAllCaughtUp {
            allCaughtUpEmptyState(scope: scope)
        } else if controller.items.isEmpty {
            SubscriptionHubEmptyState(
                icon: "text.book.closed",
                title: scope.noIssuesTitle(localeCode: localeCode),
                subtitle: scope.sourceName == nil
                    ? SubscriptionFeedL10n.string("subs_feed.empty.no_issues.subtitle", localeCode: localeCode)
                    : nil
            )
        } else {
            ScrollView {
                HStack {
                    Spacer(minLength: 0)
                    LazyVStack(spacing: PlumeMetrics.space4) {
                        ForEach(controller.items) { item in
                            SubscriptionFeedIssueCard(item: item, store: store, controller: controller)
                        }
                    }
                    .frame(maxWidth: 740)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, PlumeMetrics.space5)
                .padding(.vertical, PlumeMetrics.space5)
            }
        }
    }

    private func allCaughtUpEmptyState(scope: SubscriptionFeedScope) -> some View {
        VStack(spacing: PlumeMetrics.space4) {
            ZStack {
                Circle().fill(palette.accentSuccessSoft).frame(width: 60, height: 60)
                Circle()
                    .strokeBorder(palette.accentSuccess.opacity(palette.isDark ? 0.32 : 0.20), lineWidth: 1)
                    .frame(width: 60, height: 60)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
            }

            VStack(spacing: 6) {
                Text(scope.caughtUpTitle(localeCode: localeCode))
                    .multilineTextAlignment(.center)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(SubscriptionFeedL10n.string("subs_feed.empty.all_read.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    controller.setUnreadOnly(false, subscriptions: store.subscriptions)
                }
            } label: {
                Text(SubscriptionFeedL10n.string("subs_feed.empty.all_read.show_all", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, PlumeMetrics.space4)
                    .padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentPrimarySoft))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }
}

// MARK: - Editorial Newsletter Card

private struct SubscriptionFeedIssueCard: View {
    let item: SubscriptionFeedItem
    @Bindable var store: AppStore
    @Bindable var controller: SubscriptionFeedController

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var localeCode: String { store.effectiveLocaleCode }
    private var issueContext: FeedActionContext.Issue { .init(item: item, localeCode: localeCode) }
    private var isExpanded: Bool { controller.expandedItemIds.contains(item.id) }
    private var showAiBrief: Bool { controller.aiShowBriefIds.contains(item.id) }
    private var showBilingualRead: Bool { controller.aiShowBilingualIds.contains(item.id) }

    private var defaultAiTargetLanguage: TranslationTargetLanguage {
        NewsletterAiEngine.suggestedTargetLanguage(
            for: "\(item.subject)\n\(controller.expandedBodyById[item.id] ?? item.excerpt)",
            preferredTargetCode: store.settings.ai.targetLanguage,
            uiLocaleCode: localeCode
        )
    }

    private var showAiBriefBinding: Binding<Bool> {
        Binding(
            get: { controller.aiShowBriefIds.contains(item.id) },
            set: { isOn in
                if isOn {
                    controller.aiShowBriefIds.insert(item.id)
                } else {
                    controller.aiShowBriefIds.remove(item.id)
                }
            }
        )
    }

    private var showBilingualBinding: Binding<Bool> {
        Binding(
            get: { controller.aiShowBilingualIds.contains(item.id) },
            set: { isOn in
                if isOn {
                    controller.aiShowBilingualIds.insert(item.id)
                } else {
                    controller.aiShowBilingualIds.remove(item.id)
                }
            }
        )
    }

    private var aiTargetLanguageBinding: Binding<TranslationTargetLanguage> {
        Binding(
            get: { controller.aiTargetLanguage(for: item.id, defaultLanguage: defaultAiTargetLanguage) },
            set: { controller.aiTargetLanguageById[item.id] = $0 }
        )
    }

    private var bilingualDisplayModeBinding: Binding<NewsletterBilingualDisplayMode> {
        Binding(
            get: { controller.aiDisplayMode(for: item.id) },
            set: { controller.aiDisplayModeById[item.id] = $0 }
        )
    }
    private var isUnsubscribingThis: Bool {
        store.isUnsubscribingSender?.lowercased() == item.senderAddr.lowercased()
    }

    private var avatarColor: Color {
        store.accounts.first(where: { $0.id == item.accountId })?.color.swiftUIColor
            ?? deterministicAvatarColor(for: item.senderName)
    }

    var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(
                top: PlumeMetrics.space4 + 2,
                leading: PlumeMetrics.space5,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space5
            ),
            elevation: .card,
            accentBarColor: item.isRead ? nil : palette.accentPrimary
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(alignment: .center, spacing: PlumeMetrics.space2 + 2) {
                    if !item.isRead {
                        Circle().fill(palette.accentPrimary).frame(width: 7, height: 7)
                    }

                    PlumeAvatarBadge(monogram: item.monogram, color: avatarColor, size: 30, shape: .squircle)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.senderName)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Text(relativeTimeString(for: item.date, localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    HStack(spacing: 4) {
                        Image(systemName: "clock").font(.system(size: 10, weight: .medium))
                        Text(SubscriptionFeedEngine.formattedReadingTime(minutes: item.estimatedReadingMinutes, localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .fixedSize(horizontal: true, vertical: false)
                }

                Text(issueContext.subject)
                    .font(.system(size: 17.5, weight: item.isRead ? .medium : .bold, design: .default))
                    .tracking(-0.22)
                    .lineSpacing(3)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                if isExpanded {
                    SubscriptionFeedExpandedBodyView(
                        item: item,
                        controller: controller,
                        localeCode: localeCode
                    )
                } else if !item.excerpt.isEmpty {
                    Text(item.excerpt)
                        .font(.system(size: 13.5, weight: .regular, design: .default))
                        .lineSpacing(4.5)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if showAiBrief || showBilingualRead {
                    NewsletterAiCardOverlayView(
                        item: item,
                        store: store,
                        controller: controller,
                        showBrief: showAiBriefBinding,
                        showBilingual: showBilingualBinding,
                        targetLanguage: aiTargetLanguageBinding,
                        displayMode: bilingualDisplayModeBinding
                    )
                }

                Rectangle().fill(palette.borderSubtle).frame(height: 1).padding(.top, 2)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: PlumeMetrics.space2) {
                        expandToggleButton
                        aiBriefButton
                        bilingualReadButton
                        markReadToggleButton
                        starToggleButton
                        openReaderButton
                        Spacer(minLength: PlumeMetrics.space2)
                        unsubscribeButton
                    }
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        HStack(spacing: PlumeMetrics.space2) {
                            expandToggleButton
                            aiBriefButton
                            bilingualReadButton
                            markReadToggleButton
                            Spacer(minLength: 0)
                        }
                        HStack(spacing: PlumeMetrics.space2) {
                            starToggleButton
                            openReaderButton
                            Spacer(minLength: 0)
                            unsubscribeButton
                        }
                    }
                }
            }
        }
    }

    private var aiBriefButton: some View {
        actionChip(
            icon: "sparkles",
            label: NewsletterAiL10n.string("nl_ai.action.ai_brief", localeCode: localeCode),
            tint: showAiBrief ? palette.accentAi : palette.inkPrimary,
            bg: showAiBrief ? palette.accentAiSoft : palette.surfaceSubtle
        ) {
            ensureInitialTargetLanguage()
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showAiBriefBinding.wrappedValue.toggle() }
        }
    }

    private var bilingualReadButton: some View {
        actionChip(
            icon: "character.book.closed",
            label: NewsletterAiL10n.string("nl_ai.action.bilingual_read", localeCode: localeCode),
            tint: showBilingualRead ? palette.accentPrimary : palette.inkPrimary,
            bg: showBilingualRead ? palette.accentPrimarySoft : palette.surfaceSubtle
        ) {
            ensureInitialTargetLanguage()
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showBilingualBinding.wrappedValue.toggle() }
        }
    }

    private func ensureInitialTargetLanguage() {
        guard controller.aiTargetLanguageById[item.id] == nil else { return }
        controller.aiTargetLanguageById[item.id] = defaultAiTargetLanguage
    }

    private var expandToggleButton: some View {
        actionChip(
            icon: isExpanded ? "chevron.up" : "doc.text",
            label: SubscriptionFeedL10n.string(isExpanded ? "subs_feed.card.collapse" : "subs_feed.card.expand", localeCode: localeCode),
            tint: isExpanded ? palette.accentPrimary : palette.inkPrimary,
            bg: isExpanded ? palette.accentPrimarySoft : palette.surfaceSubtle
        ) {
            Task {
                await controller.toggleExpand(item: item, store: store)
            }
        }
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: isExpanded)
    }

    private var markReadToggleButton: some View {
        actionChip(
            icon: item.isRead ? "envelope.badge" : "checkmark.circle",
            label: SubscriptionFeedL10n.string(item.isRead ? "subs_feed.card.mark_unread" : "subs_feed.card.mark_read", localeCode: localeCode),
            tint: item.isRead ? palette.inkSecondary : palette.accentPrimary,
            bg: item.isRead ? palette.surfaceSubtle : palette.accentPrimarySoft
        ) {
            Task { await controller.markRead(item: item, isRead: !item.isRead, store: store) }
        }
    }

    private var starToggleButton: some View {
        actionChip(
            icon: item.isStarred ? "star.fill" : "star",
            label: SubscriptionFeedL10n.string(item.isStarred ? "subs_feed.card.unstar" : "subs_feed.card.star", localeCode: localeCode),
            tint: item.isStarred ? palette.accentStar : palette.inkSecondary,
            bg: item.isStarred ? palette.accentStarSoft : palette.surfaceSubtle
        ) {
            Task { await controller.toggleStar(item: item, store: store) }
        }
    }

    private var openReaderButton: some View {
        actionChip(
            icon: "arrow.up.right.square",
            label: SubscriptionFeedL10n.string("subs_feed.card.open_reader", localeCode: localeCode),
            tint: palette.inkSecondary,
            bg: palette.surfaceSubtle
        ) {
            Task { await controller.openInReader(item: item, store: store) }
        }
    }

    private var unsubscribeButton: some View {
        let key = isUnsubscribingThis ? "subs_feed.card.unsubscribing" : "subs_feed.card.unsubscribe"
        let title = SubscriptionFeedL10n.string(key, localeCode: localeCode)
        let targetLabel = issueContext.unsubscribeLabel(title)
        return Button {
            Task { await controller.unsubscribe(item: item, store: store) }
        } label: {
            HStack(spacing: 4) {
                if isUnsubscribingThis {
                    ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 11, height: 11)
                } else {
                    Image(systemName: item.unsubscribeOneClick ? "bolt.slash" : "hand.raised")
                        .font(.system(size: 10.5, weight: .medium))
                }
                Text(title)
            }
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.medium)
            .foregroundStyle(palette.accentDanger)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentDangerSoft))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .disabled(store.isUnsubscribingSender != nil)
        .help(Text(targetLabel))
        .accessibilityLabel(Text(targetLabel))
    }

    private func actionChip(
        icon: String,
        label: String,
        tint: Color,
        bg: Color,
        action: @escaping () -> Void
    ) -> some View {
        let targetLabel = issueContext.actionLabel(label)
        return Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold))
                Text(label).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(bg))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(Text(targetLabel))
        .accessibilityLabel(Text(targetLabel))
    }
}
