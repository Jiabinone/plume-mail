import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI
import UniformTypeIdentifiers

struct SubscriptionDigestIssueSheetView: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var window: DigestIssueWindow = .week
    @State private var groupBy: DigestIssueGroupBy = .topic
    @State private var unreadOnly: Bool = false
    @State private var tocVisible: Bool = true
    @State private var activeSectionId: String? = nil

    @State private var rawMessages: [MessageSummary] = []
    @State private var rawSubscriptions: [SubscriptionSenderSummary] = []
    @State var bodyTextById: [String: String] = [:]
    @State private var demoArchivedIds: Set<String> = []
    @State var aiEditor = DigestAiEditorState()

    @State private var isLoading: Bool = false
    @State private var isArchiving: Bool = false
    @State private var showArchiveConfirm: Bool = false
    @State private var didCopyMarkdown: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError: Bool = false
    @State private var feedbackResetTask: Task<Void, Never>? = nil
    @State private var anchorDate: Date = Date()

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var compiledIssue: SubscriptionDigestIssue {
        let visibleMessages = demoArchivedIds.isEmpty
            ? rawMessages
            : rawMessages.filter { !demoArchivedIds.contains($0.id) }
        let visibleSubscriptions = demoArchivedIds.isEmpty
            ? rawSubscriptions
            : rawSubscriptions.filter { !demoArchivedIds.contains($0.latestMessageId) }
        return SubscriptionDigestEngine.compileIssue(
            messages: visibleMessages,
            subscriptions: visibleSubscriptions,
            bodyTextById: bodyTextById,
            window: window,
            groupBy: groupBy,
            unreadOnly: unreadOnly,
            now: anchorDate,
            localeCode: localeCode
        )
    }

    private var dateRangeLabel: String {
        let end = anchorDate
        let start = end.addingTimeInterval(-TimeInterval(window.durationSeconds))
        let formatter = DateIntervalFormatter()
        formatter.locale = Locale(identifier: localeCode.lowercased().hasPrefix("zh") ? "zh_Hans" : "en_US")
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: start, to: end)
    }

    var body: some View {
        let issue = compiledIssue
        VStack(spacing: 0) {
            mastheadBar(issue: issue)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            controlsRow(issue: issue)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            mainReaderBody(issue: issue).frame(maxWidth: .infinity, maxHeight: .infinity)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar(issue: issue)
        }
        .frame(minWidth: 720, idealWidth: 820, minHeight: 500, idealHeight: 600)
        .background(palette.canvasDetail)
        .task { await loadDigestSources() }
        .onChange(of: isDemoActive) { _, _ in
            demoArchivedIds.removeAll()
            Task { await loadDigestSources() }
        }
        .onChange(of: localeCode) { _, _ in
            if isDemoActive { Task { await loadDigestSources() } }
        }
        .onDisappear {
            aiEditor.cancelAll()
            copyResetTask?.cancel()
            copyResetTask = nil
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
        }
        .alert(
            lf("subs_digest.confirm.title", Int64(issue.totalUnread), Int64(issue.totalArticles)),
            isPresented: $showArchiveConfirm
        ) {
            Button(l("subs_digest.confirm.confirm_btn"), role: .destructive) {
                Task { await markReadAndArchive(issue: issue) }
            }
            Button(l("subs_digest.confirm.cancel_btn"), role: .cancel) {}
        } message: {
            Text(l("subs_digest.confirm.message"))
        }
    }

    // MARK: - Masthead & Controls

    private func mastheadBar(issue: SubscriptionDigestIssue) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "book.pages.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(issue.issueTitle)
                        .plumeFont(PlumeTypography.windowTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if isDemoActive {
                        statCapsule(l("subs_digest.sheet.demo_badge"), tint: palette.accentOtp, bg: palette.accentOtpSoft, bold: true)
                    }
                }
                HStack(spacing: 6) {
                    Text(dateRangeLabel).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    Text("·").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    statCapsule(lf("subs_digest.stats.articles", Int64(issue.totalArticles)), tint: palette.inkSecondary, bg: palette.surfaceSubtle)
                    if issue.totalUnread > 0 {
                        statCapsule(lf("subs_digest.stats.unread", Int64(issue.totalUnread)), tint: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                    statCapsule(lf("subs_digest.stats.minutes", Int64(issue.totalReadingMinutes)), tint: palette.inkSecondary, bg: palette.surfaceSubtle)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 28,
                iconSize: 12,
                helpText: l("subs_digest.sheet.refresh"),
                accessibilityLabelText: l("subs_digest.sheet.refresh")
            ) { Task { await loadDigestSources() } }

            footerActionButton(
                title: l("subs_digest.sheet.close"),
                systemImage: nil,
                foreground: palette.inkPrimary,
                background: palette.surfaceCard,
                border: palette.borderSubtle
            ) { dismiss() }
            .keyboardShortcut(.escape, modifiers: [])
            .accessibilityLabel(l("subs_digest.a11y.close"))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(reduceTransparency ? palette.canvasDetail : palette.canvasDetail.opacity(0.96))
    }

    private func controlsRow(issue: SubscriptionDigestIssue) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            Picker("", selection: $window) {
                ForEach(DigestIssueWindow.allCases) { item in
                    Text(item.localizedTitle(localeCode: localeCode)).tag(item)
                }
            }
            .labelsHidden().pickerStyle(.segmented).frame(width: 190)
            .accessibilityLabel(l("subs_digest.a11y.window_picker"))

            Picker("", selection: $groupBy) {
                ForEach(DigestIssueGroupBy.allCases) { item in
                    Text(item.localizedTitle(localeCode: localeCode)).tag(item)
                }
            }
            .labelsHidden().pickerStyle(.segmented).frame(width: 185)
            .accessibilityLabel(l("subs_digest.a11y.groupby_picker"))

            Toggle(isOn: Binding(
                get: { unreadOnly },
                set: { next in PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { unreadOnly = next } }
            )) {
                Text(l("subs_digest.controls.unread_only"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(unreadOnly ? .semibold : .medium)
            }
            .toggleStyle(.button)
            .buttonStyle(PlumePressButtonStyle())
            .tint(palette.accentPrimary)
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: PlumeMetrics.space2)

            aiEditionTriggerPill

            if !issue.sections.isEmpty {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { tocVisible.toggle() }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sidebar.left").font(.system(size: 11, weight: .medium))
                        Text(l(tocVisible ? "subs_digest.controls.toc_hide" : "subs_digest.controls.toc_show"))
                            .plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    }
                    .foregroundStyle(tocVisible ? palette.accentPrimary : palette.inkSecondary)
                    .padding(.horizontal, 9).padding(.vertical, 4.5)
                    .background(Capsule().fill(tocVisible ? palette.accentPrimarySoft : palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(tocVisible ? palette.accentPrimary.opacity(0.28) : palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList)
    }

    // MARK: - Main 2-Column Editorial Layout

    @ViewBuilder
    private func mainReaderBody(issue: SubscriptionDigestIssue) -> some View {
        if isLoading && rawMessages.isEmpty {
            ProgressView().controlSize(.regular).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if issue.sections.isEmpty {
            emptyStateView
        } else {
            ScrollViewReader { scrollProxy in
                HStack(spacing: 0) {
                    if tocVisible {
                        tocSidebar(issue: issue) { sectionId in
                            activeSectionId = sectionId
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                scrollProxy.scrollTo(sectionId, anchor: .top)
                            }
                        }
                        .frame(width: 210)
                        .transition(PlumeMotion.revealTransition(edge: .leading, reduceMotion: reduceMotion))
                        Rectangle().fill(palette.borderSubtle).frame(width: 1)
                    }

                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: PlumeMetrics.space5) {
                            aiEditorialDrawerSlot(issue: issue) { articleId in
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    scrollProxy.scrollTo("article-\(articleId)", anchor: .top)
                                }
                            }
                            ForEach(issue.sections) { section in sectionBlock(section) }
                        }
                        .padding(PlumeMetrics.space4)
                    }
                    .background(palette.canvasDetail)
                }
            }
        }
    }

    private func tocSidebar(
        issue: SubscriptionDigestIssue,
        onSelectSection: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(l("subs_digest.toc.title").uppercased())
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .padding(.horizontal, PlumeMetrics.space3)
                .padding(.top, PlumeMetrics.space3)

            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(issue.sections) { section in
                        let isSelected = activeSectionId == section.id
                        Button { onSelectSection(section.id) } label: {
                            HStack(spacing: PlumeMetrics.space2) {
                                tocLeadingIcon(for: section)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(section.title)
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(isSelected ? .semibold : .medium)
                                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                                        .lineLimit(1)
                                    Text(lf("subs_digest.toc.section_meta", Int64(section.articles.count), Int64(section.totalMinutes)))
                                        .plumeFont(PlumeTypography.timestamp)
                                        .foregroundStyle(palette.inkTertiary)
                                }
                                Spacer(minLength: 4)
                                if section.unreadCount > 0 {
                                    Circle().fill(palette.accentPrimary).frame(width: 6, height: 6)
                                }
                            }
                            .padding(.horizontal, 9).padding(.vertical, 6)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.surfaceSelection : Color.clear))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.surfaceSelectionBorder : Color.clear, lineWidth: 1))
                            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .accessibilityLabel(lf("subs_digest.a11y.toc_item", section.title))
                    }
                }
                .padding(.horizontal, PlumeMetrics.space2)
                .padding(.bottom, PlumeMetrics.space3)
            }
        }
        .background(palette.canvasList)
    }

    @ViewBuilder
    private func tocLeadingIcon(for section: DigestIssueSection) -> some View {
        if groupBy == .topic, let bucket = section.articles.first?.topicBucket {
            Image(systemName: bucket.sfSymbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
                .frame(width: 18, height: 18)
        } else {
            PlumeAvatarBadge(monogram: section.articles.first?.monogram ?? "@", color: palette.accentPrimary, size: 18, shape: .squircle)
        }
    }

    private func sectionBlock(_ section: DigestIssueSection) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
                if groupBy == .topic, let bucket = section.articles.first?.topicBucket {
                    Image(systemName: bucket.sfSymbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                }
                Text(section.title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                if !section.subtitle.isEmpty {
                    Text("· \(section.subtitle)").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1)
                }
                Spacer(minLength: 4)
            }
            .padding(.bottom, 2)
            .overlay(alignment: .bottom) { Rectangle().fill(palette.borderSubtle).frame(height: 1) }
            .id(section.id)

            ForEach(section.articles) { article in
                articleCard(article)
                    .id("article-\(article.messageId)")
            }
        }
    }

    private func articleCard(_ article: DigestArticleItem) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                PlumeAvatarBadge(monogram: article.monogram, color: palette.accentPrimary, size: 26, shape: .squircle)
                VStack(alignment: .leading, spacing: 1) {
                    Text(article.senderName)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(formattedArticleDate(article.publishedDate))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: PlumeMetrics.space2)
                if article.isUnread {
                    HStack(spacing: 4) {
                        Circle().fill(palette.accentPrimary).frame(width: 6, height: 6)
                        Text(l("subs_digest.article.unread_badge"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentPrimary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                    .fixedSize(horizontal: true, vertical: false)
                }
                statCapsule(lf("subs_digest.article.reading_minutes", Int64(article.readingMinutes)), tint: palette.inkSecondary, bg: palette.surfaceSubtle)
            }

            Text(article.subject)
                .plumeFont(PlumeTypography.windowTitle)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if !article.takeaways.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("subs_digest.article.takeaways_label").uppercased())
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.accentPrimary)
                    ForEach(article.takeaways, id: \.self) { point in
                        Text(point).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 8).padding(.horizontal, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft.opacity(palette.isDark ? 0.65 : 0.55)))
                .overlay(alignment: .leading) {
                    Rectangle().fill(palette.accentPrimary).frame(width: 3).clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                }
            }

            if !article.excerpt.isEmpty {
                Text(article.excerpt).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Text(article.topicBucket.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                Spacer(minLength: PlumeMetrics.space2)
                footerActionButton(
                    title: l("subs_digest.article.open_original"),
                    systemImage: "arrow.up.forward.square",
                    foreground: palette.accentPrimary,
                    background: palette.accentPrimarySoft,
                    border: nil
                ) { openOriginal(article) }
            }
            .padding(.top, 2)
        }
        .padding(PlumeMetrics.space4)
        .background(shape.fill(palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                palette.isDark ? palette.specularRimGradient : LinearGradient(colors: [palette.borderSubtle], startPoint: .top, endPoint: .bottom),
                lineWidth: 1
            )
        )
    }

    private var emptyStateView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                Circle().fill(palette.accentPrimarySoft).frame(width: 56, height: 56)
                Image(systemName: "book.closed").font(.system(size: 22, weight: .medium)).foregroundStyle(palette.accentPrimary)
            }
            VStack(spacing: 4) {
                Text(l("subs_digest.empty.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("subs_digest.empty.subtitle"))
                    .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 360)
            }
            HStack(spacing: PlumeMetrics.space2) {
                if window != .month {
                    Button(l("subs_digest.empty.expand_month")) {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { window = .month }
                    }.buttonStyle(.borderedProminent).controlSize(.small)
                }
                if unreadOnly {
                    Button(l("subs_digest.empty.show_all")) {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { unreadOnly = false }
                    }.buttonStyle(.bordered).controlSize(.small)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    // MARK: - Footer Actions

    private func footerBar(issue: SubscriptionDigestIssue) -> some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            if let feedbackMessage {
                HStack(spacing: 5) {
                    Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                    Text(feedbackMessage).plumeFont(PlumeTypography.caption).lineLimit(1)
                }
                .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.accentSuccess)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill(feedbackIsError ? palette.accentDangerSoft : palette.accentSuccessSoft))
            }

            Spacer(minLength: PlumeMetrics.space2)

            footerActionButton(
                title: l(didCopyMarkdown ? "subs_digest.action.copied_markdown" : "subs_digest.action.copy_markdown"),
                systemImage: didCopyMarkdown ? "checkmark" : "doc.on.doc",
                foreground: didCopyMarkdown ? palette.accentSuccess : palette.inkPrimary,
                background: didCopyMarkdown ? palette.accentSuccessSoft : palette.surfaceCard,
                border: palette.borderSubtle,
                isDisabled: issue.totalArticles == 0
            ) { copyMarkdown(issue: issue) }

            footerActionButton(
                title: l("subs_digest.action.export_html"),
                systemImage: "arrow.down.doc",
                foreground: palette.inkPrimary,
                background: palette.surfaceCard,
                border: palette.borderSubtle,
                isDisabled: issue.totalArticles == 0
            ) { exportHTML(issue: issue) }

            footerActionButton(
                title: l(isArchiving ? "subs_digest.action.archiving" : "subs_digest.action.archive_issue"),
                systemImage: isArchiving ? nil : "archivebox",
                isBusy: isArchiving,
                foreground: palette.inkOnAccent,
                background: palette.accentPrimary,
                border: nil,
                isDisabled: issue.totalArticles == 0 || isArchiving
            ) { showArchiveConfirm = true }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Actions & Data Loading

    private func loadDigestSources() async {
        isLoading = true
        defer { isLoading = false }
        anchorDate = Date()

        if isDemoActive {
            let fixtures = SubscriptionDigestEngine.demoIssueFixtures(now: anchorDate, localeCode: localeCode)
            rawMessages = fixtures.messages
            rawSubscriptions = fixtures.subscriptions
            bodyTextById = fixtures.bodyTextById
            return
        }

        if store.subscriptions.isEmpty { await store.loadSubscriptions() }
        rawSubscriptions = store.subscriptions

        var fetched: [MessageSummary]
        do {
            fetched = try await store.client.searchMessages(query: "category:newsletters", limit: 120)
        } catch {
            fetched = []
        }

        let activeAddrs = Set(rawSubscriptions.filter { !$0.isUnsubscribed }.map { SubscriptionFeedEngine.normalizeAddress($0.senderAddr) })
        var seenIds = Set(fetched.map(\.id))
        for msg in store.messages where !seenIds.contains(msg.id) {
            let norm = SubscriptionFeedEngine.normalizeAddress(msg.from.address)
            if msg.category == .newsletters || activeAddrs.contains(norm) {
                seenIds.insert(msg.id)
                fetched.append(msg)
            }
        }
        rawMessages = fetched
    }

    private func copyMarkdown(issue: SubscriptionDigestIssue) {
        let md = SubscriptionDigestEngine.renderMarkdown(issue: issue, localeCode: localeCode)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)

        copyResetTask?.cancel()
        didCopyMarkdown = true
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            didCopyMarkdown = false
        }

        let message = lf("subs_digest.toast.copied_markdown", Int64(issue.totalArticles))
        showFeedback(message, isError: false)
        store.showActionToast(message)
    }

    private func exportHTML(issue: SubscriptionDigestIssue) {
        let panel = NSSavePanel()
        panel.title = l("subs_digest.export.panel_title")
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.html]
        panel.nameFieldStringValue = l("subs_digest.export.default_filename")
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        let html = SubscriptionDigestEngine.renderPrintableHTML(issue: issue, localeCode: localeCode)
        do {
            try Data(html.utf8).write(to: destURL, options: .atomic)
            let message = lf("subs_digest.toast.exported_html", destURL.lastPathComponent)
            showFeedback(message, isError: false)
            store.showActionToast(message)
        } catch {
            let message = lf("subs_digest.toast.export_failed", error.localizedDescription)
            showFeedback(message, isError: true)
            store.showActionToast(message)
        }
    }

    private func markReadAndArchive(issue: SubscriptionDigestIssue) async {
        let articles = issue.sections.flatMap(\.articles)
        guard !articles.isEmpty, !isArchiving else { return }
        isArchiving = true
        defer { isArchiving = false }

        let articleIds = Set(articles.map(\.messageId))
        if isDemoActive {
            for idx in rawMessages.indices where articleIds.contains(rawMessages[idx].id) { rawMessages[idx].isRead = true }
            demoArchivedIds.formUnion(articleIds)
            let message = lf("subs_digest.toast.archived_demo", Int64(articles.count))
            showFeedback(message, isError: false)
            store.showActionToast(message)
            return
        }

        let summaries = articles.compactMap(\.sourceSummary)
        let unreadTargets = summaries.filter { !$0.isRead }
        let readOk = unreadTargets.isEmpty ? true : await store.setMessagesRead(unreadTargets, isRead: true)
        let archiveOk = await store.archiveMessages(summaries)

        if readOk && archiveOk {
            rawMessages.removeAll { articleIds.contains($0.id) }
            rawSubscriptions.removeAll { articleIds.contains($0.latestMessageId) }
            let message = lf("subs_digest.toast.archived_issue", Int64(summaries.count))
            showFeedback(message, isError: false)
            store.showActionToast(message)
            await store.loadSubscriptions()
        } else {
            let message = l("subs_digest.toast.archive_partial_failed")
            showFeedback(message, isError: true)
            store.showActionToast(message)
        }
    }

    private func openOriginal(_ article: DigestArticleItem) {
        if isDemoActive && !store.messages.contains(where: { $0.id == article.messageId }) {
            if let fallback = store.messages.first(where: { $0.category == .newsletters }) ?? store.messages.first {
                store.openMessageInInbox(id: fallback.id)
            }
            dismiss()
            return
        }
        store.openMessageInInbox(id: article.messageId)
        dismiss()
    }

    // MARK: - Small UI Helpers

    private func statCapsule(_ text: String, tint: Color, bg: Color, bold: Bool = false) -> some View {
        Text(text)
            .font(bold ? .system(size: 10, weight: .semibold) : PlumeTypography.timestamp.font)
            .foregroundStyle(tint)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func footerActionButton(
        title: String,
        systemImage: String?,
        isBusy: Bool = false,
        foreground: Color,
        background: Color,
        border: Color?,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if isBusy {
                    ProgressView().controlSize(.small).scaleEffect(0.72).frame(width: 12, height: 12)
                } else if let systemImage {
                    Image(systemName: systemImage).font(.system(size: 11, weight: .semibold))
                }
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(background))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(border ?? Color.clear, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .disabled(isDisabled)
        .fixedSize(horizontal: true, vertical: false)
    }

    private func formattedArticleDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: localeCode.lowercased().hasPrefix("zh") ? "zh_Hans" : "en_US")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    func showFeedback(_ message: String, isError: Bool) {
        feedbackResetTask?.cancel()
        feedbackMessage = message
        feedbackIsError = isError
        feedbackResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            feedbackMessage = nil
        }
    }

    private func l(_ key: String) -> String { SubscriptionDigestL10n.string(key, localeCode: localeCode) }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: SubscriptionDigestL10n.string(key, localeCode: localeCode), arguments: args)
    }
}
