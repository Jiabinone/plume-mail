import AppKit
import PlumeClient
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI

struct ThreadBriefSheetView: View {
    let brief: ThreadExecutiveBrief
    @Bindable var store: AppStore
    let localeCode: String
    let onJumpToMessage: (String) -> Void

    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var selectedTab: ThreadBriefTab = .overview
    @State private var openQuestionsOnly: Bool = false
    @State private var hoveredItemId: String? = nil
    @State private var copiedItemId: String? = nil
    @State private var didCopyBrief: Bool = false
    @State private var copyBriefResetTask: Task<Void, Never>? = nil
    @State private var copyItemResetTask: Task<Void, Never>? = nil

    @State var aiReport: ThreadAiSynthesisReport? = nil
    @State var isLoadingAiSynthesis: Bool = false
    @State var aiSynthesisError: String? = nil
    @State var aiTargetLanguage: TranslationTargetLanguage = .en
    @State var isAiDrawerExpanded: Bool = false
    @State var showAlignmentSheet: Bool = false
    @State var didCopyAiMarkdown: Bool = false
    @State var aiSynthesisTask: Task<Void, Never>? = nil
    @State var aiCopyResetTask: Task<Void, Never>? = nil

    private var displayedQuestions: [ThreadBriefItem] {
        openQuestionsOnly ? brief.openQuestions.filter { $0.questionStatus != .likelyAnswered } : brief.openQuestions
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            VStack(spacing: PlumeMetrics.space3) {
                kpiStrip
                if isAiDrawerExpanded {
                    aiDrawerSlot
                        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                }
                segmentedTabBar
                tabContent
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)
        }
        .frame(width: 780, height: isAiDrawerExpanded ? 680 : 560)
        .background(palette.canvasDetail)
        .onAppear {
            aiTargetLanguage = TranslationTargetLanguage.from(code: localeCode)
        }
        .onDisappear {
            copyBriefResetTask?.cancel()
            copyBriefResetTask = nil
            copyItemResetTask?.cancel()
            copyItemResetTask = nil
            aiSynthesisTask?.cancel()
            aiSynthesisTask = nil
            aiCopyResetTask?.cancel()
            aiCopyResetTask = nil
        }
        .sheet(isPresented: $showAlignmentSheet) {
            alignmentSheetSlot
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "text.badge.checkmark")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("thread.brief.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if brief.isDemoSample {
                        Text(l("thread.brief.sheet.demo_badge"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentAiSoft))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                Text(
                    brief.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? l("thread.brief.sheet.subtitle")
                        : brief.subject
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiDeepBriefButton
            alignmentReplyHeaderButton
            copyBriefButton

            Button { dismiss() } label: {
                Text(l("thread.brief.sheet.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    private var copyBriefButton: some View {
        let title = l(didCopyBrief ? "thread.brief.sheet.copied_brief" : "thread.brief.sheet.copy_brief")
        let tint = didCopyBrief ? palette.accentSuccess : palette.accentPrimary
        let soft = didCopyBrief ? palette.accentSuccessSoft : palette.accentPrimarySoft

        return Button { copyExecutiveBrief() } label: {
            HStack(spacing: 5) {
                Image(systemName: didCopyBrief ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(soft))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(tint.opacity(palette.isDark ? 0.40 : 0.28), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(l("thread.brief.sheet.copy_brief_help"))
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: didCopyBrief)
    }

    // MARK: - KPI Strip & Tabs

    private var kpiStrip: some View {
        let spanText = brief.spanHours <= 0
            ? l("thread.brief.kpi.span_under_hour")
            : lf("thread.brief.kpi.span_hours", Int64(brief.spanHours))
        let latestSender = brief.lastSenderName.isEmpty ? "—" : brief.lastSenderName

        return HStack(spacing: PlumeMetrics.space2) {
            kpiPill(icon: "envelope", text: lf("thread.brief.kpi.messages", Int64(brief.messageCount)), isAccent: false)
            kpiPill(icon: "person.2", text: lf("thread.brief.kpi.participants", Int64(brief.participantCount)), isAccent: false)
            kpiPill(icon: "clock", text: spanText, isAccent: false)
            kpiPill(icon: "arrow.turn.up.right", text: lf("thread.brief.kpi.ball_in_court", latestSender), isAccent: true)
            Spacer(minLength: 0)
        }
    }

    private func kpiPill(icon: String, text: String, isAccent: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isAccent ? palette.accentPrimary : palette.inkSecondary)
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(isAccent ? palette.accentPrimary : palette.inkPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .background(Capsule().fill(isAccent ? palette.accentPrimarySoft : palette.surfaceCard))
        .overlay(
            Capsule().strokeBorder(
                isAccent ? palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22) : palette.borderSubtle,
                lineWidth: 0.75
            )
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    private var segmentedTabBar: some View {
        HStack(spacing: 4) {
            ForEach(ThreadBriefTab.allCases) { tab in
                let isSelected = selectedTab == tab
                let count = countForTab(tab)
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedTab = tab }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.systemImage).font(.system(size: 11, weight: .medium))
                        Text(tab.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .lineLimit(1)
                        if let count, count > 0 {
                            Text("\(count)")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(isSelected ? palette.accentPrimary.opacity(palette.isDark ? 0.28 : 0.16) : palette.surfaceSubtle))
                        }
                    }
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : Color.clear))
                    .overlay(Capsule().strokeBorder(isSelected ? palette.accentPrimary.opacity(0.32) : Color.clear, lineWidth: 0.75))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
            }
            Spacer(minLength: 0)
        }
        .padding(3)
        .background(Capsule().fill(palette.surfaceSubtle))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func countForTab(_ tab: ThreadBriefTab) -> Int? {
        switch tab {
        case .overview: nil
        case .decisions: brief.decisions.count
        case .questions: brief.openQuestions.count
        case .commitments: brief.commitmentsCount
        }
    }

    // MARK: - Tab Content

    @ViewBuilder
    private var tabContent: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                switch selectedTab {
                case .overview: overviewContent
                case .decisions: decisionsContent
                case .questions: questionsContent
                case .commitments: commitmentsContent
                }
            }
            .padding(.bottom, PlumeMetrics.space2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var overviewContent: some View {
        if !brief.participants.isEmpty {
            sectionHeader(title: l("thread.brief.section.pulse"), icon: "waveform.path.ecg", tint: palette.accentPrimary)
            VStack(spacing: 6) {
                ForEach(brief.participants) { participantPulseCard($0) }
            }
        }

        if brief.totalExtractedCount == 0 {
            emptyStateCard(icon: "tray", message: l("thread.brief.empty.overview"))
        } else {
            if !brief.decisions.isEmpty {
                overviewSection(
                    title: l("thread.brief.section.decisions"), icon: "checkmark.seal.fill", tint: palette.accentSuccess,
                    items: Array(brief.decisions.prefix(3)), totalCount: brief.decisions.count, targetTab: .decisions
                )
            }
            if !brief.openQuestions.isEmpty {
                overviewSection(
                    title: l("thread.brief.section.questions"), icon: "questionmark.bubble.fill", tint: palette.accentWarning,
                    items: Array(brief.openQuestions.prefix(3)), totalCount: brief.openQuestions.count, targetTab: .questions
                )
            }
            let commitmentPreview = Array((brief.deadlines + brief.amounts).prefix(3))
            if !commitmentPreview.isEmpty {
                overviewSection(
                    title: l("thread.brief.section.commitments"), icon: "calendar.badge.clock", tint: palette.accentPrimary,
                    items: commitmentPreview, totalCount: brief.commitmentsCount, targetTab: .commitments
                )
            }
        }
    }

    private func overviewSection(
        title: String, icon: String, tint: Color,
        items: [ThreadBriefItem], totalCount: Int, targetTab: ThreadBriefTab
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionHeader(title: title, icon: icon, tint: tint)
                Spacer()
                if totalCount > items.count {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedTab = targetTab }
                    } label: {
                        Text(lf("thread.brief.section.view_all", Int64(totalCount)))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
            }
            ForEach(items) { briefItemRow($0) }
        }
    }

    private func participantPulseCard(_ participant: ThreadParticipantPulse) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let ratio = min(1.0, max(0.06, participant.shareRatio))
        let pct = Int((participant.shareRatio * 100.0).rounded())
        let gapLabel: String = {
            if let gap = participant.averageReplyGapSeconds {
                return lf("thread.brief.pulse.avg_reply_prefix", ThreadBriefL10n.formatDuration(seconds: gap, localeCode: localeCode))
            }
            return l("thread.brief.pulse.no_reply_gap")
        }()

        return HStack(spacing: PlumeMetrics.space3) {
            PlumeAvatarBadge(
                name: participant.displayName,
                color: deterministicAvatarColor(for: participant.email),
                size: 26,
                shape: .circle
            )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(participant.displayName)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if participant.isVip {
                        Image(systemName: "crown.fill").font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.accentStar)
                    }
                    if participant.isLastSender {
                        Text(l("thread.brief.pulse.last_sender"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                Text(participant.email)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
            .frame(minWidth: 180, alignment: .leading)

            Spacer(minLength: PlumeMetrics.space2)

            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 6) {
                    Text(lf("thread.brief.pulse.messages_count", Int64(participant.messageCount)) + " (\(pct)%)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(palette.inkPrimary)
                    Text("·").foregroundStyle(palette.inkTertiary)
                    Text(gapLabel)
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(palette.inkSecondary)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.surfaceSubtle)
                        Capsule()
                            .fill(participant.isLastSender ? palette.accentPrimary : palette.inkSecondary.opacity(0.45))
                            .frame(width: max(6, geo.size.width * ratio))
                    }
                }
                .frame(width: 150, height: 5)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    @ViewBuilder
    private var decisionsContent: some View {
        if brief.decisions.isEmpty {
            emptyStateCard(icon: "checkmark.seal", message: l("thread.brief.empty.decisions"))
        } else {
            ForEach(brief.decisions) { briefItemRow($0) }
        }
    }

    @ViewBuilder
    private var questionsContent: some View {
        HStack(spacing: 6) {
            questionFilterPill(
                title: lf("thread.brief.questions.filter_all", Int64(brief.openQuestions.count)),
                isSelected: !openQuestionsOnly
            ) { openQuestionsOnly = false }
            questionFilterPill(
                title: lf("thread.brief.questions.filter_open_only", Int64(brief.unresolvedQuestionCount)),
                isSelected: openQuestionsOnly
            ) { openQuestionsOnly = true }
            Spacer(minLength: 0)
        }

        if displayedQuestions.isEmpty {
            let emptyKey = (openQuestionsOnly && !brief.openQuestions.isEmpty)
                ? "thread.brief.empty.questions_open_only"
                : "thread.brief.empty.questions"
            emptyStateCard(icon: "questionmark.bubble", message: l(emptyKey))
        } else {
            ForEach(displayedQuestions) { briefItemRow($0) }
        }
    }

    private func questionFilterPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion, action) } label: {
            Text(title)
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .monospacedDigit()
                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceCard))
                .overlay(Capsule().strokeBorder(isSelected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle, lineWidth: 0.75))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private var commitmentsContent: some View {
        if brief.deadlines.isEmpty && brief.amounts.isEmpty {
            emptyStateCard(icon: "calendar.badge.clock", message: l("thread.brief.empty.commitments"))
        } else {
            if !brief.deadlines.isEmpty {
                sectionHeader(title: l("thread.brief.section.deadlines"), icon: "calendar.badge.clock", tint: palette.accentWarning)
                ForEach(brief.deadlines) { briefItemRow($0) }
            }
            if !brief.amounts.isEmpty {
                sectionHeader(title: l("thread.brief.section.amounts"), icon: "banknote", tint: palette.accentPrimary)
                ForEach(brief.amounts) { briefItemRow($0) }
            }
        }
    }

    // MARK: - Item Row & Shared Components

    private func briefItemRow(_ item: ThreadBriefItem) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let isHovered = hoveredItemId == item.id
        let isCopied = copiedItemId == item.id
        let style = badgeStyle(for: item.kind)

        return HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(style.softTint)
                Image(systemName: style.icon).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(style.tint)
            }
            .frame(width: 26, height: 26)
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 5) {
                Text(item.text)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    Text(item.senderName)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Text("·").foregroundStyle(palette.inkTertiary)
                    Text(relativeTimeString(for: Date(timeIntervalSince1970: TimeInterval(item.dateTs)), localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    if item.kind == .question {
                        questionStatusBadge(for: item)
                    }
                    Spacer(minLength: 0)
                }
            }

            HStack(spacing: 5) {
                Button { copySingleItem(item) } label: {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                        .frame(width: 26, height: 24)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isCopied ? palette.accentSuccessSoft : palette.surfaceSubtle))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
                .focusEffectDisabled()
                .help(l(isCopied ? "thread.brief.item.copied" : "thread.brief.item.copy"))
                .accessibilityLabel(l("thread.brief.item.copy"))

                Button {
                    let targetId = item.messageId
                    dismiss()
                    onJumpToMessage(targetId)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.right.square").font(.system(size: 10.5, weight: .semibold))
                        Text(l("thread.brief.item.jump")).font(.system(size: 10.5, weight: .semibold)).lineLimit(1)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(shape.fill(isHovered ? palette.surfaceHover : palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        .onHover { hovering in
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                hoveredItemId = hovering ? item.id : (hoveredItemId == item.id ? nil : hoveredItemId)
            }
        }
    }

    @ViewBuilder
    private func questionStatusBadge(for item: ThreadBriefItem) -> some View {
        let isAnswered = item.questionStatus == .likelyAnswered
        let text: String = {
            if isAnswered {
                if let responder = item.answeredByName, !responder.isEmpty {
                    return lf("thread.brief.question.status.answered", responder)
                }
                return l("thread.brief.question.status.answered_generic")
            }
            return l("thread.brief.question.status.open")
        }()

        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(isAnswered ? palette.accentSuccess : palette.accentWarning)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(isAnswered ? palette.accentSuccessSoft : palette.accentWarningSoft))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func sectionHeader(title: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(tint)
            Text(title).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
        }
    }

    private func emptyStateCard(icon: String, message: String) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon).font(.system(size: 20, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(message).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, PlumeMetrics.space6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func badgeStyle(for kind: ThreadBriefEntryKind) -> (icon: String, tint: Color, softTint: Color) {
        switch kind {
        case .decision: ("checkmark.seal.fill", palette.accentSuccess, palette.accentSuccessSoft)
        case .question: ("questionmark.bubble.fill", palette.accentWarning, palette.accentWarningSoft)
        case .deadline: ("calendar.badge.clock", palette.accentWarning, palette.accentWarningSoft)
        case .amount: ("banknote.fill", palette.accentPrimary, palette.accentPrimarySoft)
        }
    }

    // MARK: - Helpers & Actions

    private func l(_ key: String) -> String {
        ThreadBriefL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ThreadBriefL10n.string(key, localeCode: localeCode)
        return String(format: template, arguments: args)
    }

    private func copyExecutiveBrief() {
        let markdown = ThreadBriefEngine.exportMarkdown(brief, localeCode: localeCode)
        guard !markdown.isEmpty else { return }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyBrief = true }
        copyBriefResetTask?.cancel()
        copyBriefResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyBrief = false }
        }
    }

    private func copySingleItem(_ item: ThreadBriefItem) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(item.text, forType: .string)

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { copiedItemId = item.id }
        copyItemResetTask?.cancel()
        copyItemResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                if copiedItemId == item.id { copiedItemId = nil }
            }
        }
    }
}
