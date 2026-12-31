import PlumeModels
import SwiftUI

extension InboxBriefingSheet {
    // MARK: - Ask My Inbox Tab

    var askInboxTabContent: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                askInputBar

                BriefingFlowLayout(spacing: PlumeMetrics.space2, lineSpacing: PlumeMetrics.space2) {
                    ForEach(starterPrompts, id: \.self) { prompt in
                        Button {
                            Task { await store.submitAskInbox(question: prompt) }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(palette.accentAi)
                                Text(prompt)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule().fill(palette.surfaceSubtle)
                            )
                            .overlay(
                                Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .disabled(store.isAskingInbox || !store.isConnected)
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.top, PlumeMetrics.space4)
            .padding(.bottom, PlumeMetrics.space3 + 2)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            if store.askInboxNeedsAiConfig {
                aiSetupCard
            } else if store.isAskingInbox {
                VStack(spacing: PlumeMetrics.space3) {
                    ProgressView()
                        .controlSize(.regular)
                    Text(store.l("briefing.ask.loading"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let err = store.askInboxError {
                errorStateCard(message: err) {
                    Task { await store.submitAskInbox() }
                }
            } else if let result = store.askInboxResult {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                        askAnswerCard(result)
                        askCitationsSection(result.citations)
                    }
                    .padding(PlumeMetrics.space5)
                }
            } else {
                VStack(spacing: PlumeMetrics.space2 + 2) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                            .fill(palette.accentAiSoft)
                        Image(systemName: "text.magnifyingglass")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                    }
                    .frame(width: 42, height: 42)

                    Text(store.l("briefing.ask.empty.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                    Text(store.l("briefing.ask.empty.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(PlumeMetrics.space5)
            }
        }
    }

    private var askInputBar: some View {
        let trimmed = store.askInboxQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        let isSubmitDisabled = trimmed.isEmpty || store.isAskingInbox || !store.isConnected

        return HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(trimmed.isEmpty ? palette.inkTertiary : palette.accentAi)

            TextField(
                "",
                text: $store.askInboxQuestion,
                prompt: Text(store.l("briefing.ask.placeholder"))
                    .foregroundStyle(palette.inkTertiary)
            )
            .textFieldStyle(.plain)
            .focusEffectDisabled()
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkPrimary)
            .focused($askFieldFocused)
            .onSubmit {
                guard !isSubmitDisabled else { return }
                Task { await store.submitAskInbox() }
            }

            if !store.askInboxQuestion.isEmpty {
                Button {
                    store.askInboxQuestion = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .accessibilityLabel(store.l("list.search.clear"))
            }

            Button {
                Task { await store.submitAskInbox() }
            } label: {
                HStack(spacing: 5) {
                    if store.isAskingInbox {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.7)
                            .frame(width: 12, height: 12)
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 10.5, weight: .bold))
                    }
                    Text(store.l("briefing.ask.submit"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(isSubmitDisabled ? palette.inkSecondary : palette.inkOnAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(isSubmitDisabled ? palette.surfaceSubtle : palette.accentPrimary)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(isSubmitDisabled ? palette.borderStrong : Color.clear, lineWidth: 1)
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(isSubmitDisabled)
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space3 + 2)
        .padding(.vertical, PlumeMetrics.space2 + 1)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(palette.borderStrong, lineWidth: 1)
        )
    }

    private func askAnswerCard(_ result: AiAskInboxResult) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(store.l("briefing.ask.answer_title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                    Spacer(minLength: PlumeMetrics.space2)

                    Text(store.lf("briefing.ask.retrieved_count", Int64(result.retrievedCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.accentAiSoft))
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                                lineWidth: 1
                            )
                        )
                        .fixedSize(horizontal: true, vertical: false)
                }

                Text(result.answer)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func askCitationsSection(_ citations: [InboxCitation]) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(store.l("briefing.ask.citations_title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                if !citations.isEmpty {
                    Text("\(citations.count)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer(minLength: 0)
            }

            if citations.isEmpty {
                Text(store.l("briefing.ask.no_citations"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            } else {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    ForEach(citations) { citation in
                        citationCard(citation)
                    }
                }
            }
        }
    }

    private func citationCard(_ citation: InboxCitation) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3 + 2,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3 + 2
            ),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
                    Text(citation.senderName)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Text("·")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)

                    Text(citation.subject.isEmpty ? store.l("common.no_subject") : citation.subject)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)

                    Spacer(minLength: PlumeMetrics.space2)

                    if citation.dateTs > 0 {
                        Text(
                            citation.date.formatted(
                                Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: true, vertical: false)
                    }

                    openSourceButton(messageId: citation.messageId)
                }

                if !citation.snippet.isEmpty {
                    Text(citation.snippet)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - Wrapping Flow Layout for Starter Prompt Pills

private struct BriefingFlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var totalWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += lineHeight + lineSpacing
                lineHeight = 0
            }
            currentX += size.width + spacing
            lineHeight = max(lineHeight, size.height)
            totalWidth = max(totalWidth, currentX - spacing)
        }

        return CGSize(
            width: maxWidth.isFinite ? maxWidth : totalWidth,
            height: currentY + lineHeight
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += lineHeight + lineSpacing
                lineHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height)
            )
            currentX += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
