import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI

/// Collapsible Plume Atelier card displaying locally-computed related conversations
/// with explainable reason badges, relevance strength bars, one-click jump, and Search 2.0 handoff.
package struct RelatedThreadsCardView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let candidates: [RelatedThreadCandidate]
    @Binding package var isCollapsed: Bool

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings

    @State private var hoveredRowId: String? = nil
    @State var isAiDrawerExpanded: Bool = false
    @State var aiReport: RelatedThreadSynthesisReport? = nil
    @State var aiHydratedInputs: [RelatedThreadHydratedInput] = []
    @State var isLoadingAiBrief: Bool = false
    @State var aiErrorMessage: String? = nil
    @State var aiTargetLanguage: TranslationTargetLanguage = .en
    @State var showBilingualNarrative: Bool = true
    @State var showAiSynthesizerSheet: Bool = false
    @State var aiSynthesisTask: Task<Void, Never>? = nil

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    private var searchAllQuery: String {
        RelatedThreadsEngine.buildSearchQuery(for: candidates, detail: detail)
    }

    package init(
        store: AppStore,
        detail: MessageDetail,
        candidates: [RelatedThreadCandidate],
        isCollapsed: Binding<Bool>
    ) {
        self.store = store
        self.detail = detail
        self.candidates = candidates
        self._isCollapsed = isCollapsed
    }

    package var body: some View {
        Group {
            if isCollapsed {
                collapsedSummary
            } else {
                expandedCard
            }
        }
        .sheet(isPresented: $showAiSynthesizerSheet) {
            aiSynthesizerSheetSlot
        }
        .onAppear {
            aiTargetLanguage = TranslationTargetLanguage.from(code: store.effectiveLocaleCode)
        }
        .onChange(of: detail.summary.id) {
            resetAiStateForMessageChange()
        }
        .onDisappear {
            aiSynthesisTask?.cancel()
            aiSynthesisTask = nil
        }
    }

    private var expandedCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 9, leading: 14, bottom: 9, trailing: 14),
            elevation: .card,
            accentBarColor: palette.accentPrimary,
            tint: palette.accentPrimary
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                headerRow

                VStack(alignment: .leading, spacing: 5) {
                    ForEach(candidates) { candidate in
                        candidateRow(candidate)
                    }
                }

                footerRow

                if isAiDrawerExpanded {
                    aiDrawerSlot
                        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                }
            }
        }
    }

    // MARK: - Header Summary Bar

    private var headerRow: some View {
        HStack(spacing: 7) {
            summaryCount
            Spacer(minLength: PlumeMetrics.space2)
            aiBriefToggleButton
            collapseButton
        }
    }

    private var collapsedSummary: some View {
        Button(action: toggleCollapsed) {
            HStack(spacing: PlumeMetrics.space2) {
                summaryCount

                Text(RelatedThreadSummary.displaySubject(
                    from: candidates.map { $0.message.subject },
                    fallback: store.l("common.no_subject")
                ))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(RelatedThreadsL10n.string("related_threads.action.expand", localeCode: localeCode))
        .accessibilityHint(RelatedThreadsL10n.string("related_threads.action.expand", localeCode: localeCode))
    }

    private var summaryCount: some View {
        HStack(spacing: 4.5) {
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .foregroundStyle(palette.accentPrimary)
                .accessibilityHidden(true)
            Text(
                RelatedThreadsL10n.format(
                    "related_threads.summary.count",
                    localeCode: localeCode,
                    Int64(candidates.count)
                )
            )
            .fontWeight(.semibold)
            .foregroundStyle(palette.inkPrimary)
            .monospacedDigit()
        }
        .plumeFont(PlumeTypography.caption)
        .fixedSize(horizontal: true, vertical: false)
    }

    private var collapseButton: some View {
        PlumeIconButton(
            systemImage: "chevron.up",
            size: 22,
            iconSize: 10,
            helpText: RelatedThreadsL10n.string("related_threads.action.collapse", localeCode: localeCode),
            accessibilityLabelText: RelatedThreadsL10n.string("related_threads.action.collapse", localeCode: localeCode),
            action: toggleCollapsed
        )
    }

    // MARK: - Candidate Row

    private func candidateRow(_ candidate: RelatedThreadCandidate) -> some View {
        let msg = candidate.message
        let isHovered = hoveredRowId == candidate.id
        let senderTitle = msg.from.displayLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let subjectText = msg.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let displaySubject = subjectText.isEmpty ? store.l("common.no_subject") : subjectText
        let relativeTime = RelatedThreadsL10n.relativeTimeString(for: msg.date, localeCode: localeCode)

        return Button {
            Task { await store.openMessageById(msg.id) }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 7) {
                    PlumeAvatarBadge(
                        name: senderTitle.isEmpty ? msg.from.address : senderTitle,
                        color: deterministicAvatarColor(for: msg.from.address),
                        size: 22,
                        shape: .circle
                    )

                    Text(senderTitle.isEmpty ? msg.from.address : senderTitle)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text(relativeTime)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize()
                }

                HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                    Text(displaySubject)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    strengthIndicator(candidate.strength)
                }

                if !candidate.reasons.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(Array(candidate.reasons.prefix(2).enumerated()), id: \.offset) { _, reason in
                            reasonPill(reason)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(isHovered ? palette.surfaceHover : palette.surfaceSubtle.opacity(0.65))
            )
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99))
        .focusEffectDisabled()
        .onHover { hovering in
            hoveredRowId = hovering ? candidate.id : (hoveredRowId == candidate.id ? nil : hoveredRowId)
        }
        .help(RelatedThreadsL10n.string("related_threads.action.open_thread", localeCode: localeCode))
    }

    // MARK: - Footer Action

    private var footerRow: some View {
        HStack {
            Spacer(minLength: PlumeMetrics.space2)
            PlumeSubtlePillButton(
                title: RelatedThreadsL10n.string("related_threads.action.search_all", localeCode: localeCode),
                systemImage: "magnifyingglass",
                horizontalPadding: 9
            ) {
                store.searchText = searchAllQuery
                Task {
                    await store.loadMessages()
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    // MARK: - Reason Pill & Strength Bar

    private func reasonPill(_ reason: RelatedThreadReason) -> some View {
        let label = RelatedThreadsL10n.reasonLabel(for: reason, localeCode: localeCode)
        let style: (fg: Color, bg: Color) = switch reason {
        case .sharedReference:
            (palette.accentPrimary, palette.accentPrimarySoft)
        case .sharedTopic:
            (palette.accentAi, palette.accentAiSoft)
        case .sameDomain:
            (palette.accentOtp, palette.accentOtpSoft)
        case .sameSender:
            (palette.inkSecondary, palette.surfaceSubtle)
        }

        return Text(label)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(style.fg)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .frame(maxWidth: 112)
            .background(Capsule().fill(style.bg))
    }

    private func strengthIndicator(_ strength: Double) -> some View {
        let clamped = min(1.0, max(0.15, strength))
        let width: CGFloat = 28
        let percent = Int64((clamped * 100).rounded())

        return ZStack(alignment: .leading) {
            Capsule()
                .fill(palette.surfaceSubtle)
                .frame(width: width, height: 3.5)
            Capsule()
                .fill(palette.accentPrimary.opacity(0.85))
                .frame(width: width * clamped, height: 3.5)
        }
        .accessibilityLabel(
            RelatedThreadsL10n.format("related_threads.accessibility.strength", localeCode: localeCode, percent)
        )
    }

    private func toggleCollapsed() {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isCollapsed.toggle()
        }
    }
}
